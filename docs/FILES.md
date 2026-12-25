# 文件与格式

> 项目保存、导入导出能力与已知格式限制。操作入口见 [MANUAL.md](MANUAL.md)，内部数据结构见 [ARCHITECTURE.md](ARCHITECTURE.md)。

打开 `.mimic` 和 `.whack` 时，进度窗口先显示读取和解析阶段，再按已完成的对象数显示重建进度。每个对象的复杂度不同，进度条无法预测剩余时间。取消加载或遇到无效项目时，原文档及未保存的修改会保留。

## 项目文件 `.mimic`

项目保存为带版本号的 JSON 场景格式 `.mimic`（当前 v6），包含：

- 对象名称、类型、父子关系、可见性/锁定状态、材质引用和局部变换
- 网格拓扑（quad-first 顶点/面数据）、UV 与孤立顶点
- 场景级共享材质库以及每个对象的材质分配
- 骨骼、蒙皮权重/绑定姿态和相机、渲染设置
- v6 在顶层保存 `sceneUuid` 和 `nextAnnotationSerial`，对象、骨骼、材质各带持久 `uuid`。打开旧版时保留原短 ID 并生成 UUID，保存后才会持久化。v6 的 UUID 缺失或重复会阻止加载。
- 新建部件时按类型分配最小可用正整数。例如删除 `box-1` 后，再建方块可重新取得 `box-1`。长期引用请保存 UUID。注记继续顺序编号。
- v5 新增顶层 `annotations` 数组。每条包含 `id`、`origin`（user/agent）、`author`、`content`、`reply`、`objectId`、`position`、可选 `normal`、`type`（point/vector/sphere）、`read`、`resolution`。矢量另存 `vector`，球另存世界半径 `radius`。有附着对象时位置、法线和矢量按对象局部坐标保存，否则使用世界坐标。
- 已阅记录包含 `by` 和 `at`（ISO 8601 UTC），处理记录另有 `type` 和 `response`，空记录为 null。旧文件加载为空注记列表，OBJ/FBX/GLB 不携带注记。

加载器兼容 v1 至 v5，并把旧场景的内联对象材质迁移到共享材质库。关闭、新建或打开其他文件前会提示保存未保存更改。欢迎页与文件菜单共用最近项目列表。默认保留 10 条，可在设置里调整或关闭。

## 动画项目 `.whack`

.mimic 保存贴图引用。若场景与贴图在同一文件系统根目录，保存时以目标场景目录为基准写入相对路径，例如 `textures/wood.psd`。另存为时重新计算，跨盘符时保留文件 URL。旧版绝对路径仍可读取。移动场景时请一并复制贴图并保持相对位置。源图丢失时可在材质面板重新绑定。

[Whack](WHACK.md) 导入场景副本，以 UUID 绑定轨道。项目内嵌场景、动作和 PNG 贴图，修改源场景不会自动更新副本。Whack 可导出带刚体和蒙皮骨骼动画的 GLB，Mimic 读取 GLB 时仍只导入静态内容。

## 文件菜单

- 新建、打开、最近打开的文件、示例场景
- 保存、另存为
- 「导入…」：OBJ / FBX / GLB
- 「导出」子菜单：OBJ / ASCII FBX / GLB
- 退出

导出范围：有选中对象时只导出选中的可见网格；没有选中对象时导出所有可见网格。

## 格式能力一览

| 格式 | 导入 | 导出 | 主要范围 |
| --- | --- | --- | --- |
| Wavefront OBJ | 是 | 是 | 对象/分组、负索引、`vt` UV、`usemtl` 与 MTL 基础色/粗糙度/贴图；导出仅几何，不写 UV/材质 |
| FBX | 是：二进制 6.x/7.x、ASCII 7.4 | 是：ASCII 7.4 | 导入保留 Model 节点层级、空节点、UV、材质、贴图、LimbNode 骨架和 Skin/Cluster 权重；导出仅几何，不写 UV/材质或层级 |
| glTF 二进制 GLB | 是 | 是 | 三角网格、UV、PBR 材质、嵌入/外部贴图；节点变换烘焙进顶点；不导入动画/蒙皮/骨骼；导出为自包含 GLB |
| Mimic 场景 `.mimic` | 是 | 是 | 完整场景、材质库、拓扑、UV、层级、骨骼/蒙皮、相机和渲染设置 |

### OBJ

- 导入：对象/分组、负索引、`vt` UV、`usemtl`，以及与 `mtllib` 关联的 MTL 基础色（`Kd`）、粗糙度（`Ns`）、透明度（`d`/`Tr`）和贴图（`map_Kd`）。
- 自动按 `usemtl` 拆分对象并保留分组。
- 贴图路径按模型所在目录解析，并用共享图像解码器验证后才挂到材质上。
- 导出为文本 OBJ。当前不写 UV、法线或材质，也不保留父子层级。

### FBX

- 导入自动识别二进制 6.x/7.x 与 ASCII 7.4。二进制解析支持 32/64 位节点头、zlib 压缩数组、独立 Geometry/Model 连接和旧式内嵌几何。
- 读取 UV、`LayerElementMaterial`、基础色材质、贴图连接、Model/Connections 节点层级、`Deformer`/`Cluster` 蒙皮权重和 LimbNode 骨架。
- 多材质/多 primitive 网格会拆成对应节点下的子对象；保留空节点组。
- 导入网格会按文件中的原权重建立 Mimic 蒙皮，并沿用当前骨骼静止姿态作为绑定姿态。
- 复杂 FBX 材质只映射基础色、粗糙度、不透明度、自发光和基础色贴图；morph、材质节点图和动画不导入。
- FBX 的 Model 旋转按默认 XYZ 顺序解释；其他 `RotationOrder`（XZY/YZX 等）暂未逐节点支持。二进制 FBX 按 Model/Geometry 连接应用对象变换；ASCII FBX 直接使用几何坐标。
- 贴图路径按模型所在目录解析。
- 导出为 ASCII 7.4；当前仅写出几何，不写 UV、材质或节点层级。二进制 FBX 只支持导入，不支持写出。

![导入的 FBX 保留 UV、材质并自动加载相对贴图](images/imported-texture.png)

![FBX 节点层级与骨骼导入](images/fbx-rig.png)

### GLB（glTF 2.0 二进制）

- 导入由 C++ 解析 glTF 2.0 JSON/BIN 区块、buffer/view/accessor、节点矩阵/TRS、mesh primitive、PBR 材质和图像；节点变换会烘焙到顶点，每个 primitive 成为一个导入部件对象，不重建 glTF 节点层级。
- 导入三角网格、法线、UV 和 PBR 材质；UV 按 glTF 约定做 V 翻转（`v = 1 - v`）。
- 支持外部图像 URI、data URI 和嵌入图像；纹理写入应用缓存目录（`glb-textures`），沙箱环境下回退到临时目录。
- 不导入动画、蒙皮、骨骼、morph、相机或复杂扩展。
- 导出生成自包含 GLB，包含渲染三角网格、法线、UV、PBR 材质和嵌入贴图；对象变换烘焙到顶点，不导出层级或骨骼/蒙皮。UV 在写出时再翻回 glTF 约定，贴图从外部文件重新编码后嵌入。

## 已知限制

- GLB 与 OBJ 导入会把对象放在世界坐标中，不重建节点层级；FBX 才会保留 Model/节点层级。
- GLB 不导入骨骼/蒙皮；FBX 导入骨骼但忽略动画与材质节点图。
- OBJ/FBX 导出不含 UV/材质；FBX 二进制只支持导入；复杂 FBX 材质只保留基础参数和基础色贴图。
- 拓扑编辑会清除导入网格的逐角 UV，并回退到盒式 UV；UV 编辑器只编辑 UV0，不支持 UV 岛、UDIM 或多套 UV，已蒙皮对象不能编辑 UV。
- Mimic 当前不会读取 glTF/GLB 动画或扩展节点，也不导出骨骼/蒙皮到 GLB。
- 场景只保存 Mimic 自己的参数化网格与基础材质；导入的复杂材质不会被完整还原。
