import QtQuick
import QtQuick.Controls
import QtQuick.Window
import "../theme"

Item {
    id: root
    property color value: "#C48D68"
    property string label: ""
    signal colorEdited(color value)

    implicitWidth: 152
    implicitHeight: 28

    Rectangle {
        id: well
        anchors.fill: parent
        radius: Ui.corner(5)
        color: Ui.bgSoft
        border.width: 1
        border.color: mouse.containsMouse ? Ui.borderStrong : Ui.borderSoft

        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            radius: Ui.corner(3)
            color: root.value
            border.width: 1
            border.color: Ui.hairlineAt(0.16)
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 28
            anchors.verticalCenter: parent.verticalCenter
            text: root.value.toString().toUpperCase()
            color: Ui.textSecondary
            font.family: Ui.monoFamily
            font.pixelSize: Ui.bodySize
        }

        Icon {
            anchors.right: parent.right
            anchors.rightMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            name: "chevronDown"
            size: 12
            color: Ui.textMuted
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: colorPopup.open()
    }

    Popup {
        id: colorPopup
        parent: root
        x: -colorPopup.width + root.width
        y: root.height + 7
        width: 230
        padding: 12
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            color: Ui.surfaceRaised
            radius: Ui.corner(8)
            border.width: 1
            border.color: Ui.borderStrong
        }

        contentItem: Column {
            spacing: 10

            Text {
                text: qsTr("颜色")
                color: Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: Ui.bodySize
                font.weight: Ui.actionWeight
            }

            Grid {
                columns: 6
                rowSpacing: 6
                columnSpacing: 6
                Repeater {
                    model: [
                        "#7A4A32", "#A66A47", "#D09A75", "#E6DCC3",
                        "#73511F", "#C89545", "#E4B54F", "#F0C969",
                        "#2E4C43", "#5E9C83", "#8FAF87", "#3B586E",
                        "#6E8EB8", "#8B6A9E", "#B55F5F", "#E2786F",
                        "#3A414A", "#69727E", "#A8B0B8", "#E9EDF1",
                        "#171A1F", "#F5F1E8", "#111111", "#FFFFFF"
                    ]
                    delegate: Rectangle {
                        width: 27
                        height: 23
                        radius: Ui.corner(4)
                        color: modelData
                        border.width: root.value.toString().toUpperCase()
                                      === color.toString().toUpperCase() ? 2 : 1
                        border.color: border.width === 2 ? Ui.accentBright
                                                         : Ui.alpha("#000000", 0.3)
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.colorEdited(modelData)
                        }
                    }
                }
            }

            Row {
                spacing: 7
                Rectangle {
                    width: 88
                    height: 28
                    radius: Ui.corner(5)
                    color: Ui.bgSoft
                    border.width: hexInput.activeFocus ? 1 : 1
                    border.color: hexInput.activeFocus ? Ui.accent : Ui.borderSoft
                    TextInput {
                        id: hexInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        verticalAlignment: TextInput.AlignVCenter
                        text: root.value.toString().substring(0, 7).toUpperCase()
                        color: Ui.text
                        font.family: Ui.monoFamily
                        font.pixelSize: Ui.bodySize
                        selectionColor: Ui.alpha(Ui.accent, 0.5)
                        onEditingFinished: colorPopup.applyHex()
                        Keys.onReturnPressed: colorPopup.applyHex()
                        Keys.onEnterPressed: colorPopup.applyHex()
                        onActiveFocusChanged: {
                            if (Window.window)
                                Window.window.textEntryActive = activeFocus
                        }
                    }
                }
                FlatButton {
                    text: qsTr("应用")
                    compact: true
                    onClicked: colorPopup.applyHex()
                }
            }
        }

        function applyHex() {
            var t = String(hexInput.text).trim()
            if (!t.startsWith("#"))
                t = "#" + t
            if (/^#[0-9a-fA-F]{6}$/.test(t)) {
                root.colorEdited(t)
                colorPopup.close()
            } else {
                hexInput.text = root.value.toString().substring(0, 7).toUpperCase()
            }
        }
    }
}
