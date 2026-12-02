# 11 · MCP 工具链与自动化验收（AshBridge + 本地 MCP 服务器）

> **v1 · 2026-11-18 · UE 5.7.4**
> 组成：工程内自研编辑器插件 `Plugins/AshBridge`（TCP `127.0.0.1:55591`，一行 JSON，原语只有 `ping` / `py`）+ 本地服务器 `F:\Tools\ashbridge-mcp\server.js`（stdio JSON-RPC → 转发成 `py`）。
> 本次扩展：**58 个工具（原 46）**，新增 12 个。
> 口径：数字全部来自 2026-11-18 实测；没测的一律写"未单独量化"，不估算。

---

## §1 一句话价值

**把"AI 只能改资产"变成"AI 能进 PIE 操作角色、并对结果做回归验证"。**

面试官真正会追问的是"**你怎么验证 AI 改的东西是对的？**"。改完一个资产能读回字段，只证明"写进去了"，不证明"跑起来是对的"。这次扩展补的是后半段：让脚本进 PIE、让角色真的走一段、把画面实拍下来、把这段时间的日志切出来。

典型闭环：`pie_move` 让角色按指定朝向走 3 秒 → 读回位移 → `pie_screenshot` 实拍 → `log_delta` 取这段时间的日志。**三者对得上才算过**。

---

## §2 架构

```
MCP client（DSH Agent 等任意 MCP 客户端）
        │  stdio JSON-RPC（标准协议，与编辑器无关）
        ▼
server.js   F:\Tools\ashbridge-mcp\server.js
        │  TCP 127.0.0.1:55591，一行 JSON：{"cmd":"ping"} / {"cmd":"py","code":"..."}
        ▼
AshBridge 插件   Plugins/AshBridge/   Editor 模块，LoadingPhase: PostEngineInit
        │  py → IPythonScriptPlugin::ExecPythonCommandEx（在编辑器进程内执行）
        ▼
编辑器进程里的 Python（unreal 模块）
        │
        ▼
PIE 世界 / 资产 / 编辑器子系统 / UE 日志
```

两个要点：

- **stdio 侧与 TCP 侧解耦**：MCP 那一侧是标准协议，换客户端不用改插件；TCP 那一侧是本工程私有，要接别的宿主程序只需实现同样的 `ping` / `py` 即可复用 `server.js`。
- **`py` 在编辑器进程内跑**：所以 `unreal` 模块、PIE 世界、编辑器子系统全都摸得到。这一点是"能读编辑器内部状态"的根因，也是它与 Remote Control 方案的分水岭（见 §5）。

---

## §3 12 个新工具

| # | 工具 | 作用 | 一行实测 |
|---|---|---|---|
| 1 | `pie_status` | PIE 世界 / 控制器 / 角色状态一屏 | 未单独量化 |
| 2 | `pie_actors` | 列 PIE 世界里的 actor | 未单独量化 |
| 3 | `pie_teleport` | 瞬移指定角色到坐标 | 未单独量化 |
| 4 | `pie_move` | 逐帧注入 movement input 真走一段，返回位移与速度 | **1454 cm / 3 s ≈ 4.85 m/s**，方向 (0.743, −0.669) 与 heading 一致 |
| 5 | `pie_look` | 设置控制 rotation（转向 / 转头） | 未单独量化 |
| 6 | `pie_console` | 在 PIE 世界执行控制台命令，回读新日志 | 未单独量化 |
| 7 | `pie_pause` | 暂停 / 恢复 PIE | 未单独量化 |
| 8 | `pie_screenshot` | 引擎 high-res 截图（过 tonemap / 曝光） | **1280×720、1.9 MB png，带曝光** |
| 9 | `actor_bounds` | 碰撞盒优先 + 全包围对照 | 未单独量化（返回值形状见 §4 附注） |
| 10 | `actor_components` | 列 actor 的组件树（类型 / 名字） | 未单独量化 |
| 11 | `viewport_camera` | 读写编辑器视口相机位姿 | 未单独量化 |
| 12 | `log_delta` | 按行首时间戳取最近 N 秒日志 | 未单独量化（**时间戳是 UTC**，见坑 5） |

`pie_move` 的单次完整数据：`pie_move(yaw=-42, 3s)` → 位置 `(−20305.48, 19173.91)` → `(−19225.16, 18201.19)`，位移 **1454 cm / 3 s ≈ 4.85 m/s**，方向 (0.743, −0.669) 与 heading 完全一致 —— 这条数字是"角色真的在走"而不是"位置被写进去了"的证据。

---

## §4 五个技术坑

**坑 1 · PIE 期间读到的是另一个 world**
- 错误做法：用 `UnrealEditorSubsystem.get_editor_world()` 读 actor / 相机 / 关卡状态。
- 正确做法：PIE 期间改用 `get_game_world()`，两个 world 分开取。
- 怎么发现的：`pie_status` 第一版返回空列表，把 `get_editor_world()` 打出来是 **`None`**。连带的结论是：所有"读编辑器世界"的老工具在 PIE 里恒为 0 —— 不是关卡空的，是**读错了世界**。

**坑 2 · 操作角色不需要输入系统**
- 错误做法：想用 `EnhancedInputLocalPlayerSubsystem.inject_input_for_action` 注入按键。
- 正确做法：`APawn.add_movement_input()` 每帧喂一次 + `PlayerController.set_control_rotation()` 就够。
- 怎么发现的：Python 里拿不到那个 subsystem 的实例（引擎没把 `SubsystemBlueprintLibrary` 的取子系统绑定暴露到 Python），`inject_input_for_action` 这条路走不通。绕开之后才发现 movement input 是**直接吃输入**的，压根不经过输入系统。

**坑 3 · 不能在主线程 sleep**
- 错误做法：在 `py` 里 `sleep` 逐帧推进。
- 正确做法：`register_slate_post_tick_callback` 注册回调，逐帧注入，时长够了在回调里自注销。
- 怎么发现的：主线程 `sleep` 一次就把整个编辑器卡死（编辑器 tick 也在主线程）。顺带好处：`pie_move` 的时长由 tick 计数给出，不是睡眠估算，所以速度值可信。

**坑 4 · `SceneCapture2D` 不吃曝光**
- 错误做法：拿 `SceneCapture2D` 的 RT 判断光照 / 曝光对不对。
- 正确做法：`take_high_res_screenshot`，走引擎截图管线，过 tonemap 与曝光。
- 怎么发现的：同一视角实拍，SceneCapture 出的图与编辑器视口明显不是一回事 —— 它不过后处理 / 曝光，判光照一定错。副作用：`take_high_res_screenshot` 在 PIE 里正常，**非 PIE 会阻塞游戏线程**，所以只放在 `pie_screenshot` 用。

**坑 5 · UE 日志时间是 UTC**
- 错误做法：按本机本地时间（UTC+8）过滤 `log_delta` 的时间窗口。
- 正确做法：按 UTC 比较行首时间戳，或把窗口两端都换算成 UTC。
- 怎么发现的：一条都取不到 —— 本机 UTC+8，日志行首是 UTC，整个窗口差 8 小时，`log_delta` 恒为空。

**附注（两条 API 漂移 + 一个静默 bug，不单独展开）**
- `HitResult` 的字段在 5.7 Python 里读不出来 → 干脆不提供 trace 工具，遮挡改用实拍判断（见 §6）。
- `get_actor_bounds(False)` 在 5.7 返回 **2 元组** `(origin, extent)`，老版本是 3 元组 → `actor_bounds` 按 2 元组解包。
- 顺带修了老工具 `actor_set_transform` 的 `unreal.Rotator` 参数顺序：UE 里是 **`(roll, pitch, yaw)`**，写错**不报错，只是转错** —— 这类"静默失败"比崩溃更难查。

---

## §5 与同类方案对比

| 方案 | 通道 | 能不能进 PIE 世界 | 能不能读编辑器内部状态 | 代价 |
|---|---|---|---|---|
| Epic 官方 MCP | 随 5.8+ 提供 | — | — | 5.7.4 引擎里**不存在**，无可选 |
| 社区方案（如 `sam-david/unreal-mcp`） | Python Remote Execution + Remote Control HTTP | 拿不到（读到的是编辑器世界） | 拿不到 | **不用编译插件**，零侵入，改资产足够 |
| **本方案 AshBridge** | 自研 TCP 插件 → `ExecPythonCommandEx` | **能**（`get_game_world()`） | **能**（在编辑器进程内跑任意 Python） | 要自己维护一个 C++ 插件 |

结论：**不是替代关系，是补位关系**。日常资产 / 材质 / 蓝图批量操作继续走 Remote Control 那套 `mcp__unreal__*` 工具（零侵入、不用编译）；**只有在"必须碰 PIE 世界"时才切到 AshBridge**。判断标准很干脆：**要读的东西在不在 game world 里**。

---

## §6 局限与下一步（诚实写）

- **单连接**：backlog 8，请求必须串行；两个脚本同时打会排队甚至失败。下一步：加请求队列 + 请求 id，做成可并发。
- **只有两个原语**：`ping` / `py`。能力全在 Python 侧，服务端看不到类型 —— MCP 工具的 schema 是手写的，改 Python 就得同步改 `server.js`。下一步：给 `py` 加超时与取消（现在长脚本会把通道占住）。
- **没有 trace**：`HitResult` 字段在 5.7 Python 读不出来，遮挡 / 命中只能靠 `pie_screenshot` 实拍判断。这是**已知能力缺口**，标注为未实现，不假装有。
- **没有动画 / 材质图编辑**：AshBridge 不管材质图与 AnimBP 图，这部分在这个插件里没有任何工具。
- **验收还没脚本化**：目前是"按需调工具"，还不是"一条命令跑完一组回归"。下一步：把 `pie_move` + `pie_screenshot` + `log_delta` 编成固定冒烟用例，让它成为改完资产后的**固定动作**，而不是临时手点。
