import QtQuick
import "../js/theme.js" as Ui

Item {
    id: root
    property string text: ""
    property string level: "info"
    property bool shown: false
    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    width: Math.min(520, Math.max(160, toastText.implicitWidth + 54))
    height: 36
    opacity: shown ? 1 : 0
    visible: opacity > 0.01
    z: 900

    Behavior on opacity { NumberAnimation { duration: 150 } }

    function show(message, kind) {
        if (!message)
            return
        text = message
        level = kind || "info"
        shown = true
        hideTimer.restart()
    }

    function hide() {
        shown = false
    }

    Timer {
        id: hideTimer
        interval: 2600
        onTriggered: root.hide()
    }

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Ui.alpha(Ui.surfaceHigh, 0.97)
        border.width: 1
        border.color: root.level === "error" || root.level === "warning"
                         ? Ui.alpha(Ui.danger, 0.55)
                         : Ui.alpha("#FFFFFF", 0.1)
    }

    Icon {
        id: statusIcon
        anchors.left: parent.left
        anchors.leftMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        size: 15
        name: root.level === "success" ? "check"
              : root.level === "error" || root.level === "warning" ? "warning" : "info"
        color: root.level === "success" ? Ui.success
               : root.level === "error" || root.level === "warning" ? Ui.danger : Ui.info
    }

    Text {
        id: toastText
        anchors.left: statusIcon.right
        anchors.leftMargin: 9
        anchors.right: parent.right
        anchors.rightMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: Ui.text
        font.family: Ui.fontFamily
        font.pixelSize: Ui.bodySize
        elide: Text.ElideRight
    }
}
