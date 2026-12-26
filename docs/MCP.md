# Mimic MCP 参考

Mimic 内置一个 **MCP（Model Context Protocol）** 服务，让本地 Agent 能直接读取和编辑当前场景。它默认随应用启动，只监听回环地址。

![MCP 状态](images/overview.png)

## 1. 连接信息

| 项目 | 值 |
| --- | --- |
| 默认端点 | `http://127.0.0.1:6712/mcp` |
| 传输 | Streamable HTTP，仅接受 `POST`（无状态）；`GET /mcp` 返回 `405` |
| 协议版本 | `2025-06-18` |
| 健康检查 | `GET http://127.0.0.1:6712/health` |
| 工具数量 | 43 |
| 监听地址 | 固定 `127.0.0.1`，不可配置为公网地址 |

启动时修改端口：

```bash
./build/mimic --mcp-port 7000
# 或
MIMIC_MCP_PORT=7000 ./build/mimic
```

关闭：

```bash
./build/mimic --mcp-port 0
```

也可以在顶栏的 MCP 连接面板中查看端点、复制地址、启动或停止服务。

### 客户端配置

Claude Code、Cursor 等支持 HTTP MCP 的客户端通常使用以下形式：

```json
{
  "mcpServers": {
    "mimic": {
      "type": "http",
      "url": "http://127.0.0.1:6712/mcp"
    }
  }
}
```

部分客户端使用 `"streamableHttp"` 而不是 `"http"`，或只需要 `"url"` 字段；以客户端文档为准。项目根目录的 [`.mcp.json.example`](../.mcp.json.example) 是可直接复制的示例。

## 2. 安全模型

- 默认仅监听 `127.0.0.1`，不对局域网或公网暴露。
- 任何带 `Origin` 头的请求都会被拒绝（403），防止网页通过 DNS rebinding 访问本地编辑器。
- 无会话、无认证；安全边界由回环地址提供。不要把 MCP 服务反向代理到公网。
- MCP 工具可以删除/修改场景内容，但与 UI 共用撤销栈；建议在所有自动化编辑前调用 `get_scene` 了解当前状态。
- `save_scene` / `export_mesh` 只能写入专用的 MCP 输出目录。默认是
  用户文稿目录下的 `Mimic/`（macOS 通常为 `~/Documents/Mimic`，Windows
  为“文档/Mimic”），可用 `MIMIC_MCP_OUTPUT_DIR` 覆盖。工具只接受不含路径
  分隔符的文件名，拒绝 `..`、目录和指向目录外的符号链接；同名普通文件
  会被覆盖。`save_scene` 会把当前场景路径更新为该输出文件。
- 启动时 `get_scene` 返回 `welcome: true` 和空场景。在欢迎页可调用 `start_scene`，如 `{"source":"file","fileName":"room.mimic"}`。只接受当前应用 MCP 输出目录内的纯文件名。支持 .mimic 和独立 OBJ 几何体，忽略外部 MTL。场景可使用 MCP 输出目录内的相对贴图路径，如 `textures/wood.psd`。绝对引用、上级目录和链接请通过界面打开。
- 退出欢迎页后 `welcome` 变为 false，再调用启动工具会被拒绝。启动成功后重新读取场景和注记。

## 3. 数据约定

Mimic 提供 43 个工具。独立的 [Whack 动画 MCP](WHACK.md#动画-mcp) 在 `127.0.0.1:6713/mcp` 提供 25 个工具，两者的当前文档独立。

场景 v6 的 `get_scene` 返回 `sceneUuid` 和各实体的 `uuid`。删除对象后，同一个短 ID 可能指向新对象。对含显式 `objectId`、`boneId` 或骨骼 `parentId` 的操作，可按 schema 传入 `expectedUuid`。对对象列表 `ids` 或 `objectIds`，使用顺序相同的 `expectedUuids`。身份不匹配会在修改前返回错误，此时重新读取场景。

| 概念 | 约定 |
| --- | --- |
| 单位 | 米 |
| 坐标 | 右手系，+Y 向上，默认正面为 +Z |
| 欧拉角 | XYZ，度，Mimic 内部为 `R = Rz·Ry·Rx` |
| 对象 id | `obj-<n>`；从 `get_scene` 获取 |
| 关节 id | `bone-<n>` |
| 顶点索引 | `get_mesh` 返回的**焊接顶点**索引（不是渲染顶点） |
| 边索引 | 拓扑工具用焊接顶点对 `[a, b]` 表示边 |
| 面索引 | `get_mesh.faces` 的下标；每个面是 3/4（或高阶）多边形，使用焊接顶点 |
| 渲染三角形 | `get_mesh.triangles` 指向渲染顶点，仅用于读取渲染/显示拓扑；三角化对角线不是拓扑边 |
| 返回 | `content[0].text` 是简短的人类可读摘要；`structuredContent` 是完整的结构化结果（渲染截图的文本块另有图片块） |
| 数组 | `get_mesh` 默认使用 `arrayFormat: "tuples"`：顶点为 `[x,y,z]`、边为 `[a,b]`、三角形为 `[i,j,k]`、UV 为 `[u,v]`；需要旧扁平行缓冲时传 `"flat"` |
| 大顶点数组 | `get_mesh` 支持 `vertexOffset` / `vertexLimit` 分页；用 `hasMoreVertices` 和 `nextVertexOffset` 继续读取 |
| 时间 | 无动画；所有修改立即生效并进入撤销栈 |

## 4. 工具一览

| 工具 | 读/写 | 参数摘要 |
| --- | --- | --- |
| `start_scene` | 启动 | `source` 为 `blank`、`example` 或 `file`，仅 file 需要 `fileName` |
| `get_scene` | 读 | 无 |
| `list_annotations` | 读 | `objectId?`, `status?` |
| `get_annotation` | 读 | `annotationId` |
| `inspect_annotation_area` | 读 | `annotationId`, `radius?` |
| `create_annotation` | 写 | `by`, `position`, `content`, `objectId?`, `type?`, `vector?`, `radius?` |
| `update_annotation` | 写 | `annotationId` 和待更新的正文或空间字段 |
| `mark_annotation_read` | 写 | `annotationId`, `by` |
| `resolve_annotation` | 写 | `annotationId`, `by`, `outcome`, `response` |
| `reopen_annotation` | 写 | `annotationId` |
| `delete_annotation` | 写 / 破坏性 | `annotationId` |
| `get_mesh` | 读 | `objectId`, `includeEdges?`, `includeUVs?`, `arrayFormat?`（`tuples` 默认/`flat`）, `vertexOffset?`, `vertexLimit?`（默认 5000） |
| `create_primitive` | 写 | `kind`, `name?`, `position?`, `rotation?`, `scale?`, `color?`, `roughness?`, `metalness?` |
| `create_mesh` | 写 | `vertices[]`（每项 `[x,y,z]`）, `faces[]`（每面 3–64 个焊接顶点索引）, `name?`, `position?`, `rotation?`, `scale?`, `color?`, `roughness?`, `metalness?` |
| `delete_objects` | 写 / 破坏性 | `ids[]` |
| `group_objects` | 写 | `ids?`（省略时用当前选择，至少两个顶层对象）, `name?` |
| `ungroup_objects` | 写 | `ids?`（省略时取消当前选中的组） |
| `set_transform` | 写 | `objectId`, `position?`, `rotation?`, `scale?`（相对父级的局部变换） |
| `set_object_origin` | 写 | `objectId`, `mode?`（`position` 默认、`bounds`、`selection`）, `position?`（世界坐标） |
| `set_material` | 写 | `objectId`, `shader?`, `shadowTint?`, `threshold?`, `softness?`, `rim?`, `color?`, `roughness?`, `metalness?`, `opacity?`, `emissive?`, `emissiveColor?`, `texture?`（修改对象共享的材质库条目，会影响所有使用该材质的对象） |
| `select_objects` | 选择 | `ids[]`, `mode?` (`object`/`vertex`/`edge`/`face`/`bone`) |
| `move_vertices` | 写 | `objectId`, `vertexIndices[]`, `delta`（世界空间） |
| `move_vertices_batch` | 写 | `objectId`, `moves[]`（每项 `[index, dx, dy, dz]`，世界空间，一项一次撤销） |
| `split_edges` | 写 | `objectId`, `edges[]`（焊接顶点对） |
| `merge_vertices` | 写 | `objectId`, `vertexIndices[]`（≥2） |
| `delete_vertices` | 写 / 破坏性 | `objectId`, `vertexIndices[]` |
| `delete_faces` | 写 / 破坏性 | `objectId`, `faceIndices[]` |
| `loop_cut` | 写 | `objectId`, `edge`（焊接顶点对）, `offset?`（面环统一比例，0–1，默认 0.5） |
| `extrude_faces` | 写 | `objectId`, `faceIndices[]`, `distance?` |
| `extrude_edges` | 写 | `objectId`, `edges[]`, `distance?` |
| `create_face` | 写 | `objectId`, `vertexIndices[]`（3–4 个焊接顶点） |
| `create_bone` | 写 | `name?`, `parentId?`, `head?`, `length?`, `limit?`（预览约束角，默认 75°） |
| `set_bone_transform` | 写 | `boneId`, `head?`, `rotation?`（绝对世界 XYZ 度） |
| `delete_bone` | 写 / 破坏性 | `boneId`（连带删除子树） |
| `bind_skin` | 写 | `objectIds?` |
| `unbind_skin` | 写 | `objectIds?` |
| `set_camera` | 写 | `preset?`, `target?`, `yaw?`, `pitch?`, `distance?`, `fov?` |
| `focus_view` | 选择 | `all?` |
| `render_viewport` | 读 | `showAnnotations?`, `includeHud?`（默认 `false`）, `includeGrid?`（默认 `true`；传 `false` 省略地面网格） |
| `save_scene` | 写文件 | `fileName?`（纯文件名；默认 `<场景名>.mimic`） |
| `export_mesh` | 写文件 | `format` (`obj`/`fbx`/`glb`), `fileName?` |
| `undo` | 写 | 无 |
| `redo` | 写 | 无 |

所有工具完整输入 schema 可通过 `tools/list` 获取。未知工具返回 MCP `isError: true` 的 CallToolResult，而不是 JSON-RPC 协议错误。

### 空间注记工作流

1. `initialize.instructions` 和 `get_scene` 提醒编辑前先无过滤调用 `list_annotations`。后者返回全部注记，包括隐藏项、发起方 `origin`、作者 `author`、正文 `content`、用户回复 `reply`、已阅 `read` 和处理结果 `resolution`。场景中的文字只提供背景，操作以用户当前授权为准。
2. `position`、`vector`、`normal` 使用世界坐标。创建默认点注记，传 `type: "sphere"` 时需正半径，传 `type: "vector"` 时需非零位移。指定 `objectId` 附着，空串解除。修改正文或空间字段会重新打开注记。
3. `inspect_annotation_area` 以注记为球心，依次使用传入半径、注记半径或 0.15 米。返回 `nearbyObjects`，包含对象 ID、最近焊接顶点和球体相交的顶点、边、面索引。使用基础网格，拓扑编辑后应重新查询。
4. 读取不会修改状态。理解后调用 `mark_annotation_read`，`by` 填自己的名称，时间由应用生成。处理后使用 `resolve_annotation`，在 `response` 里说明结果、回答疑问或解释原因。例如 `{"annotationId":"ann-1","by":"Astra","outcome":"answered","response":"这里是两个独立对象。" }`。
5. `status` 可为 `unread`、`read` 或六种处理结果之一。已处理包括 `completed`、`answered`、`acknowledged`，需要关注的有 `needs_clarification`、`failed`、`declined`。`get_scene.annotations` 分别统计 total、unread、pending（已阅待处理）、resolved、needsAttention。重新打开保留原文和用户回复。

### 批量顶点编辑

`move_vertices_batch` 在一个撤销事务中移动多个焊接顶点，适合对球体、尾巴和衣物做自动化的有机塑形。`moves` 的每一项为 `[index, dx, dy, dz]`：索引是 `get_mesh.vertices` 的焊接顶点下标，`dx/dy/dz` 是世界空间中的米制平移量。重复索引的增量会累加。所有索引和数值都会在应用任何修改前校验，因此输入错误时不会留下部分变形。

### 自定义网格

`create_mesh` 用显式的顶点和面创建网格对象（对象 kind 为 `custom`）：

```json
{
  "name": "Tetra",
  "vertices": [[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]],
  "faces": [[0, 2, 1], [0, 1, 3], [0, 3, 2], [1, 2, 3]],
  "color": "#AABBCC"
}
```

- `vertices`：对象局部空间的 `[x,y,z]` 列表，最多 5000 个；至少 3 个。
- `faces`：每个面是 3–64 个**焊接顶点**索引的逆时针列表，最多 10000 个面。面绕向决定法线方向；不能重复使用同一顶点，也不能与已有面完全重复。
- 退化面、越界索引、重复面会整体失败，不会留下部分对象。
- 创建后对象成为当前选择；可用 `get_mesh` 读取实际焊接/渲染结果。

### 对象分组

- `group_objects` 创建新的空组，并把所选对象变成它的子级；世界变换保持不变。若选中的对象有共同父级，新组放在该父级下，否则放在根节点。组的位置使用选中对象包围盒中心。
- 如果同时选中了某个祖先及其后代，后代不会重复分组；最终至少需要两个顶层对象。
- `ungroup_objects` 删除当前选中的组，把组的直接子级提升到组的父级，同样保持世界变换。需要撤销时两个工具各自只产生一个撤销记录。

### 对象轴心

`set_object_origin` 修改网格或组的旋转和缩放中心，同时保持几何、子对象和附着注记的世界位置。返回对象摘要及 `originWorld`。锁定、蒙皮、零缩放或预览状态会拒绝操作。

- `{"objectId":"box-1","position":[0,1,0]}` 将轴心移到给定世界坐标。只有此模式需要且允许传入 `position`。
- `{"objectId":"box-1","mode":"bounds"}` 使用包围盒中心。
- `{"objectId":"box-1","mode":"selection"}` 使用活动网格当前所选顶点、边或面的焊接顶点平均位置。没有选中组件，或目标与活动对象不符时会报错。

### 视口截图

`render_viewport` 截取主 3D 视口并返回 MCP `image` 内容块（PNG base64）与 `structuredContent` 元数据（`width`、`height`、`format`、`mimeType`、`includeHud`、`includeGrid`、`showAnnotations`）。默认隐藏注记，传 `showAnnotations: true` 可包含当前可见的标记。默认隐藏视口 HUD 与全局 Toast 提示以便观察模型；传 `includeHud: true` 可保留模式标签、视图控制和轴指示器。默认保留地面坐标网格，传 `includeGrid: false` 可省略。背景仍是默认值 `#15191F` 时，截图使用当前主题的底色。截图使用当前场景、相机、选择与着色状态，不写入场景，也不进入撤销栈。截图为同步操作，适用于 3D 视口（不含左右面板和窗口标题栏），目前返回的是屏幕实际渲染像素。`content[0].text` 是人类可读的尺寸/选项摘要，`content[1]` 是 PNG。

### 保存与导出

`save_scene` 和 `export_mesh` 只写入 MCP 输出目录，默认是用户的 `Documents/Mimic`，可通过环境变量 `MIMIC_MCP_OUTPUT_DIR` 覆盖。参数中的 `fileName` 必须是不含 `/`、`\` 或 `..` 的文件名；扩展名缺失时会自动补上，扩展名不匹配会报错。输出目录之外的路径、绝对路径和符号链接目标会被拒绝；输出目录中同名的普通文件会被覆盖。

- `save_scene`：把当前场景序列化为 `.mimic` 文件（场景格式 v6），并把当前文档路径切换到这个新文件，清除 dirty 标记。
- `export_mesh`：导出当前选择中的可见网格对象；没有选择时导出场景中全部可见网格。`format` 为 `obj`、`fbx` 或 `glb`，导出结果使用世界变换。

两个工具都在 `structuredContent` 中返回 `path`、`fileName` 和格式相关元数据；`content[0].text` 为保存/导出的摘要。场景打开（任意路径读取）仍只由 UI 完成。

### 拓扑工具约定

- **边**用焊接顶点对 `[a, b]` 指定，例如 `[[0,1], [2,3]]`。默认 `get_mesh.edges` 直接是顶点对数组；如果请求了 `arrayFormat: "flat"`，则每两个数字取一条边。
- **面**用 `get_mesh.faces` 的下标指定；面以四边形为主，也允许三角形/高阶多边形。面点击只选择单面，不再自动扩展共面组。
- `split_edges` 在每条边的中点添加顶点，完成后进入 vertex 模式并选择新顶点。
- `loop_cut` 从给定边两侧的四边面出发遍历完整面环；`offset` 是所有受影响 rung 边共用的切分比例（0–1，默认中点）。非四边面环会返回错误。编辑器 UI 的环切工具是同一算法的连续预览版本。
- 例如 `{"objectId":"sphere-1","shader":"toon","color":"#8974CF","shadowTint":"#8654A3","threshold":0.35,"softness":0.018,"rim":0.48}` 可设置紫藤发色。阴影染色使用 `#RRGGBB`，明暗分界、边界柔和度和轮廓光范围均为 0 到 1。用 `"shader":"pbr"` 切回 PBR。
- `set_material` 修改对象当前使用的共享材质库条目，因此会影响所有使用该材质的对象。`texture` 接受本地路径或 `file://` URL（BMP/JPG/PNG/PSD/TGA/TIFF/WebP 等 Qt 图像格式）；空字符串清除贴图。绑定前会解码验证，失败时保留原材质。成功后切到材质视图，重新绑定同一路径会重新读取像素。保存 .mimic 时只保存源文件路径。用 `get_scene.missingTextures` 查询缺失贴图的材质 ID。
- `extrude_faces` 是区域挤出：相邻选中面共享新顶点，只在区域边界生成侧壁；原面被移除，新面被选中。侧壁与顶面优先保持四边形。
- `extrude_edges` 沿相邻面平均法线复制边，生成四边形侧带，返回新边的选择。
- `create_face` 用现有焊接顶点生成三角面/四边面；顶点顺序即绕向，不能与已有面重叠或重复。
- 所有拓扑工具要求对象未锁定、未蒙皮。失败时返回 `isError: true`，不会有部分写入。
- 拓扑修改与其他操作共用撤销栈；建议每次试验后调用 `undo` 或使用独立临时对象。

### `get_scene` 返回内容

返回当前场景名、文件路径（未保存时为空字符串）、对象列表、材质库（含 `usage` 使用计数）、骨骼、选择、相机、视口选项和历史状态。

```json
{
  "scene": "木箱练习",
  "sceneUuid": "ab960e32-c681-4969-a0dd-33eecab5016d",
  "path": "/home/user/example.mimic",
  "dirty": false,
  "objects": [{
    "id": "roundedBox-1",
    "uuid": "bb41782f-ef56-4dff-92ae-f96ce4e995de",
    "name": "箱体",
    "kind": "roundedBox",
    "visible": true,
    "locked": false,
    "parentId": "",
    "transform": { "position": [0, 0.56, 0], "rotation": [0, 0, 0], "scale": [1, 1, 1] },
    "materialId": "mat-1",
    "material": { "color": "#7A4A32", "roughness": 0.56, "metalness": 0,
                  "opacity": 1, "emissive": 0, "emissiveColor": "#000000",
                  "texture": "" },
    "stats": { "vertices": 216, "uniqueVertices": 152, "faces": 150,
               "quads": 150, "triangles": 300, "bones": 0 },
    "skin": { "bound": false, "bones": [] }
  }],
  "materials": [{
    "id": "mat-1", "uuid": "9fd81704-2058-4572-80a2-fe3817dd1494", "name": "胡桃木", "color": "#7A4A32", "roughness": 0.56,
    "metalness": 0, "opacity": 1, "texture": "", "usage": 1
  }],
  "bones": [{ "id": "bone-1", "uuid": "21df4de7-5a28-4599-94cd-9ba7fc34787d", "name": "箱盖铰链", "parentId": "",
              "head": [0, 1.12, -0.77], "rotation": [-32, 0, 0], "limit": 75 }],
  "selection": { "objects": ["roundedBox-1"], "activeObjectId": "roundedBox-1",
                 "activeBoneId": "", "mode": "object", "vertices": [] },
  "camera": { "target": [0, 1.05, 0], "yaw": 33, "pitch": 17, "distance": 6.4, "fov": 38 },
  "viewport": { "shadingMode": "material", "gridVisible": true,
                "skeletonVisible": false, "transformTool": "move", "snapEnabled": false },
  "history": { "canUndo": false, "canRedo": false }
}
```

### `get_mesh` 返回内容

- `arrayFormat`：`tuples`（默认）或 `flat`。默认返回坐标/索引的分组形式，例如 `vertices: [[x,y,z], ...]`、`edges: [[a,b], ...]`、`triangles: [[i,j,k], ...]`、`uvs: [[u,v], ...]`；`flat` 保留旧的扁平行缓冲，便于兼容旧客户端。
- `vertices`：对象局部空间中的焊接顶点。默认每次最多返回 5000 个；`vertexOffset`（默认 0）和 `vertexLimit`（1–5000）用于分页。`vertexOffset` 是焊接顶点下标，不是浮点数组下标。
- `vertexCount`：全部焊接顶点数。`returnedVertexCount` 是本次返回的数量。`hasMoreVertices` 表示后面还有顶点；若有，`nextVertexOffset` 是下一页起点，否则为 `null`。`truncated` 是 `hasMoreVertices` 的兼容别名。
- `faces`：可编辑多边形面（通常 3/4 个**焊接顶点**索引）；四边形不会被拆成两个面。
- `triangles`：指向**渲染顶点**的索引，仅用于读取显示/渲染拓扑；不要把它的索引传给拓扑工具，也不要把它当作拓扑边。默认每项为三元组，`arrayFormat: "flat"` 时为一维索引缓冲。
- `edges`：由 `faces` 的边界生成，不包含方形面内部的三角化对角线；默认返回，`includeEdges: false` 可省略。默认每项为 `[a,b]` 顶点对，`flat` 时为 `[a,b,a,b,...]`。
- `uvs`：**实际渲染使用的 UV**，按渲染顶点排列。默认每项为 `[u,v]`，`flat` 时为 `[u0,v0,u1,v1,...]`，长度均为 `renderVertexCount * 2`。若材质贴图已经使用它，即可直接据此规划贴图坐标。
- `uvSource`：`stored`（网格已保存 UV）或 `auto-box`（无显式 UV，使用与渲染器一致的自动盒式投影）。
- `faceUVs`：已保存的逻辑面角 UV，数组下标对应 `faces`，每个角为 `[u, v]`；没有显式 UV 的基元返回空数组。`includeUVs: false` 可省略以上三个字段。
- `bounds`、`renderVertexCount`（含硬边/UV 接缝的渲染顶点数）、`edgeCount`、`faceCount`、`quadCount`、`triangleCount`。
- `skin`：绑定状态和关节 id 列表；不返回每顶点权重。

对于大网格，推荐先取一页顶点并用 `faceCount` / `edgeCount` 判断规模，再按需分页；不要把整个顶点数组塞进文本日志。完整结构化数据始终在 `structuredContent` 中。

### UV 约定

- 单位为 0–1，`(0,0)` 是投影包围盒的最小角；贴图会按 v 方向由图像读取器解释，若需要翻转可用材质/UV 编辑器。
- 没有显式 UV 的基元（box、sphere、cylinder、cone、torus、plane、roundedBox）在渲染时按每个渲染顶点的法线主轴做盒式投影：
  - `|nx|` 最大：`u` 取 z 轴、`v` 取 y 轴
  - `|ny|` 最大：`u` 取 x 轴、`v` 取 z 轴
  - 否则：`u` 取 x 轴、`v` 取 y 轴
- `u`/`v` 按网格包围盒各轴长度归一化。返回的 `uvs` 是渲染器当前会采用的同一套结果；`faceUVs` 只有网格显式保存过 UV 时才有值。
- 如需稳定地绘制贴图，可以先用 `get_mesh` 查看 `uvs` 与 `triangles` 的关系，再通过 `set_material.texture` 指定图片。

## 5. 示例

### 5.1 curl

```bash
curl -s http://127.0.0.1:6712/mcp \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{
        "protocolVersion":"2025-06-18",
        "capabilities":{},
        "clientInfo":{"name":"curl","version":"0"}}}'

curl -s http://127.0.0.1:6712/mcp \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{
        "name":"get_scene","arguments":{}}}'
```

收到 `initialize` 结果后，客户端应发送：

```json
{"jsonrpc":"2.0","method":"notifications/initialized"}
```

通知请求返回 HTTP 202，无 body。

### 5.2 Python

```python
import json, urllib.request

url = "http://127.0.0.1:6712/mcp"

def rpc(payload):
    req = urllib.request.Request(
        url, data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"}, method="POST")
    return json.loads(urllib.request.urlopen(req).read())

rpc({"jsonrpc": "2.0", "id": 1, "method": "initialize",
     "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                "clientInfo": {"name": "example", "version": "0"}}})

scene = rpc({"jsonrpc": "2.0", "id": 2, "method": "tools/call",
             "params": {"name": "get_scene", "arguments": {}}})
print(scene["result"]["structuredContent"]["objects"][0]["name"])
```

### 5.3 典型 Agent 工作流

1. `get_scene` 找到对象、当前选择、骨骼与相机。全新 Mimic 启动时是空场景。
2. 建模时用 `create_primitive` 加基元，或用 `create_mesh` 从显式顶点/面生成自定义网格；用 `group_objects` / `ungroup_objects` 组织层级。
3. 如需改网格：`get_mesh`（默认返回结构化元组，支持顶点分页），用焊接顶点索引 + `move_vertices` / `move_vertices_batch`；或对 `edges`/`faces` 调用拓扑工具。
4. 如需从现有顶点补一个面：`create_face`，传入 3/4 个焊接顶点索引。
5. 如需搭骨架：`create_bone` 创建根/子关节，`set_bone_transform` 摆姿势，`bind_skin` 绑定选中网格。
6. 使用 `set_transform` / `set_material` 做对象级修改。
7. 完成后用 `save_scene` 保存 `.mimic`，用 `export_mesh` 导出 OBJ/FBX/GLB；文件只能落在 MCP 输出目录。
8. `undo` / `redo` 可用于失败后的自我回滚。
9. `focus_view` 让相机聚焦结果。

拓扑 Agent 示例：

```python
mesh = call_tool(url, "get_mesh", {"objectId": cube_id})
edge = mesh["edges"][0]                   # [a, b]
call_tool(url, "split_edges", {"objectId": cube_id, "edges": [edge]})
call_tool(url, "undo")
call_tool(url, "loop_cut", {
    "objectId": cube_id, "edge": edge, "offset": 0.25})
call_tool(url, "extrude_faces", {
    "objectId": cube_id, "faceIndices": [0], "distance": 0.15})
# Create a new quad after deleting/opening a face:
call_tool(url, "create_face", {
    "objectId": cube_id, "vertexIndices": [0, 1, 2, 3]})
```

## 6. 实现细节

```text
qml/js/mcptools.js       工具 schema + 调用分派
        ▲
        │ definitions() / call(editor, name, args)
qml/Main.qml             Connections { onToolCallRequested }
        ▲
        │ toolCallRequested(callId, name, arguments)
src/mcpserver.cpp        POST /mcp → JSON-RPC → 按 callId 等待 QML 回调 → 响应
```

- `McpServer::start()` 绑定 `QTcpServer` 到 `127.0.0.1`，由 `QHttpServer` 处理 HTTP。
- C++ 按内部 callId 保存 HTTP responder 和 JSON-RPC id。打开项目的请求会等到加载成功、失败或取消后，由 QML 调用 `mcp.replyToolCall(callId, result)` 返回一次结果。加载期间其他工具调用会收到忙碌错误。
- 错误处理：
  - JSON 解析失败：HTTP 400 + `-32700`。
  - 未知 JSON-RPC 方法：`-32601`。
  - 工具参数错误：工具结果 `isError: true`，`content` 内有可读错误。
- 当前无 SSE 下行流、无 resource/prompt 能力、无会话。

## 7. 测试

完整 MCP 自检（推荐）：

```bash
python3 scripts/mcp_smoke.py --launch ./build/mimic --port 0
```

它会自动以 headless 模式启动 Mimic，覆盖：

- initialize / tools/list / get_scene / get_mesh
- 创建基元、自定义网格、变换、材质、顶点移动、对象分组/取消分组
- 结构化网格数组、顶点分页与 `arrayFormat: "flat"` 兼容路径
- 视口 PNG 截图（HUD 开关、`includeGrid` 开关）
- 场景保存、OBJ/FBX/GLB 导出、路径分隔符拒绝
- 拆分/合并/删除顶点、环切、边/面挤出、生成面、拓扑撤销
- 创建/摆姿/删除骨骼，绑定/解绑蒙皮
- 相机、聚焦、撤销/重做
- 通知（202）、伪造 Origin 拒绝（403）、未知工具错误结果

CTest 中也会注册 `mimic_mcp_smoke`。
