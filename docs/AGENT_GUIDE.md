# Agent / 后续开发者协作指南

> 这是给后续 AI Agent 与人类开发者的「上车指南」。Mimic 会持续迭代；每次修改都要同步更新本文件及 [README.md](../README.md)、使用/格式/构建手册和 [ARCHITECTURE.md](ARCHITECTURE.md)、[MCP.md](MCP.md)、[ROADMAP.md](ROADMAP.md) 中受影响的部分。

## 1. 先建立上下文

按这个顺序阅读：

1. [README.md](../README.md) —— 产品概览、快速开始与文档导航。
2. [MANUAL.md](MANUAL.md) / [FILES.md](FILES.md) —— 用户行为、操作约定与文件格式。
3. [ARCHITECTURE.md](ARCHITECTURE.md) —— 数据模型、渲染结构、C++ 边界。
4. [MCP.md](MCP.md) —— Agent 能做什么、工具契约。
5. `qml/Editor.qml` —— 所有场景修改的唯一入口。
6. `qml/js/mesh.js`、`skin.js`、`math3d.js` —— 纯逻辑。

## 2. 不可破坏的产品约束

- **Qt 6.12 + QML + Quick3D**；不要引入 QWidget 或 Qt3D。
- **尽量减少 C++**。C++ 只放渲染缓冲、文件 I/O、网络传输等桥接；不要在 C++ 里实现场景、网格或 MCP 工具语义。
- **应用边界**。Mimic 负责建模与骨骼绑定。时间线、关键帧、播放、动作注记与混合动画导出由 [Whack](WHACK.md) 负责，代码位于 `qml/whack`，两者共享 `studio_core` 和 `qml/js/rig.js`。编辑动作前通过 `list_annotations` 读取源场景和各动作的注记。
- **空白启动**。启动不得自动加载示例；示例只能从欢迎页/文件菜单/MCP/测试显式加载。
- **默认简体中文**。所有用户可见字符串使用 `qsTr()`；MCP schema/描述保持英文。
- **平台主题**。非 Windows 平台启动时使用 Qt 的 `generic` 平台主题，避免桌面主题插件在受限环境中读写 `~/.config`；Windows 使用原生 `windows` 平台主题。不要在 Windows 上强制 `generic`，`qwindows` 平台插件会在启动时访问冲突。
- **字体只用系统回退**。文本和 Canvas 字体都从 `Qt.application.font.family` 取值，不打包字体，也不要硬编码 macOS/Windows 的字体名。缺少字形时依赖平台 fallback。
- **品牌资源集中在 `assets/branding/`**。QML 通过 `BrandMark` / `BrandLogo` 按应用选择宝箱或魔法书标记与横版 logo；不要再用 Canvas 重画旧金色宝箱。平台图标分别是 macOS 的 `app-icon.icns`、Windows 的 `app-icon.ico` 和运行时窗口图标 `app-icon-256.png`。
- **UI 文案保持简短**。不要恢复大段说明性小字；必要的行为信息放进即时状态、tooltip、帮助页或文档，不要堆在属性面板里。
- **许可证兼容**。Mimic 以 GPL-3.0-or-later 发布，Qt Quick 3D、Qt HTTP Server、Qt Quick Timeline 使用 GPLv3 开源模块。新增依赖或生成二进制时不得引入与 GPLv3 冲突的条款，并同步更新 `THIRD_PARTY_NOTICES.txt`。
- **Maya 核心操作**。Alt+LMB/MMB/RMB、QWER、F8–F11、4/5/6、F/A 等遵循 Maya 预设，不要随意更改；新增快捷键时先查 Maya 是否有默认键，再选不冲突的便利键，并同步使用手册/帮助。后续新功能默认沿用这一原则。
- **每个修改可撤销**。内容修改走 `performEdit` / `beginUserEdit` / `endUserEdit`；选择本身不入栈。分组/取消分组必须单次撤销，并用 `_reparentObjectPreservingWorld()` 保持世界变换。
- **MCP 文件写入有沙箱**。`save_scene` / `export_mesh` 只经 `FileIo.resolveMcpOutputPath()` 解析，只能写 `MIMIC_MCP_OUTPUT_DIR`（默认 `Documents/Mimic`）中的纯文件名；不要把任意路径、绝对路径或读取任意文件的接口加进 MCP。
- **Toon 和 PBR** 共用材质条目。新增参数时同步维护 `Materials.clone()`、材质签名、面板和 MCP。修改 `toon.frag` 后需实际渲染验证，QML 单元测试不编译 GPU 着色器。
- **材质是场景级共享库**。对象只保存 `materialId`，`object.material` 是运行时缓存引用；快照/加载/撤销后必须重新绑定。修改材质必须走 `Editor.setMaterial()`，不能只改一个对象的副本。
- **导入 UV 归网格所有**。`mesh.faceUVs` 与 `faces` 对齐，`mesh.uvs` 与渲染顶点对齐；拓扑编辑会丢弃 UV。渲染优先导入 UV，缺失时才使用盒式 UV。
- **UV 编辑重建渲染接缝**。UV 只能通过 `Mesh.setFaceUVs()` / `Editor.setObjectFaceUVs()` 修改；重建会改变渲染顶点数，因此必须拒绝已蒙皮/锁定对象。拖动只产生一个撤销事务。
- **骨骼预览是临时姿态**。预览修改不进入撤销栈、不标记 dirty；退出必须从 `previewBoneState` 恢复 head/quat。预览期间结构编辑、关节移动、撤销/重做和保存临时姿态都被禁止或绕过。
- **对象变换和蒙皮不叠加**。蒙皮对象目前锁定对象变换；若未来实现 Armature/父级层级，必须同时重写蒙皮坐标空间和文档。
- **Quad-first 拓扑**。`mesh.faces` 是 3/4 边多边形，方形面必须保存为一个四边形；渲染三角形只是三角化结果，三角化对角线不能进入 `mesh.edges` 或选择逻辑。修改拓扑后必须用 auto-smooth 重建渲染缓冲。生成面工具创建的孤立顶点允许存在空 `uniqueToVertices` 组，移动/序列化/撤销必须支持它们；其他拓扑操作可以压缩未使用顶点。
- **注记**。记录按不可变数据处理，修改通过 Editor.saveAnnotation 传入世界坐标。注记弹窗接收草稿时要把 Qt 序列转换成普通 JS 数组，覆盖面板创建和表面拾取的跟随/世界两种模式。MCP 读取不标记已阅。对象移除前调用 detachAnnotations。显示状态不入历史或场景文件。
- **文档属于接口**。新增/修改 MCP 工具、数据字段、快捷键、构建步骤，必须在同一个改动中更新文档与测试。

## 3. 目录与职责

| 路径 | 职责 | 修改注意 |
| --- | --- | --- |
| `assets/branding/` | 应用图标、横版 logo、独立宝箱 mark 与品牌说明 | 改图标时同步 `.icns`、`.ico`、运行时 PNG 与 CMake/Windows 资源；不要重复造 Canvas 版本 |
| `qml/Editor.qml` | 文档、选择、对象层级、骨骼、变换、历史、序列化 | 单一事实来源；`parentId`/空组/世界变换必须贯穿导入、导出、撤销；UI/MCP 都调用公开函数 |
| `qml/js/mesh.js` | 基元生成、多边形/quad 拓扑、法线、边、顶点/面编辑 | 保持 `uniquePositions` / `faces` / `vertexToUnique` / `uniqueToVertices` 不变量；不要用渲染对角线作为拓扑边 |
| `qml/js/skin.js` | 自动权重、绑定、线性混合蒙皮 | 目前是对象局部空间；修改坐标空间必须同步 arch 文档和测试 |
| `qml/js/math3d.js` | 向量/四元数/相机数学 | 使用右手 Y-up；欧拉 XYZ `Rz·Ry·Rx` |
| `qml/viewport/MeshNode.qml` | 单个对象的材质与几何同步 | 几何重算在 `syncGeometry`；材质在 `syncAppearance` |
| `qml/viewport/TransformGizmo.qml` | 屏幕空间 Gizmo | 命中检测不能依赖 3D pick；开始/结束必须闭合撤销事务 |
| `qml/viewport/Viewport.qml` | 双 View3D、相机、输入、HUD | 保持两个相机参数一致；主视口用于 pick，叠加视口用于投影 |
| `qml/panels/inspector/*` | 对象/建模/材质/骨骼/渲染/注记六类属性页 | Inspector 宽度可调（默认 306）；内容宽度跟随 Loader；通过 Editor API 修改；ObjectPage 的父级下拉设置层级 |
| `qml/panels/OutlinerPanel.qml` | 树状对象大纲 / 骨架列表 / 分组菜单 | 行 `depth/expanded` 来自 Editor；不要按 `objects[]` 平铺；分组和空组都通过 Editor API |
| `qml/ui/HelpMenu.qml`、`qml/ui/HelpDialog.qml`、`qml/js/shortcuts.js` | 两款应用共用的帮助菜单、交替底纹快捷键列表、关于页和开源许可证页 | 许可证文本从 `qrc:/THIRD_PARTY_NOTICES.txt` 读取；关于页不要堆技术说明 |
| `qml/viewport/UVEditorPane.qml` | 停靠式实时 UV 编辑器（UV 点、贴图/棋盘格、重置/翻转） | 仅编辑 UV0；拖拽必须包在一个撤销事务中；蒙皮/锁定对象只读 |
| `qml/viewport/ScenePane.qml` | 双/四视图里的只读同步窗格 | 共享 Editor；每个窗格独立视角/投影/自由轨道；不接收拾取/Gizmo |
| `qml/ui/MenuPopup.qml` | 顶部/视口菜单弹出框，支持 `children` 子菜单 | 子菜单用递归 Loader；顶层切换调用 `TopBar.closeMenus()` |
| `qml/ui/SettingsDialog.qml` | 系统设置 / 用户偏好设置 | 系统页为运行信息；主题会持久化，其余偏好切换仅当前会话；可重置持久化的面板布局 |
| `qml/theme/themes.js` / `Ui.qml` | 各主题的颜色与形状表 / 供全部 QML 读取的单例 | 各表的键必须相同；改 `mimic` 表就是改两款应用的默认外观，Whack 的紫色在同文件的 `whack`；非绑定的绘制代码监听 `Ui.onTableChanged` |
| `qml/ui/StudioHeader.qml`、`qml/panels/TopBar.qml` | 共用顶栏、文件/编辑/帮助菜单、最近文件 | Logo 只作标识，设置从齿轮进入 |
| `qml/panels/PanelDockHandle.qml` / `PanelResizeHandle.qml` / `PanelDropOverlay.qml` | 面板拖动、缩放与落点预览 | 面板通过重设 parent 复用同一对象；落点用 Main 的 workspace 坐标判定 |
| `src/fileio.*` | 文件读写、纹理信息、FBX/GLB 二进制桥接、最近文件、面板布局与 MCP 输出目录 | 最近项目默认 10 条，可设为 1–16 条或禁用；面板布局用 `panelLayout` 保存；`qrc:` 文本读取和 MCP 输出路径安全都在这里 |
| `src/viewportcapture.*` | MCP 主视口 PNG 捕获的薄桥接 | 只裁剪窗口渲染并编码 PNG；隐藏 HUD/Toast 由 QML 负责 |
| `qml/panels/SelectionBar.qml` | 选择模式、变换选项、撤销重做与即时操作 | 交互工具放在 `ToolRail.qml`，通过 `currentTool` 高亮 |
| `qml/js/fileformats.js` | OBJ / ASCII FBX 解析与导出、MTL/UV、二进制结果转换 | 不依赖外部 SDK；导出烘焙对象变换；FBX/GLB 二进制由 C++ 读取 |
| `src/glbbinary.cpp` | GLB (glTF 2.0) 读写、节点变换、UV、PBR 材质、嵌入贴图 | 仅三角网格；不解析动画/蒙皮/复杂扩展 |
| `src/fbxbinary.cpp` | 二进制 FBX 6.x/7.x 解析（zlib、32/64 位节点、UV/材质连接、Model 层级、LimbNode 骨骼、Deformer/Cluster 权重） | 不导出二进制、不导入 morph/动画/复杂材质节点图 |
| `qml/viewport/TopologyOverlay.qml` | 已选边面和生成面预览 | 使用世界坐标，蓝色悬停由主视口 Canvas 绘制 |
| `qml/viewport/WelcomeOverlay.qml` | 空白启动欢迎层 | 只遮挡视口；不在启动时加载示例 |
| `qml/js/mcptools.js` | 全部 MCP 工具 schema + 实现 | 任何工具变化都要同步 MCP.md、smoke test 和 README 工具数 |
| `src/mcpserver.*` | HTTP/JSON-RPC/请求回执 | 不要在其中加入场景概念 |
| `docs/MANUAL.md` / `docs/FILES.md` / `docs/BUILDING.md` | 用户手册、文件格式与构建测试 | README 只保留概览；具体行为与限制写入手册并保持链接 |
| `CMakePresets.json` / `docs/WINDOWS.md` / `docs/MACOS.md` / `.github/workflows/{windows,macos}.yml` | 跨平台构建与 CI 入口 | `dev` 用于本地 Ninja；`windows-msvc` 需要 MSVC 环境、`QT_ROOT_DIR` 与 `VCPKG_ROOT`；`macos-arm64` 需要 macOS 14.4+、Qt 6.12 与 `QT_ROOT_DIR`；macOS CI 只生成未签名 DMG |
| `tests/` | QML 测试（editor/mesh/topology） | 改数据模型/撤销/蒙皮/拓扑时加断言 |
| `scripts/mcp_smoke.py` | 黑盒 MCP 回归 | 新工具应加入覆盖 |

## 4. 构建与验证

```bash
cmake --preset dev
cmake --build --preset dev
ctest --preset dev --output-on-failure
```

等价的手动命令：

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build -j
ctest --test-dir build --output-on-failure
```

完整的依赖、启动参数与测试说明见 [BUILDING.md](BUILDING.md)。Windows 构建使用 `windows-msvc` 预设，需在 MSVC 开发环境（如 VS Developer PowerShell）中运行；依赖、验证和 `windeployqt` 部署步骤见 [WINDOWS.md](WINDOWS.md)。macOS 构建使用 `macos-arm64` 预设，依赖、`macdeployqt` 和本地签名限制见 [MACOS.md](MACOS.md)。CI 工作流为 `.github/workflows/windows.yml` 和 `.github/workflows/macos.yml`；Windows 流程会自动定位当前 Visual Studio 并加载开发环境，macOS 流程在 Apple Silicon runner 上编译、测试并生成未签名 DMG。

如果新增了 QML 文件或修改了 CMake glob：

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
```

开发期直接加载源码 QML：

```bash
./build/mimic --dev --mcp-port 0
```

> QML 修改目前**不会热重载**；重启应用。C++ 修改需重新构建。

没有图形显示时可以用 Xvfb 做视觉回归：

```bash
Xvfb :99 -screen 0 1600x1000x24 -nolisten tcp &
DISPLAY=:99 QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 QSG_RHI_BACKEND=opengl \
  ./build/mimic --mcp-port 0 --screenshot /tmp/mimic.png --screenshot-delay 3000
```

注意：此容器中通过 `/usr/bin/qmltestrunner` 会调到 Qt5 版本；必须使用 `qmltestrunner6`（CTest 已处理）。

## 5. 常用改法

### 新增一个基础体

1. 在 `qml/js/mesh.js` 增加 `buildXxx` 和 `create()` 分支。
2. 加入 `PRIMITIVES`（这会让添加菜单和 MCP enum 自动看到）。
3. 若需要新 icon，在 `qml/ui/Icon.qml` 画线稿；同时实现 `kindIcon()` 的映射（通常在 `primitiveDef.icon` 已覆盖）。
4. 添加至少一个 mesh/UI 测试。
5. 更新 [MANUAL.md](MANUAL.md) 的「创建对象」、[ARCHITECTURE.md](ARCHITECTURE.md) 的网格/基元说明与测试。

### 新增一个可撤销的编辑操作

1. 纯几何操作先写在 `mesh.js`，返回新顶点或原地修改并调用 `refreshAfterVertexEdit`。
2. 在 `Editor.qml` 用 `performEdit(qsTr("操作名"), function() { ... })` 包装。如果是连续手势，使用 `beginUserEdit`/`endUserEdit`。
3. 修改后调用 `_touchObject(obj, "mesh")`（或对应 aspect），让 `MeshNode` 刷新；调用 `_refreshInteraction()` 更新 Gizmo/顶点叠加。
4. 如有 UI，加入快捷键和帮助；如有 MCP 需求，加入 `mcptools.js`。
5. 添加撤销测试。

### 新增 Gizmo 工具

1. 在 `TransformGizmo.qml` 加可视模型与命中检测分支。
2. 在 `Viewport.qml` 工具栏/快捷键暴露；同步 `Editor.transformTool` 的白名单。
3. 确保 `beginDrag` 时检查 `canTransformSelection()`，结束拖动调用 `endUserEdit()`。
4. 手动检查：无移动的单击不能产生撤销节点（当前实现开始在第一次有效位移）。

### 新增拓扑算子

1. 在 `qml/js/mesh.js` 的拓扑层实现纯函数：输入 `mesh.uniquePositions` 与 `mesh.faces` 的拷贝，输出新数组；`faces` 中每个面是 3/4（或更高阶）顶点数组，不要直接操作渲染顶点。
2. 调 `_applyTopology(mesh, positions, faces)` 重建渲染数据。保留四边形；不要为了三角化把对角线写回 `faces`。注意生成面工具可能留下合法的孤立顶点；不要无条件假设每个 `uniqueToVertices` 组非空。
3. 在 `Editor.qml` 包装 `performEdit`，操作后设置正确模式/选择并调用 `_touchObject` + `selectionChanged`。一次操作只能有一个撤销节点。
4. 在 `ToolRail.qml` 加入工具入口，在 `Editor.setTopologyTool()` 注册，并在 `Viewport.componentHit()` 里定义支持元素与优先级；纯选择变换操作用按钮直接调用 Editor，不要塞进工具状态。属性面板只放选项/说明。
5. 若对同一对象重复编辑，验证保存 → 加载后的 quad 拓扑仍可继续操作；场景保存必须包含 logicalPositions/faces。
6. 增加 `tst_topology.qml` 纯算法测试和 `tst_editor.qml` 状态/撤销测试；MCP 工具加入 `mcptools.js` 与 `mcp_smoke.py`。

### 新增骨骼/蒙皮能力

1. 修改 `Editor` 的骨骼递归传播函数，**同时**修改 `skin.js` 的绑定坐标转换。
2. 如果改变绑定姿态语义，`Skin.bind/deform/toSerialized` 和 `ARCHITECTURE.md` 一起改。
3. 用 `tst_editor.qml` 的 `test_skinDeformation` 验证；增加带旋转/平移的边界。
4. 不要假设对象变换可以复用；目前已绑定对象锁定变换。

### 新增 MCP 工具

1. 在 `mcptools.js` 增加 `definitions()` 条目（完整 JSON Schema、annotations）。
2. 在 `call()` 分派中接入 Editor API。普通工具直接返回结果。异步加载项目时保留 callId，在完成、取消或失败后回复一次。
3. 优先重用 Editor 公开方法，不要复制场景逻辑。
4. 工具结果形状为 `{content, structuredContent, isError}`；`content` 可以包含 `text` 或 `image` 块（`render_viewport` 使用 PNG image 块）。错误用 `isError: true`。
5. 需要窗口级上下文（如视口截图）的工具，接收 `McpTools.call` 的第四个参数 `{ window, viewport, capture }`；`Main.qml` 负责提供，工具层不要直接依赖 C++ 对象。
6. 更新 `docs/MCP.md` 的工具表和示例。
7. 更新 `scripts/mcp_smoke.py` 的期望工具集合并添加行为测试。
8. README 中的工具数量。

### 新增组件选择/叠加

- 组件索引约定：顶点=焊接顶点；边=`mesh.edges/2` 的索引；面=`mesh.faces` 的索引。
- 拓扑变化会改变索引；任何拓扑操作后必须清空并重建选择，不能沿用旧索引。
- 拓扑工具的悬停索引是临时数据；操作前应清空悬停，操作后由鼠标移动重新计算。
- 新增拓扑工具时，在 `ToolRail.qml` 加入口、在 `Editor.setTopologyTool()` 注册、在 `Viewport.componentHit()` 给出支持类型和优先级，并在 主视口 Canvas 验证蓝色悬停。
- 环切预览由 `Mesh.previewEdgeLoopCut()` 提供；实际写入只走 `Mesh.loopCutEdgeLoop()`，预览不能改网格或撤销栈。
- 生成面空白点击的构造平面/表面逻辑在 `Viewport.faceConstructionPoint()`；新顶点通过 `Editor.addFaceVertex()` 进入撤销栈。
- 面点击用 `Mesh.faceAtPoint()` 找多边形面并只选择该面；框选按面中心选择。
- 框选在 `Viewport.applyMarqueeSelection()` 中完成；对象按屏幕包围盒相交，组件按投影点/边中点/面中心。
- 叠加层和 `MeshNode` 根使用世界坐标；`MeshNode` 内部几何顶点仍是对象局部坐标，不要混用。
- 组件 Gizmo 的枢轴由 `selectedComponentVertices()` 计算，变换统一走 `_writeUniquePositions`。
- 生成面预览由 `TopologyOverlay` 根据 `faceCreateActive` + `selectedVertices` 绘制。

### 新增 UI 文案 / 属性页

- 文案用 `qsTr()`；不要直接写中文到 Text 的硬编码值（品牌名、MCP 等专有名词除外）。
- 控件文字颜色使用 `Ui.*`，不要引入新的硬编码色值，除非是特定材质强调色。圆角使用 `Ui.corner(n)` 或 `Ui.pill(n)`，`n` 是默认主题的值。
- Inspector 页是 Loader，宽度跟随 `flick.width - 28`；新页需要在 `InspectorPanel.qml` 的 source 三元表达式中注册，并在 `onLoaded` 设置 editor。
- 面板应通过 `editor.objectChanged`、`editor.skeletonChanged` 等信号刷新，不要依赖 QML 中 JS 对象内部属性的自动通知（属性对象原地修改不会触发绑定）。

## 6. QML / Quick3D 常见坑（重要）

1. **内置基元是 100 单位大**。`source: "#Sphere"`/`#Cube` 的尺寸是 100，不是 1。顶点/骨骼叠加层用 `scale = radius / 100`。
2. **显示模式必须即时生效**。`MeshNode.syncGeometry()` 负责几何/线缓冲，`syncAppearance()` 负责材质/颜色；`shadingMode`、`wireframeOverlay` 等变化需要两者都刷新。不要在未定义局部变量的作用域中引用 `mode`（v0.2 曾因此导致菜单切换要等一次点击才生效）。
3. **拓扑面与渲染三角形不是同一索引域**。`faces` 使用焊接顶点；`indices`/`triangles` 使用渲染顶点。跨层操作必须显式映射，或重建。三角化对角线不能进入 `mesh.edges`。
4. **不能覆盖 QML Item 的 FINAL 属性**。不要定义自己的 `visible`、`opacity`、`rotation`、`scale`。对象列表里用 `isVisible` role，属性页用 `objectScale`/`materialOpacity`/`eulerRotation`。
5. **Loader 会控制加载项尺寸**。Inspector 的 Loader 使用 `x:14, width: flick.width - 28`，面板可缩放；页面按 Loader 提供的宽度布局，不要假设固定 278。
6. **QML 属性通知不会递归进入 JS 对象**。旋转/位置数组 `object.position[0] = x` 不会让任何绑定刷新；要通过 `objectChanged`、`dataRevision` 或赋值新数组。
7. **快照必须深拷贝网格并单独克隆材质库**。`Mesh.clone`、`Skin.clone` 会复制 typed array；材质库在快照中单独克隆，对象只保留 `materialId`，恢复时重新绑定，不能共享网格或材质对象。
8. **gizmo/骨架/顶点必须在叠加 View3D**。主场景深度测试会遮挡它们；两个 View3D 的 Camera 参数必须一致。
9. **Canvas 图标使用 `Canvas.Immediate`**。在 Xvfb/llvmpipe 上 Cooperative 会在截图中出现空黑块。
10. **QML 文件中的 `qsTr` 来自加载上下文**；`.pragma library` JS 中的 `qsTr` 也可以被 lupdate 提取，但不要在 JS 模块顶层执行依赖 UI 的副作用。
11. **加载资源与源模式**。默认从 `qrc:/qml/Main.qml`；`--dev` 从源码目录加载。新增 QML 文件会自动通过 CMake glob 嵌入，但需要重新配置。
12. **热重载**：目前没有；编辑 QML 后重启。
13. **QML 属性绑定的数值精度通过 `decimals` 控制**；位置/缩放 3 位、旋转 2 位、PBR/渲染 3 位。不要用 `toFixed` 再截断。
14. **WelcomeOverlay 只存在于启动空场景**；任何 `sceneReloaded`/`objectAdded` 都要关闭它，New 之后也不应再次出现。
15. **生成面是临时交互状态**。`faceCreateActive` 时左键点击只追加/移除顶点，禁用框选、Gizmo 和顶点合并/删除；第 4 个顶点自动确认，Backspace 撤回，Esc 取消。空白点击会创建孤立顶点；优先调用 `nearestVertex`，不要反过来让构造平面抢走现有顶点。
16. **生成面空白点必须来自真实视线**。`Viewport._viewRay()` 使用 `mapTo3DScene`；`_surfaceHitWorld()` 返回世界坐标，最后只做一次逆变换。误把局部坐标再逆变换一次会把顶点放到地面以下（本轮修过）。
17. **拓扑工具与选择模式解耦**。工具入口在 `ToolRail.qml`，状态是 `Editor.activeTopologyTool`；悬停组件由 `Viewport.componentHit()` 计算，主视口 Canvas 画蓝色高亮。工具内部调用 `setSelectionMode(mode, true)` 时不会退出工具；用户通过 F8–F11/QWER 等正常入口切换时会退出工具。合并/删除是操作，不是 `activeTopologyTool` 的取值。
18. **不要把工具按钮放回 ModelingPage**。该页只保留网格信息、当前工具/选项（如环切位置滑杆）；工具在左侧，操作按钮在顶部。
19. **环切预览**。视口预览保存在 `previewHit`，悬停不改变活动对象。确认有效命中后才切换目标并执行环切。无效预览不得写入历史。
20. **挤出是拖动事务**。`beginExtrudeDrag()` 只在 LMB 拖动超过阈值后调用，内部 `beginUserEdit()` 一次；拖动中 `_writeUniquePositions` 移动新顶面/顶边，松开 `endExtrudeDrag()` 提交。不要在拖动中创建多个撤销节点，也不要让单击触发一次性挤出。
21. **合并顶点必须折叠重复角点而不是删面**。面重映射后去重重复索引；四边形折叠一条边后会成为三角形。只有去重后 <3 个角点或零面积时才删面，否则相邻面会错误消失。
22. **框选与点击共享左键**：移动超过 4 px 进入框选，原点击逻辑不再执行；拓扑工具激活时禁用框选。生成面/环切工具期间同样禁用。
23. **地面只画网格线**。不要恢复不透明 y=0 地板；它会遮挡位于下方或与地面相交的模型。需要地面阴影时应使用不参与模型遮挡的替代方案，而不是重新加实心平面。
24. **删除键不能吞掉操作**。`Main.deleteSelection()` 不应在 `loopCutActive` 时只结束工具并 return；`deleteSelectedComponents()` 自己会结束工具后继续删除。面生成工具激活时 Del/Backspace 仍用于撤回顶点，这是工具内语义。
25. **材质面板是库 + 共享编辑**。`MaterialPage` 顶部列表来自 `Editor.materials`；创建材质走预设菜单，编辑走 `Editor.setMaterial()`，指定走 `assignMaterialToSelected()`。字段绑定必须显式读取 `rev`，否则滑杆/颜色只更新渲染，面板停留在旧值。
26. **保存格式升级**：当前场景 v6，保存 sceneUuid、对象/骨骼/材质 uuid 和 nextAnnotationSerial。短 ID 按类型复用，跨文档引用使用 UUID。v5 增加 annotations。v4 在 v3 的顶层 `materials`、对象 `materialId`、`logicalPositions`、`faces`、UV 基础上增加 `parentId` 和空组（`mesh: null`）；加载器必须兼容 v1 至 v5。不要只保存渲染三角形，否则 quad 会丢失；不要丢弃 `parentId`，否则树/父级变换会断。
27. **边环切割不是平面切**。`loopCutEdgeLoop()` 只沿种子边两侧的四边面对边遍历，所有 rung 边按传播的同一比例切；非四边面环直接返回 null。不要退回平面切割实现环切工具。
28. **自由多切割依赖屏幕投影**。`Mesh.freeformCut()` 需要 `projectLocal(local)->{x,y}`；每个被切面必须恰有两个边界交点；端点会自动延长 24 px。修改投影或相机时保持 MouseArea、overlayView 坐标空间一致。
29. **贴图变更必须同时刷新几何和外观**。`MeshNode.handleChange("material")` 需要 `syncGeometry()` 才能切换到带 UV 的 `MeshGeometry.setTexturedTriangleData()`；否则 `baseColorMap` 会贴在无 UV 的旧几何上。有导入 UV 时必须使用 `mesh.uvs`，只有缺失时才回退盒式投影；UV 使用绑定姿态顶点，避免蒙皮时游动。
30. **FBX/OBJ 导入要保留 UV、材质与贴图**。OBJ 读 `vt/usemtl/mtllib` 与 MTL `Kd/Ns/map_Kd`；FBX 读 `LayerElementUV`、`LayerElementMaterial`、`Material`/`Texture`/`Video`/Connections。贴图路径相对模型目录解析，必须经 `TextureImage::read` 解码验证后再设置；按材质拆分对象，导入后共享同名/同参数材质。二进制 C++ 解析器要容忍尾部填充/损坏字符串，但不能静默返回空模型。
31. **UV 接缝影响渲染顶点**。`rebuildRenderFromFaces()` 必须在 auto-smooth 分组之外再按逐角 UV 拆分渲染顶点；`mesh.uvs` 与 `uniqueToVertices` 必须同步。`_applyTopology()` 不传 `faceUVs` 时必须清空旧 UV，不能保留错位数据。
32. **骨骼 Gizmo 拖动必须走 `_afterBoneTransform()`**。只修改 `bone.head/quat` 而不重建 `boneVisuals`/发出 `skeletonChanged` 会导致骨架和蒙皮延迟；属性页的 `setBoneHead/Rotation` 仍走 `_afterBoneMutation()` 完整路径。
33. **缩放 Gizmo 的可视手柄与命中轴是分开的**。视觉用立方体，`hitTest` 仍沿轴线检测；改视觉时不要改变 `axis` 名称或拖动数学。
34. **工具和组件模式可先于对象启用**。通过 `targetMesh()` 确定编辑目标，跨网格保持模式并清理旧组件索引。生成面支持无对象草稿。
35. **不要启动独立本地服务器替代 `dsh web`**；如果必须验证 Web 产物，遵循运行环境说明。
36. **UV 编辑器必须实时重建但只撤销一次**。`UVEditorPane` 拖动期间调用 `beginUserEdit` 一次，后续 `setObjectFaceUVs(..., true)` 走实时路径；松开才 `endUserEdit`。不要每帧入栈，也不要跳过 `rebuildRenderFromFaces`，否则视口贴图不会更新。UV 编辑会改变渲染顶点顺序，已蒙皮对象必须禁止。
37. **骨骼预览必须可逆且不脏文档**。进入快照 head/quat 和局部静止四元数；旋转用 `_clampPreviewBone` 限制，IK 用 `moveIKTarget` 的 CCD 并逐关节约束。Gizmo 在预览中跳过 `beginUserEdit/endUserEdit`；退出恢复快照，`serializeScene` 在预览中写原始姿态。不要用普通 `performEdit` 包预览旋转。
38. **旋转箭头按切线绘制**。`Icon.qml` 的旋转类图形统一用 `arcArrow()`，箭头位于圆弧终点并沿切线；不要手写 `arrow()` 坐标导致箭头反向。
39. **多窗格只有一个交互主视口**。`Main.qml` 的 `viewportLayout` 为 `single/dual/quad/uv`。默认排列：双视图左前视/右主透视；四视图左上/右上/左下为前/顶/侧，右下为主透视。辅助 `ScenePane` 只共享 Editor 渲染，不复制拾取/Gizmo；它有自己的视角菜单、自由轨道和投影模式，每个窗格可独立切前/后/左/右/顶/底/自由视角和透视/平行。布局切换是 UI 状态，不进入撤销栈或场景文件。窄主窗格（<640 px）要隐藏底部统计。
40. **UV 编辑是停靠窗格，不再是模态框**。材质页按钮发出 `uvEditRequested`，由 `InspectorPanel` 转给 `Main.openUVEditor()`；打开时记录 `layoutBeforeUV`，关闭恢复。不要再恢复旧的 `Popup`/`UVDialog` 遮罩实现。
41. **OrthographicCamera 的 magnification 是屏幕缩放而不是世界高度**。ScenePane/主视口用 `Math.max(1, height) / orthoHeight` 同时设置 vertical/horizontal magnification，才能得到正确大小的平行视图；直接填世界高度会缩成几像素。主视口和 ScenePane 两侧的透视/平行相机都要随视角切换 `camera` 引用和 lookAt。
42. **GLB 的 UV V 轴与 Mimic 相反**。读写 GLB 时在 C++ 中做 `v = 1 - v`；材质贴图写入 GLB 时要嵌入 PNG/JPEG，外部 file URL 通过 QImage 重新编码。GLB 只导出三角网格（渲染顶点/法线/UV），对象变换烘焙进顶点；不要声称保留骨骼/蒙皮。
43. **菜单结构**。Mimic 文件菜单依次为新建、打开、最近、示例，保存、另存为，导入、导出，退出。最近文件存入 FileIo 的 QSettings。设置在右上角齿轮，关于在帮助菜单。两个应用共用 McpButton，点击显示连接详情。
44. **MenuPopup 子菜单使用递归 Loader**。父菜单打开子菜单时把 closePolicy 收为仅 Esc，子菜单关闭后恢复；不要在菜单项 label 中写 `>`，箭头由 `chevronRight` 图标绘制。

45. **对象层级以 parentId 为唯一事实**。对象 position/rotation/scale 是相对父级的局部变换；渲染、拾取、框选、拓扑 overlay、导出统一走 `objectWorldTransform()` / `objectWorldPoint()` / `objectWorldToLocalPoint()`。不要直接再用 `M.transformPoint(object.position, ...)`，否则父级移动/缩放不会带动子对象。空组是 `kind:"group"` 且 `mesh:null`，`MeshLayer` 不创建 MeshNode，但大纲/变换/删除/序列化必须支持。
46. **父级变换要保持世界位置**。`setObjectParent(..., true)` 先缓存世界 TRS，改 parentId 后反算局部 TRS；gizmo 作用于父级时通过 `_touchSubtree()` 递归刷新子节点。禁止把对象设为自己或后代，防止环。
47. **FBX 导入的节点/骨骼/蒙皮**。Model 层级转为组对象，Geometry/primitive 网格作为节点子对象；LimbNode/Limb 进入 `bones`（世界 head/quat），网格保持节点局部坐标。Deformer/Cluster 的每控制点权重必须映射到渲染顶点，并用导入骨骼当前静止姿态构造 `bindPose`；ASCII 和二进制都要保留 `nodeId`/`parentId`/`skin`。不要再用 `Skin.bind()` 覆盖导入权重。
48. **骨骼旋转面板是局部欧拉角**。`BonePage` 用 `boneLocalEuler()` / `setBoneLocalRotationEuler()`；`boneEuler()` / `setBoneRotationEuler()` 仍是世界空间，MCP 继续使用。Gizmo 旋转的屏幕角度是 Y-down 的顺时针正值，需按 `dot(axis, camera-pivot)` 翻转符号，否则测试姿态会朝视觉反方向转。
49. **网格与骨骼选择是两个独立集合**。`selectBone()` 不要求清空 `selectedObjectIds`；绑定应作用于选中网格（未选时回退 active object），不要要求两者互斥。BonePage 的绑定目标来自 `bindTargets`，绑定前过滤掉空组。
50. **多切割以选中对象为筛选器**。`topologyCandidateObjects()` 优先使用选中对象并展开组，空选时返回可见可编辑网格。环切直接跟随指针所在网格。
51. **多切割是单条连续非自交曲线**。`Mesh.freeformCut()` 当前按屏幕线段与网格边求交，每个面必须恰好有两个边界交点；自交/打结会产生分支或 >2 交点，必须明确拒绝而不是部分修改。`Mesh.polylineSelfIntersects()` 在编辑前检查。
52. **绑定目标要有 active 兜底**。`bindSkin()` 不能只依赖 `selectedObjectIds`：先过滤选中网格，若为空再用 active mesh；对象局部非均匀缩放在绑定时必须用 `Mesh.applyScale()` 烘焙进网格并把 `object.scale` 置 1，不能直接在世界非均匀缩放下做局部 LBS，否则旋转会产生剪切/扭曲。所有目标应在 `performEdit` 前进 preflight，失败要报告具体原因，避免空撤销。
53. **界面一致性**。使用 `Ui`（`qml/theme/Ui.qml`）中的 captionSize、bodySize、headingSize、titleSize、displaySize 和对应字重。两个应用共用 StudioHeader 和 ViewActions。grid、focus、frame 分别保留给地面网格、聚焦所选、显示全部。
54. **骨骼控制点是逆变换后的世界点驱动**。选中关节时 Canvas 绘制头/尾/屏幕旋转环；头拖动调用 `_moveBoneSubtree()`，尾端用屏幕平面目标点旋转，旋转环用相机 forward 轴施加屏幕角增量。正常模式由 Viewport 包一次 `beginUserEdit/endUserEdit`，预览模式不写历史；不要在每次 mousemove 里 `performEdit`。
55. **每根骨骼拥有出射段，不是入射线**。`Skin.boneSegments()` 必须用 `bone.head -> 第一个子关节 head`（叶关节用 `head + quat*length`），不能用 `parent.head -> bone.head`；否则多段链会把每根骨骼的权重挂到上一段，控制整体错位。骨骼线、尾端控制和 IK 目标也要使用同一出射段。
56. **非均匀对象缩放在蒙皮前必须烘焙**。`Skin.deform` 在对象局部空间做 LBS；若再用非均匀 object scale 包住，世界旋转无法由局部四元数表示，会剪切/扭曲。`bindSkin` 对非均匀目标先用 `Mesh.applyScale()` 烘焙并重置 scale，再计算 `bindPose`；已绑定对象缩放后需要重新绑定。
57. **自动权重不是硬分段**。`Skin.bind` 按到骨骼出射段的距离取最近 2 个权重，关节附近的环切密集区会出现平滑混合/夹持，这是 LBS 的预期行为，不是单纯旋转。要严格分段需导入权重或后续权重绘制；尾端改 length 也不会自动重算既有权重。
58. **FBX 二进制与 QML 的欧拉角复合顺序必须一致**。Mimic 的 `M.quatFromEuler` 和对象层级使用 `Rz * Ry * Rx`；`FbxBinary::localMatrix()` 必须按 Z→Y→X 乘，不能按 X→Y→Z。后者会让二进制 FBX 骨骼与 T-pose 网格错位（手臂偏向前方）。ASCII 路径已走 QML 顺序。当前未按 Model 的 RotationOrder 分支处理，默认 XYZ。
59. **可停靠面板复用同一对象，不重建**。`Main` 只创建一次 Outliner/Inspector，通过 `parent` 在 `leftDock`/`rightDock` 与 `Window.contentItem` 之间移动；宽高只绑定 parent，不要加固定宽度或 Layout 尺寸。停靠状态/宽度/浮动几何由 `FileIo` 的 `panelLayout` 持久化；修改面板区域时保持 `panelDropTargetAt()`、左右 Dock key 与浮动窗口关闭逻辑一致。主窗口退出前必须 `forceClose = true` 再 `Qt.quit()`，否则浮动窗口的 `onClosing` 会拒绝辅助窗口关闭并重停靠，导致应用无法退出。主窗口快捷键使用 `Qt.ApplicationShortcut`；两个浮动 Window 声明 `textEntryActive`，`shortcutsEnabled` 同时纳入它们，避免在浮窗文本框中输入时触发工具键。

## 7. 测试基线

运行：

```bash
ctest --test-dir build --output-on-failure
```

期望：

- `studio_ui_qml`、`origin_qml`、`animator_qml`、`whack_ui_qml`、`whack_export_qml`、`whack_mcp_smoke` 通过，覆盖原点、IK、动作编辑和嵌入项目往返。
- `mimic_editor_qml` 全部通过（场景/撤销/材质库/UV 编辑/批量选择/拓扑工具/连续环切/生成面/孤立顶点/导入材质与 UV/对象层级/分组与取消分组/自定义网格/FBX 层级与骨骼/蒙皮导入/GLB 导出部件/骨骼控制点/本地旋转/骨骼预览约束与 IK/网格+骨骼选择/多切割筛选/蒙皮/序列化/注记及 UUID 迁移与短 ID 复用等 60 个测试函数）。
- `mimic_mesh_qml` 全部通过（基元/焊接/数学/权重/quad 边/UV 盒式与持久化/孤立顶点/多切割自交检测、批量顶点移动、连续骨链分段权重等 14 个测试函数）。
- `mimic_topology_qml` 全部通过（quad/拆分/合并并保留相邻面/挤出/边环切割/自由曲线切割/生成面等 13 个测试函数）。
- `mimic_material_qml` 全部通过（材质库创建/共享指定/嵌套字段/贴图 URL/UV 编辑器打开 5 个测试函数）。
- `mimic_fileformats_qml` 全部通过（OBJ 分组/负索引、OBJ UV/MTL、ASCII FBX UV/材质/贴图、ASCII FBX 层级/骨骼/蒙皮、二进制 FBX/GLB 几何/UV/材质转换 10 个测试函数）。
- `mimic_help_qml` 全部通过（两款应用的快捷键分组、行底纹、滚动位置、关于与许可页切换、文件 IO 为空时的回退）。
- `mimic_theme_qml` 全部通过（各主题的键与类型一致、默认主题不改动组件里的数值、Whack 的配色、切换立即生效、默认背景跟随主题、偏好设置中的主题选择 6 个测试函数）。
- `mimic_fbx_binary` 全部通过（FBX 6.1 32 位 + FBX 7.5 64 位二进制夹具，含压缩数组/旧式内嵌几何/UV/材质/FileIo 桥接 3 个测试函数）。
- `mimic_glb_binary` 全部通过（GLB 几何/UV/材质/嵌入 PNG 往返与动画写入）。
- `mimic_mcp_smoke` 通过（43 个工具，含自定义网格、结构化网格分页、视口网格开关、保存/导出、分组、批量顶点、UV、拓扑与生成面）。
- 启动为空场景；示例场景由 `qml/js/diorama.js` 生成，含 4 个顶层组、箱盖铰链、7 节尾骨和 2 条默认隐藏的对白注记。编辑器与材质测试使用独立的简单网格，避免依赖示例对象编号。

做视觉/交互变更时额外检查：

1. 启动欢迎页、示例场景或建模面板截图是否需要更新（`docs/images/welcome.png`、`overview.png`、`modeling.png`、`materials.png`、`material-presets.png`、`imported-texture.png`、`uv-editor.png`、`multiview.png`、`bone-preview.png`、`loopcut.png`、`multicut.png`）。
2. 启动欢迎页的空白/示例/打开入口；示例加载后欢迎层消失，空白场景没有中央提示。
3. 对象选择、Shift/Ctrl 多选、空处取消；左键拖拽框选对象。
4. 顶点/边/面选择；点击面只选单面；选中边/面叠加与 Gizmo；F8–F11 与 4/5/6。
5. Quad 显示：线框不出现三角化对角线；环切四边面后仍为四边形。
6. 左侧工具轨：五个工具可进入/退出；工具在无对象时也能启用，选择对象后保持；激活工具后移动/旋转/缩放不应同时高亮。合并/删除是操作按钮。
7. 挤出：按住 LMB 拖动面或边，新顶面/顶边在拖动时跟随，松开确认；撤销只回退一次；单击不拖动不应挤出。
8. 环切：选择工具后移动鼠标即预览；预览必须是边两侧四边面构成的面环，所有 rung 边同一比例；非四边面环/空处无预览且点击无效。
9. 多切割：按住 LMB 画过模型两侧的曲线，松开生成新顶点/面；曲线可见；前后表面都切；无效线不修改网格。
10. 生成面：第 4 个自动完成；空白点击创建新顶点且靠近已有顶点时优先吸附；Backspace/Esc；生成后选中新面。
11. 添加顶点、合并、删除、边/面挤出及撤销/重做；合并一条边的两个顶点时，能保留的相邻面应变为三角形；只有退化到少于 3 个角点的面才可移除。
12. 顶点/面框选；Shift 添加、Ctrl 切换。
13. 地面网格不遮挡位于 y=0 下方或与地面相交的模型。
14. Alt+左/中/右键的相机操作与 F/A。
15. 移动/旋转/缩放 Gizmo，顶点拖动；缩放 Gizmo 应是立方体手柄。
16. 材质库列表/创建预设菜单/共享指定；基色/粗糙度/金属度/透明度/自发光控件立即更新；选择 PNG/JPG/BMP/PSD 贴图后视口显示，清除后恢复；UV 编辑切换为右侧停靠窗格，关闭恢复原布局，拖动角点实时更新贴图；`mimic_material_qml` 覆盖。
17. 骨骼模式：拖动关节时骨架线、关节球、蒙皮与数值即时刷新；绑定/解绑；预览模式旋转受约束角度限制，拖动青色 IK 点可改变姿态，退出后完整恢复。
18. 新建/关闭的未保存提示。
19. 保存 `.mimic` 后重新打开（可临时用 QML harness 或走 UI）；v4 材质库/拓扑/UV/孤立顶点/贴图/对象父子层级保存加载，旧 v2/v3 场景可迁移。
20. 导入/导出 OBJ 与 ASCII FBX；导入 FBX 6.x/7.x 二进制与 ASCII 文件，确认 UV、材质分组和相对贴图自动导入，导入后网格可继续编辑。
21. MCP smoke（43 个工具，含自定义网格、分组、保存/导出、结构化网格分页、PNG 截图和 `includeGrid`/`includeHud` 开关）。
22. 顶部撤销/重做/旋转工具的箭头沿圆弧切线方向（`arcArrow`），没有反向或脱离曲线。
23. 视图布局单/双/四/UV 切换；四视图顶/前/侧与主视图同步，主视口仍可操作，辅助窗格只读；UV 窗格关闭后恢复原布局。
24. 在两款应用的偏好设置中来回切换主题：面板、视口、网格、线框、骨架、注记、UV 窗格、时间线和曲线同时更换，重启后保持；默认主题的外观不变。

## 8. 代码风格

- QML 2 空格缩进；对象属性按语义分组；避免超长单行。
- JS 使用 `var` 以兼容 QML JS（现有代码如此；若确认引擎版本固定可逐步迁移到 `let`/`const`，但不要混用造成 review 噪音）。
- C++ 20；Qt 命名风格；提交前避免未使用变量。
- 字符串：UI 中文、代码标识/MCP schema 英文。
- 不要创建“伪实现”按钮或承诺未实现的菜单项；未实现的能力应放入路线图或在 UI 中禁用并说明。

## 9. 文档更新协议

任何 PR/提交批次结束前检查：

- [ ] README 概览与文档导航是否仍准确？
- [ ] MANUAL/FILES/BUILDING 中的操作、格式和构建信息是否与实现一致？
- [ ] ARCHITECTURE 的数据结构、C++ 行数边界、渲染拓扑是否仍准确？
- [ ] MCP.md 的工具列表/参数/示例是否同步？
- [ ] ROADMAP 的完成/未完成状态是否同步？
- [ ] translations 是否需要 lupdate？
- [ ] 品牌图标/logo 是否同时更新了运行时 QML、平台图标与文档？
- [ ] 测试与截图是否更新？

如果以上有一项未完成，明确标注「文档待更新，原因」，不要默默留下过期文档。
