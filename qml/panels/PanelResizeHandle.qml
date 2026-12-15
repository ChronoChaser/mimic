import QtQuick
import "../js/theme.js" as Ui

Item {
    id: root
    signal resizeStarted(real globalX)
    signal resizeMoved(real globalX)
    signal resizeFinished()

    implicitWidth: 6
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 2
        height: parent.height
        color: mouse.containsMouse ? Ui.accent : Ui.borderSoft
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SplitHCursor
        onPressed: function(pointer) {
            var p = mapToGlobal(pointer.x, pointer.y)
            root.resizeStarted(p.x)
        }
        onPositionChanged: function(pointer) {
            if (!pressed)
                return
            var p = mapToGlobal(pointer.x, pointer.y)
            root.resizeMoved(p.x)
        }
        onReleased: root.resizeFinished()
        onCanceled: root.resizeFinished()
    }
}
