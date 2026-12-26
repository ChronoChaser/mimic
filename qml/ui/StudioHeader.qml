import QtQuick
import "../theme"

Rectangle {
    id: bar
    required property string documentTitle
    required property bool modified
    property bool canSave: true
    required property var server
    required property int port
    required property bool canUndo
    required property bool canRedo
    property alias menus: menuRow.data
    property alias accessories: accessoryRow.data
    signal openRequested()
    signal saveRequested()
    signal undoRequested()
    signal redoRequested()
    signal notify(string message, string level)

    function showConnection() { connection.showDetails() }

    implicitHeight: Ui.topBarHeight
    color: Ui.barFill
    Rectangle { width: parent.width; height: 1; anchors.bottom: parent.bottom; color: Ui.barLine }

    Row {
        id: left
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        BrandLogo { width: 112; height: 31; anchors.verticalCenter: parent.verticalCenter }
        Row { id: menuRow; spacing: Ui.cards ? 6 : 2; anchors.verticalCenter: parent.verticalCenter }
        Rectangle { width: 1; height: 18; color: Ui.border; anchors.verticalCenter: parent.verticalCenter }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            IconButton { icon: "folder"; tooltip: qsTr("打开 (Ctrl+O)"); onClicked: bar.openRequested() }
            IconButton { icon: "save"; enabled: bar.canSave; tooltip: qsTr("保存 (Ctrl+S)"); onClicked: bar.saveRequested() }
            IconButton { icon: "undo"; tooltip: qsTr("撤销 (Ctrl+Z)"); enabled: bar.canUndo; onClicked: bar.undoRequested() }
            IconButton { icon: "redo"; tooltip: qsTr("重做 (Ctrl+Shift+Z)"); enabled: bar.canRedo; onClicked: bar.redoRequested() }
        }
    }

    Row {
        anchors.centerIn: parent
        spacing: 7
        Text {
            text: bar.documentTitle
            color: Ui.text
            font.family: Ui.fontFamily
            font.pixelSize: Ui.headingSize
            font.weight: Ui.headingWeight
            width: Math.min(implicitWidth, Math.max(0, bar.width - 2*Math.max(left.x+left.width,right.width+16) - 54))
            elide: Text.ElideMiddle
        }
        Rectangle {
            visible: bar.modified
            width: 6; height: 6; radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: Ui.primary
        }
    }

    Row {
        id: right
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        Row { id: accessoryRow; anchors.verticalCenter: parent.verticalCenter }
        McpButton {
            id: connection
            objectName: "mcpButton"
            mcp: bar.server
            mcpPort: bar.port
            onNotify: function(message,level) { bar.notify(message,level) }
        }
    }
}
