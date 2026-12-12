> 当前第一人称使用纯二维平面内的可见边界生成水平视带。本轮验证范围见 `run_readiness.md`。

# Defold 编辑器验证风险清单

本清单用于在 Defold 编辑器和 Windows 运行包中快速定位入口、资源和绘制风险。

## 1. 项目入口和资源路径

重点关注 Console 是否出现：

- `game.project` 无法读取。
- `/main/main.collectionc` 找不到。
- `/main/main.go` 找不到。
- `/main/main.gui` 找不到。
- `/main/main.gui_script` 找不到。
- `require "main.game_data"` 失败。
- 确认 `main.world`、`main.investigation`、`main.interaction`、`main.scene_geometry`、`main.renderer` 及其依赖能随主 GUI 加载。检查切换房间或开门后，碰撞、视带、互动和提示能否同时更新。

## 2. GUI 资源格式

重点风险：

- `main/main.gui` 的 `material`、`fonts` 或 `max_nodes` 字段不被当前 Defold 版本接受。
- 动态 GUI texture 创建失败。
- `gui.new_pie_node`、`gui.set_inner_radius`、`gui.set_fill_angle` 在目标版本行为不同。

## 3. 输入绑定

重点验证：

- WASD / 方向键。
- Q / E。
- Shift。
- Tab。
- Esc。

如果输入无效，优先在 Defold Editor 的 Input Binding 视图中重新保存 `input/game.input_binding`。

## 4. 中文字体

当前使用 OFL 授权 Noto Sans SC 的项目子集。若出现缺字、方块或空白：

1. 确认 `main/main.gui` 中 `default` 指向 `assets/fonts/main.font`。
2. 新增中文后运行 `python scripts/prepare_assets.py` 重建字体子集。
3. clean build 后再检查，避免旧字形缓存。

## 5. 玩家控制和碰撞

重点验证：

- 移动方向是否正确。
- Shift 是否减速。
- 头部朝向线条是否跟随移动方向。
- 墙体碰撞是否阻挡玩家。
- 切面通道打开时是否可以穿过。

## 6. 流程状态

重点验证：

- 未接任务时不能离开办公室。
- 未通过守卫确认时不能进入囚室。
- 未记录墙体和中断痕迹时不能进入异象房间。
- 未穿过通道时不能收集隐藏证据。
- 收集异常证据后可以触发结尾。

## 7. 绘制和性能

重点验证：

- 俯视图中墙、人物和家具由线段或圆周围出，内部露出纸色。守卫的三个顶点与第一人称使用的轮廓一致。
- 四个场景的第一人称环境线段都在同一水平线上，玩家标记位于下方。检查两条可见边相接处的角点、端向观察门槛时的点，以及被遮挡的角点消失。
- 三角守卫可以挡住远墙中段，两侧继续显示同一堵墙。走近守卫时其可见宽度增加，向右转时其位置向左移动。
- 门禁授权后须看得见门洞后的场景。切面扩大、缩小和消失时对应的色段同步更新。
- 面向横越视野的长墙、部分出屏的物体和近处圆周时，检查边缘连续可见，遮挡按每个方向单独计算。
- 证据芯片、互动提示、测量面板和对话框不重叠到不可读。
- 动态节点没有明显闪烁或严重掉帧。

每次变更后运行 `python tests/run_tests.py`，构建 Windows 包并在实际窗口核对画面。本轮验证范围见 `run_readiness.md`。
