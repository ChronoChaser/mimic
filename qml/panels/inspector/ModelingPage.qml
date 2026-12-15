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
    readonly property int vertices: editor ? editor.selectedVertices.length : 0
    readonly property int edges: editor ? editor.selectedEdges.length : 0
    readonly property int faces: editor ? editor.selectedFaces.length : 0
    readonly property string activeTool: editor ? editor.activeTopologyTool : ""
    readonly property bool loopActive: editor ? editor.loopCutActive : false
    readonly property bool faceActive: editor ? editor.faceCreateActive : false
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

        Text {
            visible: !root.obj
            width: parent.width
            text: qsTr("选择一个网格对象后，可以从顶部工具栏进入拓扑工具。")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 11
            wrapMode: Text.WordWrap
            lineHeight: 1.4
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

        Text {
            visible: !!root.obj
            width: parent.width
            text: qsTr("当前选中：%1 顶点 · %2 边 · %3 面")
                  .arg(root.vertices).arg(root.edges).arg(root.faces)
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        SectionHeader {
            visible: !!root.obj
            width: parent.width
            title: qsTr("工具选项")
            hint: root.activeTool !== "" ? root.toolLabel : qsTr("未选择")
            line: true
        }

        Text {
            visible: !!root.obj && root.activeTool === "" && !root.faceActive
            width: parent.width
            text: qsTr("顶部工具栏的工具会自动高亮可操作元素；合并/删除是对当前选择执行的即时操作，不进入工具模式。")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.4
        }

        Text {
            visible: !!root.obj && root.activeTool !== "" && !root.loopActive
            width: parent.width
            text: root.editor ? root.editor.topologyToolHint(root.activeTool) : ""
            color: Ui.info
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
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

        Text {
            visible: !!root.obj && root.loopActive
            width: parent.width
            text: qsTr("移动鼠标或拖动滑杆定位；点击视口添加切面，可连续切多刀。Esc / Enter 结束。")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }

        Text {
            visible: !!root.obj && root.faceActive
            width: parent.width
            text: qsTr("已指定 %1 / 4 个顶点。选满 4 个自动生成；Backspace 撤回上一个，Esc 取消。空白处点击会按视线创建顶点。")
                  .arg(root.editor ? root.editor.selectedVertices.length : 0)
            color: Ui.info
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }

        Text {
            visible: !!root.obj
            width: parent.width
            text: qsTr("M 合并顶点  ·  Ctrl+E 挤出  ·  Del / Backspace 删除")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }
    }
}
