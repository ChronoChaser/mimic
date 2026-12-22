import QtQuick
import "../theme"

Item {
    id: root
    property string icon: "cube"
    property string tooltip: ""
    property string tipSide: "bottom"
    property bool active: false
    property bool accent: false
    property bool subtle: false
    property bool tool: false      // tool rail: the current tool, ringed in some themes
    property bool onHeader: false  // sits on a panel header
    property int buttonSize: 30
    property int iconSize: 17
    property color baseColor: Ui.textSecondary
    property color activeColor: Ui.accent
    signal clicked()

    implicitWidth: buttonSize
    implicitHeight: buttonSize
    opacity: enabled ? 1.0 : 0.35

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Ui.pill(6)
        color: {
            if (root.active)
                return root.accent ? Ui.accent : root.tool ? Ui.toolFill : Ui.accentSoft
            if (mouse.containsMouse)
                return root.onHeader ? Ui.headerHover : Ui.surfaceHover
            return root.subtle ? "transparent" : "transparent"
        }
        border.width: root.active && !root.accent ? Ui.chosenBorder : root.tool ? Ui.toolRing : 0
        border.color: root.active ? Ui.alpha(Ui.accent, 0.38) : Ui.border
        Behavior on color { ColorAnimation { duration: 90 } }
    }

    Icon {
        anchors.centerIn: parent
        name: root.icon
        size: root.iconSize
        color: root.active
               ? (root.accent ? Ui.inverseText : root.tool ? Ui.toolInk : Ui.accentBright)
               : root.onHeader ? Ui.onHeader(mouse.containsMouse ? Ui.text : root.baseColor)
               : (mouse.containsMouse ? Ui.text : root.baseColor)
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            tipTimer.stop()
            tip.close()
            root.clicked()
        }
        onEntered: tipTimer.restart()
        onExited: {
            tipTimer.stop()
            tip.close()
        }
    }

    Timer {
        id: tipTimer
        interval: 430
        repeat: false
        onTriggered: {
            if (root.tooltip.length > 0 && mouse.containsMouse)
                tip.open()
        }
    }

    TipPopup {
        id: tip
        text: root.tooltip
        target: root
        side: root.tipSide
    }
}
