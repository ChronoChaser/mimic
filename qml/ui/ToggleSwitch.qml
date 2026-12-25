import QtQuick
import "../js/theme.js" as Ui

Item {
    id: root
    property bool checked: false
    property string label: ""
    property string description: ""
    signal toggled(bool checked)

    implicitWidth: 200
    implicitHeight: 26
    opacity: enabled ? 1 : 0.38

    Text {
        id: labelText
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Ui.textSecondary
        font.family: Ui.fontFamily
        font.pixelSize: Ui.bodySize
    }

    Rectangle {
        id: track
        width: 32
        height: 18
        radius: 9
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        color: root.checked ? Ui.accent : Ui.surfaceHigh
        border.width: 1
        border.color: root.checked ? Ui.accentDeep : Ui.borderStrong
        Behavior on color { ColorAnimation { duration: 110 } }

        Rectangle {
            width: 12
            height: 12
            radius: 6
            y: 2
            x: root.checked ? track.width - width - 3 : 3
            color: root.checked ? Ui.inverseText : Ui.textSecondary
            Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}
