import QtQuick
import "../js/theme.js" as Ui

MenuPopup {
    objectName: "helpMenu"
    items: [
        { id: "shortcuts", label: qsTr("操作与快捷键"), icon: "help", shortcut: "F1" },
        { id: "mcp", label: qsTr("MCP 接入信息"), icon: "plug" },
        { separator: true },
        { id: "about", label: Ui.whack ? qsTr("关于 Whack") : qsTr("关于 Mimic"), icon: "info" }
    ]
}
