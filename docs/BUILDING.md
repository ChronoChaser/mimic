# 构建、运行与测试

> 通用构建说明。Windows 的 Qt 模块清单、vcpkg 和 `windeployqt` 部署步骤见 [WINDOWS.md](WINDOWS.md)；macOS 的 Apple Silicon 构建与自行安装见 [MACOS.md](MACOS.md)；MCP 工具说明见 [MCP.md](MCP.md)。

## 依赖

- CMake ≥ 3.24
- C++20 编译器
- Qt **6.12**：Concurrent、Quick、QuickControls2、Quick3D、HttpServer（含 WebSockets 依赖）、Network、Qml、LinguistTools
- zlib（二进制 FBX 数组解压）
- Ninja（推荐）
- 测试额外需要 `qmltestrunner6` 与 Python 3.10+

openSUSE Tumbleweed 上对应的开发包通常包括：

```text
qt6-core-devel qt6-declarative-devel qt6-quick3d-devel qt6-httpserver-devel qt6-linguist-devel zlib-devel
```

Windows 对应 MSVC（Visual Studio）+ Qt 6.12 + vcpkg 的 `zlib`，详见 [WINDOWS.md](WINDOWS.md)；macOS 对应 Xcode 16+、Qt 6.12 和 Apple Silicon，详见 [MACOS.md](MACOS.md)。CI 工作流为 `.github/workflows/windows.yml` 和 `.github/workflows/macos.yml`；macOS 流程只生成未签名 DMG，不做 Developer ID 签名或公证。

## 构建

仓库提供 [CMakePresets.json](../CMakePresets.json)，推荐使用 `dev` 预设：

```bash
cmake --preset dev
cmake --build --preset dev
./build/mimic
```

等价的手动配置：

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build -j
./build/mimic
```

`mimic` 是可执行文件；`mimic_*` 测试目标由 CTest 管理。仓库的 `windows-msvc` 预设用于 Windows，详见上方链接。

## 运行

默认生成 `mimic` 和 `whack` 两个目标。在 Linux 上可以直接运行 `./build/whack` 进入欢迎页，使用 `./build/whack --example` 直接体验地下城动画，或执行 `./build/whack path/to/model.mimic` 导入副本。也可传入 `.whack` 项目。两个应用支持 `--dev`、`--qml`、`--screenshot` 和 `--mcp-port`。Whack 使用 `WHACK_MCP_PORT`（默认 6713）和 `WHACK_MCP_OUTPUT_DIR`。

MCP 默认监听 `127.0.0.1:6712`，默认配置示例：

```bash
./build/mimic
./build/mimic --mcp-port 0      # 关闭 MCP
./build/mimic --dev             # 从 qml/ 源码目录加载界面
```

常用启动参数：

| 参数 | 作用 |
| --- | --- |
| `--mcp-port <port>` | MCP 端口；`0` 关闭。也可用环境变量 `MIMIC_MCP_PORT` 设置默认值。 |
| `--screenshot <path>` | 启动后渲染窗口截图并退出（用于回归检查）。 |
| `--screenshot-delay <ms>` | 截图延迟，默认 2200 ms。 |
| `--dev` | 从仓库中的 `qml/` 目录加载界面，方便编辑 QML（仍需重新启动应用）。 |
| `--qml <dir>` | 从指定目录加载 `Main.qml`。 |

环境变量：

- `MIMIC_MCP_PORT`：MCP 默认端口。
- `MIMIC_MCP_OUTPUT_DIR`：MCP `save_scene` / `export_mesh` 的输出目录；默认使用 `Documents/Mimic`。只允许在目录内写入不含路径的文件名。
- `MIMIC_LANG`：覆盖系统语言，例如 `MIMIC_LANG=en_US`。当前只有中文源字符串。
- Mimic 使用完全自绘的 QML 界面。在非 Windows 平台上启动时会优先使用 Qt 的 `generic` 平台主题，避免桌面主题插件在受限环境中读写 `~/.config`；Windows 上使用原生 `windows` 平台主题。如有特殊需要可显式设置 `QT_QPA_PLATFORMTHEME` 覆盖。

## 测试

```bash
ctest --preset dev --output-on-failure
# 或：ctest --test-dir build --output-on-failure
```

测试覆盖：

- `mimic_editor_qml`：场景、撤销、材质库、UV 编辑、对象层级、FBX 节点/骨骼/蒙皮导入、拓扑工具、生成面、骨骼预览/IK 和序列化等。
- `mimic_mesh_qml`：基元、焊接拓扑、数学、UV、蒙皮权重、批量顶点移动和自动 UV 等纯逻辑。
- `mimic_topology_qml`：quad 边、拆分/合并、挤出、环切、Multi-Cut、生成面与自动平滑。
- `mimic_material_qml`：材质库创建/共享、材质字段与贴图 URL。
- `mimic_fileformats_qml`：OBJ/ASCII FBX 的 UV、材质、贴图、层级与骨骼蒙皮转换。
- `mimic_help_qml`：快捷键/关于/开源许可证页的模式切换和许可证文本加载。
- `mimic_theme_qml`：各主题的键一致、默认外观不变、Whack 的配色、切换与偏好设置。
- `mimic_fbx_binary`、`mimic_glb_binary`：二进制 FBX 夹具与 GLB 读写往返。
- `studio_ui_qml` 验证欢迎入口、MCP 连接详情和两个主视口的公共操作。
- `origin_qml` 验证原点补偿与 IK。`animator_qml`、`whack_ui_qml`、`whack_export_qml` 验证动作、曲线、多圈旋转与 GLB 采样。
- `whack_mcp_smoke` 通过临时回环端口验证编辑、保存、贴图嵌入、项目重开与二进制动画导出。
- `mimic_mcp_smoke`：自动启动无头 Mimic，覆盖 43 个工具、自定义网格、结构化网格分页、视口 PNG、保存/导出、对象分组、Origin 安全策略和错误处理。

MCP 黑盒 smoke 也可以单独运行：

```bash
python3 scripts/mcp_smoke.py --launch ./build/mimic
```

该脚本默认自己启动一个新的 Mimic 进程，并验证 43 个工具及主要调用路径。应用使用系统默认字体与字形回退，不随仓库打包字体。

### 开发 QML

修改 QML 后可用 `--dev` 直接从源码加载界面，仍需重启进程才能看到改动。测试时的无头环境变量由 CTest 定义和 smoke 脚本负责设置。
