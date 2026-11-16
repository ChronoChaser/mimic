import QtQuick
import "../js/theme.js" as Ui

Item {
    id: root
    property string title: ""
    property string hint: ""
    property bool line: false
    implicitHeight: 25

    Text {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        text: root.title
        color: Ui.textMuted
        font.family: Ui.fontFamily
        font.pixelSize: 10
        font.letterSpacing: 0.7
        font.capitalization: Font.AllUppercase
    }

    Text {
        visible: root.hint !== ""
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        text: root.hint
        color: Ui.textFaint
        font.family: Ui.monoFamily
        font.pixelSize: 10
    }

    Rectangle {
        visible: root.line
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Ui.borderSoft
    }
}
