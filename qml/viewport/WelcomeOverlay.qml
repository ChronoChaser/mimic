import QtQuick
import QtQuick.Controls
import "../ui"
import "../theme"

// The first thing a new user sees. The scene behind it is intentionally empty;
// the chest scene is offered here as a self-contained example project rather
// than being loaded automatically.
Item {
    id: root
    property bool animationMode: false
    property bool active: false
    property var recentFiles: []
    property var actions: [
        {key:"new", icon:"newFile", label:animationMode ? qsTr("从 Mimic 场景新建") : qsTr("空白场景")},
        {key:"open", icon:"folder", label:qsTr("打开已有项目")},
        {key:"example", icon:"spark", label:qsTr("Mimi & Mimic · 示例")}
    ]
    signal openRecent(string path)
    signal startBlank()
    signal openExample()
    signal openProject()

    visible: active
    z: 100

    Rectangle {
        anchors.fill: parent
        color: Ui.alpha(Ui.scrim, 0.58)
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.max(0, Math.min(654, root.width - 32))
        height: content.implicitHeight + 54
        radius: Ui.corner(16)
        color: Ui.alpha(Ui.surfaceRaised, 0.97)
        border.width: 1
        border.color: Ui.hairlineAt(0.10)

        Rectangle {
            visible: !Ui.cards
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

            Column {
                spacing: 2
                BrandLogo {
                    width: 158
                    height: 43
                }
                Text {
                    text: root.animationMode ? qsTr("3D 动画编辑") : qsTr("轻量 3D 建模")
                    color: Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.bodySize
                }
            }

            Item { width: 1; height: 16 }

            Text {
                text: root.animationMode ? qsTr("欢迎使用 Whack") : qsTr("欢迎使用 Mimic")
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: Ui.displaySize
                font.weight: Ui.headingWeight
            }

            Item { width: 1; height: 18 }

            Row {
                id: choices
                width: parent.width
                spacing: 10
                Repeater {
                    model: root.actions
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        objectName: "welcome-" + modelData.key
                        width: (choices.width - (root.actions.length-1)*choices.spacing) / root.actions.length
                        height: 96
                        radius: Ui.corner(10)
                        color: tileHover.hovered ? Ui.surfaceHover : Ui.surface
                        border.color: tileHover.hovered ? Ui.accent : Ui.borderStrong
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Rectangle {
                            x: 12; y: 12; width: 30; height: 30; radius: Ui.corner(8)
                            color: Ui.accentSoft
                            Icon {
                                anchors.centerIn: parent
                                name: tile.modelData.icon
                                size: 17; color: Ui.accentBright
                            }
                        }
                        Text {
                            x: 12; y: 44; width: parent.width - 24; height: 46
                            verticalAlignment: Text.AlignVCenter
                            text: tile.modelData.label
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: Ui.text
                            font.family: Ui.fontFamily
                            font.pixelSize: Ui.headingSize
                            font.weight: Ui.headingWeight
                        }
                        HoverHandler { id: tileHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (tile.modelData.key==="new") root.startBlank()
                                else if (tile.modelData.key==="open") root.openProject()
                                else root.openExample()
                            }
                        }
                    }
                }
            }
            Column {
                width: parent.width
                visible: root.recentFiles.length > 0
                Item { width:1; height:14 }
                SectionHeader { width:parent.width; title:qsTr("最近使用的项目") }
                ListView {
                    id: recent
                    objectName: "recentList"
                    width: parent.width
                    height: Math.min(6*42,count*42,Math.max(42,root.height-400))
                    model: root.recentFiles
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Rectangle {
                        required property string modelData
                        required property int index
                        width: recent.width - (recent.contentHeight>recent.height ? 12 : 0)
                        height: 42
                        radius: Ui.corner(5)
                        color: over.hovered ? Ui.surfaceHover : index%2 ? "transparent" : Ui.surface
                        Icon { x:10; anchors.verticalCenter:parent.verticalCenter; name:"file"; color:Ui.accentBright }
                        Column {
                            x: 38; width:parent.width-50; anchors.verticalCenter:parent.verticalCenter
                            Text {
                                width:parent.width; text:modelData.split(/[\\/]/).pop()
                                textFormat:Text.PlainText; elide:Text.ElideMiddle
                                color:Ui.text; font.pixelSize:Ui.bodySize; font.weight:Ui.actionWeight
                            }
                            Text {
                                width:parent.width; text:modelData; textFormat:Text.PlainText
                                elide:Text.ElideMiddle; color:Ui.textMuted; font.pixelSize:Ui.captionSize
                            }
                        }
                        HoverHandler { id: over }
                        MouseArea {
                            anchors.fill:parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openRecent(modelData)
                        }
                    }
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
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "v" + Qt.application.version
                    color: Ui.textFaint
                    font.family: Ui.monoFamily
                    font.pixelSize: Ui.captionSize
                }
            }
        }
    }
}
