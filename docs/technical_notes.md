# 技术说明

## 引擎与入口

- 引擎：Godot 4.2 / Godot 4.x
- 主场景：`res://scenes/main.tscn`
- 主脚本：`res://scripts/main.gd`
- 渲染：`gl_compatibility`
- 视口：1280 × 720

## 当前结构

当前 Demo 仍以 `main.gd` 作为主控脚本。优化方向是先保持 Demo 行为不变，再逐步拆出相对独立的系统。

已规划/拆分的脚本职责：

- `scripts/scene_data.gd`：四个 Demo 区域的出生点、墙体和交互物数据。
- `scripts/sfx_controller.gd`：程序化音效生成与播放。
- `scripts/dialog_state.gd`：对话文本状态。
- `scripts/slice_system.gd`：切面周期、半径和通道开启状态计算。
- `scripts/player_controller.gd`：玩家移动、潜行速度修正和墙体碰撞点检测。
- `scripts/evidence_state.gd`：证据收集状态和“囚室证据是否齐全”的判断。
- `scripts/dialog_data.gd`：调度员、守卫、Orbis、Sphere 等对话文本数据。
- `scripts/feedback_copy.gd`：门禁、证据、结尾等交互反馈文案。
- `scripts/main.gd`：主流程、输入分发、交互、剧情分支和绘制入口。

## 数据与文案

关卡数据、对话文本、交互反馈和证据状态已经从 `main.gd` 中拆出。当前仍使用 GDScript 常量保存数据，优点是改动小、和原型兼容；后续如果内容明显增加，可以再迁移为 `.tres` Resource、JSON 或 Godot Translation CSV。

## 玩家控制

玩家移动逻辑已从 `main.gd` 抽到 `scripts/player_controller.gd`。第三人称视角沿用原型阶段的 WASD / 方向键平面移动；伪第一人称视角使用同一套输入动作，其中 W/S 前进后退、A/D 左右转向。两种视角都继续使用 Rect2 墙体膨胀碰撞。后续若要支持更复杂地形或更稳定的碰撞，应再评估迁移到 `CharacterBody2D`、`StaticBody2D` 或 TileMap 碰撞。

## UI 与绘制

Godot 的 `draw_*` API 依赖 `CanvasItem` 绘制上下文，所以当前不强拆完整 Renderer。`main.gd` 继续保留 `_draw()` 和主要绘制函数，只将重复 UI 文案和目标文字整理成常量/辅助函数。后续若要进一步拆 UI，建议优先改为 Control 节点或 Node2D 子节点，而不是把 `draw_*` 函数搬到普通 `RefCounted`。

## 输入配置

正式输入动作应配置在 `project.godot` 的 `[input]` 中：

- `move_up`: W / Up
- `move_down`: S / Down
- `move_left`: A / Left
- `move_right`: D / Right
- `view_toggle`: Tab
- `interact`: E
- `measure`: Q
- `sneak`: Shift
- `menu`: Escape

`main.gd` 中保留运行时输入兜底，避免项目配置缺失时 Demo 无法操作。

## 字体策略

当前文本文件保持 UTF-8，检查中未发现典型乱码标记。运行时仍使用 `SystemFont`，但已扩展为 Windows / macOS / Linux 常见 CJK 字体候选列表，降低中文显示为方块、空白或缺字的风险。该方案仍依赖目标系统实际安装的字体；发布 Demo 前建议在 `assets/fonts/` 中加入有授权的中文字体，例如 Noto Sans CJK / 思源黑体，并优先加载项目内 FontFile 或统一 Theme。字体目录下的 `assets/fonts/README.md` 记录了授权和提交注意事项。

## 验证方式

当前没有自动化测试。主要验证方式是使用 Godot 编辑器运行主场景并手动走通 Demo。若本机配置了 Godot CLI，可额外使用命令行启动做冒烟检查。
