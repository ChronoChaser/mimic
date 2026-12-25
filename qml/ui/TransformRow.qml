import QtQuick
import "../js/theme.js" as Ui

Item {
    id: root
    property string label: ""
    property var values: [0, 0, 0]
    property int decimals: 3
    property real step: 0.05
    property real minimum: -1e9
    property real maximum: 1e9
    signal edited(int axis, real value)

    implicitHeight: 27

    Item {
        width: 30
        height: parent.height
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: Ui.bodySize
        }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 30
        anchors.right: parent.right
        spacing: 4
        NumberField {
            width: Math.floor((parent.width - 8) / 3)
            label: "X"
            labelColor: Ui.axisX
            focusColor: Ui.axisX
            decimals: root.decimals
            step: root.step
            minimum: root.minimum
            maximum: root.maximum
            value: root.values && root.values.length > 0 ? root.values[0] : 0
            enabled: root.enabled
            onEdited: function(value) { root.edited(0, value) }
        }
        NumberField {
            width: Math.floor((parent.width - 8) / 3)
            label: "Y"
            labelColor: Ui.axisY
            focusColor: Ui.axisY
            decimals: root.decimals
            step: root.step
            minimum: root.minimum
            maximum: root.maximum
            value: root.values && root.values.length > 1 ? root.values[1] : 0
            enabled: root.enabled
            onEdited: function(value) { root.edited(1, value) }
        }
        NumberField {
            width: Math.floor((parent.width - 8) / 3)
            label: "Z"
            labelColor: Ui.axisZ
            focusColor: Ui.axisZ
            decimals: root.decimals
            step: root.step
            minimum: root.minimum
            maximum: root.maximum
            value: root.values && root.values.length > 2 ? root.values[2] : 0
            enabled: root.enabled
            onEdited: function(value) { root.edited(2, value) }
        }
    }
}
