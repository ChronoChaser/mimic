# Mimic 架构与数据模型

> 本文档描述 Mimic v0.16 和 Whack v0.3 的可运行基础架构。修改核心数据结构、交互约定或 MCP 工具时，必须同步更新本文档和 [AGENT_GUIDE.md](AGENT_GUIDE.md)。

## 项目加载

两个应用共用 `ProjectReader` 和 `qml/ui/ProjectLoader.qml`。Qt Concurrent 工作线程读取并解析 JSON，主线程逐个取出对象，用 `Mesh.restoreSteps()` 分批恢复网格。存在有效的逻辑顶点和面时可以直接恢复拓扑，旧数据或映射失效时再从三角形推导。网格准备好后交给 Editor 或 Animator 校验并替换当前文档。取消时丢弃暂存状态，忽略仍在运行的读取任务的结果。贴图解码和最终视口更新仍在主线程执行。

## 1. 设计目标

CMake 通过 `studio_core` 静态库共享 C++ 桥接和资源。两个程序各自启动 QML 引擎、文档历史和 MCP 服务。Mimic 从 `qml/Main.qml` 启动，Whack 从 `qml/whack/Main.qml` 启动。后者用 `Animator.qml` 管理动作，使用独立的 Editor 预览姿势。`rig.js` 向两个应用提供 IK 解算和关节约束。Whack 从静止姿态求出每帧骨骼变换，通过 `bonePoseChanged` 通知引用变化骨骼的网格更新蒙皮。详见 [Whack 数据与接口](WHACK.md)。

Mimic 是一个以「直觉操作」为优先的轻量 DCC（数字内容创建）工具。第一阶段不做动画，重点是把以下闭环打通：

模型对象 → 可编辑网格 → 材质/渲染 → 骨骼蒙皮 → 保存/加载 → MCP 自动化

技术约束：

- Qt 6.12 + QML + Quick3D。
- 尽量减少 C++。**所有领域逻辑**（场景、几何、骨骼、编辑、MCP 工具语义）在 QML/JS 中。
- C++ 只承担 QML 不容易承担、或需要稳定系统 API 的「薄桥接」。
- 界面只有简体中文；代码与 MCP schema 使用英文标识符。

## 2. 分层

```text
┌─────────────────────────────────────────────────────────────┐
│ QML UI                                                      │
│ Main.qml · panels/* · viewport/* · ui/*                     │
│ 自绘界面；不依赖桌面平台主题                                   │
└──────────────────────────┬──────────────────────────────────┘
                           │ properties / signals / invokables
┌──────────────────────────▼──────────────────────────────────┐
│ Editor.qml（文档与交互模型）                                  │
│ objects[] · bones[] · ListModel · selection · undo · camera  │
│ 所有场景修改入口；UI、快捷键、MCP 共用                          │
└───────┬───────────────────────────────┬─────────────────────┘
        │                               │
┌───────▼─────────────────┐   ┌─────────▼─────────────────────┐
│ JS 领域层                │   │ Quick3D 渲染场景               │
│ mesh.js / skin.js / ...  │   │ MeshLayer → MeshNode          │
│ 纯函数、可测试            │   │ 主视图 + 透明叠加视图           │
└───────┬─────────────────┘   └─────────┬─────────────────────┘
        │                               │
┌───────▼─────────────────┐   ┌─────────▼─────────────────────┐
│ McpTools.js             │   │ MeshGeometry (C++)            │
│ 43 个工具的 schema/实现  │   │ 只负责上传打包的顶点/索引缓冲    │
└───────┬─────────────────┘   └───────────────────────────────┘
        │ QML signal bridge
┌───────▼─────────────────────────────────────────────────────┐
│ McpServer (C++)                                             │
│ QTcpServer + QHttpServer：/mcp、/health、JSON-RPC、Origin 防护 │
└─────────────────────────────────────────────────────────────┘
```

快捷键策略：核心视图/变换遵循 Maya 预设（QWER、Alt+鼠标、F8–F11、4/5/6、F1、F/A）；Maya 没有默认映射的 Mimic 操作（顶点合并、边环循环切割）使用显式便利键并在帮助中标注；左键拖拽框选。拓扑操作是独立工具，集中放在顶部「拓扑」工具栏，不要求先切换 F8–F11 选择模式。显示模式切换必须即时刷新 `syncGeometry` 与 `syncAppearance`。

**关键原则**：`McpServer` 不知道任何几何/场景概念。它按 callId 保存请求和 responder，交给 QML 分派，在收到回执时返回对应的 `CallToolResult`。工具目录位于 `qml/js/mcptools.js`。主视口截图由很薄的 `ViewportCapture` C++ 桥接完成：QML 决定是否隐藏 HUD 与 Toast、是否隐藏地面网格，C++ 只负责把窗口渲染裁剪到视口并编码为 PNG，结果仍由 QML 工具层组装成 `content` 中的 `image` 块。

MCP 工具结果由简短的人类可读文本 `content[0].text` 和完整 `structuredContent` 组成。`get_mesh` 默认把坐标/索引数组组织为元组，并支持按焊接顶点分页；旧客户端可传 `arrayFormat: "flat"`。`create_mesh` 通过 `Mesh.fromFaces()` 和 `Editor.addCustomMesh()` 创建任意顶点/面拓扑；`group_objects` / `ungroup_objects` 调用 `Editor.groupSelectedObjects()` / `ungroupSelectedObjects()`；`save_scene` / `export_mesh` 只经 `FileIo.resolveMcpOutputPath()` 写入专用输出目录（默认 `Documents/Mimic`）。

## 3. 坐标与单位

| 项目 | 约定 |
| --- | --- |
| 单位 | 米（m） |
| 坐标系 | 右手系，+Y 向上，默认正面为 +Z |
| 对象旋转 | XYZ 欧拉角（度）；内部约定 `R = Rz · Ry · Rx`；发送给 Quick3D 时转四元数 |
| 骨骼旋转 | 四元数 `[w,x,y,z]` 内部存储，界面与 MCP 显示绝对 XYZ 欧拉角 |
| 四元数 | `[w,x,y,z]` |
| 法线 | 右手系、朝外；网格构建时自动计算并按面积加权 |
| 网格面 | 拓扑面为 3/4 边多边形（以四边形为主，也支持 n-gon）；渲染三角形由多边形三角化；显示/选择使用焊接顶点 |

Maya 的视图语义也遵循该约定：`+X` 红、`+Y` 绿、`+Z` 蓝；默认透视角为 yaw=33°、pitch=17°。

## 4. 核心数据

### 4.1 对象（Object）

`Editor.objects[]` 是稳定顺序的 JS 对象数组，`Editor.objectById{}` 是索引。

```js
{
  id: "roundedBox-1",
  uuid: "bb41782f-ef56-4dff-92ae-f96ce4e995de",
  name: "箱体",
  kind: "roundedBox",
  parentId: "",               // 空字符串表示根节点
  visible: true,
  locked: false,
  position: [0, 0.56, 0],     // 相对父级的局部坐标
  rotation: [0, 0, 0],        // XYZ 欧拉角，度
  scale: [1, 1, 1],
  materialId: "mat-1",        // 指向材质库
  material: { last material reference }, // 运行时缓存，便于渲染/MCP
  mesh: { ... } | null,       // 组/空节点为 null，见 4.2
  skin: { ... } | null        // 见 4.3
}
```

`material` 是运行时缓存引用：加载、撤销、复制后必须重新指向 `materialById[materialId]`，不能在对象上独立修改副本，否则对象之间不再共享材质。序列化只依赖 `materialId` 和顶层材质库。

对象通过 `parentId` 组成树，`objects[]` 保持稳定顺序，大纲按父子关系递归生成（`objectModel` 行带 `depth`/`hasChildren`/`expanded`）。`kind: "group"` 且 `mesh: null` 表示空组；`_createObject`、删除、复制、序列化都必须支持。`_reparentObjectPreservingWorld()` 是所有重设父级操作（对象父级下拉、分组、取消分组、导入）的统一入口；`groupSelectedObjects()` 创建组并把顶层选中对象移入，`ungroupSelectedObjects()` 删除选中组并提升直接子级，二者都保持世界变换且各占一次撤销。`objectWorldTransform()` 递归组合父级 TRS，`objectWorldPoint()`/`objectWorldToLocalPoint()` 是视口、拓扑工具和导出的统一入口；`MeshNode` 直接使用世界变换，因此父级移动会带动子网格。父级非均匀缩放与子级旋转组合会产生剪切，当前用 TRS 近似并记录为限制。

对象变换字段是相对父级的局部变换；检查器显示“相对父级”。Gizmo 的世界位移/旋转/缩放会通过 `objectWorldToLocalPoint()` 换算回局部。已蒙皮对象的对象变换被锁定（`_ensureTransformable` / `canTransformSelection`），因为蒙皮和对象自身变换会叠加。解除蒙皮后可正常变换。

`Editor.setObjectOrigin(id, worldPoint)` 将世界目标转换为父空间中的新位置，同时从局部焊接顶点、渲染顶点、直接子级的位置和本对象的附着注记中减去该目标在原对象空间的坐标。单次事务保留法线、UV、层级与世界位置，轴心随原有 TRS 和网格保存。包围盒居中与选中组件居中均调用这个入口。

### 4.1.1 材质库（Materials）

`Editor.materials[]` 是场景级共享材质库，`Editor.materialById{}` 是索引；每个条目形如：

```js
{
  id: "mat-1",
  name: "胡桃木",
  shader: "pbr", shadowTint: "#987EAF", threshold: 0.25, softness: 0.03, rim: 0.15,
  color: "#7A4A32", roughness: 0.56, metalness: 0,
  opacity: 1, emissive: 0, emissiveColor: "#000000",
  texture: "file:///...", preset: "walnut"
}
```

- 场景 v6 的可选字段由 `Materials.clone()` 补全，旧场景默认使用 PBR。两个视口共用 `MeshNode`，仅在材质预览且 `shader === "toon"` 时按需创建 `CustomMaterial`，由 `toon.frag` 分别计算方向光与点光的明暗带。
- `Materials.PRESETS` 只作为创建模板。材质窗格的「创建材质」菜单调用 `Editor.createMaterial(presetId)` 新建独立条目；预设本身不是场景材质。
- 对象通过 `materialId` 共享条目；`Editor.setMaterial()` 替换库条目并更新所有使用者的 `object.material` 引用，因此一次编辑会同步到全部关联对象。
- `assignMaterialToSelected()` 给当前对象选择换引用；`materialUsageCount()` 供列表显示使用数。
- 快照必须同时克隆材质库；`cloneObject()` 保留 `materialId` 并共享引用，恢复时由库重新绑定。
- 旧 v2 场景的对象内联材质在加载时由 `_ensureMaterialLibrary()` 按参数签名去重后迁移到库；新建基元使用当前对象材质或默认材质。

### 4.2 可编辑网格（Mesh）

由 `qml/js/mesh.js` 统一构建和维护。它同时保存**渲染顶点**与**焊接拓扑**：

```js
{
  vertices: Float32Array,       // 渲染顶点 XYZ，接缝/硬边可重复
  normals: Float32Array,
  indices: Uint32Array,         // 指向渲染顶点
  vertexCount,
  triangleCount,

  uniquePositions: Float32Array,// 焊接顶点 XYZ（编辑/选择用）
  vertexToUnique: Uint32Array,  // 渲染顶点 → 焊接顶点
  uniqueToVertices: [[int]],    // 焊接顶点 → 渲染顶点
  edges: Uint32Array,           // 所有焊接边（2 个 index/边）
  featureEdges: Uint32Array,    // 仅保留硬边/曲率边，用于线框显示
  faces: [[int]],               // 可编辑拓扑面（焊接顶点索引，通常 4 个/3 个）
  faceCount,
  uvs: Float32Array,            // 渲染顶点 UV（可空）
  faceUVs: [[[u,v]]],           // 与 faces 对齐的逐角 UV（可空）
  bounds: { min, max }
}
```

不变量：

- `vertices`、`normals` 长度 = `vertexCount * 3`。
- `indices` 长度 = `triangleCount * 3`。
- `uniqueToVertices`、`vertexToUnique` 与焊接数据一致。
- `faces` 引用焊接顶点。`uniqueToVertices` 允许空组：生成面工具的空白点击会创建不参与任何面的孤立焊接顶点；它们只由顶点叠加层显示，后续生成面时才进入渲染拓扑。
- `faces` 是显示/选择/环切/挤出的权威拓扑；`indices` 只是每个多边形三角化后的渲染三角形，三角化对角线不属于拓扑边。
- 四边形优先：方形面保存为一个 4 顶点面，`mesh.edges` 由其边界生成，不会包含渲染三角化的对角线。
- 改顶点必须同时更新一个焊接组内的所有渲染顶点，然后调用 `Mesh.refreshAfterVertexEdit()`。
- 拓扑编辑后必须调用 `_applyTopology()` / `rebuildRenderFromFaces()`，由 `faces` 重建渲染顶点、法线、三角形、边与焊接映射。
- 有 UV 时，渲染顶点还会按 UV 接缝拆分；`uvs` 长度 = `vertexCount * 2`，`faceUVs` 长度 = `faces` 长度。拓扑重建会丢弃旧 UV（导入网格编辑后回退到盒式 UV）。

渲染网格和焊接网格分离的原因：立方体需要硬边法线，必须复制接缝顶点；而用户编辑顶点时不应该出现裂缝。从 v0.3 起，拓扑面 `faces` 是权威数据（`v0.4` 增加孤立顶点与交互式环切）；拓扑变化后用 **auto-smooth 分组**（40° 阈值）重建渲染顶点——同一焊接顶点处、通过光滑边相连的面共享法线，硬边/边界则复制渲染顶点。普通顶点拖动（包括孤立顶点）仍走增量路径，不会重建拓扑；`Mesh.moveUniqueVertices`/`setUniqueVertexPosition` 会直接更新 `uniquePositions`，空焊接组不会产生 NaN。

**几何上传**：`Mesh.triangleVertexData()` 生成交错的 `[pos(3), normal(3)]` Float32 数据；有图像贴图时 `Mesh.texturedTriangleVertexData()` 生成 `[pos(3), normal(3), uv(2)]`。`Mesh.wireVertexData()` 生成 `[pos(3), rgba(4)]`。`src/MeshGeometry.cpp` 只负责设置 stride/attribute/primitive 并调用 `update()`；`setTexturedTriangleData()` 额外注册 `TexCoord0Semantic`。

**几何与渲染的持久化**：`.mimic` v6 同时保存渲染顶点/法线/三角形、逻辑顶点位置 `logicalPositions`、多边形面 `faces`、渲染 UV `uvs` 和逐角 UV `faceUVs`。加载时优先使用保存的逻辑拓扑，并按位置把渲染顶点重新映射到逻辑顶点，从而保留渲染缓冲顺序与蒙皮权重；旧 v1 文件不带拓扑字段，会回退为从渲染三角形推导拓扑。拓扑操作会压缩未被任何面使用的旧顶点。

### 4.2.1 拓扑编辑

组件模式与操作：

| 模式 | 选择单元 | 常用操作 |
| --- | --- | --- |
| vertex | 焊接顶点 | 移动/旋转/缩放、合并、删除、生成面时连续指定顶点 |
| edge | 焊接边（`mesh.edges/2`） | 移动/旋转/缩放、拆分边（添加顶点）、挤出、环切、删除相邻面 |
| face | 多边形面（`mesh.faces`，通常为四边形） | 移动/旋转/缩放、区域挤出、删除、单面选择 |

- **添加顶点**：对每条选中边取中点，拆分所有包含该边的多边形。三角形拆成两个三角形；四边形拆成一个三角形和一个四边形；更高阶边形保留为插入新顶点的 n-gon。操作后切换到顶点模式并选中新顶点。
- **合并顶点**：选中顶点求平均位置，重映射所有面；面中重复的角点被折叠去重，而不是整面删除。因此合并一条边时，相邻的四边形会变为合法三角形，边消失但面保留；只有在去重后少于 3 个角点或面积为零时才移除。
- **挤出边**：沿相邻面的平均法线复制端点，每个选中边生成一个四边面。开放网格的所有面使用 NoCulling，避免背面消失。
- **挤出面**：对选中多边形的顶点做区域级复制；只在区域边界生成四边侧壁，内部共享新顶点；原始面被移除，新顶面替换它们。
- **边环循环切割**：`Mesh._edgeLoopPlan()` 从种子边的两个相邻四边面出发，沿每个面的对边向两侧遍历；每个面用 `[v0,p,q,v3]` / `[p,v1,v2,q]` 一分为二。所有 rung 边共享从种子边传播的同一物理比例；遇到非四边面、不可达或无有效面环时返回 null。`previewEdgeLoopCut()` 只生成线段预览，`loopCutEdgeLoop()` 写回拓扑。
- **自由多切割（Multi-Cut）**：`Mesh.freeformCut(mesh, screenPoints, projectLocal)` 把焊接边投影到屏幕，筛选与屏幕曲线相交的边；每个被曲线穿过的面必须恰有两个交点，按边界顺序拆成两个多边形。这样等价于用曲线沿视角扫出的曲面贯穿模型，前后表面都会切开。端点沿首尾切线延长 24 px，避免起笔/收笔在边上的漏交。每个面得到两个交点后只做一次 `_applyTopology`；整个手势一个撤销节点。
- **生成面**：`Mesh.addFace()` 从选中的 3–4 个焊接顶点构造一个多边形；按点击顺序确定绕向，并可选择朝向相机；重复/重叠面与共线面被拒绝。第 4 个顶点自动完成；空白点击通过 `Mesh.addVertex()` 在活动对象表面或构造平面上创建孤立顶点，且始终先做现有顶点的 13 px 屏幕命中。

- **删除**：顶点删除会移除使用它的面；边删除删除相邻面；面删除直接移除。之后都压缩拓扑。

所有操作通过 `Editor` 的公开方法执行；UI、快捷键和 MCP 共用这些方法，并且每个操作恰好进入一个撤销节点。操作后若切换了组件类型（如拆分边后进入顶点模式），会显式发出 `selectionChanged`，并更新 Gizmo 枢轴与叠加层。

### 4.2.2 拓扑工具与操作

左侧 `ToolRail.qml` 通过 `Editor.currentTool` 显示当前工具，启动时为选择。Q/W/E/R、拓扑工具、关节与注记放置互斥。`SelectionBar.qml` 提供选择模式、撤销/重做、坐标轴、吸附和多选枢轴，挤出所选、合并与删除直接调用 Editor 操作。

工具执行不依赖当前 `selectionMode`：

- `split`：悬停边，点击调用 `splitEdgeAt()`；内部切到 edge 模式后拆分，再保留工具。
- `extrude`：按住 LMB 拖动面或边。拖动超过 3 px 后调用 `beginExtrudeDrag()`，先以极小距离建立挤出拓扑，随后 `updateExtrudeDrag(distance)` 根据鼠标在投影法线上的位移移动新顶面/顶边；松开 LMB 时 `endExtrudeDrag()` 一次提交撤销节点。新元素在拖动期间实时跟随。
- `loopcut` 通过 `componentHit` 找到指针附近的边，使用沿边投影或固定比例生成面环预览。单击时将该次命中的预览传给 `previewLoopCutAt` 后调用 `applyLoopCut`。交互与选边命令共用 `_commitLoopCut`，在副本上执行切割，成功后才写入历史并更新原网格。
- `face` 有活动网格时在其上生成面。没有活动网格时，首次点击模型确定目标，首次点空白则在相机目标平面上累积 `draftPoints`，三点按 Enter 或第四点自动提交新网格。
- `multicut`：按住 LMB 在屏幕空间采样曲线（`multiCutPoints`），Canvas 实时绘制；松开后 `Editor.applyFreeformCut(points, projectorForObject)` 对 `topologyCandidateObjects()` 的每个对象独立预检并切割，选中对象作为范围筛选。工具保持开启，可连续绘制。曲线先经 `Mesh.polylineSelfIntersects()` 检查；自交/打结会明确拒绝，因为当前算法要求每个面恰有两个边界交点，不处理分支切缝。

`Viewport.updatePreview()` 通过 `componentHit()` 生成临时命中结果。蓝色悬停与环切预览由视口 Canvas 绘制，悬停不修改活动对象和历史。单击右键退出拓扑工具或打开上下文菜单，拖动右键通过 `ModeWheel` 在释放时选择模式，Alt + 右键留给相机。

## 4.2.3 图像贴图与 UV

材质的 `texture` 在 Mimic 内存中是文件或资源 URL，场景文件中优先使用相对路径。`TextureImage` 按 [Adobe PSD 规范](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/) 读取合并图像，其他格式走 Qt。两个应用通过 `TextureStore` 缓存以内容哈希命名的 PNG。同路径重绑会重新解码，像素发生变化时给 Quick 3D 新 URL。`MeshNode` 在材质变化时同时刷新几何与外观：有贴图时用 `Mesh.texturedTriangleVertexData()` 生成 `[pos,norm,uv]`，经 `MeshGeometry.setTexturedTriangleData()` 上传；否则回退普通 `[pos,norm]`。有 `mesh.uvs` 时直接使用导入 UV；否则按每个渲染顶点法线的主轴做盒式投影，范围取对象局部包围盒。蒙皮变形时 UV 仍取绑定姿态，避免贴图游动。没有贴图时 `baseColorMap=null`。

**实时 UV 编辑器**：`UVEditorPane.qml` 作为可停靠窗格，以 0–1 的 UV 平面显示棋盘格/当前基础色贴图、UV 面轮廓和逐角 UV 点。拖动一个角点会移动所有 UV 坐标重合的角点，保留 UV 岛的接缝；拖动期间只建立一个撤销事务，`Editor.setObjectFaceUVs(id, faceUVs, true)` 更新 `mesh.faceUVs` 并调用 `Mesh.setFaceUVs()` 重建渲染 UV，`MeshNode` 随即刷新视口贴图。`resetObjectBoxUVs`、`flipObjectUVs` 提供盒式重置和 U/V 翻转。重建会改变渲染顶点接缝，因此已蒙皮/锁定对象禁止编辑 UV；编辑器只处理 UV0。

## 4.2.4 文件交换

`qml/js/fileformats.js` 负责 OBJ 与 ASCII FBX；二进制 FBX 由 `src/fbxbinary.cpp` 读取，`FileIo.readBinaryFbx()` 交给 QML。OBJ 解析 `v/vt/vn`、`o/g`、`usemtl`、`mtllib` 和负索引；MTL 解析 `Kd/Ns/d/Tr/map_Kd`。FBX 导入解析 `LayerElementUV`、`LayerElementMaterial`、`Material`、`Texture`/`Video` 与连接，按材质分组后用 `Mesh.fromFaces(positions, faces, faceUVs)` 构造网格。Model/Connections 会转成 `nodes`：每个非骨骼 Model 成为空组对象，网格作为其子对象；`LimbNode`/`Limb` 转成世界空间骨骼（head/quat/parent/length），网格保留节点局部坐标。Deformer/Cluster 连接会生成每控制点的 Skin 权重；QML 通过 `vertexToUnique` 将权重映射到渲染顶点（UV/法线接缝复制同样权重），使用导入骨骼当前静止姿态构造 `bindPose`，因此网格会保留原有骨骼绑定而不是自动重新分配权重。`Main.importMeshFile()` 读取 OBJ 的 MTL 文本，并在模型目录下查找贴图；FBX 的纹理路径同样按模型目录解析，只有 `QImageReader` 验证成功才写入材质。ASCII 与二进制都支持 FBX 6.x/7.x 常见结构；Model 的 `Lcl Rotation` 必须和 QML 节点层级使用同一复合顺序 `Rz * Ry * Rx`，否则骨骼会与 T-pose 网格错位。二进制解析器支持 32/64 位节点头、zlib 压缩数组、独立 Geometry + Model 连接和旧式 Model 内嵌几何，字符串会清理 NUL/非法 UTF-8，尾部填充/损坏数据不会破坏已解析节点。OBJ/FBX 导出仍为移动/烘焙变换的几何子集，暂不写 UV/材质。GLB 读写见下节。

**GLB（glTF 2.0）**：`GlbBinary::readFile()` 解析 12 字节 GLB 头、JSON/BIN chunk、buffers/views/accessors、node matrix/TRS、mesh primitive、PBR 材质、纹理和嵌入图像；节点变换烘焙到顶点，三角 primitive 转成 `positions/indices/faceUVs/material` 导入部件。嵌入图像用 SHA1 缓存到应用纹理目录（沙箱下回退到临时目录），转成 file URL 供普通材质管线使用；读取 UV 时按 glTF 约定做 `v = 1 - v`。`writeFile()` 从 `Editor.exportBinaryParts()` 接收已烘焙变换的渲染顶点、法线、索引、UV 和简单材质，构建 accessor/bufferView、PBR material、PNG 嵌入纹理和自包含 GLB；UV 再翻回 glTF 约定。仅支持三角网格和基础 PBR，不支持动画、蒙皮、morph、相机或扩展节点。

## 4.2.5 材质面板刷新

`MaterialPage` 顶部是场景材质库列表，列表项显示颜色、名称和使用数；「创建材质」通过 `MenuPopup` 展示 `Materials.PRESETS`。选中材质后字段绑定显式依赖 `rev`（`dataRevision + selectionRevision`），因为材质是 JS 对象内的嵌套字段，仅修改库条目不会自动触发 QML 属性通知。`setMaterial()` 会替换条目并更新所有对象引用。材质字段读取必须保留 `rev` 依赖。


组件变换复用顶点变换数学：`selectedComponentVertices()` 收集当前选中的边端点或面顶点，`translateSelection` / `rotateSelection` / `scaleSelection` 统一处理。Gizmo 枢轴是这些顶点的世界坐标平均值；修改只影响选中组件所属的焊接顶点。

### 4.3 蒙皮（Skin）

`qml/js/skin.js` 实现线性混合蒙皮。绑定以**对象局部空间**存储：

```js
{
  enabled: true,
  maxInfluences: 2,             // 手动绑定 2；FBX 导入最多 4
  boneIds: ["bone-1"],          // 影响顺序索引
  indices: Uint16Array,         // 每顶点 2 个 boneIds 索引
  weights: Float32Array,        // 每顶点 2 个归一化权重
  bindPose: {
    "bone-1": { head: [x,y,z], quat: [w,x,y,z] }
  }
}
```

手动绑定的目标来自 `selectedObjectIds` 中的网格；如果过滤后为空，则回退到 active mesh，避免“属性面板可见但选择集为空”时无法绑定。绑定前先在 `performEdit` 外预检每个目标，锁定/失败会返回具体原因，不产生空撤销。对象局部非均匀缩放在绑定时会先用 `Mesh.applyScale()` 烘焙进网格并把对象缩放重置为 1，再计算局部绑定姿态；局部 LBS 与外部非均匀 object scale 相乘会产生剪切，不能直接支持。

绑定过程：

1. 用对象当前变换把世界空间骨骼转换到对象局部空间。
2. 每根骨骼拥有**出射段**：`head -> 第一个子关节 head`；叶关节使用 `head + quat * length`。不能用 `parent.head -> bone.head`，否则整条链的权重会错位一段。
3. 对每个焊接顶点计算到所有骨骼出射段的距离；距离越近权重越高。
4. 取最近的 2 个关节，归一化权重；同一焊接组的所有渲染顶点使用同一组权重。
5. 记录当前 head/quat 作为绑定姿态。自动权重在关节附近是平滑混合，不是硬分段；需要严格分段时应使用导入权重或后续权重绘制。环切越靠近关节，混合区越密，旋转时会表现为平滑弯折/轻微夹持，而不是两段刚体。

变形公式（在对象局部空间）：

```text
p' = head_now + (q_now * q_bind⁻¹) * (p - head_bind)
```

父关节的旋转/位移会先传播到子关节的位置和世界四元数，再分别用于蒙皮，因此不需要额外的父级矩阵乘。已绑定的网格由 `MeshNode.qml` 在 `skeletonChanged` 时重新计算位置与法线，并上传给 `MeshGeometry`。

### 4.4 骨骼（Bone）

```js
{
  id: "bone-1",
  name: "箱盖铰链",
  parentId: "",
  head: [0, 1.12, -0.77], // 世界坐标
  quat: [w,x,y,z],        // 绝对世界旋转
  length: 0.7,
  limit: 75                 // 预览约束：相对静止姿态的最大旋转角，度
}
```

- 关节没有单独的「尾端」；子关节用 `parent.head → head` 画线。根关节用 `quat * +Y * length` 画一条短线。
- 移动或旋转关节会递归影响所有子关节。`limit` 随场景保存，旧场景缺省为 75°。

**骨骼控制点**：选中关节后，`Viewport` 的 `boneHandleCanvas` 在屏幕空间绘制关节头、尾端和旋转环。拖头部调用 `moveBoneHeadFromControl()` 平移整条子链；拖尾端通过相机平面求交后旋转，并在叶关节上更新 length；拖旋转环用相机 forward 轴施加屏幕角增量。正常模式由 Viewport 包一次撤销事务，预览模式只临时修改并在退出时恢复。

**骨骼预览 / 测试**：`Editor.enterBonePreview()` 保存每根骨骼的 head/quat，并保存相对于父骨骼的局部静止四元数；临时修改不进入撤销栈，也不标记 dirty。旋转通过 `_clampPreviewBone()` 限制相对静止姿态的旋转角；`translateSelection` 在预览中拒绝移动关节。青色 IK 控制点位于活动骨骼末端，由 `Viewport` 投影后用相机平面投射鼠标位置；`moveIKTarget()` 用 CCD 迭代链上的关节（优先末端）逼近目标，每次调整后都应用同一约束。`SkeletonOverlay` 绘制 IK 球，`TransformGizmo` 在预览中跳过 `beginUserEdit/endUserEdit`。`exitBonePreview()` 逐根恢复快照，因此蒙皮回到进入前状态；预览期间撤销/重做被禁止，`serializeScene()` 在预览中写入进入前的骨骼姿态。
- `ikChain(ikRootId)` 限定参与求解的祖先。双节链以余弦定理求中间关节位置，优先沿用户指定的世界弯曲方向或原有弯曲面。更长的共线链先按两段初始化，反向平行向量使用稳定垂线构造旋转轴。每次更新都遵守关节限位，再用至多 24 轮 CCD 修正残差。链根和弯曲方向只用于当前预览。
- 关节的 `head` 和 `quat` 是绝对世界姿态；骨骼检查器的 X/Y/Z 旋转字段显示**相对父关节的局部欧拉角**，写回时先乘父级世界四元数再生成世界增量。MCP 的 `boneEuler/setBoneRotationEuler` 仍是世界欧拉角。
- Gizmo 旋转使用屏幕角增量；Qt 屏幕坐标 Y 向下，`atan2` 正角是视觉顺时针。根据旋转轴指向相机还是背离相机翻转符号（`dot(axis, camera-pivot)`），否则骨骼测试姿态会朝反方向转。
- 删除关节会一并删除其子树；所有引用被删关节的蒙皮会解除绑定并提示。
- 网格对象选择和活动骨骼是两个独立集合：选择骨骼不会清空 `selectedObjectIds`，BonePage 的绑定目标来自选中网格（未选时回退 active object，且过滤空组）。因此可以先选一个/多个网格，再切到骨架选择关节，最后点击「绑定选中网格」。

### 4.5 相机与渲染设置

相机是围绕 `target` 的轨道相机：

```text
position = target + distance * [cos(pitch)sin(yaw), sin(pitch), cos(pitch)cos(yaw)]
```

存储在 `Editor` 上的属性：`cameraTarget`、`cameraYaw`、`cameraPitch`、`cameraDistance`、`cameraFov`。`Viewport.qml` 用 `PerspectiveCamera.lookAt()` 对准 target。

渲染设置：`backgroundColor`、`exposure`、`keyLightIntensity`、`shadows`、`ambientOcclusion`、`showGrid`、`showSkeleton`、`wireframeOverlay`、`shadingMode`。注意 `exposure` 当前通过灯光强度近似，并不是后处理曝光。

## 4.5 多视图窗格

`Main.qml` 的 `viewportLayout` 控制主工作区：`single`、`dual`（左前视 + 右主透视）、`quad`（左上/右上/左下前/顶/侧平行投影，右下主透视）和 `uv`（主透视 + UV 编辑）。只有一个主 `Viewport`，负责全部拾取、Gizmo、拓扑交互和 HUD；辅助窗格是只读的 `ScenePane`，复用同一个 `Editor`，因此对象、材质、选择、骨骼、蒙皮和拓扑永远同步。辅助窗格（`ScenePane.qml`）各自保存视角方向、自由轨道参数和投影模式，默认显示平行投影的前/顶/侧视图；每个窗格都有视角菜单，可切到自由视角或其他方向，并在透视/平行投影间切换。自由视角下 Alt+左/中/右键可环绕/平移/推拉，固定视角也可平移和缩放。辅助窗格不参与拾取/Gizmo，但共享同一个 Editor 场景。主视口通过 HUD 的投影按钮或视角菜单在透视/平行间切换；平行相机与透视相机共享轨道位置和 lookAt，overlay 相机同步切换以保证拾取。顶部选择栏由所有布局共用。

平行投影使用 `OrthographicCamera`；实测其 magnification 是屏幕缩放而非世界高度，因此主视口/辅助窗格都使用 `height / orthoHeight` 作为 vertical/horizontal magnification（`orthoHeight = 2 * distance * tan(fov/2)`），否则模型会缩成几个像素。

`UVEditorPane` 是独立的无模态 UV 窗格，由材质页「UV 编辑…」或视图布局菜单打开。它只在活动对象是未锁定、未蒙皮网格时可用；打开时保存原布局，关闭后恢复。UV 拖动、贴图预览和主视图实时更新与独立编辑器完全相同，但不再遮挡 3D 视口。

`Main.openUVEditor()` 是唯一入口：检查活动对象、记录 `layoutBeforeUV`、切换 `viewportLayout="uv"`；`closeUVEditor()` 恢复之前的单/双/四布局。布局状态是 UI 状态，不写入 `.mimic`，也不进入撤销栈。

## 4.6 可停靠面板

大纲与属性面板由 `Main.qml` 管理停靠状态：`outlinerDock` / `inspectorDock` 为 `left`、`right` 或 `float`，每侧最多一个面板；拖到已被占用的侧面时，原面板交换到另一侧（若拖拽面板来自浮动窗口，则原面板转为浮动）。两个面板对象始终只创建一次，停靠与浮动之间通过重设 `parent` 在 `leftDock`/`rightDock` 与独立 `Window.contentItem` 之间移动，因此标签、滚动位置、选择和编辑状态不会丢失。

- `PanelDockHandle.qml` 在面板标题左侧显示拖动点阵；拖动超过阈值后发出全局坐标，`Main` 用 `workspace.mapFromGlobal()` 判定左/右/浮动落点，`PanelDropOverlay.qml` 负责三区预览。双击手柄或点击标题上的浮动按钮调用 `togglePanelDock()`。
- 面板根节点只绑定 `width: parent.width` / `height: parent.height`，所以既能填满停靠栏，也能填满浮动窗口内容区。不要使用固定宽度。
- `PanelResizeHandle.qml` 贴在左右停靠栏内侧；拖动更新 `outlinerPanelWidth` / `inspectorPanelWidth`，布局自动重新排布。
- 浮动窗口有独立标题栏，关闭窗口会调用 `setPanelDock()` 回到上次停靠侧，而不是隐藏面板。主窗口接受关闭时先令 `panelLayoutReady = false` 隐藏浮动窗口、设置 `forceClose = true` 并调用 `Qt.quit()`；`Qt.quit` 关闭辅助 Window 时会触发它们的 `onClosing`，若 `forceClose` 未置位会被“重新停靠”逻辑拒绝，进程将不退出。主窗口无浮动窗口时也走同一路径。
- 状态由 `FileIo.loadPanelLayout()` / `savePanelLayout()` 写入 `QSettings("Mimic","Mimic")` 的 `panelLayout`；启动时 `restorePanelLayout()` 校验侧别/宽度/浮动几何并恢复，偏好设置的「重置面板布局」调用 `resetPanelLayout()`。
- 主窗口快捷键使用 `Qt.ApplicationShortcut`，因此焦点在浮动面板时仍可操作；浮动 `Window` 声明 `textEntryActive`，文本输入焦点会进入 `shortcutsEnabled`，避免工具键和输入冲突。
- 工具轨、顶栏和状态栏不参与停靠；UV 编辑器仍是视口布局，不是侧边面板。

## 5. 渲染结构

```text
Main workspace RowLayout
├── ToolRail.qml（固定工具轨）
├── leftDock（可停靠大纲/属性 + PanelResizeHandle）
├── GridLayout（视口）
│   ├── Viewport.qml（主窗格：拾取/Gizmo/HUD）
│   ├── ScenePane.qml × 0–3（顶/前/左只读同步窗格）
│   └── UVEditorPane.qml（可选 UV 窗格）
├── rightDock（可停靠大纲/属性 + PanelResizeHandle）
└── PanelDropOverlay.qml（拖动面板时的落点预览）

Floating Window × 0–2（outlinerWindow / inspectorWindow）
└── 同一个面板对象（重设 parent，不重新创建）

Viewport.qml
├── 背景渐变（随 backgroundColor 改变；Sage 主题为单一底色）
├── View3D（主场景，透明背景）
│   ├── PerspectiveCamera
│   ├── DirectionalLight × 2 + PointLight + 补光
│   ├── GroundPlane（仅网格线；无遮挡地板）
│   └── MeshLayer → 每个对象一个 MeshNode
│       ├── Model：实体（PrincipledMaterial）
│       └── Model：选中/线框/顶点叠加线框
├── View3D（透明叠加层）
│   ├── 复制相机
│   ├── SkeletonOverlay
│   ├── VertexOverlay
│   ├── TopologyOverlay（选中的边面轮廓、填充与循环切割预览）
│   └── TransformGizmo
├── Vignette Canvas
├── CardFrame × 每个窗格（仅卡片式主题：用底色盖住四角）
├── Canvas（悬停高亮、生成面草稿与切割预览）
├── MouseArea
└── HUD（选中信息、视角/着色、显示菜单、轴指示器）
```

**为什么有两个 View3D**：Quick3D 没有内建的「始终显示在几何体之上」材质选项。将 Gizmo、顶点、骨架放到第二个透明 View3D 中，可以保证它们不会被模型遮挡，同时保持同一台相机与屏幕坐标一致。主视图的拾取仍由主 View3D 完成。

### 5.1 屏幕空间 Gizmo

`TransformGizmo.qml` 不依赖 3D 拾取，而是：

1. 把轴端点/圆环采样点用 `View3D.mapFrom3DScene()` 投到屏幕；
2. 用点到线段/折线距离做命中检测；
3. 拖拽时按屏幕方向累计世界位移/角度/缩放；
4. 拖拽开始时调用 `editor.beginUserEdit(label)`，结束时 `endUserEdit()`，因此一次手势只有一个撤销节点。骨骼预览期间跳过这两个调用，避免把临时姿态写进历史或弄脏文档。

Gizmo 的尺寸根据相机距离和 FOV 保持近似恒定的屏幕尺寸；中心的立方体用于屏幕平面平移（移动工具）或等比缩放（缩放工具）。

### 5.2 相机操控

`Viewport.qml` 的 MouseArea 实现 Alt+LMB/MMB/RMB 的操作，`Editor.orbitCamera / panCamera / dollyCamera` 更新轨道参数。变换 Gizmo 优先于相机操作：没有 Alt 时先做 Gizmo 命中检测。

## 6. 选择

- **对象模式**：通过 `View3D.pick(x, y)` 获取最近的 Model，`objectName` 形如 `mesh:<objectId>`；`Shift` 加选，`Ctrl` 切换。F8 在对象/上次组件模式之间切换，F9/F10/F11 直接进入顶点/边/面模式（Maya 预设）。
- **顶点模式**：通过投影每个焊接顶点，找 13 px 内的最近点；同一对象的焊接顶点参与选择。点击空白清除顶点选择。
- **边模式**。拾取 10 px 内最近的焊接边，利用相邻面投影绕序过滤背面。单个网格的投影和邻接表按需缓存，相机、视口尺寸或场景数据变更时失效。
- **面模式**：用 `View3D.pick` 得到精确表面点，转换到对象局部空间后对多边形做三角化重心/平面测试，找到最近面并只选择该面；Shift/Ctrl 用于加选/切换。框选按面中心选择矩形内的面。
- **骨骼模式**：通过投影每个关节 head，找 16 px 内的最近关节。
- 骨骼/顶点/线框/拓扑叠加层的 Model 不可拾取，避免干扰主对象拾取。

组件模式可在空选时进入。点击可编辑网格通过 `Editor.targetMesh()` 确定活动对象，切换网格时清空旧索引，保留模式。同一时刻只有一个网格持有组件选择。`TopologyOverlay` 在透明叠加视图中绘制选中的金色边、边端点和半透明面填充，并在生成面模式下绘制顶点顺序预览。边模式下 `MeshNode` 显示全部拓扑边，其他模式显示特征边；默认开启线框叠加。选择变化不进入撤销栈；内容修改才进入。

**框选**：在视口左键拖拽超过 4 px 进入框选，不再触发相机或 Gizmo。对象模式按屏幕包围盒与矩形相交选择；顶点/边/面模式选择活动对象中投影落在矩形内的顶点、边中点或面中心。Shift 添加，Ctrl 切换。生成面/环切工具进行中禁用框选，避免破坏工具状态。

**空白处生成顶点**：生成面模式下，点击空白处先用 Quick3D 的 `pick` 找活动对象表面；若没有命中，则使用 `mapTo3DScene` 得到的视线与以下构造平面求交：已有 3 个选中顶点时用顶点平面，否则用选中顶点/对象包围盒中心且垂直于视线的平面。新点按对象局部坐标写入 `uniquePositions`，选中并刷新顶点叠加层；靠近现有顶点时优先选择现有顶点。

**地面**：`GroundPlane.qml` 只绘制网格线，不再绘制不透明地板平面，因此 y=0 平面不会遮挡位于其下方或与其相交的模型。

### 空间注记

`Editor.annotations` 独立于 objects 和 bones。选择模式 `annotation` 仅允许移动。文档记录采用替换更新，快照共享未改变的记录。显隐由 `hiddenAnnotations` 单独保存。附着对象删除或组解散前先转换到世界坐标。
`js/annotations.js` 负责局部/世界坐标转换、校验、状态推导和球与基础网格相交查询。`AnnotationOverlay.qml` 通过每个 View3D 的相机投影绘制固定像素图钉、矢量和范围。主视口处理拾取，`AnnotationDialog` 和 MCP 共用 Editor 的写入接口。

## 7. 撤销与文档

- `Editor` 使用**快照式撤销**，栈上限 60。
- 一个快照包括对象（含网格、蒙皮）、材质库、骨骼、选择、当前模式、生成面交互状态、当前场景名和 ID 计数器；对象只保存 `materialId`，恢复时从克隆后的库重新绑定引用。若在骨骼预览中因其他文档操作产生快照，骨骼使用预览前的原始 head/quat。快照不包含相机/渲染设置、`activeTopologyTool`、`loopCutActive`、`extrudeDragActive` 或悬停状态。撤销会退出当前拓扑工具；预览期间撤销/重做直接拒绝。
- 连续操作由 `beginUserEdit(label)` 暂存快照。提交时 `endUserEdit()` 将快照写入撤销栈，取消时 `endUserEdit(false)` 恢复快照和脏标记，保留重做记录。
- 单次操作：`performEdit(label, op)` 自动开始/结束事务。
- `restoreSnapshot` 重建对象/骨骼 map、ListModel，并通过 `sceneReloaded` 让 `MeshLayer` 重建所有节点。
- 文件脏标记在 `endUserEdit()` 中设置，保存后清空。打开/新建会重置历史。
- 关闭/新建/打开前在 `Main.qml` 中通过三按钮对话框询问保存/不保存/取消。

## 8. 项目格式

扩展名 `.mimic`，UTF-8 JSON，`format: "mimic-scene"`，当前 `version: 6`（加载器兼容 v1 至 v5）。

```json
{
  "format": "mimic-scene",
  "version": 6,
  "sceneUuid": "ab960e32-c681-4969-a0dd-33eecab5016d",
  "nextAnnotationSerial": 1,
  "annotations": [],
  "name": "木箱练习",
  "materials": [
    { "id": "mat-1", "uuid": "9fd81704-2058-4572-80a2-fe3817dd1494", "name": "胡桃木", "color": "#7A4A32", "roughness": 0.56,
      "metalness": 0, "opacity": 1, "emissive": 0,
      "emissiveColor": "#000000", "texture": "", "preset": "walnut" }
  ],
  "objects": [
    {
      "id": "roundedBox-1", "uuid": "bb41782f-ef56-4dff-92ae-f96ce4e995de", "name": "箱体", "kind": "roundedBox",
      "parentId": "",
      "visible": true, "locked": false,
      "position": [0, 0.56, 0], "rotation": [0,0,0], "scale": [1,1,1],
      "materialId": "mat-1",
      "mesh": { "vertices": [], "normals": [], "indices": [],
                "logicalPositions": [], "faces": [[0,1,2,3]],
                "uvs": [], "faceUVs": [] },
      "skin": null
    }
  ],
  "bones": [ { "id": "bone-1", "uuid": "21df4de7-5a28-4599-94cd-9ba7fc34787d", "...": "..." } ],
  "selection": { "objects": [], "activeObjectId": "", "bone": "", "mode": "object" },
  "camera": { "target": [0,1,0], "yaw": 33, "pitch": 17, "distance": 6.4, "fov": 38 },
  "render": { "shadingMode": "material", "showGrid": true, "showSkeleton": false }
}
```

`js/identity.js` 为 v1 至 v5 补齐 UUID，校验 v6 的持久标识。新短 ID 按类型取最小空缺，清除或重建索引时丢弃分配游标。注记独立递增。加载器会先完整解析并验证所有网格/父级，再替换当前文档；失败时不会破坏当前场景。v4 增加 `parentId`、空组和组网格；v3 恢复共享材质库、`logicalPositions`、`faces` 与 UV；v2 把对象内联材质迁移到库；没有拓扑字段的 v1 文件回退为三角形面。材质 `texture` URL 随场景保存；当前版本仍不包含历史栈、组件选择状态和框选状态。

## 9. C++ 边界

| 类 | 行数量级 | 职责 | 明确不做 |
| --- | --- | --- | --- |
| `MeshGeometry` | ~180 | 把 QML 打包的顶点/索引/线/UV 数据上传到 QRhi | 不生成几何，不算法线，不编辑 |
| `FbxBinary` | ~1210 | 二进制 FBX 6.x/7.x 节点树、数组解压、Geometry/Model/UV/材质/贴图连接读取、Model 层级、LimbNode 骨骼、Deformer/Cluster 蒙皮权重 | 不导出二进制 FBX，不导入 morph/动画/复杂材质节点图 |
| `FileIo` | ~190 | UTF-8/`qrc:` 文本读写、QSaveFile 原子保存、`QImageReader` 格式探测、文件存在性、二进制 FBX/GLB 桥接、最近文件 QSettings、MCP 输出目录沙箱 | 不解析场景 JSON/OBJ/ASCII FBX/GLB |
| `TextureStore` | ~80 | 共享图片缓存、路径转换与 Whack 的 PNG 嵌入 | 不请求网络 |
| `GlbBinary` | ~1100 | GLB/glTF 2.0 读写、节点变换、UV、PBR 材质、嵌入贴图、写入 Whack 的骨架、蒙皮与动画通道 | 不解析动画/蒙皮/复杂扩展 |
| `McpServer` | ~390 | HTTP、JSON-RPC、MCP 信封、工具调用与异步回执 | 不认识任何场景/网格/骨骼概念 |
| `ViewportCapture` | ~90 | 视口裁剪、PNG 编码 | 只处理窗口像素与视口矩形；不处理场景 |
| `main.cpp` | ~130 | 应用启动、QML 注入、语言加载、截图模式 | 不承载业务逻辑 |

总计约 3090 行（含头文件），其中二进制 FBX 解析器约 1210 行、GLB 约 980 行。新增领域 API 时优先扩展 `Editor.qml` / JS；只有必须访问 QML 无法覆盖的系统 API 时才加 C++。

## 10. I18N

- 源字符串为简体中文，全部通过 `qsTr()` 标记；`lupdate` 覆盖 QML、JS 和 C++。
- CMake 的 `qt_add_translations` 生成 `.qm` 并嵌入 `:/i18n/`；启动时根据 `MIMIC_LANG` 或系统 locale 加载。
- 目前只翻译了中文（源语言），`translations/mimic_en_US.ts` 是 0 翻译的脚手架；英文界面会在后续添加。
- 新增 UI 文案必须使用 `qsTr`，且需要时可给 `qsTr` 第三参数加 disambiguation 注释。

## 11. 启动与欢迎流程

`Main.qml` 启动时不调用 `editor.loadDemo()`，因此 Editor 保持空文档。`Viewport` 在 `welcomeActive && objectCount === 0` 时显示 `WelcomeOverlay`：

- 「空白场景」→ 只关闭欢迎层；视口保持干净，不再显示中央空场景提示。
- 「Mimi & Mimic · 示例」→ `Main.requestAction("example")` → `Editor.loadDemo()`。
- 「打开已有项目」→ `Main.requestAction("open")` → 原生文件对话框。
- 任何 `sceneReloaded` / `objectAdded` 都会关闭欢迎层，避免在用户已开始工作后重新出现。

欢迎层只遮挡视口并拦截视口输入；顶栏和侧栏仍可使用。这样默认场景保持干净，同时示例项目仍然是一键可达的“欢迎示例”。

### 示例场景的生成

`qml/js/diorama.js` 用截面放样、路径扫掠和倒角块生成按部件与材质拆分的三角面和四边面。几何数据通过 `Mesh.fromFaces` 建立正常的可编辑拓扑，部件原点取包围盒中心。石台与拱门在组坐标中投影 UV，三张贴图由 CMake 打包到 `qrc:/assets/demo/`。

`Editor.loadDemo()` 一次构建对象树和材质库，再使用对象世界变换为四块箱盖网格绑定同一铰链，为尾巴绑定独立的七关节链。铰链在绑定后打开 13°。含蒙皮的组默认锁定变换，未蒙皮的子网格仍可编辑。两条点注记分别附着在角色组上。初始化不写历史，场景沿用 v6 保存流程。

## 11.1 顶部菜单与设置

`StudioHeader.qml` 复用品牌、菜单槽、文件与历史操作、文档名和 `McpButton`。Mimic 的 `TopBar.qml` 提供设置入口、最近文件与导出子菜单，Whack 在相同位置提供自动关键帧。Logo 只作标识。「关于 Mimic」在帮助菜单。菜单与快捷键共用主窗口的复制、删除、全选、取消选择逻辑。

两个主视口共用 `ViewActions`、`StudioEnvironment` 和 `StudioLights`。网格图标控制地面网格，焦点图标聚焦所选，取景框显示全部。`Ui` 统一提供辅助文字、正文、标题、对话框和欢迎标题的字号及字重。

最近场景在 `FileIo` 中通过 `QSettings("Mimic", applicationName)` 分别保存 `recentFiles`、`recentEnabled` 和 `recentLimit`，默认 10 条，打开/保存成功时更新，读取时过滤已不存在的路径。`Main.openRecentFile()` 在脏文档时走保存确认流程；打开/保存统一经过 `openScenePath()` / `saveToPath()`。

`SettingsDialog.qml` 有两种模式：系统设置显示版本、平台、语言、MCP 状态和场景格式；用户偏好设置提供主题和最近项目，Mimic 另有网格、线框、吸附、阴影和环境光遮蔽开关。主题与最近项目会持久化，其余偏好当前只影响会话。两款应用共用 `HelpMenu.qml` 和 `HelpDialog.qml`。操作列表由 `js/shortcuts.js` 按应用分组，行底纹在组内交替。关于页使用应用各自的品牌、版本和简介，许可证页读取 qrc 中的 `THIRD_PARTY_NOTICES.txt`。界面不打包字体，`qml/theme/Ui.qml` 从 `Qt.application.font.family` 读取系统 UI 字体并依赖平台 fallback。

## 11.2 主题

所有 QML 通过 `import "../theme"` 得到单例 `Ui`，颜色和形状都从这里读取。`qml/theme/themes.js` 为每套主题保存一张表，各表的键必须相同；`Ui.qml` 把当前表的每个键变成可绑定属性，`Ui.choose(name)` 后界面立即更新，不需要重启。两款应用共用这些表，Whack 用同文件的 `whack` 把默认主题的金色换成自己的紫色。

- 组件里的圆角数字是默认主题的值：`Ui.corner(8)`、`Ui.pill(6)` 在默认主题下原样返回，其他主题可以映射到自己的圆角。白色细线用 `Ui.hairlineAt(a)`，面板标题上的文字用 `Ui.onHeader(color)`。
- `Ui.accent` 表示界面里选中或正在编辑的项目，`Ui.picked` / `Ui.pickedBright` 表示视口和 UV 窗格里选中的部件，`Ui.primary` 只用于主按钮和未保存标记；默认主题里都是同一组颜色（Mimic 金色，Whack 紫色）。禁用、隐藏和占位文字用 `Ui.inactive(color)`，默认主题原样返回传入的颜色。
- Canvas、线框几何和骨架颜色不是绑定，需要监听 `Ui.onTableChanged` 后重绘。
- 切换主题会改变面板间距，视口尺寸随之变化。用 `mapFrom3DScene` 定位的控件要等新尺寸画出一帧后再投影，见 `qml/whack/BoneHandles.qml`。
- `Ui.stage(color)` 决定视口底色：背景仍是默认值 `#15191F` 时使用主题底色，场景或用户指定的颜色保持不变，场景文件不受主题影响。
- 三维视图不能按圆角裁剪，`qml/viewport/CardFrame.qml` 用窗口底色盖住四角；默认的 MCP 截图不含这层边框（Mimic 传 `includeHud: true` 时包含），背景仍是当前主题的底色。
- `Ui` 用 QML `Settings` 把选择写入应用设置的 `appearance/theme`，两款应用分别保存，并在窗口布局前读取；未知名称回退到默认主题。

新增主题：在 `themes.js` 的 `table` 里加一张表，再在 `SettingsDialog.qml` 的 `themes` 里加上它的键和显示名称。`tests/tst_theme.qml` 检查各表的键与类型，以及每张表都能在偏好设置中选到。

## 12. 扩展点与约束

建议的扩展入口：

- 新基础体：`qml/js/mesh.js` 的构建器 + `create()` + `PRIMITIVES`。
- 新编辑算子：先在 `mesh.js` 的拓扑层实现纯函数（输入 `uniquePositions`/`faces`，返回新数组），再在 `Editor.qml` 包装为可撤销命令，最后接入 `ModelingPage`/快捷键/MCP。
- 新组件选择叠加：遵循 `TopologyOverlay.qml` 的模式，在透明叠加视图中用世界坐标绘制，并在 `selectionChanged` / `dataRevisionChanged` 时重建数据。
- 新 Gizmo 工具：`TransformGizmo.qml` 的 `hitTest/dragTo`。
- 新材质参数：`materials.js` + `Editor.setMaterial()` + `MeshNode.syncAppearance()` + MaterialPage + MCP schema。
- UV 相关操作：优先扩展 `Mesh.boxFaceUVs/setFaceUVs/flipFaceUVs` 与 `Editor.setObjectFaceUVs`，再由 `UVEditorPane` 或 MCP 调用；不要直接改 `mesh.uvs`，它由 `faceUVs` 重建。
- 骨骼预览/IK：姿态修改应走 `_rotateBoneSubtree`/`moveIKTarget` 并调用 `_clampPreviewBone`；退出必须从 `previewBoneState` 恢复。
- 新视图窗格：优先新增 `ScenePane` 的 viewMode 或新的只读 pane 组件，不要在辅助窗格复制鼠标/Gizmo 逻辑；主窗格必须保持唯一交互入口。布局切换不应进入撤销栈或场景文件。
- 新 MCP 工具：`mcptools.js` 的 `definitions()`/`call()` + `docs/MCP.md` + smoke test。
- 新面板：`qml/panels/`；**不要**把场景状态复制到面板本地，应该直接操作 `Editor` API。

工具轨宽 52 固定；大纲/属性默认宽 246/306，可通过停靠栏内侧手柄调整并持久化。Inspector 的 Loader 宽度已改为 `flick.width - 28`，属性页应继续使用父级宽度，不要恢复固定 278 宽。
