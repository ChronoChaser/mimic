import QtQuick
import "../ui"
import "../theme"

// Drag handle used by the left/right inspector panels. A small movement starts
// a dock drag; a double click toggles floating and docking.
Item {
    id: root
    property bool floating: false
    signal dragStarted(real globalX, real globalY)
    signal dragMoved(real globalX, real globalY)
    signal dragFinished(real globalX, real globalY)
    signal doubleClicked()

    implicitWidth: 18
    implicitHeight: 43

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: Ui.corner(5)
        color: mouse.containsMouse ? Ui.headerHover : "transparent"
    }

    Column {
        anchors.centerIn: parent
        spacing: 3
        Repeater {
            model: 3
            Row {
                spacing: 4
                Repeater {
                    model: 2
                    Rectangle {
                        width: 2
                        height: 2
                        radius: 1
                        color: Ui.onHeader(Ui.textMuted)
                    }
                }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeAllCursor
        property bool dragging: false
        property real pressX: 0
        property real pressY: 0

        onEntered: {
            tipTimer.restart()
        }
        onExited: {
            tipTimer.stop()
            tip.close()
        }
        onPressed: function(pointer) {
            var p = mapToGlobal(pointer.x, pointer.y)
            pressX = p.x
            pressY = p.y
            dragging = false
        }
        onPositionChanged: function(pointer) {
            if (!pressed)
                return
            var p = mapToGlobal(pointer.x, pointer.y)
            if (!dragging
                    && Math.abs(p.x - pressX) + Math.abs(p.y - pressY) > 4) {
                dragging = true
                root.dragStarted(p.x, p.y)
            }
            if (dragging)
                root.dragMoved(p.x, p.y)
        }
        onReleased: function(pointer) {
            if (!dragging)
                return
            var p = mapToGlobal(pointer.x, pointer.y)
            dragging = false
            root.dragFinished(p.x, p.y)
        }
        onCanceled: {
            if (!dragging)
                return
            dragging = false
            root.dragFinished(pressX, pressY)
        }
        onDoubleClicked: root.doubleClicked()
    }

    Timer {
        id: tipTimer
        interval: 500
        onTriggered: if (mouse.containsMouse && !mouse.dragging) tip.open()
    }

    TipPopup {
        id: tip
        target: root
        text: root.floating ? qsTr("拖动停靠 · 双击停靠面板")
                             : qsTr("拖动停靠 · 双击浮动面板")
        side: "bottom"
    }
}
