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
| 工具数量 | 27 |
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

也可以在顶栏的 MCP 状态药丸中查看端点、复制地址、启动或停止服务。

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
- 当前文档的脏标记、保存、文件打开不由 MCP 暴露，避免远程任意文件读写。

## 3. 数据约定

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
| 返回 | `content[0].text` 为 JSON 摘要；`structuredContent` 为同一数据的结构化版本 |
| 时间 | 无动画；所有修改立即生效并进入撤销栈 |

## 4. 工具一览

| 工具 | 读/写 | 参数摘要 |
| --- | --- | --- |
| `get_scene` | 读 | 无 |
| `get_mesh` | 读 | `objectId`, `includeEdges?`, `includeUVs?`（都默认 true） |
| `create_primitive` | 写 | `kind`, `name?`, `position?`, `rotation?`, `scale?`, `color?`, `roughness?`, `metalness?` |
| `delete_objects` | 写 / 破坏性 | `ids[]` |
| `set_transform` | 写 | `objectId`, `position?`, `rotation?`, `scale?`（相对父级的局部变换） |
| `set_material` | 写 | `objectId`, `color?`, `roughness?`, `metalness?`, `opacity?`, `emissive?`, `emissiveColor?`, `texture?`（修改对象共享的材质库条目，会影响所有使用该材质的对象） |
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
| `render_viewport` | 读 | `includeHud?`（默认 `false`） |
| `undo` | 写 | 无 |
| `redo` | 写 | 无 |

所有工具完整输入 schema 可通过 `tools/list` 获取。未知工具返回 MCP `isError: true` 的 CallToolResult，而不是 JSON-RPC 协议错误。

### 批量顶点编辑

`move_vertices_batch` 在一个撤销事务中移动多个焊接顶点，适合对球体、尾巴和衣物做自动化的有机塑形。`moves` 的每一项为 `[index, dx, dy, dz]`：索引是 `get_mesh.vertices` 的焊接顶点下标，`dx/dy/dz` 是世界空间中的米制平移量。重复索引的增量会累加。所有索引和数值都会在应用任何修改前校验，因此输入错误时不会留下部分变形。

### 视口截图

`render_viewport` 截取主 3D 视口并返回 MCP `image` 内容块（PNG base64）与 `structuredContent` 元数据（`width`、`height`、`format`、`mimeType`、`includeHud`）。默认隐藏视口 HUD 与全局 Toast 提示以便观察模型；传 `includeHud: true` 可保留模式标签、视图控制和轴指示器。截图使用当前场景、相机、选择与着色状态，不写入场景，也不进入撤销栈。截图为同步操作，适用于 3D 视口（不含左右面板和窗口标题栏），目前返回的是屏幕实际渲染像素。

### 拓扑工具约定

- **边**用焊接顶点对 `[a, b]` 指定，例如 `[[0,1], [2,3]]`。从 `get_mesh` 的 `edges` 数组每两个数字取一条边，或自行从 `faces` 推导。
- **面**用 `get_mesh.faces` 的下标指定；面以四边形为主，也允许三角形/高阶多边形。面点击只选择单面，不再自动扩展共面组。
- `split_edges` 在每条边的中点添加顶点，完成后进入 vertex 模式并选择新顶点。
- `loop_cut` 从给定边两侧的四边面出发遍历完整面环；`offset` 是所有受影响 rung 边共用的切分比例（0–1，默认中点）。非四边面环会返回错误。编辑器 UI 的环切工具是同一算法的连续预览版本。
- `set_material` 修改对象当前使用的共享材质库条目，因此会影响所有使用该材质的对象。`texture` 接受本地路径或 `file://` URL（BMP/JPG/PNG/PSD/TGA/TIFF/WebP 等 Qt 图像格式）；空字符串清除贴图。贴图与场景一起保存。
- `extrude_faces` 是区域挤出：相邻选中面共享新顶点，只在区域边界生成侧壁；原面被移除，新面被选中。侧壁与顶面优先保持四边形。
- `extrude_edges` 沿相邻面平均法线复制边，生成四边形侧带，返回新边的选择。
- `create_face` 用现有焊接顶点生成三角面/四边面；顶点顺序即绕向，不能与已有面重叠或重复。
- 所有拓扑工具要求对象未锁定、未蒙皮。失败时返回 `isError: true`，不会有部分写入。
- 拓扑修改与其他操作共用撤销栈；建议每次试验后调用 `undo` 或使用独立临时对象。

### `get_scene` 返回内容

返回当前场景名、文件路径（未保存时为空字符串）、对象列表、材质库（含 `usage` 使用计数）、骨骼、选择、相机、视口选项和历史状态。

```json
{
  "scene": "宝箱怪 · 示例",
  "path": "/home/user/example.mimic",
  "dirty": false,
  "objects": [{
    "id": "obj-1",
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
    "id": "mat-1", "name": "胡桃木", "color": "#7A4A32", "roughness": 0.56,
    "metalness": 0, "opacity": 1, "texture": "", "usage": 1
  }],
  "bones": [{ "id": "bone-1", "name": "箱盖铰链", "parentId": "",
              "head": [0, 1.12, -0.77], "rotation": [-32, 0, 0], "limit": 75 }],
  "selection": { "objects": ["obj-1"], "activeObjectId": "obj-1",
                 "activeBoneId": "", "mode": "object", "vertices": [] },
  "camera": { "target": [0, 1.05, 0], "yaw": 33, "pitch": 17, "distance": 6.4, "fov": 38 },
  "viewport": { "shadingMode": "material", "gridVisible": true,
                "skeletonVisible": false, "transformTool": "move", "snapEnabled": false },
  "history": { "canUndo": false, "canRedo": false }
}
```

### `get_mesh` 返回内容

- `vertices`：对象局部空间中的焊接顶点数组 `[x,y,z,...]`，最多 5000 个顶点（`truncated` 表示是否截断）。
- `faces`：可编辑多边形面（通常 3/4 个**焊接顶点**索引）；四边形不会被拆成两个面。
- `triangles`：指向**渲染顶点**的索引，仅用于读取显示/渲染拓扑；不要把它的索引传给拓扑工具，也不要把它当作拓扑边。
- `edges`：由 `faces` 的边界生成，不包含方形面内部的三角化对角线。
- `edges`：默认返回，每两个整数一条焊接边；`includeEdges: false` 可省略。
- `uvs`：**实际渲染使用的 UV**，长度为 `renderVertexCount * 2`，按渲染顶点排列。若材质贴图已经使用它，即可直接据此规划贴图坐标。
- `uvSource`：`stored`（网格已保存 UV）或 `auto-box`（无显式 UV，使用与渲染器一致的自动盒式投影）。
- `faceUVs`：已保存的逻辑面角 UV，数组下标对应 `faces`，每个角为 `[u, v]`；没有显式 UV 的基元返回空数组。`includeUVs: false` 可省略以上三个字段。
- `bounds`、`vertexCount`（焊接顶点数）、`renderVertexCount`（含硬边/UV 接缝的渲染顶点数）、`edgeCount`、`faceCount`、`triangleCount`。
- `skin`：绑定状态和关节 id 列表；不返回每顶点权重。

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
2. 如需改网格：`get_mesh`，用焊接顶点索引 + `move_vertices` / `move_vertices_batch`；或对 `edges`/`faces` 调用拓扑工具。
3. 如需从现有顶点补一个面：`create_face`，传入 3/4 个焊接顶点索引。
4. 如需搭骨架：`create_bone` 创建根/子关节，`set_bone_transform` 摆姿势，`bind_skin` 绑定选中网格。
5. 使用 `set_transform` / `set_material` 做对象级修改。
6. `undo` / `redo` 可用于失败后的自我回滚。
7. `focus_view` 让相机聚焦结果。

拓扑 Agent 示例：

```python
mesh = call_tool(url, "get_mesh", {"objectId": cube_id})
edge = mesh["edges"][:2]                  # [a, b]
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
qml/js/mcptools.js       工具 schema + 同步实现
        ▲
        │ definitions() / call(editor, name, args)
qml/Main.qml             Connections { onToolCallRequested }
        ▲
        │ toolCallRequested(callId, name, arguments)
src/mcpserver.cpp        POST /mcp → JSON-RPC → 同步等待 QML 回调 → 响应
```

- `McpServer::start()` 绑定 `QTcpServer` 到 `127.0.0.1`，由 `QHttpServer` 处理 HTTP。
- MCP 请求处理与 QML 同线程，工具实现**必须同步返回**。QML 调用 `mcp.replyToolCall(callId, result)` 后 C++ 才构造响应。
- 错误处理：
  - JSON 解析失败：HTTP 400 + `-32700`。
  - 未知 JSON-RPC 方法：`-32601`。
  - 工具参数错误：工具结果 `isError: true`，`content` 内有可读错误。
- 当前无 SSE 下行流、无 resource/prompt 能力、无会话。如果未来加入异步工具，需要把响应存储与异步完成机制改造为持有 responder。

## 7. 测试

完整 MCP 自检（推荐）：

```bash
python3 scripts/mcp_smoke.py --launch ./build/mimic --port 0
```

它会自动以 headless 模式启动 Mimic，覆盖：

- initialize / tools/list / get_scene / get_mesh
- 创建基元、变换、材质、顶点移动
- 拆分/合并/删除顶点、环切、边/面挤出、生成面、拓扑撤销
- 创建/摆姿/删除骨骼，绑定/解绑蒙皮
- 相机、聚焦、撤销/重做
- 通知（202）、伪造 Origin 拒绝（403）、未知工具错误结果

CTest 中也会注册 `mimic_mcp_smoke`。
