# 字体资源说明

当前 Demo 仍在 `scripts/main.gd` 中使用 `SystemFont`，并通过跨平台 CJK 字体候选列表降低中文缺字风险：

- Windows: Microsoft YaHei / Microsoft YaHei UI / SimHei / SimSun
- macOS: PingFang SC / Hiragino Sans GB / Arial Unicode MS
- Linux: Noto Sans CJK SC / Noto Sans SC / Source Han Sans SC / WenQuanYi Micro Hei
- Fallback: Arial

这可以覆盖常见开发环境，但仍依赖目标系统实际安装的字体。后续发布 Demo 前，建议在本目录放入有明确授权的中文字体文件，并让 `scripts/main.gd` 优先加载项目内 `FontFile` 或统一 Theme。

推荐方向：

- Noto Sans CJK / 思源黑体
- Noto Serif CJK / 思源宋体
- 其他明确允许项目使用和分发的中文字体

注意事项：

1. 不要提交授权不明确的商业字体。
2. 字体文件较大时，应确认仓库和发行包体积是否可接受。
3. 添加字体后，在 `docs/technical_notes.md` 记录字体名称、授权来源和用途。
