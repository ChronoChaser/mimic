import QtQuick
import "../ui"
import "../js/theme.js" as Ui

// The first thing a new user sees. The scene behind it is intentionally empty;
// the chest scene is offered here as a self-contained example project rather
// than being loaded automatically.
Item {
    id: root
    property bool active: false
    signal startBlank()
    signal openExample()
    signal openProject()

    visible: active
    z: 100

    Rectangle {
        anchors.fill: parent
        color: Ui.alpha("#080A0D", 0.58)
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(568, root.width - 56)
        height: content.implicitHeight + 54
        radius: 16
        color: Ui.alpha(Ui.surfaceRaised, 0.97)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.10)

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Ui.alpha(Ui.accent, 0.14)
        }

        Column {
            id: content
            x: 28
            y: 25
            width: parent.width - 56
            spacing: 0

            Row {
                width: parent.width
                spacing: 12
                BrandMark {
                    size: 42
                    anchors.verticalCenter: parent.verticalCenter
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        text: "Mimic"
                        color: Ui.text
                        font.family: Ui.fontDisplay
                        font.pixelSize: 23
                        font.weight: 600
                    }
                    Text {
                        text: qsTr("简单、直觉的 3D 建模")
                        color: Ui.textMuted
                        font.family: Ui.fontFamily
                        font.pixelSize: 11
                    }
                }
            }

            Item { width: 1; height: 16 }

            Text {
                text: qsTr("欢迎使用 Mimic")
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: 26
                font.weight: 550
            }
            Item { width: 1; height: 5 }
            Text {
                width: parent.width
                text: qsTr("从一个空场景开始，或者先看看一只完整的宝箱怪。")
                color: Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            Item { width: 1; height: 18 }

            Row {
                width: parent.width
                spacing: 12

                // Blank scene
                Item {
                    id: blankTile
                    width: (parent.width - 12) / 2
                    height: 116
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: blankHover.hovered ? Ui.surfaceHover : Ui.surface
                        border.width: 1
                        border.color: blankHover.hovered ? Ui.alpha(Ui.accent, 0.55)
                                                         : Ui.alpha("#FFFFFF", 0.08)
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on border.color { ColorAnimation { duration: 100 } }
                    }
                    Column {
                        x: 15
                        y: 14
                        width: parent.width - 30
                        spacing: 6
                        Rectangle {
                            width: 30
                            height: 30
                            radius: 8
                            color: Ui.accentSoft
                            Icon {
                                anchors.centerIn: parent
                                name: "newFile"
                                size: 17
                                color: Ui.accentBright
                            }
                        }
                        Text {
                            text: qsTr("空白场景")
                            color: Ui.text
                            font.family: Ui.fontFamily
                            font.pixelSize: 14
                            font.weight: 550
                        }
                        Text {
                            width: parent.width
                            text: qsTr("添加基础体，从零开始")
                            color: Ui.textMuted
                            font.family: Ui.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    HoverHandler { id: blankHover }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.startBlank()
                    }
                }

                // Starter project
                Item {
                    id: exampleTile
                    width: (parent.width - 12) / 2
                    height: 116
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: exampleHover.hovered ? Ui.alpha(Ui.accentSoft, 0.62) : Ui.surface
                        border.width: 1
                        border.color: exampleHover.hovered ? Ui.accent : Ui.alpha(Ui.accent, 0.24)
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on border.color { ColorAnimation { duration: 100 } }
                    }
                    Column {
                        x: 15
                        y: 14
                        width: parent.width - 30
                        spacing: 6
                        Rectangle {
                            width: 30
                            height: 30
                            radius: 8
                            color: Ui.alpha(Ui.accent, 0.13)
                            BrandMark {
                                anchors.centerIn: parent
                                size: 26
                            }
                        }
                        Text {
                            text: qsTr("宝箱怪 · 示例")
                            color: Ui.accentBright
                            font.family: Ui.fontFamily
                            font.pixelSize: 14
                            font.weight: 550
                        }
                        Text {
                            width: parent.width
                            text: qsTr("9 个网格、材质与骨骼")
                            color: Ui.textMuted
                            font.family: Ui.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    HoverHandler { id: exampleHover }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openExample()
                    }
                }
            }

            Item { width: 1; height: 15 }

            Item {
                width: parent.width
                height: 28
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "folder"
                        size: 14
                        color: openHover.hovered ? Ui.text : Ui.textMuted
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("打开已有项目")
                        color: openHover.hovered ? Ui.text : Ui.textSecondary
                        font.family: Ui.fontFamily
                        font.pixelSize: 12
                    }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "arrowRight"
                        size: 12
                        color: openHover.hovered ? Ui.accent : Ui.textFaint
                    }
                }
                HoverHandler { id: openHover }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openProject()
                }
            }

            Item { width: 1; height: 14 }

            Rectangle {
                width: parent.width
                height: 1
                color: Ui.borderSoft
            }
            Item { width: 1; height: 13 }

            Item {
                width: parent.width
                height: 14
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Alt + 左键旋转  ·  中键平移  ·  右键推拉")
                    color: Ui.textFaint
                    font.family: Ui.monoFamily
                    font.pixelSize: 10
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "v" + Qt.application.version
                    color: Ui.textFaint
                    font.family: Ui.monoFamily
                    font.pixelSize: 10
                }
            }
        }
    }
}
