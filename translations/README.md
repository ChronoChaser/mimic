# I18N

Mimic 的源字符串语言是**简体中文**，默认界面也是简体中文。

- QML 中使用 `qsTr()`；JS 模块中同样可用 `qsTr()` 并由 `lupdate` 提取。
- 英文（及其他语言）是后续能力；当前 `mimic_en_US.ts` 是 0 翻译的脚手架，只会让应用回退到中文源字符串。
- C++ 启动时按 `MIMIC_LANG`（推荐测试时使用）或系统 locale 加载 `mimic_<lang>.qm`；未找到翻译时保持中文。
- CMake 的 `qt_add_translations` 会把 `.qm` 嵌入 `:/i18n/`。默认构建会运行 `lrelease`；`update_translations` 目标会运行 `lupdate`。

更新翻译目录：

```bash
cmake --build build --target update_translations
```

增加一种语言：

1. 在 `translations/` 创建 `mimic_<lang>.ts`，或运行 `lupdate6 qml src -ts translations/mimic_<lang>.ts`。
2. 把该文件加入 `CMakeLists.txt` 的 `TS_FILES`。
3. 翻译后用 Qt Linguist 打开 `.ts` 并填写，或使用 `lrelease` 检查。
4. 目前没有语言选择 UI；会依据系统语言/`MIMIC_LANG` 自动加载。若未来加入界面语言切换，应把选择存入设置并通过 `QTranslator` 重载 UI。

约定：

- 不把中文硬编码进 UI 文本对象；品牌名与协议缩写例外。
- 给容易歧义的字符串加 `qsTr("文本", "disambiguation")`。
- MCP 工具描述保持英文，以便 Agent 客户端和模型理解。
