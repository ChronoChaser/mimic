# Whack 动画编辑器

Whack 给 Mimic 模型中的刚体部件和组制作动画。一个项目保存一份场景副本和多个独立动作（Clip）。每次编辑或播放一个动作。建议先在 Mimic 里把轮轴、舱门铰链等部位的对象原点放到旋转中心，再导入 Whack。

![Whack 欢迎页](images/whack-welcome.png)

## 从地下城开始

欢迎页左边的「从 Mimic 场景新建」会导入一份 `.mimic` 副本。右边的「Mimi & Mimic · 示例」直接打开地下城，下方的「打开已有项目」可以继续编辑 `.whack`。也可在文件菜单中打开示例，或运行 `./build/whack --example`。

![Mimi 与宝箱怪的关键帧时间线](images/whack.png)

按空格播放「发现宝箱了！」。Mimi 探头，宝箱突然张嘴，Mimi 跳起来，尾巴跟着摆动。左下角可切换到循环动作「假装没看见」。两个应用共用场景生成器，Whack 示例使用刚体组绕后铰链和尾根转动。Mimic 保留骨骼绑定。普通导入不会自动把蒙皮转换为刚体。

![从第 0 帧到第 120 帧的六帧预览](images/whack-frames.png)

试着让箱盖打开再慢慢合上。

1. 在左侧动作列表旁点加号新建动作。保留默认的末帧 60 和 30 fps。
2. 展开大纲里的 Mimic，选中「箱盖」。时间线位于第 0 帧，按 **S** 记录起始姿势。
3. 把播放头移到第 15 帧，将右侧局部旋转 X 设为 −50°，再按 **S**。
4. 在第 60 帧把 X 改回 −13° 并记录。点击「旋转 X」轨道上第 15 帧的菱形，把「出段插值」改成「贝塞尔」，拖动手柄调节回落速度。
5. 按空格播放。按 **Ctrl+S** 保存为 `.whack`。

默认关闭「自动关键帧」。修改姿势后，按 **S** 把选中对象的九个变换通道一起记录，或按 **Esc** 恢复当前帧。**临时姿势会在切帧、播放或切换动作时丢弃**，保存前请先记录或还原。开启自动关键帧后，编辑属性会记录相应通道，拖动变换手柄会在松开时记录所选对象的姿势。

### 时间线与快捷键

按 **F1** 或选择「帮助 → 操作与快捷键」打开[分组列表](images/whack-shortcuts.png)。播放中的动画会暂停，按 Esc 关闭帮助。「帮助 → [关于 Whack](images/whack-about.png)」显示版本与开发协作信息，可进入开源软件许可证页。

| 操作 | 效果 |
| --- | --- |
| 单击或拖动时间尺 | 暂停并定位到指定帧 |
| 单击菱形 | 选中对象、通道和关键帧 |
| 左右拖动菱形 | 移动关键帧，遇到已有键时保留原位 |
| Delete | 删除当前通道当前帧的关键帧 |
| 空格 | 播放或暂停，在末帧再次播放会从头开始 |
| ← / → | 上一帧 / 下一帧 |
| Shift + ← / → | 在整个动作中跳到上一个 / 下一个有键的时刻 |
| Q / W / E / R | 选择 / 移动 / 旋转 / 缩放 |
| Alt + 左 / 中 / 右键拖动 | 环绕 / 平移 / 推拉 |
| F / A | 聚焦选择 / 显示全部 |
| Ctrl+Z / Ctrl+Shift+Z 或 Ctrl+Y | 撤销 / 重做 |
| Ctrl+O / Ctrl+S / Ctrl+Shift+S | 打开或导入 / 保存 / 另存为 |

### 插值与曲线

相邻两键之间的插值由**左端关键帧**决定。首键之前保持首键值，末键之后保持末键值。只有一个键时，该通道在整个动作内保持该值。没有轨道的通道始终采用初始值。

| 选项 | 文件内名称 | 适用情形 |
| --- | --- | --- |
| 保持 | `step` | 卡扣瞬间切换 |
| 线性 | `linear` | 车轮、传送带、螺旋桨 |
| 缓入 / 缓出 / 缓入缓出 | `easeIn` / `easeOut` / `easeInOut` | 二次缓动，默认缓入缓出 |
| Smoothstep / Smootherstep | `smoothstep` / `smootherstep` | 起止速度平缓的三次或五次曲线 |
| 回拉 / 弹跳 / 弹性 | `back` / `bounce` / `elastic` | 超调回落、碰撞感或振荡 |
| 贝塞尔 | `bezier` | 拖动两个控制点自定义节奏 |

右侧曲线的横轴表示这段时间的进度，纵轴表示从起始值到结束值的变化进度。选择「贝塞尔」后可拖动控制柄。两端固定为 (0,0) 和 (1,1)，文件中的 `controlPoints` 按 `[x1,y1,x2,y2]` 排列。横坐标限制在 0 到 1，纵坐标允许超出此范围。未选中关键帧时修改的是新键的默认插值。当前编辑器只调整单段缓动曲线。

## 项目与模型

- 「打开项目 / 导入场景副本」可打开 `.whack` 或导入 `.mimic`。导入时复制场景，原始文件保持不变。修改源模型后，Whack 不会自动跟随更新。
- 每个动作的末帧为 1 至 1,000,000 的整数，帧率为 1 至 240 的整数。时间从帧 0 开始，时长（秒）等于末帧除以帧率。末帧可打键；循环播放到达结束时刻就回到开头，建议首尾姿势衔接。缩短动作时不能截断已有关键帧。
- 对象的局部变换沿父子层级传递。锁定对象、已蒙皮网格和包含蒙皮网格的祖先不可打键。当前版本只制作刚体动画，暂不编辑骨骼、IK 目标和网格形状。
- `.whack` 保留可编辑的关键帧和曲线。导出到其他应用前请保留项目文件。构建与外部工具接入见[构建指南](BUILDING.md)和 [MCP 指南](MCP.md)。

### 文件结构

`.whack` 是 UTF-8 JSON。顶层 `format` 为 `whack-project`，`version` 为 1。`scene` 存放完整的 Mimic v6 场景对象，包括初始层级、变换、材质和网格。`images` 是贴图字典，键如 `image-1`，值为 PNG 数据的 Base64 字符串。材质的 `texture` 使用对应字典键，重复引用同一贴图只需嵌入一次。`activeClipId` 指向 `clips` 数组中的当前动作。

以下是一条动作记录，其中目标 UUID 必须存在于场景对象列表。

```json
{
  "id": "clip-1",
  "uuid": "d01a1d14-992f-42b7-8d9b-62aadad835b2",
  "name": "宝箱开盖",
  "duration": 60,
  "fps": 30,
  "loop": false,
  "tracks": [
    {
      "target": "62c97c86-abb1-4cbf-9f4f-963610d962aa",
      "channel": "rotation.x",
      "keys": [
        { "frame": 0, "value": 0, "interpolation": "linear" },
        { "frame": 60, "value": -37, "interpolation": "linear" }
      ]
    }
  ]
}
```

动作至少保留一个。短 ID 从最小空缺的 `clip-N` 分配，每个新动作都有独立 UUID。每个动作中，同一对象的同一通道只能有一条轨道，同一条轨道上每帧只能有一个键。轨道通过目标对象的 UUID 绑定，不能填写对象名或可回收的短 ID。

**右侧面板显示绝对局部值，轨道保存相对初始姿势的值。** 每个属性都可分别对 `.x`、`.y`、`.z` 打键。

| 通道 | 关键帧 `value` 的含义 | 例子 |
| --- | --- | --- |
| `position` | 相对局部初始位置的增量，单位为米 | 初始 X 为 3，键值 2，结果为 5 |
| `rotation` | 相对局部初始 XYZ 欧拉角的增量，单位为度 | 初始 Z 为 5°，键值 720°，结果为 725° |
| `scale` | 初始局部缩放乘以正倍率 | 初始 Y 为 2，键值 3，结果为 6 |

旋转按各轴独立插值，保留整圈旋转，合成顺序是 `Rz · Ry · Rx`。需要精确指定圈数时推荐直接输入角度。缩放曲线可能因超调接近零或反向，求值时将倍率下限限制为 0.0001。

## 导出 GLB 动画

选择「文件 → 导出 GLB 动画…」。导出包含整个刚体层级（含隐藏部件）、初始变换、材质和所有带轨道的动作。导出前先按 S 记录需要的临时姿势。节点的 `extras.uuid` 保留对象身份，动作的 `extras` 包含 UUID 和循环标志。不同播放器可能需要手动开启循环。

动画按帧烘焙，旋转转换为四元数。跨帧角度较大时会细分采样以保留整圈旋转。整组通道只含保持插值时写出 STEP，其余按 LINEAR 在采样点间插值，混合曲线的帧间表现可能和原曲线有差异。每次导出最多 100 万个通道采样点。项目含已蒙皮网格时会拒绝导出。

## 动画 MCP

默认端点为 `http://127.0.0.1:6713/mcp`。端口可用 `WHACK_MCP_PORT` 或 `--mcp-port` 指定，传 0 可关闭。调用方式与 [Mimic MCP](MCP.md) 相同。点击顶栏 MCP 可查看端点、复制地址和启停服务。欢迎页上 `get_project` 返回 `loaded: false`，载入项目后才可编辑。建议先读项目和场景，再用 UUID 查找部件。所有编辑针对当前动作。界面有临时姿势时，请先记录或还原。

| 工具 | 参数与行为 |
| --- | --- |
| `get_project`、`get_scene` | 分别读取文档状态、初始层级与可编辑标记 |
| `list_clips`、`get_tracks` | 列出所有动作或当前动作的轨道与键 |
| `create_clip`、`update_clip` | 可传 `name`、`duration`（末帧）、`fps`、`loop` |
| `select_clip`、`delete_clip` | 传动作短 `id`，仅允许删除当前动作，至少保留一个 |
| `set_time`、`get_pose` | 传 `frame`，分别用于定位播放头或只读求值 |
| `set_keyframes`、`delete_keyframes` | 传 `target`（对象 UUID）、`channel` 及 `keys` 或 `frames` 数组。批量操作可一次撤销 |
| `validate_bindings` | 校验所有动作的绑定和键值 |
| `render_frame`、`render_contact_sheet` | 传 `frame` 或 1 至 6 个 `frames`，返回 PNG 并恢复原播放位置 |
| `save_project`、`export_glb` | 传不含路径的 `fileName`，扩展名分别为 `.whack`、`.glb` |
| `undo`、`redo` | 撤销或重做 |

例如在新建动作中调用 `set_keyframes`，把下例的 `target` 换成 `get_scene` 返回的箱盖组 UUID。X 轴相对初始姿势旋转 −37°，最终局部角度为 −50°。

```json
{
  "target": "62c97c86-abb1-4cbf-9f4f-963610d962aa",
  "channel": "rotation.x",
  "keys": [
    {"frame": 0, "value": 0, "interpolation": "bezier", "controlPoints": [0.42, 0, 0.58, 1]},
    {"frame": 60, "value": -37}
  ]
}
```

MCP 输出写入文档目录下的 `Whack` 文件夹，可用 `WHACK_MCP_OUTPUT_DIR` 指定。保存副本不改变界面当前的保存路径或未保存状态。

## 开发接口

[Animator.qml](../qml/whack/Animator.qml) 管理文档、播放和历史。[animation.js](../qml/whack/animation.js) 提供纯函数采样与校验。界面和 MCP 共用同一套编辑方法。

- `importScene(text)` 导入 Mimic 场景，`captureScene()` 把预先构造的场景作为起点。两者都会开启一个未保存的项目。`loadProject(text)` 校验并打开内部项目 JSON。`serializeProject()` 只序列化初始场景与动作。磁盘读写通过 [Project.js](../qml/whack/Project.js) 的 `open` 和 `serialize` 恢复或嵌入贴图。写入成功后调用 `markSaved()`。
- `scene` 保存初始场景，`editor` 是视口预览。`getPose(frame)` 从初始场景计算指定帧的绝对局部变换，不改变当前时间。`seek(frame)`、`play()`、`pause()` 操作播放头。切帧和播放不写历史，也不会把临时姿势写回模型。
- `createClip(name, duration, fps, loop)`、`selectClip(id)`、`updateClip(patch)`、`deleteClip()` 操作动作。`clip` 和 `clips` 分别为当前动作和动作列表。
- `setPose(uuid, channel, value)` 接受面板使用的绝对局部值。`finishGizmo()` 在拖动提交时处理预览。`keySelection()` 为当前选择打键。`poseModified` 表示存在临时姿势。
- `keysFor(uuid, channel)` 查询轨道。`setKeyframes(uuid, channel, keys)` 批量合并相对值，已有同帧键会被替换。`deleteKeyframes(uuid, channel, frames)` 批量删除。`moveKey(uuid, channel, from, to)` 移动单键。`setInterpolation(uuid, channel, frame, name, controlPoints)` 修改出段曲线。
- 项目和动作编辑方法返回布尔值，失败原因见 `error`。批量编辑整批校验后提交，单次修改可通过 `undo()` 与 `redo()` 撤销和重做。历史上限为 60 次，保存后撤销或重做回保存点会恢复干净状态。
