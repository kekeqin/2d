# 运行前准备清单

本清单总结当前静态重构后的运行准备状态。下一次使用 Godot 编辑器运行项目前，建议先阅读本文和 `docs/validation_risk_checklist.md`。

## 静态检查状态

已完成的静态检查：

- 新增脚本文件已逐个只读检查。
- README 中列出的主要 docs/scripts 与真实文件一致。
- `project.godot` 中存在 `[input]` 段和当前 Demo 所需动作。
- 已多次执行 `git diff --check`，没有发现实质 diff 格式错误。
- 当前仅有 Windows 常见 LF → CRLF 警告。

## 当前不能静态保证的内容

以下内容必须依赖 Godot 编辑器验证：

- GDScript 解析和类型系统是否接受所有 helper 脚本。
- `project.godot` 手写 InputEventKey 对象格式是否被编辑器接受。
- `Array[String]`、`Dictionary.assign()` 等运行时类型是否完全符合 Godot 4.2 行为。
- 所有 `preload()` 路径是否在 Godot 中正常解析。
- 绘制标签常量化后画面是否正常显示。
- 切面通道、动态墙和碰撞手感是否保持原样。

## 运行时优先关注点

第一次运行时建议按顺序看：

1. Godot Output 面板是否有脚本解析错误。
2. 如果报错，优先检查：
   - `scripts/dialog_data.gd`
   - `scripts/evidence_state.gd`
   - `scripts/main.gd` 的常量字典访问
   - `project.godot` 输入映射
3. 如果能启动主场景，先测基础输入：WASD、方向键、Q、E、Shift、Esc。
4. 再按 `docs/manual_test_checklist.md` 走完整 Demo。
5. 如果流程卡住，按 `docs/validation_risk_checklist.md` 对应章节定位。

## 推荐修复策略

如果 Godot 编辑器发现问题：

- 优先修小语法/类型问题，不要立刻进行新的大重构。
- 每次只改一个报错点。
- 修完后重新运行主场景。
- 通过完整手动清单前，不建议继续拆 Renderer 或节点化。

## 可以继续推进的下一阶段

只有在 Godot 编辑器验证完整通过后，才建议考虑：

- 将 UI 改成 Control 节点。
- 将场景数据从 GDScript 常量迁移到 Resource 或 JSON。
- 将玩家碰撞迁移到 `CharacterBody2D`。
- 引入项目内中文字体资源。
