import QtQuick
import QtQuick.Window
import "../theme"

Item {
    id: root
    property string text: ""
    property string placeholder: ""
    property bool readOnly: false
    property int textPixelSize: Ui.bodySize
    property color accentColor: Ui.accent
    signal edited(string text)

    implicitHeight: 30
    implicitWidth: 160

    function sync() {
        if (!input.activeFocus)
            input.text = root.text
    }

    onTextChanged: sync()
    Component.onCompleted: sync()

    Rectangle {
        anchors.fill: parent
        radius: Ui.corner(5)
        color: Ui.bgSoft
        border.width: 1
        border.color: input.activeFocus ? root.accentColor
                                        : (hover.hovered ? Ui.borderStrong : Ui.borderSoft)
        Behavior on border.color { ColorAnimation { duration: 90 } }
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 9
        anchors.rightMargin: 9
        verticalAlignment: TextInput.AlignVCenter
        color: root.readOnly ? Ui.textMuted : Ui.text
        selectionColor: Ui.alpha(Ui.accent, 0.5)
        selectedTextColor: Ui.text
        font.family: Ui.fontFamily
        font.pixelSize: root.textPixelSize
        readOnly: root.readOnly
        selectByMouse: true
        clip: true
        onActiveFocusChanged: {
            if (Window.window)
                Window.window.textEntryActive = activeFocus
            if (activeFocus)
                selectAll()
            else if (input.text !== root.text)
                root.edited(input.text)
        }
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                input.text = root.text
                input.focus = false
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (input.text !== root.text)
                    root.edited(input.text)
                input.focus = false
                event.accepted = true
            }
        }
    }

    Text {
        anchors.fill: input
        anchors.leftMargin: 0
        anchors.rightMargin: 0
        verticalAlignment: Text.AlignVCenter
        visible: !input.text && !input.activeFocus && root.placeholder !== ""
        text: root.placeholder
        color: Ui.inactive(Ui.textFaint)
        font.family: Ui.fontFamily
        font.pixelSize: root.textPixelSize
    }

    HoverHandler { id: hover }
}
