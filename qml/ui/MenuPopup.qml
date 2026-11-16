import QtQuick
import QtQuick.Controls
import "../js/theme.js" as Ui

// Small custom menu used by the top bar and viewport. Items are plain JS
// objects: { id, label, icon, shortcut, separator, checked, enabled, danger }.
Popup {
    id: popup
    property Item target: null
    property var items: []
    property int menuWidth: 204
    property string header: ""
    property bool alignRight: false
    property bool dropUp: false
    signal triggered(string id)

    parent: target
    x: alignRight && target ? target.width - width : 0
    y: target ? (dropUp ? -height - 6 : target.height + 6) : 0
    width: menuWidth
    padding: 5
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle {
        color: Ui.surfaceRaised
        radius: 8
        border.width: 1
        border.color: Ui.borderStrong
        layer.enabled: true
    }

    contentItem: Column {
        width: popup.menuWidth - 10
        spacing: 1

        Item {
            visible: popup.header !== ""
            width: parent.width
            height: visible ? 27 : 0
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: popup.header
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 10
                font.letterSpacing: 0.5
                font.capitalization: Font.AllUppercase
            }
        }

        Repeater {
            model: popup.items
            delegate: Item {
                id: row
                width: parent.width
                height: modelData.separator ? 7 : 30
                visible: modelData.hidden !== true

                Rectangle {
                    visible: modelData.separator === true
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 1
                    color: Ui.borderSoft
                }

                Rectangle {
                    visible: !modelData.separator
                    anchors.fill: parent
                    radius: 4
                    color: rowMouse.containsMouse ? Ui.surfaceHover : "transparent"
                }

                Row {
                    visible: !modelData.separator
                    anchors.left: parent.left
                    anchors.leftMargin: modelData.checked === true ? 24 : 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 9
                    Icon {
                        visible: !!modelData.icon
                        width: 14
                        height: 14
                        name: modelData.icon || "cube"
                        size: 14
                        color: modelData.danger ? Ui.danger
                                                : (modelData.enabled === false ? Ui.textFaint : Ui.textSecondary)
                    }
                    Text {
                        text: modelData.label || ""
                        color: modelData.danger ? Ui.danger
                                               : (modelData.enabled === false ? Ui.textFaint : Ui.text)
                        font.family: Ui.fontFamily
                        font.pixelSize: 12
                    }
                }

                Text {
                    visible: !modelData.separator && !!modelData.shortcut
                    anchors.right: parent.right
                    anchors.rightMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.shortcut || ""
                    color: Ui.textFaint
                    font.family: Ui.monoFamily
                    font.pixelSize: 10
                }

                Icon {
                    visible: !modelData.separator && modelData.checked === true
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    name: "check"
                    size: 12
                    color: Ui.accent
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    enabled: !modelData.separator && modelData.enabled !== false
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popup.close()
                        popup.triggered(modelData.id || "")
                    }
                }
            }
        }
    }
}
