# Demo 拍摄 · 操作步骤（照着敲版）

> 配套 `docs/Demo拍摄单_BIgworld.md`（机位数据）。本文只写"**怎么按**"，0 次编辑器调用、纯复制粘贴。
> API 已逐个核对 5.7 头文件：`ULevelEditorSubsystem::EditorRequestBeginPlay/EndPlay/SaveCurrentLevel/IsInPlayInEditor`、**`UGameplayStatics::SetGamePaused`（注意：在 GameplayStatics，不是 SystemLibrary）**、`UKismetRenderingLibrary::CreateRenderTarget2D/ExportRenderTarget/ClearRenderTarget2D`、`USceneCaptureComponent2D::CaptureScene`。
## §0 公共准备与出图模板（六个机位都复用）
**① 进 PIE 前（每轮光照只做一次）**
```python
import unreal
les = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
les.load_level("/Game/0_/Map/Text/BIgworld")     # 确认在 BIgworld（EditorStartupMap 已是它）
les.save_current_level()                         # 有 dirty 就先存，避免"改图不保存"
les.editor_request_begin_play()
```
**② 出图模板（一张图 = 一次调用，别拆开）**
```python
def shoot(x, y, z, pitch, yaw, fov, name):
    w  = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    rt = unreal.KismetRenderingLibrary.create_render_target2d(w, 1920, 1080, unreal.TextureRenderTargetFormat.RTF_RGBA8)
    sc = unreal.get_editor_subsystem(unreal.EditorActorSubsystem).spawn_actor_from_class(
            unreal.SceneCapture2D, unreal.Vector(x, y, z), unreal.Rotator(0, yaw, pitch))
    cc = sc.capture_component2d
    cc.texture_target, cc.fov_angle, cc.post_process_blend_weight = rt, fov, 1.0
    cc.capture_scene()
    unreal.KismetRenderingLibrary.export_render_target(w, rt, r"F:/MyProject/UE5.4/AshlandFarm/Saved/DemoShots", name)
    sc.destroy_actor(); unreal.KismetRenderingLibrary.clear_render_target2d(w, rt)   # 当场销毁
```
**③ 失败预案（三种）**
- **视角没到/构图不对**：坐标是点不是视锥，先复核 `pitch/yaw`；偏 >200 uu 就改参数重跑 `shoot`，**别用鼠标微调**（不可复现）。
- **画面全黑**：① 先看是否处于暂停态——**PIE 暂停时视口不刷新**（`ad0f2ce0` 实测），出图前 `unreal.GameplayStatics.set_game_paused(w, False)` 等 1–2 s；② 确认 `post_process_blend_weight=1.0` 与 `capture_scene()` 都执行了；③ 仍黑换 `RTF_RGBA16f`（HDR 下 RGBA8 可能过曝成白）。
- **PIE 起不来**：`is_in_play_in_editor()` 为 False 就别继续；看 Output Log 是否卡在 shader 编译（大地图首轮 PSO 可能数分钟）。
**④ 拍完退出（每轮一次）**：`les.editor_request_end_play()`。**铁律**：`SceneCapture2D` 与 RT 必须**同一次调用**内创建→使用→销毁，跨调用持有会被 GC（`World Memory Leaks` fatal）。
## C4 集装箱阵地（正午组第 1 张）
- **① 前置**：本轮方向光 7,600 K（见拍摄单 §Y），无其它前置。
- **② 操作**：`shoot(-15200, 16600, -1150, -4, 180, 90, "demo_C4.png")`；静物可先 `set_game_paused(True)`，出图后立刻 `False`。
- **③ 失败预案**：同 §0-③；集装箱被裁 → FOV 90→100 或后退 5 m。
- **④ 退出**：同 §0-④。
## C5 物资点（正午组第 2 张）
- **① 前置**：无需时段。若要补拍弹药箱，本轮多跑一次 `shoot(-16700,14950,-1150,-8,24,60,"demo_C5b.png")`（方位差 66°，原 yaw 拍不到）。
- **② 操作**：`shoot(-16700, 14950, -1150, -8, 90, 60, "demo_C5.png")`；建议暂停。
- **③ 失败预案**：同 §0-③；只想拍 2 件时 FOV 60→45。
- **④ 退出**：同 §0-④。
## C1 出生点第一眼（正午组第 3 张）
- **① 前置**：⚠ **先把 PlayerStart 的 yaw 从默认改成 −42° 并保存关卡**（唯一要动的既有资产，需批准）；不改只能拍到空地。
- **② 操作**：`shoot(-20305, 19174, -1195, -3, -42, 90, "demo_C1.png")`；**不暂停**（保留草丛与运行时观感）。
- **③ 失败预案**：同 §0-③；看不到营地 = yaw 没生效，回去查 PlayerStart 是否保存成功。
- **④ 退出**：同 §0-④；正午组完。
## C3 篝火 + 三盏点光（黄昏组第 1 张）
- **① 前置**：切黄昏配光（sun 5,200 K、低角度）并重进 PIE；确认 `LD_FIRE_LIGHT`/`LD_LAMP_A`/`LD_LAMP_B` 三盏点光仍在。
- **② 操作**：`shoot(-15800, 15100, -1150, -5, 138, 75, "demo_C3.png")`；**不暂停**（要火苗与点光波动）。
- **③ 失败预案**：同 §0-③；火堆不亮 = 时段没切（正午拍不到火），不是机位问题。
- **④ 退出**：同 §0-④。
## C2 围栏门户（黄昏组第 2 张）
- **① 前置**：⚠ **先看围栏段方向是否一致**——`LD_FENCE_00~04` 五段是同一个 `ModularLeft` 模块、yaw 全 0，全一致画面会像复制粘贴；一致就侧移 45° 拍纵深避开重复感。
- **② 操作**：`shoot(-14200, 15100, -1150, -2, 180, 90, "demo_C2.png")`；静物可暂停。
- **③ 失败预案**：同 §0-③；开口没居中 → 机位 ±200 uu 平移重拍，别改 FOV。
- **④ 退出**：同 §0-④。
## C6 破车 + 土路贴花 + 天际线（黄昏组第 3 张）
- **① 前置（必做）**：选中 `LD_PAD` 读包围盒：`a = [x for x in eas.get_all_level_actors() if x.get_actor_label()=="LD_PAD"][0]; o, e = a.get_actor_bounds(False); print(o.z, e)`
  - `o.z − (−1520) ≈ 0` → **中心枢轴**：盒体 `z −2820..−220`，顶面高出地面约 11 m，C6 机位 `(−18700,14900,−1180)` **正落在盒内** → 机位抬到 **`z ≈ +80`**，或 `y` 挪到 **>16000** 之外。
  - `o.z` 明显低于 −1520 → 底面枢轴，原机位可用。
- **② 操作**：`shoot(-18700, 14900, Z, -2, -31, 90, "demo_C6.png")`，`Z` 按 ① 取 −1180 或 +80。
- **③ 失败预案**：同 §0-③；**发黑且贴脸** = 拍进 `LD_PAD` 内部，按 ① 抬机位。
- **④ 退出**：同 §0-④；两轮拍完。
## §X 一次 PIE 能连拍几张
| 轮次 | 时段 | 连拍 | 为什么这么分组 |
|---|---|---|---|
| 1 | 正午灰降（7,600 K） | **C4 → C5 → C1（3 张）** | 三张都吃平光；C1 放最后——新开 PIE 玩家就出生在那儿，省一次传送 |
| 2 | 黄昏（5,200 K） | **C3 → C2 → C6（3 张）** | 都吃暖冷对比；由内向外走（火堆→门户→天际），路线不回头 |

两轮各 3 张 = **共 2 次 PIE**。切换光照必须重进 PIE：方向光是世界级参数，且**阴影方向不许突变**（拍摄单 §Y 铁律）。
## §Y 五个"照这步骤也会翻车"的地方
1. **桥超时**：单次脚本超过 60 s 会被断开。`shoot` 只做一张（≈3–5 s），**绝不把 6 张写一个循环**。
2. **PIE 暂停时视口不刷新**：暂停后肉眼看到旧画面，容易误判构图。要确认先 `set_game_paused(False)` 等 1–2 s。
3. **SceneCapture / RT 跨调用被 GC**：创建、`capture_scene()`、导出、销毁必须同一次调用；分开写会 `World Memory Leaks` fatal。
4. **全量扫描卡死主线程**：别在 PIE 里跑 `get_assets_by_path("/Game")` 或 `scan_paths_synchronous`，查资产用定向 `load_asset`。
5. **改图不保存**：C1 改了 PlayerStart 的 yaw，不 `save_current_level()` 下一轮 PIE 就白改。
6. **（场景特有）C6 可能拍不出来**：`LD_PAD` 是 26 倍放大的原型方块；若为中心枢轴，C6 机位落在它内部。**这是场景占位块、不是我们的资产，改它要用户批准**，本轮只做"抬机位"规避。
## §Z 一小时拍得完吗
| 环节 | 顺利 | 现实 |
|---|---|---|
| 进 PIE（大地图 WP + Lumen） | 2–3 min | **首轮 shader 编译可能 8–10 min** |
| 每张（摆位+暂停+出图+落盘） | 1.5 min × 6 = 9 min | 2.5 min × 6 = 15 min |
| 两轮间切光照 + 重进 PIE | 4 min | 8 min |
| 构图返工（至少 1–2 张要重拍） | 0 | 5–10 min |
| **合计** | **≈15–20 min** | **≈40–55 min** |

**结论：顺利能压进 20 分钟，但首轮编译 + 返工的现实值是 40–55 分钟。别按"一小时"排成硬节点，留 90 分钟更稳。**
