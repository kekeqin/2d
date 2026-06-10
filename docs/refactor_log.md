# 重构记录

本文记录当前 Godot Demo 从单脚本原型向可维护结构拆分的过程。目标是保持现有 Demo 行为不变，逐步降低 `scripts/main.gd` 的职责密度。

## 原始状态

重构前，`scripts/main.gd` 同时负责：

- 输入映射兜底。
- 玩家移动和墙体碰撞。
- 四个场景的出生点、墙体、交互物数据。
- 测量和互动逻辑。
- 剧情阶段、证据状态和结尾流程。
- 对话文本和对话播放状态。
- 程序化音效生成和播放。
- 切面半径、通道开关和动态墙。
- 全部场景、玩家、UI、标题画面绘制。

## 已完成拆分

### 输入配置

- 在 `project.godot` 中新增 `[input]` 配置。
- `main.gd` 保留 `ensure_input_actions()` 作为运行时兜底。

行为要求：WASD / 方向键、Q、E、Shift、Esc 仍全部可用。

### 场景数据

新增：`scripts/scene_data.gd`

迁移内容：

- 场景出生点。
- 墙体 Rect2。
- 交互物名称、类型、区域、测量文本和提示。

行为要求：四个场景的交互点、墙体和出生位置不变。

### 音效

新增：`scripts/sfx_controller.gd`

迁移内容：

- 程序化 `AudioStreamWAV` 音效生成。
- `measure`、`interact`、`door`、`slice`、`evidence`、`warning` 播放。

行为要求：所有原有事件仍触发对应短音效。

### 对话状态

新增：`scripts/dialog_state.gd`

迁移内容：

- 当前说话人。
- 当前对话行列表。
- 当前行索引。
- 对话开始、推进、清理、当前行读取。

行为要求：对话期间玩家不能移动，按 E 顺序推进。

### 对话文本

新增：`scripts/dialog_data.gd`

迁移内容：

- 调度员对话。
- 系统教学对话。
- 三角形守卫对话。
- Orbis 对话。
- Sphere 留言。

行为要求：说话人和台词顺序不变。

### 切面系统

新增：`scripts/slice_system.gd`

迁移内容：

- 切面相位。
- 半径曲线。
- 通道开启阈值。
- 本帧是否刚刚打开。

行为要求：切面节奏、通道开启时机和动态墙行为不变。

### 玩家控制

新增：`scripts/player_controller.gd`

迁移内容：

- 输入方向读取。
- Shift 潜行速度修正。
- 玩家朝向和步行动画参数。
- Rect2 墙体点检测碰撞。

行为要求：移动手感、潜行速度、碰撞结果不变。

### 视角切换

修改：`scripts/main.gd`、`scripts/player_controller.gd`、`project.godot`

整理内容：

- 新增 `view_toggle` 输入动作，Tab 切换第三人称 / 伪第一人称视角。
- 第三人称保留原 WASD / 方向键平面移动。
- 伪第一人称使用 W/S 前进后退、A/D 左右转向。
- 使用 2D 射线采样和竖向条带绘制伪 3D 观察画面。

行为要求：原第三人称流程不变；第一人称视角下仍可测量、互动、潜行和推进 Demo。

### 证据状态

新增：`scripts/evidence_state.gd`

迁移内容：

- 墙体证据。
- 痕迹证据。
- 切面证据。
- 囚室证据是否齐全的判断。

行为要求：证据芯片点亮条件和关卡门槛不变。

### 交互反馈文案

新增：`scripts/feedback_copy.gd`

迁移内容：

- 任务缺失。
- 门禁拒绝/通过。
- 无法进入。
- 证据记录。
- 证据不足。
- 无法接近。
- 现场未完成。

行为要求：玩家看到的反馈文案不变。

### 绘制标签

修改：`scripts/main.gd`

整理内容：

- 场景名。
- 门标签。
- 角色标签。
- 物件标签。
- 标题文本。

行为要求：绘制文字位置和内容不变。

## 暂未拆分

以下内容有意暂缓：

- 完整 Renderer 拆分：Godot `draw_*` API 依赖 `CanvasItem` 上下文，直接搬到普通类风险较高。
- 多 `.tscn` 场景化：当前先保持单主场景原型，降低引用路径和节点路径风险。
- `CharacterBody2D` 碰撞迁移：当前先保留原手写碰撞，避免改变手感。
- `.tres` / JSON 数据化：当前使用 GDScript 常量，等内容规模继续扩大后再迁移。

## 后续建议

1. 用 Godot 编辑器按 `docs/manual_test_checklist.md` 完整验证。
2. 若验证通过，再考虑将 UI 改为 Control 节点。
3. 若继续扩展关卡，再考虑把 `scene_data.gd` 迁移为 Resource 或 JSON。
4. 若移动/碰撞需求变复杂，再评估 `CharacterBody2D`。
