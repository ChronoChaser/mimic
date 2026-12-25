import QtQuick
import "../js/theme.js" as Ui

Item {
    id: root
    property string label: ""
    property real value: 0
    property real from: 0
    property real to: 1
    property string valueText: value.toFixed(3)
    property color accentColor: Ui.accent
    property bool dragging: trackMouse.pressed
    signal edited(real value)
    signal editStarted()
    signal editFinished()

    implicitHeight: 40
    implicitWidth: 200
    opacity: enabled ? 1 : 0.4

    function _valueAt(px) {
        var t = Math.max(0, Math.min(1, px / Math.max(1, track.width)))
        return root.from + t * (root.to - root.from)
    }

    Text {
        id: title
        anchors.left: parent.left
        anchors.top: parent.top
        text: root.label
        color: Ui.textSecondary
        font.family: Ui.fontFamily
        font.pixelSize: Ui.bodySize
    }

    Text {
        anchors.right: parent.right
        anchors.top: parent.top
        text: root.valueText
        color: root.dragging ? Ui.accentBright : Ui.textMuted
        font.family: Ui.monoFamily
        font.pixelSize: Ui.bodySize
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 9
        height: 4
        radius: 2
        color: Ui.surfaceHigh

        Rectangle {
            width: Math.max(0, Math.min(1, (root.value - root.from) / Math.max(0.00001,
                                                   root.to - root.from))) * parent.width
            height: parent.height
            radius: 2
            color: root.accentColor
        }

        Rectangle {
            width: 11
            height: 11
            radius: 5.5
            x: Math.max(0, Math.min(track.width - width,
                     (root.value - root.from) / Math.max(0.00001, root.to - root.from)
                     * track.width - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            color: trackMouse.pressed ? Ui.accentBright : Ui.text
            border.width: 2
            border.color: root.accentColor
        }

        MouseArea {
            id: trackMouse
            anchors.fill: parent
            anchors.margins: -7
            enabled: root.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: function(mouse) {
                root.editStarted()
                root.edited(root._valueAt(mouse.x - 7))
            }
            onPositionChanged: function(mouse) {
                if (pressed)
                    root.edited(root._valueAt(mouse.x - 7))
            }
            onReleased: root.editFinished()
            onCanceled: root.editFinished()
        }
    }
}
