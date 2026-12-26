import QtQuick
import "../theme"

// Translucent drop targets shown while a panel header is dragged. The three
// zones mirror the host layout: left dock, floating, right dock.
Item {
    id: root
    property string target: ""
    visible: false
    z: 80

    Rectangle {
        anchors.fill: parent
        color: Ui.alpha(Ui.bg, 0.55)
    }

    Rectangle {
        x: 0
        y: 0
        width: parent.width * 0.28
        height: parent.height
        radius: Ui.cardRadius
        color: root.target === "left" ? Ui.alpha(Ui.accent, Ui.cards ? 0.12 : 0.24)
                                      : Ui.alpha(Ui.surfaceRaised, 0.72)
        border.width: 1
        border.color: root.target === "left" ? Ui.accent : Ui.borderSoft
        Text {
            anchors.centerIn: parent
            text: qsTr("停靠到左侧")
            color: root.target === "left" ? Ui.accentBright : Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: Ui.headingSize
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: parent.width * 0.4
        height: 86
        radius: Ui.corner(10)
        color: root.target === "float" ? Ui.alpha(Ui.accent, Ui.cards ? 0.12 : 0.22)
                                       : Ui.alpha(Ui.surfaceRaised, 0.72)
        border.width: 1
        border.color: root.target === "float" ? Ui.accent : Ui.borderSoft
        Text {
            anchors.centerIn: parent
            text: qsTr("浮动窗口")
            color: root.target === "float" ? Ui.accentBright : Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: Ui.headingSize
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width * 0.28
        radius: Ui.cardRadius
        color: root.target === "right" ? Ui.alpha(Ui.accent, Ui.cards ? 0.12 : 0.24)
                                       : Ui.alpha(Ui.surfaceRaised, 0.72)
        border.width: 1
        border.color: root.target === "right" ? Ui.accent : Ui.borderSoft
        Text {
            anchors.centerIn: parent
            text: qsTr("停靠到右侧")
            color: root.target === "right" ? Ui.accentBright : Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: Ui.headingSize
        }
    }
}
