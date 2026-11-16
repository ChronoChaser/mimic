# Mimic

> 一只以「开箱即用、操作直觉」为核心的轻量 3D 建模工具。名字来自 JRPG 中常见的宝箱怪。

Mimic 使用 **Qt 6 + QML + Quick3D** 构建。编辑器逻辑、场景数据、网格生成、蒙皮与 MCP 工具层都在 QML/JS 中；C++ 只保留渲染缓冲上传、文件读写和 MCP HTTP 传输这类薄桥接层。

![Mimic 主界面](docs/images/overview.png)

## 当前版本可以做什么

- **多对象 Mesh 场景**：场景大纲、多选、复制、删除、可见性/锁定、对象变换。
- **可编辑网格**：内置立方体、球体、圆柱、圆锥、圆环、平面和圆角方块。进入顶点模式后可选择焊接顶点，并通过 Gizmo 或 MCP 移动顶点。
- **Maya 风格操作**：Q/W/E/R 工具切换、Alt+左中右键的旋转/平移/推拉、单击选择、Shift 加选、Ctrl 切换选择、F 聚焦、A 显示全部。
- **骨骼与蒙皮**：创建关节层级、在视口或骨架列表中编辑关节、绑定/解除蒙皮，使用自动权重做实时线性混合蒙皮（每顶点最多 2 个关节）。
- **材质**：每个对象一套简单 PBR 材质参数 —— 基础色、粗糙度、金属度、不透明度、自发光与 10 个预设。暂时不放贴图。
- **实时渲染**：Quick3D 材质预览 / 实体 / 线框显示，软阴影、环境光遮蔽、Fog、工作室灯光与屏幕空间 Gizmo。
- **Maya 式 Gizmo**：世界坐标移动、旋转环、沿轴缩放；提示条、工具栏与快捷键同步。
- **项目保存**：`.mimic` 为带版本号的 JSON 场景格式。包含网格、材质、骨骼、蒙皮绑定、相机和渲染设置；关闭/新建/打开前会提示保存。
- **MCP**：默认在 `127.0.0.1:6712/mcp` 提供 MCP Streamable HTTP 服务（仅 POST，无状态），共 17 个工具，可操作场景、网格、材质、骨骼、蒙皮、相机与撤销/重做。
- **I18N 骨架**：界面默认简体中文，所有 UI 字符串使用 `qsTr()`；包含英文 `.ts` 翻译目录脚手架，但目前只提供中文。

内置的「宝箱怪 · 示例」场景包含 9 个网格和一个已绑定蒙皮的箱盖铰链，启动即可体验选择、顶点编辑、材质、骨骼和 MCP。

## 构建

依赖：

- CMake ≥ 3.24，C++20 编译器
- Qt **6.12**（Quick、QuickControls2、Quick3D、HttpServer、Network、Qml、LinguistTools）
- Ninja（推荐）
- 测试额外需要 `qmltestrunner6` 与 Python 3.10+

openSUSE Tumbleweed 上对应的开发包通常包括
`qt6-core-devel qt6-declarative-devel qt6-quick3d-devel qt6-httpserver-devel qt6-linguist-devel`。

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build -j
./build/mimic
```

MCP 默认监听 `127.0.0.1:6712`。关闭 MCP：

```bash
./build/mimic --mcp-port 0
```

常用启动参数：

| 参数 | 作用 |
| --- | --- |
| `--mcp-port <port>` | MCP 端口；`0` 关闭。也可用环境变量 `MIMIC_MCP_PORT` 设置默认值。 |
| `--screenshot <path>` | 启动后渲染窗口截图并退出（用于回归检查）。 |
| `--dev` | 从仓库中的 `qml/` 目录加载界面，方便热改 QML（仍需重新启动应用）。 |
| `--qml <dir>` | 从指定目录加载 `Main.qml`。 |
| `--screenshot-delay <ms>` | 截图延迟，默认 2200 ms。 |

环境变量：

- `MIMIC_MCP_PORT`：MCP 默认端口。
- `MIMIC_LANG`：覆盖系统语言，例如 `MIMIC_LANG=en_US`。当前只有中文源字符串。
- Mimic 使用完全自绘的 QML 界面，启动时会优先使用 Qt 的 `generic` 平台主题，避免桌面主题插件在受限环境中读写 `~/.config`。如有特殊需要可显式设置 `QT_QPA_PLATFORMTHEME`。

## 操作

### 视口与相机

| 操作 | 行为 |
| --- | --- |
| 左键单击 | 选择对象；空处取消选择 |
| Shift + 左键 | 加选 / 从选择中添加 |
| Ctrl + 左键 | 切换对象选择状态 |
| Alt + 左键拖拽 | 环绕（Tumble） |
| Alt + 中键拖拽 | 平移（Track） |
| Alt + 右键拖拽 / 滚轮 | 推拉 / 缩放（Dolly） |
| 左键双击 | 聚焦选中对象 |
| `F` | 聚焦选中对象；骨骼模式聚焦当前关节及其子关节 |
| `A` | 显示全部 |

### 工具与编辑

| 快捷键 | 行为 |
| --- | --- |
| `Q` / `W` / `E` / `R` | 选择 / 移动 / 旋转 / 缩放 |
| `1` / `2` / `3` | 对象 / 顶点 / 骨骼模式 |
| `Ctrl+Z` / `Ctrl+Shift+Z` 或 `Ctrl+Y` | 撤销 / 重做 |
| `Ctrl+D` / `Delete` | 复制 / 删除 |
| `Ctrl+A` / `Esc` | 全选 / 取消选择 |
| `Ctrl+N` / `Ctrl+O` | 新建 / 打开 |
| `Ctrl+S` / `Ctrl+Shift+S` | 保存 / 另存为 |

**顶点编辑**：选中一个未绑定蒙皮的网格，按 `2` 或点击底部「顶点」，在视口点击顶点（Shift 加选），然后用移动 Gizmo 编辑。网格使用「焊接顶点」做选择，移动会同步移动所有接缝重复顶点。

**骨骼**：

1. 选中网格，按 `3` 进入骨骼模式；在右侧「骨骼」标签中创建关节或绑定蒙皮。
2. 左键选择关节后，用 `W`/`E` 与 Gizmo 摆姿态，绑定网格会实时变形。
3. 当前版本以对象局部空间保存蒙皮；已蒙皮对象的普通对象变换会被锁定，以避免双重变换。需要移动整体时先解除蒙皮，或直接编辑影响它的关节。

## MCP

客户端配置示例：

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

更多说明见 [MCP 文档](docs/MCP.md)。快速自检：

```bash
# 在一个新进程中自动启动 Mimic，并跑完整的 MCP 冒烟测试
python3 scripts/mcp_smoke.py --launch ./build/mimic
```

## 测试

```bash
ctest --test-dir build --output-on-failure
```

包括：

- `mimic_editor_qml`：场景、撤销、材质、顶点编辑、蒙皮、骨骼层级、序列化与选择逻辑。
- `mimic_mesh_qml`：基元生成、焊接拓扑、特征边、数学往返、蒙皮权重与牙齿网格。
- `mimic_mcp_smoke`：自动以无头模式启动 Mimic，覆盖 17 个 MCP 工具、通知、Origin 安全策略与错误处理。

## 项目结构

```text
src/                    C++ 薄桥接层（约 770 行，含头文件）
  main.cpp              启动、截图模式、翻译器、QML 注册
  meshgeometry.*        Quick3D 几何缓冲上传
  fileio.*              QSaveFile 文本读写
  mcpserver.*           MCP Streamable HTTP 传输与 JSON-RPC 封装
qml/
  Main.qml              应用壳、文件对话框、快捷键、MCP 工具桥
  Editor.qml            场景/骨骼状态、选择、变换、撤销、序列化
  js/                   网格生成、数学、蒙皮、材质、MCP 工具、主题
  viewport/             Quick3D 视口、MeshNode、Gizmo、骨架/顶点叠加层
  panels/               顶栏、工具轨、大纲、属性面板、状态栏
  panels/inspector/     对象、材质、骨骼、渲染四个属性页
  ui/                   自绘的按钮、数字输入、滑杆、弹窗、图标等
tests/                  QML 端到端测试
scripts/                运行脚本与 MCP 冒烟测试
translations/           I18N 翻译目录（源语言：简体中文）
docs/                   架构、MCP、协作与路线图文档
```

## 文档索引

- [架构与数据模型](docs/ARCHITECTURE.md)
- [MCP 接入与工具参考](docs/MCP.md)
- [Agent / 后续开发者协作指南](docs/AGENT_GUIDE.md)
- [路线图与已知限制](docs/ROADMAP.md)
- [I18N 说明](translations/README.md)

## 设计原则

1. **直接操作优先**：能拖就不需要对话框；数值编辑只作为精确补充。
2. **Maya 的肌肉记忆**：Alt + 鼠标、QWER、F/A 等核心操作尽量与 Maya 对齐。
3. **默认好看的场景**：启动就能看到一个完整的 Mimic 成品，而不是空网格。
4. **C++ 只做桥接**：领域行为一律在 QML/JS；这降低了插件式工具与 MCP 的接入成本。
5. **每个操作都可撤销**：连续手势开始前拍快照，结束时落一个历史节点。
6. **文档即接口**：MCP schema 和 Agent 指南与实现同一次变更更新。

## 已知限制

当前是核心基础版本，尚未实现：动画、离线渲染/导出图片、纹理、法线贴图、面/边选择与挤出等拓扑操作、自由权重绘制、正交相机、框选、对象父子层级、自动保存、设置面板、英文翻译。

完整清单与建议优先级见 [路线图](docs/ROADMAP.md)。
