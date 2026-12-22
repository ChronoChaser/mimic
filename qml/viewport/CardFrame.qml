import QtQuick
import "../theme"

// Gives a viewport pane the theme's rounded card shape. A 3D view cannot be
// clipped to a radius, so the desk colour is drawn over its four corners.
Item {
    anchors.fill: parent
    visible: Ui.cards
    clip: true
    z: 200

    Rectangle {
        readonly property real cover: Ui.cardRadius
        anchors.fill: parent
        anchors.margins: -cover
        radius: Ui.cardRadius + cover
        color: "transparent"
        border.width: cover
        border.color: Ui.bg
    }
    Rectangle {
        anchors.fill: parent
        radius: Ui.cardRadius
        color: "transparent"
        border.width: 1
        border.color: Ui.borderSoft
    }
}
