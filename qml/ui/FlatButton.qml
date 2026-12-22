import QtQuick
import "../theme"

Item {
    id: root
    property string text: ""
    property string icon: ""
    property bool active: false
    property bool accent: false
    property bool danger: false
    property bool compact: false
    property bool tool: false      // current mode or tool, not just switched on
    property int horizontalPadding: compact ? 9 : 12
    property int buttonHeight: compact ? 26 : 30
    property color baseColor: Ui.textSecondary
    property string tooltip: ""
    property string tipSide: "bottom"
    signal clicked()

    implicitWidth: Math.ceil(content.implicitWidth + horizontalPadding * 2)
    implicitHeight: buttonHeight
    opacity: enabled ? 1 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: Ui.pill(6)
        color: {
            if (root.accent)
                return mouse.containsMouse ? Ui.primaryBright : Ui.primary
            if (root.active)
                return root.tool ? Ui.toolFill : Ui.accentSoft
            if (root.danger && mouse.containsMouse)
                return Ui.alpha(Ui.danger, 0.12)
            return mouse.containsMouse ? Ui.surfaceHover : Ui.buttonFill
        }
        border.width: root.active && !root.accent ? Ui.chosenBorder : 0
        border.color: Ui.alpha(Ui.accent, 0.34)
        Behavior on color { ColorAnimation { duration: 90 } }
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 6
        Icon {
            visible: root.icon !== ""
            name: root.icon
            size: root.compact ? 14 : 15
            color: root.accent ? Ui.inverseText
                               : root.danger ? Ui.danger
                               : (root.active ? (root.tool ? Ui.toolInk : Ui.accentBright)
                                              : (mouse.containsMouse ? Ui.text : root.baseColor))
        }
        Text {
            text: root.text
            color: root.accent ? Ui.inverseText
                               : root.danger ? Ui.danger
                               : (root.active ? (root.tool ? Ui.toolInk : Ui.accentBright)
                                              : (mouse.containsMouse ? Ui.text : root.baseColor))
            font.family: Ui.fontFamily
            font.pixelSize: root.compact ? 11.5 : 12
            font.weight: 500
        }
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
        onEntered: if (root.tooltip) tipTimer.restart()
        onExited: {
            tipTimer.stop()
            tip.close()
        }
    }

    Timer {
        id: tipTimer
        interval: 500
        onTriggered: if (mouse.containsMouse && root.tooltip) tip.open()
    }

    TipPopup {
        id: tip
        text: root.tooltip
        target: root
        side: root.tipSide
    }
}
