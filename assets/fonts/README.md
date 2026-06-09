# 字体资源说明

当前 Demo 仍在 `scripts/main.gd` 中使用 `SystemFont`，优先查找 Windows 系统字体：

- Microsoft YaHei
- SimHei
- Arial

这适合本机原型验证，但不适合跨平台发布。后续发布 Demo 前，建议在本目录放入有明确授权的中文字体文件，并将 UI 字体改为项目内 `FontFile` 或统一 Theme。

推荐方向：

- Noto Sans CJK / 思源黑体
- Noto Serif CJK / 思源宋体
- 其他明确允许项目使用和分发的中文字体

注意事项：

1. 不要提交授权不明确的商业字体。
2. 字体文件较大时，应确认仓库和发行包体积是否可接受。
3. 添加字体后，在 `docs/technical_notes.md` 记录字体名称、授权来源和用途。
