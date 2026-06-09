# 静态检查说明

这些检查用于不启动 Godot 的情况下发现明显重构问题。它们不能替代 Godot 编辑器运行验证。

## Git 检查

```powershell
git diff --check
git status --short
git diff --stat
```

用途：

- `git diff --check`：检查尾随空白、冲突标记等问题。
- `git status --short`：确认修改和新增文件范围。
- `git diff --stat`：快速观察变更规模是否异常。

Windows 环境中可能出现 LF → CRLF 警告，这是换行提示，不等同于语法错误。

## 旧变量残留检查

玩家控制拆分后：

```powershell
rg "player_size|player_speed|player_step|player_facing|move_with_walls" scripts/main.gd
```

证据状态拆分后：

```powershell
rg "evidence_closed_room|evidence_traces|evidence_anomaly|evidence_state\.has\([^\)]*\)\s*=" scripts/main.gd
```

对话和反馈数据拆分后：

```powershell
rg "方格 47|圆审判官要求|你们把墙|到此为止|证据不足|无法接近|现场未完成|守卫尚未确认|先在测量台" scripts/main.gd
```

说明：`方格 47` 如果只出现在玩家头顶绘制标签中，是允许的；对话和反馈文本不应继续散落在交互分支中。

## 绘制标签整理检查

```powershell
rg "测量局办公室|监牢走廊|封闭囚室|异象房间|隐藏证据|边界短暂断开|观察切面扩大规律|E 继续" scripts/main.gd
```

这些文字优先应来自 `SCENE_LABELS`、`DOOR_LABELS`、`ACTOR_LABELS`、`PROP_LABELS`、`TITLE_TEXT` 等常量。如果出现在常量定义中是正常的。

## Godot 运行验证

静态检查只能发现文本残留、明显赋值错误和 Git 层面的格式问题。以下问题必须用 Godot 编辑器验证：

- GDScript 运行时类型错误。
- `preload()` 路径错误。
- `project.godot` 输入映射格式问题。
- 绘制结果是否正确。
- 玩家移动、碰撞和切面通道是否符合手感。
- 对话推进和结尾状态是否正确。

完整流程见 `docs/manual_test_checklist.md`。
