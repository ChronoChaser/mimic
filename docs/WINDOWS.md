# Windows 构建与部署

通用依赖、启动参数和测试说明见 [BUILDING.md](BUILDING.md)。Mimic 是纯 Qt 6 / QML / Quick3D 应用：C++ 只处理文件 I/O、Quick3D 缓冲上传、MCP 传输和视口截图。代码不使用 POSIX 专用 API 或 `/tmp` 等硬编码路径；文件和临时目录分别由 `QFile`、`QUrl`、`QDir::tempPath()` 处理。因此 Windows 只需要准备好 Qt 与 zlib，不需要修改源码。

默认构建生成 `mimic.exe` 和 `whack.exe`，两者在 CI 发布目录中共享 Qt 运行库和插件。

## 依赖

- Windows 10/11 x64
- Visual Studio（2022 或更新版本），安装「使用 C++ 的桌面开发」工作负载（含 MSVC x64 工具链）
- CMake ≥ 3.24
- Ninja（`windows-msvc` 预设使用 Ninja 生成器）
- Qt **6.12**（MSVC 2022 64-bit 包），除基础模块外还需要：
  - Qt Quick 3D
  - Qt Quick Timeline（Quick 3D 的动画/时间线依赖）
  - Qt Shader Tools（Quick 3D 的着色器工具依赖）
  - Qt HTTP Server 与 Qt WebSockets（HTTP Server 的链接依赖）
- vcpkg 的 `zlib`（x64-windows）
- 可选：Python 3.10+（运行 `mimic_mcp_smoke`）与 `qmltestrunner`（运行 QML 测试）。如果 Qt 安装包没有附带 `qmltestrunner`（本次 CI 使用的 Qt 6.12.0 Windows 包没有），CMake 会跳过 QML 测试，只运行 C++ 测试与 MCP smoke

这些模块与 Linux 构建所需的 Qt 模块相同，只是通过 Qt Online Installer 的 MSVC 2022 64-bit 套件安装。

## 构建

`windows-msvc` 预设使用 Ninja + MSVC 工具链。请在已加载 x64 MSVC 环境的 **Visual Studio Developer PowerShell**（或 x64 Native Tools Command Prompt）中运行；下面以 PowerShell 为例，普通 PowerShell 直接运行会找不到 `cl.exe` 和 Windows SDK。

```powershell
$env:QT_ROOT_DIR = 'C:\Qt\6.12.0\msvc2022_64'   # 改成实际 Qt 安装目录
$env:VCPKG_ROOT = 'C:\vcpkg'                      # 改成实际 vcpkg 根目录

& "$env:VCPKG_ROOT\vcpkg.exe" install zlib:x64-windows

cmake --preset windows-msvc
cmake --build --preset windows-msvc
ctest --preset windows-msvc --output-on-failure
```

预设通过 `VCPKG_ROOT` 下的 vcpkg toolchain 提供 zlib，并从 `QT_ROOT_DIR` 查找 Qt；产物在 `build-msvc\mimic.exe`。

如果不用 preset，等价的手动配置是：

```powershell
cmake -S . -B build-msvc -G Ninja -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_TOOLCHAIN_FILE="$env:VCPKG_ROOT\scripts\buildsystems\vcpkg.cmake" `
  -DCMAKE_PREFIX_PATH="$env:QT_ROOT_DIR"
cmake --build build-msvc --parallel
ctest --test-dir build-msvc --output-on-failure
```

## 运行与部署

开发时直接从 Qt 命令提示符运行，或把 Qt 的 `bin` 加入 `PATH`：

```powershell
.\build-msvc\mimic.exe
```

分发给没有安装 Qt 的机器前，用 `windeployqt` 收集运行库与 QML 插件：

```powershell
& "$env:QT_ROOT_DIR\bin\windeployqt.exe" --qmldir qml .\build-msvc\mimic.exe
Get-ChildItem "$env:VCPKG_ROOT\installed\x64-windows\bin\*.dll" -ErrorAction SilentlyContinue |
  Copy-Item -Destination .\build-msvc
```

`--qmldir qml` 会让 windeployqt 扫描 QML 导入（Quick 3D、Controls、Dialogs 等）；第二条命令把 vcpkg 的运行时 DLL（如 zlib 的 `libz.dll`/`zlib1.dll`）放到可执行文件旁。部署后把整个 `build-msvc` 目录一起分发。MCP 仍只监听 `127.0.0.1:6712`；关闭方式与 Linux 相同：

```powershell
.\build-msvc\mimic.exe --mcp-port 0
```

相关环境变量（`MIMIC_MCP_PORT`、`MIMIC_LANG`）在两个平台上含义一致。

## 持续集成

`.github/workflows/windows.yml` 在 `windows-latest` 上安装 Qt 6.12（含 Quick 3D / Quick Timeline / Shader Tools / HTTP Server）和 zlib，然后用 `vswhere` 自动定位当前 runner 上带 x64 C++ 工具链的 Visual Studio 并加载其开发环境，再执行 `cmake --preset windows-msvc`、构建和 CTest。这样 runner 从 VS 2022 升级到 VS 2026/2027 时不需要改生成器名称；Linux 开发者可用 `dev` 预设或上文的原始命令本地验证。

测试通过后，workflow 会用 `windeployqt` 打包 `mimic.exe`、Qt 运行库、QML 插件和 MSVC 运行库，并复制 vcpkg 的运行时 DLL（如 zlib），然后放入 `dist/mimic-windows-x64`。打包目录还会包含 `LICENSE`、`THIRD_PARTY_NOTICES.txt` 和 `LICENSES/`，以随二进制提供 GPLv3/LGPLv3 和第三方许可声明。上传前，workflow 会在真实的 `windows` 平台下、清除了构建机 Qt 插件/QML 环境变量及 Qt PATH 的环境中启动一次 `mimic.exe --screenshot`，确认打包目录自身可以启动；该检查能捕获 `offscreen` 测试覆盖不到的平台插件问题。最后目录作为名为 `mimic-windows-x64` 的 GitHub Actions artifact 上传；在对应 workflow run 的 Artifacts 区域即可下载。
