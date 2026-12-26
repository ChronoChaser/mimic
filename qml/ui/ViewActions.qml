import QtQuick

Row {
    id: actions
    required property var editor
    spacing: 2
    IconButton {
        icon: "grid"
        tooltip: qsTr("地面网格")
        active: actions.editor.showGrid
        onClicked: actions.editor.showGrid = !actions.editor.showGrid
    }
    IconButton {
        icon: "focus"
        tooltip: qsTr("聚焦所选 (F)")
        onClicked: actions.editor.frameSelection()
    }
    IconButton {
        icon: "frame"
        tooltip: qsTr("显示全部 (A)")
        onClicked: actions.editor.frameAll()
    }
}
