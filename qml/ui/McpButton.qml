import QtQuick
import QtQuick.Controls
import "../theme"

FlatButton {
    id: root
    required property var mcp
    required property int mcpPort
    signal notify(string message, string level)
    function showDetails() { mcpPopup.open() }

    icon: "plug"
    text: mcp && mcp.running ? "MCP  " + mcp.port : qsTr("MCP 关闭")
    tooltip: mcp && mcp.running ? mcp.endpoint : qsTr("本机 MCP 服务")
    baseColor: mcp && mcp.errorString ? Ui.danger : mcp && mcp.running ? Ui.success : Ui.textSecondary
    active: mcpPopup.visible
    onClicked: showDetails()

    Popup {
        id: mcpPopup
        parent: root
        x: -width + root.width
        y: root.height + 8
        width: 360
        padding: 16
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            color: Ui.surfaceRaised
            radius: Ui.corner(9)
            border.width: 1
            border.color: Ui.borderStrong
        }

        contentItem: Column {
            spacing: 11

            Item {
                width: parent.width
                height: 22
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Icon {
                        name: "plug"
                        size: 16
                        color: root.mcp && root.mcp.running ? Ui.success : Ui.textMuted
                    }
                    Text {
                        text: qsTr("MCP 服务")
                        color: Ui.text
                        font.family: Ui.fontDisplay
                        font.pixelSize: Ui.headingSize
                        font.weight: Ui.actionWeight
                    }
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mcp && root.mcp.running ? qsTr("运行中") : qsTr("已停止")
                    color: root.mcp && root.mcp.running ? Ui.success : Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.captionSize
                }
            }

            Text {
                width: parent.width
                text: qsTr("Streamable HTTP · 仅本机")
                color: Ui.textFaint
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
            }

            Rectangle {
                width: parent.width
                height: 32
                radius: Ui.corner(5)
                color: Ui.bgSoft
                border.width: 1
                border.color: Ui.borderSoft
                TextEdit {
                    id: endpointText
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 35
                    anchors.topMargin: 8
                    text: root.mcp ? root.mcp.endpoint : ""
                    readOnly: true
                    selectByMouse: true
                    color: Ui.accentBright
                    selectionColor: Ui.alpha(Ui.accent, 0.4)
                    font.family: Ui.monoFamily
                    font.pixelSize: Ui.captionSize
                    clip: true
                }
                IconButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "duplicate"
                    tooltip: qsTr("复制地址")
                    buttonSize: 26
                    iconSize: 13
                    onClicked: {
                        endpointText.selectAll()
                        endpointText.copy()
                        root.notify(qsTr("MCP 地址已复制"), "success")
                    }
                }
            }

            Item {
                width: parent.width
                height: 28
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("%1 个工具").arg(root.mcp ? root.mcp.toolDefinitions.length : 0)
                    color: Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.captionSize
                }
                FlatButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    compact: true
                    text: root.mcp && root.mcp.running ? qsTr("停止服务") : qsTr("启动服务")
                    onClicked: {
                        if (!root.mcp)
                            return
                        if (root.mcp.running) {
                            root.mcp.stop()
                            root.notify(qsTr("MCP 服务已停止"), "info")
                        } else {
                            if (root.mcp.start(root.mcpPort)) {
                                root.notify(qsTr("MCP 服务已启动：%1")
                                                       .arg(root.mcp.endpoint), "success")
                            } else {
                                root.notify(root.mcp.errorString, "error")
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: root.mcp && root.mcp.errorString !== ""
                width: parent.width
                height: errorLabel.implicitHeight + 14
                radius: Ui.corner(5)
                color: Ui.alpha(Ui.danger, 0.1)
                border.width: 1
                border.color: Ui.alpha(Ui.danger, 0.3)
                Text {
                    id: errorLabel
                    anchors.fill: parent
                    anchors.margins: 7
                    text: root.mcp ? root.mcp.errorString : ""
                    color: Ui.danger
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.captionSize
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
