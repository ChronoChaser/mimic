# Mimic

> 一只以「开箱即用、操作直觉」为核心的轻量 3D 建模工具。名字来自 JRPG 中常见的宝箱怪。

[![Windows build](https://github.com/Suzuco/mimic/actions/workflows/windows.yml/badge.svg)](https://github.com/Suzuco/mimic/actions/workflows/windows.yml)
[![macOS build](https://github.com/Suzuco/mimic/actions/workflows/macos.yml/badge.svg)](https://github.com/Suzuco/mimic/actions/workflows/macos.yml)
[![License: GPL v3+](https://img.shields.io/badge/License-GPL--3.0--or--later-blue.svg)](LICENSE)

Mimic 使用 **Qt 6 + QML + Quick3D** 构建。场景、网格拓扑、材质、蒙皮与 MCP 工具层都在 QML/JS 中；C++ 只保留渲染缓冲上传、文件读写、视口截图和 MCP HTTP 传输这类薄桥接层。

![Mimic 示例场景](docs/images/overview.png)

## 亮点

- **建模**：多对象 Mesh、quad-first 拓扑、对象/顶点/边/面选择、Gizmo 变换，以及挤出、环切、自由多切割和生成面。支持对象分组/取消分组并保留世界变换，操作可撤销，已锁定或已蒙皮对象会被保护。
- **材质与 UV**：场景级共享材质库、PBR 与 Toon 着色、14 个内置材质预设、基础色贴图，以及可实时重建网格的 UV 编辑器。
- **骨骼与蒙皮**：关节层级、绑定/解绑、权重、单轴约束预览与 CCD IK，以及 Live2D 风格的头部/尾端/旋转环控制点。
- **选择与建模**：默认使用选择工具。无需预选对象，按 F9/F10/F11 即可直接选点、边、面。右键打开上下文菜单，右键拖动快速切换模式。
- **界面与视图**：可浮动/停靠的面板、单/双/四视图、每个窗格独立的视角与投影切换，以及线框/实体/材质显示模式。界面有默认与 Sage 两套主题，见[使用手册](docs/MANUAL.md#主题)。
- **空间注记**：用点、矢量和球形范围标明位置，用户与 Agent 可以互相留言、确认已阅并记录处理结果。见[使用手册](docs/MANUAL.md#空间注记)。
- **文件交换**：Mimic `.mimic` 场景（v6），以及 OBJ、FBX、GLB 的导入导出；FBX 支持二进制导入并保留节点层级、骨架与蒙皮，GLB 支持三角网格、UV 与 PBR 材质。
- **MCP 自动化**：默认在 `127.0.0.1:6712/mcp` 提供 MCP，共 43 个工具。Agent 可以编辑场景、拓扑、材质、骨骼和分组，创建自定义网格，批量移动顶点、分页读取结构化网格数据、导出 OBJ/FBX/GLB，把场景保存到受限输出目录，并把当前 3D 视口截成 PNG（可选择省略地面网格）。
- **空白启动**：从欢迎页打开「Mimi & Mimic · 示例」，在微缩地下城里转动宝箱盖、摆动猫尾巴，或到注记页看看双方的悄悄话。

## Whack 动画编辑器

![Whack 的地下城示例与时间线](docs/images/whack.png)

同一次构建还会生成 [Whack](docs/WHACK.md)。启动 `./build/whack`，在欢迎页选「Mimi & Mimic · 示例」，按空格看 Mimi 发现宝箱后的反应。切到「假装没看见」可以体验循环动作。也可以在 Mimic 设置好部件原点，把 `.mimic` 导入 Whack，按 **S** 记录姿势，拖动关键帧并调整出段曲线。项目另存为自带模型和贴图的 `.whack`，支持导出刚体和骨骼混合动画 GLB。同一个示例中可试用 FK、IK 和带帧范围的动作注记。

## 快速开始

需要 Qt 6.12（含 Quick 3D、HttpServer 等模块）、CMake ≥ 3.24、C++20 和 zlib；完整依赖、运行参数和测试见 [构建、运行与测试](docs/BUILDING.md)。Windows 见 [Windows 构建与部署](docs/WINDOWS.md)，macOS 见 [macOS 构建与自行安装](docs/MACOS.md)；macOS 的 Apple Silicon 未签名测试包由 [macOS build](https://github.com/Suzuco/mimic/actions/workflows/macos.yml) 工作流生成。

```bash
cmake --preset dev
cmake --build --preset dev
./build/mimic
```

启动后 MCP 默认监听 `127.0.0.1:6712`，可用 `./build/mimic --mcp-port 0` 关闭。

## MCP

将以下配置加入支持 Streamable HTTP 的 MCP 客户端：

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

MCP 无状态、仅接受 POST，并默认只监听本机回环地址。完整工具列表与协议约定见 [MCP 接入与工具参考](docs/MCP.md)。

## 文档

| 文档 | 内容 |
| --- | --- |
| [使用手册](docs/MANUAL.md) | 视口、选择、建模、对象层级、材质与 UV、骨骼与蒙皮 |
| [文件与格式](docs/FILES.md) | `.mimic` 项目、OBJ/FBX/GLB 交换能力与已知格式限制 |
| [构建、运行与测试](docs/BUILDING.md) | 依赖、CMake 预设、启动参数、环境变量和测试套件 |
| [Windows 构建与部署](docs/WINDOWS.md) | MSVC、Qt 模块、vcpkg zlib 与 `windeployqt` |
| [macOS 构建与自行安装](docs/MACOS.md) | Apple Silicon、未签名 CI DMG、Qt 6.12 与 macdeployqt |
| [Whack 手册](docs/WHACK.md) | 关键帧、插值、嵌入项目和动画 MCP |
| [MCP 接入与工具参考](docs/MCP.md) | MCP 接入、43 个工具的 schema 与使用约定 |
| [架构与数据模型](docs/ARCHITECTURE.md) | QML/JS 分层、渲染结构、C++ 边界与数据不变量 |
| [Agent / 开发者指南](docs/AGENT_GUIDE.md) | 上车顺序、产品约束、开发与验证流程 |
| [路线图](docs/ROADMAP.md) | 已完成能力、后续优先级与明确不做的事项 |
| [I18N 说明](translations/README.md) | 源语言约定与翻译目录更新方式 |
| [许可证](LICENSE) | GNU GPL v3.0 或更高版本（GPL-3.0-or-later） |
| [第三方声明](THIRD_PARTY_NOTICES.txt) | Qt、zlib 及其他组件的许可与 attribution |

## 项目结构

```text
qml/          界面、Editor、网格/拓扑/蒙皮等 QML/JS 领域逻辑
assets/       应用图标、logo、品牌源资源与示例贴图
src/          C++ 薄桥接层（渲染缓冲、文件、MCP HTTP、视口截图）
tests/        QML 单元/回归测试与 C++ 二进制格式测试
scripts/      运行与 MCP 冒烟测试
docs/         手册、架构、MCP、路线图与开发文档
translations/ I18N 源语言与翻译脚手架
```

Mimic 的取舍很简单：能拖就不弹窗；常用视口与快捷键优先对齐 Maya；领域行为保持在 QML/JS，C++ 只做桥接；每个场景修改都进入撤销栈；文档与实现同一次变更更新。

## Contributors · 贡献者

- 项目作者与维护者 · [Suzuco Kitsuneko](https://github.com/Suzuco)
- AI 开发协作 · DeepSeek、Codex / GPT

## 许可证

Mimic 自有代码以 **GNU GPL v3.0 或更高版本（GPL-3.0-or-later）** 发布。Qt Quick 3D、Qt HTTP Server 和 Qt Quick Timeline 的开源版使用 GPLv3；包含这些模块的二进制组合作品需按 GPLv3 条款分发。第三方组件和字体说明见 [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt)。应用内「关于 Mimic → 开源软件许可证」也可查看同一份声明。

## 已知限制

Mimic v0.16.0 专注建模，动画由 Whack v0.3.0 负责。Mimic 暂不支持权重绘制、倒角/桥接、PBR 多通道贴图或离线渲染；GLB 不导入骨骼/蒙皮，OBJ/FBX 导出不含 UV/材质，macOS 提供 Apple Silicon 的未签名 CI 测试包和自行编译指引、没有官方签名包。完整行为限制见 [使用手册](docs/MANUAL.md#已知限制) 与 [文件与格式](docs/FILES.md#已知限制)，后续优先级见 [路线图](docs/ROADMAP.md)。
