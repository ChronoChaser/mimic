import QtQuick
import "../../ui"
import "../../js/theme.js" as Ui

Item {
    id: root
    property var editor: null
    width: parent ? parent.width : 278
    implicitHeight: content.implicitHeight

    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    readonly property var obj: editor && editor.activeObjectData && editor.activeObjectData.mesh ? editor.activeObjectData : null
    readonly property int uniqueVertCount: { rev; return obj ? obj.mesh.uniqueToVertices.length : 0 }
    readonly property int faceCount: { rev; return obj ? obj.mesh.faces.length : 0 }
    readonly property string activeTool: editor ? editor.activeTopologyTool : ""
    readonly property bool loopActive: activeTool === "loopcut"
    readonly property string toolLabel: editor && activeTool !== ""
                                        ? editor.topologyToolLabel(activeTool) : ""

    Column {
        id: content
        width: parent.width
        spacing: 12

        SectionHeader {
            width: parent.width
            title: qsTr("网格编辑")
            hint: root.obj ? qsTr("%1 顶点 · %2 面")
                             .arg(root.uniqueVertCount).arg(root.faceCount) : ""
            line: true
        }

        Text {
            visible: !!root.obj
            width: parent.width
            text: root.obj ? root.obj.name : ""
            color: Ui.text
            font.family: Ui.fontFamily
            font.pixelSize: Ui.headingSize
            font.weight: Ui.headingWeight
            elide: Text.ElideRight
        }

        Rectangle {
            visible: !!root.obj
            width: parent.width
            height: 1
            color: Ui.borderSoft
        }

        SectionHeader {
            visible: !!root.obj
            width: parent.width
            title: qsTr("已选")
            hint: !root.editor ? "" : root.editor.selectionMode === "face" ? qsTr("面")
                  : root.editor.selectionMode === "edge" ? qsTr("边")
                  : root.editor.selectionMode === "vertex" ? qsTr("顶点") : qsTr("对象")
            line: true
        }

        Text {
            visible: !!root.obj
            width: parent.width
            text: qsTr("顶点 %1  ·  边 %2  ·  面 %3")
                  .arg(root.editor.selectedVertices.length).arg(root.editor.selectedEdges.length).arg(root.editor.selectedFaces.length)
            color: Ui.textMuted
            font.family: Ui.monoFamily
            font.pixelSize: Ui.captionSize
        }


        SectionHeader {
            visible: !!root.activeTool
            width: parent.width
            title: qsTr("工具选项")
            hint: root.activeTool !== "" ? root.toolLabel : qsTr("未选择")
            line: true
        }

        FlatButton {
            visible: root.loopActive
            text: active ? qsTr("固定切入位置") : qsTr("切入位置跟随鼠标")
            active: root.editor && root.editor.fixedCutOffset
            onClicked: root.editor.fixedCutOffset = !root.editor.fixedCutOffset
        }
        SliderField {
            visible: root.loopActive && root.editor && root.editor.fixedCutOffset
            width: parent.width
            label: qsTr("切入位置")
            value: root.editor ? root.editor.cutFraction : 0.5
            from: 0.02
            to: 0.98
            valueText: (root.editor ? Math.round(root.editor.cutFraction * 100) : 50) + "%"
            onEdited: function(value) { root.editor.cutFraction = value }
        }

    }
}
