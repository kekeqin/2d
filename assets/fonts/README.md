# 中文字体

- 原始字体：Noto Sans SC，来自 https://github.com/google/fonts/tree/main/ofl/notosanssc 。
- 授权全文见 `common/OFL.txt`。Defold 打包时会将它复制到游戏发布目录。
- `NotoSansSC.ttf`：上游可变字体源文件。
- `SliceDemoCJK.ttf`：由源文件固定为 400 字重、按项目文本裁剪并重命名的字体子集。
- `main.font`：GUI 使用的 32px 距离场字体。

增加文案后运行 `python scripts/prepare_assets.py` 更新字形子集，需安装 fonttools。
脚本检查项目文本字符覆盖，缺字时失败。不要直接修改生成字体。
