import QtQuick
import "../js/theme.js" as Ui

Item {
    id: wheel
    property real dx: 0
    property real dy: 0
    readonly property var modes: ["bone", "annotation", "edge", "object", "vertex", "face"]
    readonly property int sector: dx*dx + dy*dy < 144 ? -1
        : (Math.round(Math.atan2(dy,dx)*3/Math.PI)+6)%6
    readonly property string choice: sector < 0 ? "" : modes[sector]
    visible: sector >= 0
    z: 40

    Rectangle {
        anchors.centerIn: parent
        width: 10; height: 10; radius: 5
        color: Ui.accent
    }
    Repeater {
        model: [qsTr("骨骼"),qsTr("注记"),qsTr("边"),qsTr("对象"),qsTr("顶点"),qsTr("面")]
        delegate: Rectangle {
            width: 60; height: 28; radius: 7
            x: Math.cos(index*Math.PI/3)*78-width/2
            y: Math.sin(index*Math.PI/3)*62-height/2
            color: index === wheel.sector ? Ui.accent : Ui.surfaceRaised
            border.color: index === wheel.sector ? Ui.accent : Ui.borderStrong
            Text {
                anchors.centerIn: parent
                text: modelData
                font.pixelSize: Ui.bodySize
                color: index === wheel.sector ? Ui.inverseText : Ui.text
            }
        }
    }
}
