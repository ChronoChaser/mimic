import QtQuick
import QtQuick.Window
import "../theme"
import "../js/math3d.js" as M

// A compact numeric field in the spirit of Maya's channel box. Enter or focus
// loss commits; Esc reverts. Arrow keys step, mouse wheel nudges.
Item {
    id: root
    property string label: ""
    property color labelColor: Ui.textMuted
    property real value: 0
    property real step: 0.01
    property real minimum: -1e9
    property real maximum: 1e9
    property int decimals: 3
    property color borderColor: Ui.borderSoft
    property color focusColor: Ui.accent
    signal edited(real value)

    implicitWidth: 82
    implicitHeight: 27
    opacity: enabled ? 1 : 0.38

    function formatted() {
        if (Math.abs(value) < Math.pow(10, -decimals) * 0.55)
            return "0"
        return Number(value).toFixed(decimals).replace(/\.?0+$/, "")
    }

    function sync() {
        if (!input.activeFocus)
            input.text = formatted()
    }

    function commit() {
        var parsed = Number(String(input.text).replace(",", "."))
        if (isNaN(parsed)) {
            sync()
            return
        }
        parsed = Math.max(root.minimum, Math.min(root.maximum, parsed))
        if (Math.abs(parsed - root.value) > 1e-9)
            root.edited(parsed)
        else
            sync()
    }

    onValueChanged: sync()
    Component.onCompleted: sync()

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Ui.corner(5)
        color: input.activeFocus ? Ui.surfaceHigh : Ui.bgSoft
        border.width: 1
        border.color: input.activeFocus ? root.focusColor
                                        : (mouse.containsMouse ? Ui.borderStrong : root.borderColor)
        Behavior on border.color { ColorAnimation { duration: 90 } }
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 7
        spacing: 5

        Item {
            id: axisLabelWrap
            width: root.label !== "" ? 10 : 0
            height: parent.height
            Text {
                id: axisLabel
                anchors.centerIn: parent
                text: root.label
                color: root.enabled ? root.labelColor : Ui.inactive(Ui.textFaint)
                font.family: Ui.monoFamily
                font.pixelSize: Ui.bodySize
                font.weight: Ui.headingWeight
            }
        }

        TextInput {
            id: input
            width: parent.width - axisLabelWrap.width - (root.label !== "" ? parent.spacing : 0)
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            color: root.enabled ? Ui.text : Ui.textMuted
            selectionColor: Ui.alpha(Ui.accent, 0.5)
            selectedTextColor: Ui.text
            font.family: Ui.monoFamily
            font.pixelSize: Ui.bodySize
            readOnly: !root.enabled
            selectByMouse: true
            inputMethodHints: Qt.ImhFormattedNumbersOnly
            clip: true
            onEditingFinished: root.commit()
            onActiveFocusChanged: {
                if (!activeFocus) {
                    root.commit()
                    if (Window.window)
                        Window.window.textEntryActive = false
                } else {
                    selectAll()
                    if (Window.window)
                        Window.window.textEntryActive = true
                }
            }
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                    input.text = root.formatted()
                    input.focus = false
                    event.accepted = true
                } else if (event.key === Qt.Key_Up) {
                    root.edited(Math.min(root.maximum, root.value + root.step))
                    event.accepted = true
                } else if (event.key === Qt.Key_Down) {
                    root.edited(Math.max(root.minimum, root.value - root.step))
                    event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.commit()
                    input.focus = false
                    event.accepted = true
                }
            }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse
                onWheel: function(event) {
                    if (!root.enabled)
                        return
                    var direction = event.angleDelta.y > 0 ? 1 : -1
                    var factor = (event.modifiers & Qt.ShiftModifier) ? 0.1 : 1.0
                    root.edited(Math.max(root.minimum,
                                         Math.min(root.maximum,
                                                  root.value + direction * root.step * factor)))
                    event.accepted = true
                }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        cursorShape: input.activeFocus ? Qt.IBeamCursor : Qt.PointingHandCursor
    }
}
