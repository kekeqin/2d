# 重构记录（历史资料）

本文仅记录迁移 Defold 前的旧 Godot 原型重构背景。当前工程入口以 `game.project` 为准，当前运行和验收说明请看：

- `README.md`
- `docs/technical_notes.md`
- `docs/manual_test_checklist.md`
- `docs/defold_migration.md`

## 旧原型状态

迁移前，Godot 原型已经从单脚本 Demo 拆出若干职责文件：

- 场景数据
- 对话文本
- 反馈文案
- 证据状态
- 玩家控制
- 切面周期
- 程序化音效

这些内容已经在本轮迁移中并入 Defold 版本：

- 数据进入 `main/game_data.lua`。
- 运行时和绘制进入 `main/main.gui_script`。
- 输入进入 `input/game.input_binding`。

## 保留原因

旧 Godot 工程已归档到 `legacy/godot/`，用于在 Defold 版本首次编辑器验收前对照行为。等 Defold 版本通过完整验收后，可以清理该目录。