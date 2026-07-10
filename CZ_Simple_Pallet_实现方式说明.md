# 简化川字托盘实现方式说明

## 1. 设计范围

CZS-1.3 只生成三类构件：1 个上面板、2 个相同侧梁、1 个中间梁，共 4 个 `3DSOLID`。不生成网格、支撑脚、加强筋或装饰结构。

## 2. 参数模型

中文 DCL 参数窗口只提供 7 个用户输入：

| 参数 | 含义 |
| --- | --- |
| `TOP_L / TOP_W / TOP_H` | 上面板长、宽、高 |
| `SIDE_W / SIDE_H` | 两侧梁共用宽、高 |
| `MID_W / MID_H` | 中间梁宽、高 |

派生关系：

- `SIDE_L = MID_L = TOP_L`
- 总长 `= TOP_L`
- 总宽 `= TOP_W`
- 总高 `= TOP_H + max(SIDE_H, MID_H)`
- 单边梁间净空 `= (TOP_W - 2 × SIDE_W - MID_W) / 2`

内部 XData 仍保存 9 个参数名以兼容 CZS-1.0 老图，但 `czs:couple-beam-lengths` 每次读取和重建时都会把两个梁长强制同步为 `TOP_L`。

## 3. 几何与定位

X 为长度方向，Y 为宽度方向，Z 为高度方向；上面板底面中心为 `(0,0,0)`。

- 上面板最小点：`(-TOP_L/2, -TOP_W/2, 0)`；尺寸 `TOP_L × TOP_W × TOP_H`。
- 左侧梁最小点：`(-TOP_L/2, -TOP_W/2, -SIDE_H)`；尺寸 `TOP_L × SIDE_W × SIDE_H`。
- 右侧梁最小点：`(-TOP_L/2, TOP_W/2-SIDE_W, -SIDE_H)`；尺寸同左侧梁。
- 中间梁最小点：`(-TOP_L/2, -MID_W/2, -MID_H)`；尺寸 `TOP_L × MID_W × MID_H`。

因此两侧梁外侧天然与上面板平齐，所有梁在 X 方向与面板同长，三根梁顶面均位于 Z=0 并贴住面板底面。

## 4. AutoLISP 结构

主程序为 `CZ_Simple_Pallet.lsp`：

- `vla-AddBox` 创建 4 个实体。
- 每次创建独立匿名风格块定义，再以块参照插入模型空间。
- `CZS_TOP / CZS_SIDE / CZS_MIDDLE` 区分三类模型构件。
- `CZSIMPLE` XData 保存版本和关键尺寸。
- DCL 文件在运行时写入临时目录，用户只需加载一个 LSP。

执行 `CZPEDIT` 时，单个托盘自动识别，多个托盘要求点选；新块创建成功后才删除旧块，并保留插入点、旋转角及比例。随后重建三视图。

## 5. 中文二维三视图

`czs:build-three-view-layout` 不切换三维相机，而是直接按参数计算俯视、主视和右视二维投影，写入纸空间布局 `CZ_3VIEWS`。每次刷新先清空旧布局对象，避免重复累积，并在完成后自动切换到该布局。

图层与颜色：

- 上面板可见/隐藏：`CZS_3V_TOP_FG / CZS_3V_TOP_BG`，蓝色（AutoCAD color 5）。
- 梁可见/隐藏：`CZS_3V_BEAM_FG / CZS_3V_BEAM_BG`，黄色（color 2）。
- 尺寸线和尺寸文字：`CZS_3V_DIM`，青色（color 4），对象类型为真正的 `AcDbRotatedDimension`。
- 标题、视图名、参数表和命令说明：`CZS_3V_TEXT`，全部使用中文内容。
- 参数表重点行：`CZS_3V_NOTE_RED`，红色（color 1），用于上面板、腿高和过货叉间距。
- 填充层：`CZS_3V_TOP_HATCH / CZS_3V_BEAM_HATCH`，与轮廓层分离但保持解锁，便于和托盘线条一起复制。

中文文字样式 `CZS_CN` 使用独立字体文件 `simhei.ttf`，不再使用 `msyh.ttc` 字体集合，避免 AutoCAD 2021 在 `CZP3VIEW` 刷新或打开 DWG 时报告字体读取错误。

二维投影位于纸空间并固定按 `1:1` 绘制。每个青色尺寸对象的 `LinearScaleFactor` 为 1，因此 `DIST`、线性测量、对象长度和尺寸显示值完全一致。图框宽高根据 `TOP_W + TOP_L` 及 `TOP_L + totalHeight` 动态扩展，不再强制压缩到 A3；打印时由打印设置完成纸张缩放。

`*czs-annotation-scale*` 默认为 7.0。`czs:add-text`、`czs:add-mtext` 和真实尺寸对象统一应用该系数，基础 2.5 mm 尺寸字高放大为 17.5 mm，基础 5 mm 标题放大为 35 mm；尺寸箭头、偏移距离、视图间距和多行文字宽度同步扩大。

参数区使用多个独立 MText 对象而不是一个整体 MText，以便逐行控制颜色。腿高逻辑为：`SIDE_H = MID_H` 时显示单值；否则显示“两侧梁=SIDE_H，中间梁=MID_H”。过货叉间距计算为 `TOP_W - 2 × SIDE_W`。命令说明定位使用动态页面宽度计算右侧坐标，并固定在图框右下区域。

主视图腿高标注同样使用 `AcDbRotatedDimension`。`SIDE_H = MID_H` 时增加一个“腿高”尺寸，默认图共 7 个尺寸对象；高度不一致时增加“侧梁腿高”和“中梁腿高”两个尺寸，共 8 个尺寸对象。主视图左侧预留 130 mm 布置这些青色尺寸。

可见面板使用较密的 `ANSI32`（图案比例为通用值的 0.5 倍），可见梁使用 `ANSI31`。`czs:hatch-rect` 先创建临时闭合多段线，再用 `vlax-vbObject` 对象数组传给 `AppendOuterLoop`；填充计算完成后删除非关联临时边界，最后另画正式轮廓。隐藏投影只画 `HIDDEN2` 虚线，不填充。

图纸按 1:1 自动排入随外形扩展的非标准大图框。图中同时放置中文关键参数和以下操作说明：`CZPALLET`、`CZPEDIT`、`CZP3VIEW`、`CZPINFO`。结果只保存在 DWG，不输出 PDF。

`czs:configure-layout-display` 通过 AutoCAD 显示首选项关闭固定白色纸张、纸张阴影和页边距显示；布局直接使用灰色画布背景。灰色背景不是 DWG 实体，天然不可选择。刷新时还会删除旧版本遗留的 `CZS_3V_BACKGROUND` 图层和填充对象，并执行 `ZoomExtents` 显示完整动态图框。

### 图层锁定流程

`*czs-sheet-locked-layers*` 定义辅助图层：图框、尺寸、普通文字和红色文字。`czs:build-three-view-layout` 开始时先调用 `czs:set-sheet-layer-locks` 解锁这些图层，清理旧对象并重建；完成后把纸空间视口移到图框层，再统一锁定辅助图层。托盘的 `TOP_FG / TOP_BG / BEAM_FG / BEAM_BG` 轮廓层及两个填充层始终保持解锁。

`LAYLOCKFADECTL` 设置为 0，使锁定内容保持原显示亮度。自动验证会同时检查辅助图层均为锁定状态、四个托盘线条图层和两个填充图层均为解锁状态。

## 6. 参数校验

建模前要求：

- 7 个输入均为正数。
- `TOP_W - 2 × SIDE_W - MID_W > 0`，保证梁不重叠。

不再校验梁长是否小于面板长，因为梁长始终由系统设为 `TOP_L`。非法输入会直接在中文窗口显示原因，不生成错误几何。

## 7. 验证标准

自动验证报告检查：

- 固定 4 个三维实体。
- 模型外包络与 XData 参数计算结果一致；程序默认值为 `1200 × 1000 × 150 mm`，发布示例可保存其它已验证尺寸。
- 两侧梁外侧与上面板齐平。
- 两种梁长均跟随 `TOP_L`。
- 中文 DCL 可加载，`CZ_3VIEWS` 存在。
- 面板、梁、青色尺寸图层颜色正确。
- 三视图包含预期的 7 个填充对象。
- 等高模型包含 7 个真实尺寸对象；腿高不一致模型包含 8 个。
- 固定白色纸张显示关闭，背景实体数量为 0。
- 图框、尺寸和文字辅助图层全部锁定；托盘轮廓及填充图层保持解锁。
- 最终 DWG 经 AutoCAD `AUDIT` 检查无错误。

## 8. 扩展入口

如以后需要圆角、孔位或其它生产细节，在 `czs:add-geometry` 扩展三维几何；新增二维标注或材料信息时，在 `czs:build-three-view-layout` 中按现有图层规则增加对象。当前版本保持 7 个用户输入和梁长自动联动不变。
