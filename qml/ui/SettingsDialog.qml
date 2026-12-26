import QtQuick
import QtQuick.Controls
import "../theme"

Popup {
    id: root
    property var editor: null
    property var mcp: null
    property var fileIo: null
    property string mode: "system" // system | preferences
    signal closeRequested()
    signal resetPanelLayoutRequested()
    signal themeRequested(string name)
    // One entry per table in theme/themes.js.
    readonly property var themes: [{ name: "mimic", label: qsTr("默认") },
                                   { name: "sage", label: "Sage" }]

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 470
    padding: 22
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle {
        color: Ui.surfaceRaised
        radius: Ui.corner(12)
        border.width: 1
        border.color: Ui.borderStrong
    }

    contentItem: Column {
        spacing: 14

        Item {
            width: parent.width
            height: 32
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                BrandMark { width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mode === "system" ? qsTr("系统设置") : qsTr("用户偏好设置")
                    color: Ui.text
                    font.family: Ui.fontDisplay
                    font.pixelSize: Ui.titleSize
                    font.weight: Ui.actionWeight
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                tooltip: qsTr("关闭")
                buttonSize: 28
                onClicked: root.closeRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Ui.borderSoft
        }

        Column {
            visible: root.mode === "system"
            width: parent.width
            spacing: 10

            Text {
                width: parent.width
                text: qsTr("Mimic %1").arg(Qt.application.version)
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: Ui.displaySize
                font.weight: Ui.actionWeight
            }

            Repeater {
                model: [
                    { label: qsTr("运行平台"), value: Qt.platform.os },
                    { label: qsTr("界面语言"), value: qsTr("简体中文") },
                    { label: qsTr("MCP 服务"), value: root.mcp && root.mcp.running
                          ? qsTr("运行中 · 端口 %1").arg(root.mcp.port) : qsTr("关闭") },
                    { label: qsTr("场景格式"), value: qsTr("Mimic JSON · v6") }
                ]
                delegate: Item {
                    width: parent.width
                    height: 30
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label
                        color: Ui.textMuted
                        font.family: Ui.fontFamily
                        font.pixelSize: Ui.bodySize
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.value
                        color: Ui.textSecondary
                        font.family: Ui.monoFamily
                        font.pixelSize: Ui.bodySize
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Ui.alpha(Ui.borderSoft, 0.6)
                    }
                }
            }

        }

        Item {
            visible: root.mode === "preferences"
            width: parent.width
            height: 26
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("主题")
                color: Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: Ui.bodySize
            }
            SegmentedControl {
                anchors.right: parent.right
                model: root.themes
                currentIndex: Math.max(0, root.themes.findIndex(function(theme) {
                    return theme.name === Ui.name
                }))
                onActivated: function(index) { root.themeRequested(root.themes[index].name) }
            }
        }

        Column {
            visible: root.mode === "preferences" && !!root.fileIo
            width: parent.width
            spacing: 8
            ToggleSwitch {
                width: parent.width
                label: qsTr("记录并显示最近使用的项目")
                checked: !!root.fileIo && root.fileIo.recentEnabled
                onToggled: function(v) { root.fileIo.recentEnabled = v }
            }
            Row {
                spacing: 12
                Text {
                    text: qsTr("保留项目数（1–16）")
                    anchors.verticalCenter: parent.verticalCenter
                    color: Ui.textSecondary
                    font.pixelSize: Ui.bodySize
                }
                NumberField {
                    width: 68; step: 1; decimals: 0; minimum: 1; maximum: 16
                    enabled: !!root.fileIo && root.fileIo.recentEnabled
                    value: root.fileIo ? root.fileIo.recentLimit : 10
                    onEdited: function(v) { root.fileIo.recentLimit = Math.round(v); sync() }
                }
                FlatButton {
                    text: qsTr("清空列表")
                    compact: true
                    onClicked: root.fileIo.clearRecentFiles()
                }
            }
        }

        Column {
            visible: root.mode === "preferences" && !!root.editor
            width: parent.width
            spacing: 7

            Text {
                width: parent.width
                text: qsTr("视口与操作")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
                font.letterSpacing: 0.4
            }
            ToggleSwitch {
                width: parent.width
                label: qsTr("显示地面网格")
                checked: root.editor ? root.editor.showGrid : true
                onToggled: function(value) { if (root.editor) root.editor.showGrid = value }
            }
            ToggleSwitch {
                width: parent.width
                label: qsTr("线框叠加")
                checked: root.editor ? root.editor.wireframeOverlay : false
                onToggled: function(value) { if (root.editor) root.editor.wireframeOverlay = value }
            }
            ToggleSwitch {
                width: parent.width
                label: qsTr("吸附")
                checked: root.editor ? root.editor.snapEnabled : false
                onToggled: function(value) { if (root.editor) root.editor.snapEnabled = value }
            }
            ToggleSwitch {
                width: parent.width
                label: qsTr("阴影")
                checked: root.editor ? root.editor.shadows : true
                onToggled: function(value) { if (root.editor) root.editor.shadows = value }
            }
            ToggleSwitch {
                width: parent.width
                label: qsTr("环境光遮蔽")
                checked: root.editor ? root.editor.ambientOcclusion : true
                onToggled: function(value) { if (root.editor) root.editor.ambientOcclusion = value }
            }

            Item { width: 1; height: 3 }

            FlatButton {
                text: qsTr("恢复视口默认值")
                compact: true
                baseColor: Ui.textSecondary
                onClicked: {
                    if (!root.editor)
                        return
                    root.editor.showGrid = true
                    root.editor.wireframeOverlay = true
                    root.editor.snapEnabled = false
                    root.editor.shadows = true
                    root.editor.ambientOcclusion = true
                }
            }
            FlatButton {
                text: qsTr("重置面板布局")
                compact: true
                baseColor: Ui.textSecondary
                onClicked: root.resetPanelLayoutRequested()
            }
        }
    }
}
