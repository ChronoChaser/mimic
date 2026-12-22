import QtQuick
import "../ui"
import "../theme"

Rectangle {
    id: root
    property var editor
    color: Ui.barFill
    component Divider: Rectangle {
        width: 1; height: 18; color: Ui.border
        anchors.verticalCenter: parent.verticalCenter
    }
    Row {
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        IconButton {
            icon: "undo"; buttonSize: 28
            tooltip: qsTr("撤销 %1 (Ctrl+Z)").arg(root.editor ? root.editor.undoLabel : "")
            enabled: !!root.editor && !!root.editor.undoStack.length && !root.editor.transactionActive
            onClicked: root.editor.undo()
        }
        IconButton {
            icon: "redo"; buttonSize: 28
            tooltip: qsTr("重做 %1 (Ctrl+Shift+Z)").arg(root.editor ? root.editor.redoLabel : "")
            enabled: !!root.editor && !!root.editor.redoStack.length && !root.editor.transactionActive
            onClicked: root.editor.redo()
        }
        Divider {}
        Repeater {
            model: [["object","cube",qsTr("对象"),"F8"], ["vertex","vertex",qsTr("顶点"),"F9"],
                    ["edge","edge",qsTr("边"),"F10"], ["face","face",qsTr("面"),"F11"],
                    ["bone","bone",qsTr("骨骼"),""]]
            delegate: FlatButton {
                icon: modelData[1]
                text: modelData[2]
                tooltip: modelData[3]
                tool: true
                active: root.editor && root.editor.selectionMode === modelData[0]
                onClicked: root.editor.setSelectionMode(modelData[0])
            }
        }
        Divider {}
        FlatButton {
            icon: "orbit"
            text: active ? qsTr("局部") : qsTr("世界")
            tooltip: qsTr("切换世界轴与活动对象局部轴")
            active: root.editor && root.editor.localAxes
            onClicked: root.editor.localAxes = !root.editor.localAxes
        }
        FlatButton {
            icon: "magnet"; text: qsTr("吸附")
            active: root.editor && root.editor.snapEnabled
            onClicked: root.editor.snapEnabled = !root.editor.snapEnabled
        }
        FlatButton {
            icon: "focus"; text: qsTr("选择中心")
            tooltip: qsTr("多选时以选择中心为变换枢轴")
            enabled: root.editor && root.editor.selectionMode === "object"
            active: root.editor && root.editor.centerPivot
            onClicked: root.editor.centerPivot = !root.editor.centerPivot
        }
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        visible: root.editor && root.editor.componentMode && !root.editor.faceCreateActive
        FlatButton {
            icon: "extrude"; text: qsTr("挤出所选"); tooltip: "Ctrl+E"
            enabled: !!root.editor && (root.editor.selectedFaces.length || root.editor.selectedEdges.length)
            onClicked: root.editor.extrudeSelectedComponents()
        }
        FlatButton {
            icon: "merge"; text: qsTr("合并"); tooltip: "M"
            enabled: root.editor && root.editor.selectedVertices.length >= 2
            onClicked: root.editor.mergeSelectedVertices()
        }
        FlatButton {
            icon: "trash"; text: qsTr("删除"); tooltip: "Del"; danger: true
            enabled: !!root.editor && (root.editor.selectedVertices.length || root.editor.selectedEdges.length || root.editor.selectedFaces.length)
            onClicked: root.editor.deleteSelectedComponents()
        }
    }
}
