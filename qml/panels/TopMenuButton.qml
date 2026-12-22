import QtQuick
import "../theme"

// Top-bar text menu button. The label is positioned from a shared baseline so
// it lines up with the brand, status pills and icon controls.
Item {
    id: root
    property string text: ""
    property real baselineY: 30
    property color baseColor: Ui.textSecondary
    property bool active: false
    signal clicked()

    implicitWidth: label.implicitWidth + 20
    implicitHeight: 50
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        x: 0
        y: Math.round((root.height - 30) / 2)
        width: root.width
        height: 30
        radius: Ui.pill(6)
        color: root.active ? Ui.accentSoft
                           : (mouse.containsMouse ? Ui.headerHover : "transparent")
    }

    Text {
        id: label
        x: 10
        y: root.baselineY - baselineOffset
        text: root.text
        color: Ui.onHeader(mouse.containsMouse || root.active ? Ui.text : root.baseColor)
        font.family: Ui.fontFamily
        font.pixelSize: 12
        font.weight: 500
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
