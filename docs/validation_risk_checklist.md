# Godot 编辑器验证风险清单

本清单用于第一次打开 Godot 验证本轮重构时快速定位高风险点。静态检查不能覆盖这些问题。

## 1. preload 路径和脚本解析

重点关注 Output 面板是否出现：

- `res://scripts/scene_data.gd` 找不到。
- `res://scripts/sfx_controller.gd` 找不到。
- `res://scripts/dialog_state.gd` 找不到。
- `res://scripts/slice_system.gd` 找不到。
- `res://scripts/player_controller.gd` 找不到。
- `res://scripts/evidence_state.gd` 找不到。
- `res://scripts/dialog_data.gd` 找不到。
- `res://scripts/feedback_copy.gd` 找不到。

如果出现，优先检查文件名、路径大小写和 `preload()` 字符串。

## 2. GDScript 类型和字典访问

重点风险：

- `Array[String]` 与普通 `Array` 互转。
- `Dictionary` 中取 `scene_data["walls"]`、`scene_data["interactables"]` 后使用 `assign()`。
- 标签常量字典如 `SCENE_LABELS[0]`、`PROP_LABELS["..."]` 的键名是否存在。
- `DialogData.get_lines()` 是否返回 Godot 可接受的 `Array[String]`。

如遇类型错误，优先检查这些位置。

## 3. 输入映射

`project.godot` 已手写 `[input]` 段，并且 `main.gd` 保留运行时兜底。

重点验证：

- WASD / 方向键。
- Q / E。
- Shift。
- Esc。

如果 Project Settings 中 Input Map 显示异常，优先使用 Godot 编辑器重新保存输入映射。

## 4. 玩家控制

玩家移动已拆到 `player_controller.gd`，但应保持原行为。

重点验证：

- 移动方向是否正确。
- Shift 是否减速。
- 头部朝向/玩家正面线条是否仍跟随移动方向。
- 墙体碰撞是否仍阻挡玩家。
- 切面通道打开时是否可以穿过。

## 5. 场景数据

场景数据已从 `main.gd` 移到 `scene_data.gd`。

重点验证：

- 每个场景出生点是否正确。
- 每个交互目标位置是否正确。
- 测量文本是否正确显示。
- 交互提示是否正确显示。
- 动态墙 `DYNAMIC_PASSAGE_WALL` 是否仍和场景 3 的切面通道逻辑匹配。

## 6. 对话和反馈

对话文本已移到 `dialog_data.gd`，反馈文案已移到 `feedback_copy.gd`。

重点验证：

- 调度员、守卫、Orbis、Sphere 的说话人正确。
- 对话顺序正确。
- 按 E 推进不会跳句或卡住。
- 任务缺失、门禁拒绝、证据不足、无法接近、现场未完成等反馈仍能出现。

## 7. 证据系统

证据状态已移到 `evidence_state.gd`。

重点验证：

- 记录北侧墙体后，“墙体”芯片点亮。
- 记录中断痕迹后，“痕迹”芯片点亮。
- 收集隐藏证据后，“切面”芯片点亮。
- 只有墙体 + 中断痕迹齐全时才能进入异象房间。
- 只有收集异常证据后才能完成现场出口。

## 8. 绘制标签

绘制标签已常量化。

重点验证：

- 场景名没有消失。
- 门标签没有消失。
- NPC 标签没有消失。
- 标题画面和副标题正常。
- “边界短暂断开”和“观察切面扩大规律”正常切换。

## 9. 首次验证建议顺序

1. 打开项目，先看 Output 是否有脚本解析错误。
2. 如果没有解析错误，运行主场景。
3. 先只测试移动、Q/E、Esc。
4. 再按 `docs/manual_test_checklist.md` 完整走流程。
5. 如果某一步失败，优先按本清单对应章节定位。
