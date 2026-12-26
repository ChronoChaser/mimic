import QtQuick
import "../theme"

Item {
    id: root
    property var model: []
    property int currentIndex: 0
    property int segmentHeight: 26
    property bool accent: true
    signal activated(int index)

    implicitHeight: segmentHeight
    implicitWidth: row.implicitWidth + 6

    Rectangle {
        anchors.fill: parent
        radius: Ui.pill(6)
        color: Ui.trackFill
        border.width: 1
        border.color: Ui.borderSoft
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: root.model
            delegate: Item {
                width: Math.max(46, label.implicitWidth + 20)
                height: root.segmentHeight - 6
                Rectangle {
                    anchors.fill: parent
                    radius: Ui.pill(4)
                    color: root.currentIndex === index
                           ? (root.accent ? Ui.accentSoft : Ui.surfaceHigh) : "transparent"
                    border.width: root.currentIndex === index ? Ui.chosenBorder : 0
                    border.color: Ui.alpha(Ui.accent, 0.3)
                }
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: modelData.label
                    color: root.currentIndex === index ? Ui.accentBright : Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.bodySize
                    font.weight: root.currentIndex === index ? Ui.actionWeight : Ui.bodyWeight
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activated(index)
                }
            }
        }
    }
}
