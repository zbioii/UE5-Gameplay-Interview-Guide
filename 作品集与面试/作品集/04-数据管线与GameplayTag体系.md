# 04 · 数据管线与 GameplayTag 体系

> 这是我给一个 UE5 生存 RPG 做的**数据层**：14 张权威表、13 个 RowStruct、70 条可执行校验规则、2,708 个 GameplayTag。全部是 DataTable / GameplayTag 这类 Gameplay 基础设施，不是 UI 也不是角色控制器——但它决定了**内容能不能被批量生产而不崩**。
> 数据规模：14 张 CSV、521 数据行、223 个字段，全部带 UTF-8 BOM、LF、`Name` 首列，行名即主键。

## §1 数据管线全貌

```
L0  LevelCurve(50×17)   Vehicle(6×15)   Item(166×17)   POIType(18×11)
                                                             │
L1                        POI(45×14) ───────────────────────┘
                          NPC(25×20) ──► POI.Name
                                 │
L2                        EventTemplate(17×17) ──► POIType.TypeTag
                                 │
L3                        EventInstance(12×17) ──► EventTemplate.Name
                                 │
L4    EventText(30×12) ◄─────────┘            DialogueLine(54×12) ──► NPC（自引用）
      SideQuest(8×12) ──► T* / E* / Q*        Ally(8×17)  ──► NPC
      Enemy(26×23) ──► Item / POIType          Recipe(54×19) ──► Item
```

**为什么分 5 层**：外键指向的那张表必须先存在，否则导入后的悬空引用只能靠人肉回查。L0 四张表没有任何表外键；L4 六张表全是叶子。

**为什么跨表引用用 `FName` 而不是 `FDataTableRowHandle`**（面试常追问）：
1. **资产级循环依赖**：RowHandle 是结构体里的资产引用，A 表引用 B、B 又引用 A 时，DataTable 的加载顺序不可控，CDO 加载期可能拿到半初始化的表。`FName` 只是字符串，零依赖。
2. **Excel 填不了**：CSV 里 RowHandle 得写成 `(DataTable="/Game/...",RowName="T05")`，策划不可能手填；路径一改，全表失效且**不报错**。
3. **校验成本**：`FName` 比较是一次字符串查找，RowHandle 要 Resolve 资产才能判悬空。

## §2 主键与外键设计

**三层主键，各管一层，绝不混用**：

| 层 | 键 | 类型 | 例 | 谁用 |
|---|---|---|---|---|
| 表行 | `Name` | `FName` | `Checkpoint` / `E05` / `T01` | 资产引用、存档、日志 |
| 类别 | `TypeTag` | `FGameplayTag` | `POI.Checkpoint` | 事件匹配、刷怪、音频 |
| 实例 | `ZoneTag` + Actor 名 | tag + `FName` | `Zone.Ruin.Church` + `BP_POI_Church_01` | 关卡、状态写回 |

铁律：**中文显示名永不作为键**（会本地化、会改字、会重复）。

**F1–F6 外键方向表**（全部 Error，悬空即整批回滚）：

| # | 源 | 方向 | 目标 |
|---|---|---|---|
| F1 | `EventInstance.TemplateName` | → | `EventTemplate.Name` |
| F2 | `EventTemplate.POITypes[]` | → | `POIType.TypeTag` |
| F3 | `SideQuest.PrereqEvent`（按 `T*`/`E*`/`Q*`/`Event.*` 路由） | → | 三张表 |
| F4 | `POI.TypeTag` | → | `POIType.Name` |
| F5 | `EventText.EventId` | → | `EventInstance.Name` |
| F6 | `POI.ZoneTag` | → | 已注册 `Zone.*` tag |

**为什么 `OnPostDataImport` 里不能做跨表校验**：它是**逐行**回调，参数里的 `InDataTable` 只有当前表，看不到别的表。硬要跨表就得在导入中途 `LoadObject` 另一张表——此时那张表可能还没导入完或是脏的，**校验会基于半成品误判**。正确做法是两阶段：逐行钩子只做行内校验（类型、枚举、tag 合法性），跨表校验放在两表都导入完成后的 `UAshDataSubsystem::ValidateForeignKeys()`，且**必须先于**派生逻辑（派生会覆写字段，把悬空引用一起掩盖）。

## §3 校验体系：70 条规则，七类

| 类别 | 条数 | 管什么 |
|---|---|---|
| S 结构 | 12 | 首列名、列数一致、无注释行/图例行、BOM、换行、引号、空行 |
| P 主键 | 6 | 唯一、非空、全 ASCII、前缀约定 |
| F 外键 | 13 | §2 的 F1–F6 + 7 条扩展（Item/Enemy/Ally/DialogueLine） |
| T 类型枚举 | 12 | bool 只 0/1、枚举白名单、数值区间、五轴合计 |
| D 分隔符 | 7 | 值列表 `;` / 纯引用多选 `|` / 文本列豁免 / 元素内禁半角分隔符 |
| G tag | 6 | 必须存在于 2,708 条权威 tag 表、段数、域白名单、大小写 |
| N 跨表数量 | 7 | `ΣEventCount = POI 行数`、`CRCapOK` 50/50、人口账 |
| C 内容 | 7 | 三分支非空、每分支至少一条代价、代价必须带数字 |
| **合计** | **70** | **Error 56 / Warn 12 / Info 2** |

三条最有代表性的规则原文：

- **S01（结构）**：`首列必须是 Name；header[1] != "Name" 且不是例外表（LevelCurve 允许 Level）→ Error` → `[S01] {表}.header[1]="{值}"，应为 "Name"`
- **N01（跨表数量）**：`Σ POIType.EventCount 必须 = POI 行数` → `[N01] ΣEventCount={n}，POI 行数={m}`（实测 45 = 45）
- **G01（tag）**：`所有 tag 列值必须存在于 Tag_全量2709_原始导出.csv 的 Tag 列` → `[G01] {表}.row[{行号}].{列}="{值}" 不在 tag 表（2708 条）`

判定口径：每条都写成"`X` 必须 `Y`"，不读代码也能判。**新增 Error 级规则必须走评审**（会阻断导入），Warn/Info 可自行登记。

## §4 GameplayTag 体系（GAS 相关，这部分最能聊）

权威源是 `DT_GameplayTag` 资产的全量导出：**2,709 行 / 2,708 个唯一 tag**（有 1 条重复行：`角色.状态.减益.其他疾病.烧伤`），10 个一级域：

| 域 | 条数 | 域 | 条数 |
|---|---|---|---|
| 物品 | 784 | 载具 | 145 |
| 角色 | 488 | 环境 | 104 |
| 世界 | 448 | 声音 | 61 |
| NPC | 301 | 游戏 | 44 |
| GameplayCue | 300 | UI | 34 |

**我做的一个"不做"决定：取消 ASCII 迁移。**
评审规范原本要求"全 ASCII、2–4 段、PascalCase"。我实测后否决了整库迁移，理由是**量化过**的：
1. UE 对非 ASCII GameplayTag **完全支持**——`InvalidTagCharacters` 只含 `"` `'` `,`，中文不会报错；
2. **2,699 / 2,708 = 99.67% 零引用**：全量扫 2,903 个 `.uasset`/`.umap`（2,787 MB）后，只有 **9 个唯一 tag 被 14 个真实资产引用（0.33%）**，且全在射击/GAS 原型链路；`Source/**` 里 `FGameplayTag` 出现 **0 次**，代码层根本没接；
3. 迁移 2,699 行是纯成本、零收益，而中文名 `物品.武器属性.伤害类型.电烧伤` 对中文策划+中文文档的可读性高于 `Damage.Type.Electric`。

结论：**只把有引用的 9 条纳入受控命名，其余保持原样**。旧的"收敛到 236 条 ASCII"作废。

**清污方案（已算净变化）**：2709 − 51（停用外来 IP，全部 0 引用）− 6（合并）− 1（重复行）+ 21（叙事缺口新增）= **2,672 行**。其中 `世界.组织` 81 条需全部处置（外来 IP 残留集中在这里）。停用分 C1 奇幻 30 / C2 赛博 9 / C3 江湖 12。

## §5 CSV ↔ DataTable 的工程坑（都踩过）

1. **CSV 必须带 UTF-8 BOM**。`FFileHelper::BufferToString` 只认 BOM；没有 BOM 就按 ANSI 逐字节转，中文表头解码失败 → `Name` 列认不出 → **导入 0 行且不报错**（编辑器只显示"导入成功"）。这是最耗时的 bug 类型：静默失败，只能靠"行数对不上"反查。
2. **首列必须是 `Name`**。DataTable 的行名是 `FTableRowBase` 自带的隐式 `RowName`，首列只用来填它。**结构体里再声明 `FName Name` 字段 = 同一列同时喂行名和字段，必然错位或整列丢失**。唯一例外是数值曲线表（`LevelCurve` 首列 `Level`）。
3. **数组列没有原生 CSV 语法**。引擎只认 `(A,B)`；`TArray<FGameplayTag>` **完全不支持 CSV 导入**（tag 是结构体，不是可 `ImportText` 的标量）。所以数组列一律声明成 `TArray<FString>`，在 `OnPostDataImport` 里按约定分隔符拆、校验、再转 `FName`/`FGameplayTag`。
4. **`bool` 只写 `0/1`**。Excel 会把布尔值统一成大写的 `TRUE`，中文版还会把"是否"本地化成"是/否"，两种都会被 `ImportText` 静默解析失败 → 变 `false`。
5. **注释行 / 类型图例行会被当成数据行**。CSV 没有注释语法，任何第 2 行的 `FName/物品ID,...` 图例行都会变成一条垃圾记录，还会让整表列数校验失败。

## §6 这套东西的可复用价值

**能直接搬的（跨项目通用）**：① `verify_tables.ps1` 那套结构+外键自检脚本（只读、幂等、退出码即结论）；② 70 条规则总表（去重编号+严重度+报错文案模板）；③ 5 层导入依赖表（任何「表引用表」的项目都长这样）；④ `FName` 外键 / `TArray<FString>` + `OnPostDataImport` / BOM 这三条结论本身。
**不能搬的**：具体 tag 值、表名、域划分——那些是内容，不是架构。

**做到什么程度算"工程化"**：不是"用了 DataTable"，而是**任何一条数据违规都能在导入前被一条命令判死，且报错能直接定位到表/行/列/规则 ID**。这套管线达到的是：521 行数据、70 条规则、一条命令、退出码 0/1，人不需要读代码就能判断数据能不能上线。


