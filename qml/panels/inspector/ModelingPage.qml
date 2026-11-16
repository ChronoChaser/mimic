import QtQuick
import "../../ui"
import "../../js/theme.js" as Ui

Item {
    id: root
    property var editor: null
    width: 278
    implicitHeight: content.implicitHeight

    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property int uniqueVertCount: { rev; return obj ? obj.mesh.uniqueToVertices.length : 0 }
    readonly property int faceCount: { rev; return obj ? obj.mesh.faces.length : 0 }
    readonly property int edgeCount: { rev; return obj ? obj.mesh.edges.length / 2 : 0 }
    readonly property bool editable: {
        rev
        var current = obj
        return !!editor && !!current && !current.locked
               && !(current.skin && current.skin.enabled)
    }
    readonly property int vertices: editor ? editor.selectedVertices.length : 0
    readonly property int edges: editor ? editor.selectedEdges.length : 0
    readonly property int faces: editor ? editor.selectedFaces.length : 0
    readonly property bool edgeMode: editor && editor.selectionMode === "edge"
    readonly property bool vertexMode: editor && editor.selectionMode === "vertex"
    readonly property bool faceMode: editor && editor.selectionMode === "face"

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
            text: qsTr("选择一个网格对象后，可以在这里进行拓扑编辑。")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 11
            wrapMode: Text.WordWrap
            lineHeight: 1.4
        }

        // -------------------------------------------------------------
        // Vertex tools
        SectionHeader {
            width: parent.width
            title: qsTr("顶点")
            hint: root.vertexMode ? qsTr("已选 %1").arg(root.vertices) : ""
            line: true
        }
        Row {
            width: parent.width
            spacing: 6
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("添加顶点")
                icon: "plus"
                compact: true
                enabled: root.edgeMode && root.edges > 0
                onClicked: root.editor.splitSelectedEdges()
            }
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("合并顶点")
                icon: "merge"
                compact: true
                enabled: !(root.editor && root.editor.faceCreateActive) && root.vertexMode && root.vertices >= 2
                onClicked: root.editor.mergeSelectedVertices()
            }
        }
        FlatButton {
            width: parent.width
            text: qsTr("删除选中顶点")
            icon: "trash"
            compact: true
            danger: true
            enabled: !(root.editor && root.editor.faceCreateActive) && root.vertexMode && root.vertices > 0
            onClicked: root.editor.deleteSelectedVertices()
        }
        Text {
            width: parent.width
            text: qsTr("添加顶点会拆分选中的边；删除顶点会移除相邻面。")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }

        // -------------------------------------------------------------
        // Edge tools
        SectionHeader {
            width: parent.width
            title: qsTr("边")
            hint: root.edgeMode ? qsTr("已选 %1").arg(root.edges) : ""
            line: true
        }
        Row {
            width: parent.width
            spacing: 6
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("挤出边")
                icon: "extrude"
                compact: true
                enabled: root.edgeMode && root.edges > 0
                onClicked: root.editor.extrudeSelectedEdges()
            }
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("环切")
                icon: "loopCut"
                compact: true
                enabled: root.edgeMode && root.edges > 0
                onClicked: root.editor.loopCutSelectedEdge()
            }
        }
        Text {
            width: parent.width
            text: qsTr("环切以选中边的方向作为切面法线，穿过整张网格。挤出后可用 Gizmo 继续调整。")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }

        // -------------------------------------------------------------
        // Face tools
        SectionHeader {
            width: parent.width
            title: qsTr("面")
            hint: root.faceMode ? qsTr("已选 %1").arg(root.faces) : ""
            line: true
        }
        Row {
            width: parent.width
            spacing: 6
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("挤出面")
                icon: "extrude"
                compact: true
                enabled: root.faceMode && root.faces > 0
                onClicked: root.editor.extrudeSelectedFaces()
            }
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("删除面")
                icon: "trash"
                compact: true
                danger: true
                enabled: root.faceMode && root.faces > 0
                onClicked: root.editor.deleteSelectedFaces()
            }
        }
        Text {
            width: parent.width
            text: qsTr("点击面选择单个面；Shift 加选，Ctrl 切换。")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }

        // -------------------------------------------------------------
        // Face generation
        SectionHeader {
            width: parent.width
            title: qsTr("生成面")
            hint: root.editor && root.editor.faceCreateActive
                  ? qsTr("已指定 %1 / 4").arg(root.editor.selectedVertices.length) : ""
            line: true
        }
        FlatButton {
            visible: !(root.editor && root.editor.faceCreateActive)
            width: parent.width
            text: qsTr("生成面")
            icon: "face"
            compact: true
            enabled: !!root.obj && root.editable
            onClicked: root.editor.beginFaceCreation()
        }
        Row {
            visible: root.editor && root.editor.faceCreateActive
            width: parent.width
            spacing: 6
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("完成面")
                icon: "check"
                compact: true
                enabled: root.editor.selectedVertices.length >= 3
                onClicked: root.editor.finishFaceCreation()
            }
            FlatButton {
                width: (parent.width - 6) / 2
                text: qsTr("取消")
                icon: "close"
                compact: true
                onClicked: root.editor.cancelFaceCreation()
            }
        }
        Text {
            width: parent.width
            text: root.editor && root.editor.faceCreateActive
                  ? qsTr("依次点击 3–4 个顶点；顶点顺序决定面的绕向。按 Backspace 撤回上一个顶点。")
                  : qsTr("从现有顶点生成三角面或四边面；选择顺序即面的边界顺序。")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Ui.borderSoft
        }

        Text {
            width: parent.width
            text: root.editor && root.editor.selectionMode === "object"
                  ? qsTr("提示：按 F9 / F10 / F11 进入顶点、边、面模式。")
                  : qsTr("快捷键：M 合并顶点 · Ctrl+E 挤出 · Ctrl+R 环切 · Del 删除。")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }
    }
}
