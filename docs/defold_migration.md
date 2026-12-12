> 2026-10-12 更新：已接入中文字体和六种音效，Bob 1.13.2 构建与 Windows 打包通过，15 项 Lua 回归测试通过。以下迁移初版说明保留作历史参考；当前状态以 `run_readiness.md` 和 README 为准。

# Defold 迁移记录

## 本轮迁移结果

项目入口已从 Godot 切换为 Defold：

- 新增 `game.project`。
- 新增 `input/game.input_binding`。
- 新增 `main/main.collection`、`main/main.go`、`main/main.gui`。
- 新增 `main/game_data.lua`，承接旧 `scene_data.gd`、`dialog_data.gd`、`feedback_copy.gd`、`evidence_state.gd` 中的数据。
- 新增 `main/main.gui_script`，承接旧 `main.gd`、`player_controller.gd`、`slice_system.gd` 中的运行时逻辑。

## 保留的旧文件

以下 Godot 文件暂时保留，仅作为迁移参考：

- `legacy/godot/project.godot`
- `legacy/godot/scenes/`
- `legacy/godot/scripts/`
- `.godot/` 本地缓存，已在 `.gitignore` 中忽略

等 Defold 版本通过编辑器验收后，可以再决定是否删除 `legacy/godot/`。

## 行为迁移映射

- Godot `_draw()` → Defold 动态 GUI node 绘制。
- Godot `InputMap` → Defold `input/game.input_binding`。
- Godot `Rect2` → Lua `{ x, y, w, h }`。
- Godot `Vector2` → Lua `{ x, y }` 或局部数值。
- Godot `AudioStreamPlayer` 程序化音效 → 暂时降级为 `play_sfx()` 钩子。
- Godot `SystemFont` CJK 回退 → Defold 内置字体占位，后续接入项目字体。

## 待办

1. 用 Defold Editor 打开项目并修正可能的资源格式问题。
2. 补充 CJK 字体并更新 `main/main.gui`。
3. 补充真实音效资源或音频扩展。
4. 如果第一人称动态 GUI 节点性能不稳，改为更低节点数的 mesh / sprite / render script 方案。
5. Defold 验收通过后清理 `legacy/godot/`。