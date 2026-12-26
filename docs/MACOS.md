# macOS 构建与自行安装

> 通用依赖、启动参数和测试说明见 [BUILDING.md](BUILDING.md)。Windows 见 [WINDOWS.md](WINDOWS.md)。

Mimic 使用 Qt 6.12 的 QML、Quick 3D 和本地 HTTP 服务。当前发布目标是
**Apple Silicon（arm64）**，最低系统版本为 **macOS 14.4**。本仓库不提供
已签名、已公证的 macOS 官方二进制；GitHub Actions 的 `macOS build` 工作流
会生成未签名的 Apple Silicon 测试包，也可以按本页自行编译。

默认构建在 `build-macos/` 中生成 `Mimic.app` 与 `Whack.app`。CI 为两个应用分别部署 Qt 依赖、验证启动，并一起放入未签名 DMG。

## 依赖

- macOS 14.4 或更高版本（建议 macOS 15 或更新）
- Apple Silicon Mac
- Xcode 16 或更新版本（含命令行工具和 macOS SDK）
- CMake ≥ 3.24
- Ninja
- Qt 6.12（开源版即可，包含以下模块）：
  - Qt Quick 3D
  - Qt Quick Timeline
  - Qt Shader Tools
  - Qt HTTP Server 与 Qt WebSockets
  - Qt Quick Controls 2、Qt Quick Dialogs、Qt Quick Layouts
- zlib（使用 macOS SDK 自带的系统库，不需要 vcpkg）

Mimic 以 GPL-3.0-or-later 发布。Qt Quick 3D、Qt HTTP Server 和 Qt Quick
Timeline 的开源版使用 GPLv3；把 Mimic 与这些模块一起分发时，应同时遵守
GPLv3 和 Qt 的许可条款。详见 [LICENSE](../LICENSE) 与
[THIRD_PARTY_NOTICES.txt](../THIRD_PARTY_NOTICES.txt)。

## 获取代码

```bash
git clone https://github.com/Suzuco/mimic.git
cd mimic
```

## 获取 Qt

推荐使用 Qt Online Installer 安装 Qt 6.12 的 macOS 开源套件，并在安装时
选中上面列出的模块。安装后确认目录中存在 `bin/macdeployqt`，例如：

```bash
export QT_ROOT_DIR="$HOME/Qt/6.12.1/macos"
test -x "$QT_ROOT_DIR/bin/macdeployqt"
```

如果使用 `aqtinstall` 等命令行安装器，也需要安装同样的 Qt 模块，并让
`QT_ROOT_DIR` 指向 `.../macos` 目录。

## 构建

从仓库根目录执行：

```bash
export QT_ROOT_DIR="$HOME/Qt/6.12.1/macos"

cmake --preset macos-arm64
cmake --build --preset macos-arm64
ctest --preset macos-arm64 --output-on-failure
```

`macos-arm64` 预设会生成 `build-macos/Mimic.app`，构建类型为 Release，
架构固定为 `arm64`。如果不用预设，等价的手动命令是：

```bash
cmake -S . -B build-macos -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_PREFIX_PATH="$QT_ROOT_DIR" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=14.4
cmake --build build-macos
ctest --test-dir build-macos --output-on-failure
```

单元测试会在无图形界面的 `offscreen` 平台上运行。完整 MCP 测试会启动一个
临时 Mimic 进程并访问本机端口。与 Windows 一样，如果所用的 Qt 安装包没有
附带 `qmltestrunner`，QML 测试会被 CMake 跳过，请以 C++ 测试和 MCP smoke
为准并自行确认。

## GitHub Actions 未签名构建

[.github/workflows/macos.yml](../.github/workflows/macos.yml) 会在 push、
pull request 和手动触发时运行，使用 GitHub 托管的 Apple Silicon
`macos-15` runner：

1. 安装 Qt 6.12 和所需模块；
2. 使用 `macos-arm64` 预设编译并运行 CTest；
3. 用 `macdeployqt` 部署 Qt 框架和 QML 插件；
4. 启动打包后的 `Mimic.app` 做一次原生 Cocoa 截图冒烟测试；
5. 生成 `Mimic-<version>-macos-arm64-unsigned.dmg` 与 `.sha256`，上传为
   Actions artifact；在对应运行页的 Artifacts 区域下载。

该工作流不读取任何 Apple 凭据，也不做 Developer ID 签名或公证：
`macdeployqt` 仅使用 ad-hoc 签名。下载的 DMG 首次打开时可能被 Gatekeeper
拦截，请右键 `Mimic.app` 选择“打开”，或在“系统设置 → 隐私与安全性”中
允许。DMG 根目录和应用包 `Contents/Resources` 都带 `LICENSE`、
`THIRD_PARTY_NOTICES.txt`、`LICENSES/`，并附有 `UNSIGNED-BUILD.txt`。

## 本地运行

构建完成后可以直接运行应用包内的可执行文件：

```bash
open build-macos/Mimic.app
# 或需要查看终端日志时：
./build-macos/Mimic.app/Contents/MacOS/Mimic --mcp-port 0
```

如果只想验证应用能否启动并截图：

```bash
./build-macos/Mimic.app/Contents/MacOS/Mimic \
  --mcp-port 0 --screenshot /tmp/mimic.png --screenshot-delay 2000
```

Mimic 使用 Qt 的系统字体回退，不随应用打包字体文件；界面字体会随 macOS
的系统默认 UI 字体变化。

## 放在 Applications 中

若只是自己使用，可以在 `build-macos` 中完成 macdeployqt 部署后把应用包
复制到 `/Applications`。部署前把许可文件放进应用包的 Resources，再用
macdeployqt 收集 Qt 框架、QML 插件，并让 macdeployqt 做本地临时签名：

```bash
cp LICENSE THIRD_PARTY_NOTICES.txt build-macos/Mimic.app/Contents/Resources/
cp -R LICENSES build-macos/Mimic.app/Contents/Resources/
"$QT_ROOT_DIR/bin/macdeployqt" build-macos/Mimic.app \
  -qmldir="$PWD/qml" -verbose=2
open build-macos/Mimic.app
```

macdeployqt 默认使用 ad-hoc 签名，适合本机运行和开发测试。将应用复制到
其他 Mac 后，如果应用没有 Developer ID 签名和公证，Gatekeeper 会显示
“无法验证开发者”等提示；可以在“系统设置 → 隐私与安全性”中手动允许，
但这不适合作为面向普通用户的生产分发方式。

如需一个可分发的磁盘映像，可以在 `build-macos` 目录内运行
`"$QT_ROOT_DIR/bin/macdeployqt" Mimic.app -qmldir="$PWD/../qml" -dmg`；
生成的 DMG 仍受上面的签名/公证条件限制。

## 签名与公证（可选）

正式向其他用户分发时，需要加入 Apple Developer Program（年费 $99），
然后使用 `Developer ID Application` 证书签名并提交 Apple 公证：

1. 用 `macdeployqt` 部署依赖，或自行收集 Qt 框架与 QML 插件；
2. 用 Developer ID 对应用包内的所有代码签名；
3. 用 `xcrun notarytool` 提交公证，并把公证票据 staple 到 `.app`；
4. 创建 DMG，允许用户直接把 `Mimic.app` 拖入 Applications。

项目当前配置了未签名 CI 构建，但没有自动签名/公证和正式发布 workflow；
如果后续需要官方 DMG，请另外申请开发者账号并配置签名凭据。

## 分发源码构建的二进制

如果把自己编译的 Mimic 二进制分享给他人，需要同时满足：

- 提供 Mimic 的对应源码，或有效的 GPLv3 源码提供方式；
- 保留 `LICENSE`、`THIRD_PARTY_NOTICES.txt`、`LICENSES/` 目录；
- 附带所用 Qt 版本（含其第三方组件）的许可文件和版权声明；
- 在二进制组合作品中遵守 Qt Quick 3D / Qt HTTP Server / Qt Quick
  Timeline 的 GPLv3 条款。

## 已知限制

- 当前只验证 Apple Silicon 构建；Intel Mac 不在本版本的发布目标内。
- macOS 14.4 以下不受 Qt 6.12 支持。
- 没有官方签名、公证或 Mac App Store 分发；CI 产物只是未签名的测试构建。
- CI 构建在 GitHub 托管 runner 上完成；打包后的原生 UI 仍建议在真实
  Apple Silicon Mac 上人工验收。
- Qt 安装包缺少 `qmltestrunner` 时，CI 中的 QML 测试会被跳过，C++ 测试和
  MCP smoke 仍会运行。
