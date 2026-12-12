> 2026-10-12 更新：已接入中文字体和六种音效，Bob 1.13.2 构建与 Windows 打包通过，15 项 Lua 回归测试通过。以下迁移初版说明保留作历史参考；当前状态以 `run_readiness.md` 和 README 为准。

# 静态检查说明

这些检查用于不启动 Defold 的情况下发现明显迁移问题。它们不能替代 Defold Editor 运行验证。

## 资源引用

```powershell
rg -n "game.project|main.collection|main.go|main.gui|main.gui_script|game_data" .
```

重点确认：

- `game.project` 的 `main_collection` 指向 `/main/main.collectionc`。
- `main/main.collection` 的 prototype 指向 `/main/main.go`。
- `main/main.go` 的 GUI 组件指向 `/main/main.gui`。
- `main/main.gui` 的脚本指向 `/main/main.gui_script`。
- `main/main.gui_script` require `main.game_data`。

## 旧引擎残留

```powershell
rg -n "Godot|godot|project.godot|res://|\.gd" README.md docs main input game.project
```

允许出现的情况：

- 文档中明确说明旧 Godot 文件是迁移参考。
- `docs/defold_migration.md` 或历史日志描述旧原型来源。

## Lua 重点检查

```powershell
rg -n "function |local function|gui\.new|gui\.set|hash\(" main
rg -n "TODO|FIXME" main docs README.md
```

重点确认：

- `main/main.gui_script` 中没有未完成 TODO。
- 交互、测量、对话、证据、切面和结尾函数仍存在。
- `play_sfx()` 当前明确是降级钩子。

## 必须运行验证的问题

- GUI 资源格式是否兼容当前 Defold。
- 内置字体是否能显示中文。
- 动态 GUI 节点数量是否影响性能。
- 输入绑定是否在编辑器中正常识别。