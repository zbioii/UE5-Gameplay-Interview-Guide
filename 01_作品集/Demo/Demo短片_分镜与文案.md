# 系统演示短片 · 分镜与文案

成片：`Saved/Perf/demo_reel.gif`（640x360 · 8 段 45 帧 · **27.9 s** · 无限循环）
总览：`Saved/Perf/demo_reel_sheet.png`（3x3 contact sheet，一眼看全 8 段）
中文字体：`Microsoft YaHei`（GDI+ 实际解析为 **微软雅黑**）；已逐帧抽检，无豆腐块/乱码。
流程：`Saved/Tools/make_reel.ps1` 用 System.Drawing 合成 960x540 帧 -> 调用 `Saved/Tools/assemble_gif.ps1` 编码（逐帧延迟 + GCE 重写 + 关透明 + 循环）。

## 分镜表

| 段 | 时长 | 素材 | 字幕原文 |
|---|---|---|---|
| 01 | 3.0 s | 纯黑底 | 一人 + AI · UE 5.7 俯视角射击 ／ 系统演示 · 2026-11 |
| 02 | 3.5 s | Final_01_spawn.png | 俯视角射击 · 相机固定在角色上 |
| 03 | 3.5 s | Final_02_garage_open.png | 室内外无缝 · 9 盏灯 + 24 吊灯 |
| 04 | 1.1 s x3 | TrailFrame_000 / _011 / _023 | 自研足迹系统：走一步，留一个印 |
| 05 | 0.1 s x36 | TrailFrame 偶数 12 帧，循环 3 遍 | 渲染到世界坐标 RT，无贴花残留 |
| 06 | 3.5 s | E2a_createDMI.png | RenderTarget → Decal · 30 个采样点 |
| 07 | 3.5 s | Final_04_offroad_car.png | 素材包 + 自研工具链 |
| 08 | 4.0 s | 纯黑底 | 足迹 / 地形混合 / 地表音 / 轨迹烘焙 四个自研插件 · MCP 桥：58 个工具（原 46） · —— 待补：战斗镜头 |

排版：底图等比缩放居中留黑边（不拉伸）；底部 64 px 半透明黑条（成片约 42 px）+ 28 px 白色字幕；左上角 `NN/08` 段号；字幕条顶部 3 px 绿线。

## 怎么重跑

pwsh -File Saved\Tools\make_reel.ps1     # 可加 -GifWidth 800 -Out Saved\Perf\reel_wide.gif 出宽版

## 待补什么

战斗镜头（敌人尚未配置）、交互与 UI 段；GIF 每帧 256 色，渐变处有色带，宽版本更明显。