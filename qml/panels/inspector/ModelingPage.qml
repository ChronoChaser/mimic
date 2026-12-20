import QtQuick
import "../../ui"
import "../../js/theme.js" as Ui

Item {
    id: root
    property var editor: null
    width: parent ? parent.width : 278
    implicitHeight: content.implicitHeight

    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property int uniqueVertCount: { rev; return obj ? obj.mesh.uniqueToVertices.length : 0 }
    readonly property int faceCount: { rev; return obj ? obj.mesh.faces.length : 0 }
    readonly property int edgeCount: { rev; return obj ? obj.mesh.edges.length / 2 : 0 }
    readonly property string activeTool: editor ? editor.activeTopologyTool : ""
    readonly property bool loopActive: editor ? editor.loopCutActive : false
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
            font.pixelSize: 13
            font.weight: 550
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
            title: qsTr("选择")
            hint: root.obj ? (root.activeTool !== "" ? root.toolLabel : qsTr("对象")) : ""
            line: true
        }

        Text {
            visible: !!root.obj
            width: parent.width
            text: qsTr("顶点 %1  ·  边 %2  ·  面 %3")
                  .arg(root.uniqueVertCount).arg(root.edgeCount).arg(root.faceCount)
            color: Ui.textMuted
            font.family: Ui.monoFamily
            font.pixelSize: 10
        }


        SectionHeader {
            visible: !!root.obj
            width: parent.width
            title: qsTr("工具选项")
            hint: root.activeTool !== "" ? root.toolLabel : qsTr("未选择")
            line: true
        }

        SliderField {
            visible: !!root.obj && root.loopActive
            width: parent.width
            label: qsTr("切入位置")
            value: root.editor ? root.editor.loopCutOffset : 0.5
            from: 0.02
            to: 0.98
            valueText: (root.editor ? Math.round(root.editor.loopCutOffset * 100) : 50) + "%"
            onEdited: function(value) { root.editor.setLoopCutOffset(value) }
        }

    }
}
