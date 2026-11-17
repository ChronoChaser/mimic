import QtQuick
import QtQuick.Layouts
import "../ui"
import "../js/theme.js" as Ui

Rectangle {
    id: root
    property var editor: null
    implicitHeight: 40
    color: Ui.surface
    border.width: 0

    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property bool canEdit: !!obj && !obj.locked
                                      && obj.visible !== false
                                      && !(obj.skin && obj.skin.enabled)
    readonly property bool toolActive: editor && editor.activeTopologyTool !== ""
    readonly property int selectedVertices: editor ? editor.selectedVertices.length : 0
    readonly property int selectedEdges: editor ? editor.selectedEdges.length : 0
    readonly property int selectedFaces: editor ? editor.selectedFaces.length : 0
    readonly property bool canMerge: canEdit && editor
                                     && editor.selectionMode === "vertex"
                                     && selectedVertices >= 2
    readonly property bool canDelete: canEdit && editor
                                      && ((editor.selectionMode === "vertex" && selectedVertices > 0)
                                          || (editor.selectionMode === "edge" && selectedEdges > 0)
                                          || (editor.selectionMode === "face" && selectedFaces > 0))

    function toolEnabled() {
        // Topology tools can be armed before an object is selected.
        return !!editor
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Ui.borderSoft
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 2

        Text {
            text: qsTr("工具")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            font.weight: 500
            Layout.rightMargin: 4
        }

        FlatButton {
            text: qsTr("添加顶点")
            icon: "plus"
            compact: true
            horizontalPadding: 6
            active: root.editor && root.editor.activeTopologyTool === "split"
            enabled: root.toolEnabled()
            tooltip: qsTr("添加顶点：点击边插入顶点")
            onClicked: root.editor.setTopologyTool("split")
        }
        FlatButton {
            text: qsTr("挤出")
            icon: "extrude"
            compact: true
            horizontalPadding: 6
            active: root.editor && root.editor.activeTopologyTool === "extrude"
            enabled: root.toolEnabled()
            tooltip: qsTr("挤出：按住并拖动面或边")
            onClicked: root.editor.setTopologyTool("extrude")
        }
        FlatButton {
            text: qsTr("环切")
            icon: "loopCut"
            compact: true
            horizontalPadding: 6
            active: root.editor && root.editor.activeTopologyTool === "loopcut"
            enabled: root.toolEnabled()
            tooltip: qsTr("环切：移动鼠标预览，点击执行")
            onClicked: root.editor.setTopologyTool("loopcut")
        }
        FlatButton {
            text: qsTr("生成面")
            icon: "face"
            compact: true
            horizontalPadding: 6
            active: root.editor && root.editor.activeTopologyTool === "face"
            enabled: root.toolEnabled()
            tooltip: qsTr("生成面：点选 3–4 个顶点")
            onClicked: root.editor.setTopologyTool("face")
        }
        FlatButton {
            text: qsTr("多切割")
            icon: "multiCut"
            compact: true
            horizontalPadding: 6
            active: root.editor && root.editor.activeTopologyTool === "multicut"
            enabled: root.toolEnabled()
            tooltip: qsTr("多切割：按住拖动绘制切割曲线")
            onClicked: root.editor.setTopologyTool("multicut")
        }

        Rectangle {
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            width: 1
            height: 18
            color: Ui.borderSoft
        }

        Text {
            text: qsTr("操作")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            font.weight: 500
            Layout.rightMargin: 4
        }
        FlatButton {
            text: qsTr("合并")
            icon: "merge"
            compact: true
            horizontalPadding: 6
            enabled: root.canMerge
            tooltip: qsTr("合并选中的顶点 (M)")
            onClicked: {
                if (root.editor.activeTopologyTool !== "")
                    root.editor.deactivateTopologyTool()
                root.editor.mergeSelectedVertices()
            }
        }
        FlatButton {
            text: qsTr("删除")
            icon: "trash"
            compact: true
            horizontalPadding: 6
            danger: true
            enabled: root.canDelete
            tooltip: qsTr("删除选中的顶点、边或面 (Del)")
            onClicked: {
                if (root.editor.activeTopologyTool !== "")
                    root.editor.deactivateTopologyTool()
                root.editor.deleteSelectedComponents()
            }
        }

        Item { Layout.fillWidth: true }

        Text {
            text: {
                if (!root.editor)
                    return ""
                if (root.editor.loopCutActive)
                    return qsTr("移动鼠标预览 · 点击执行 · Esc 退出")
                if (root.editor.faceCreateActive)
                    return qsTr("已指定 %1/4 · 满 4 自动生成 · Esc 退出")
                           .arg(root.editor.selectedVertices.length)
                if (root.editor.activeTopologyTool !== "")
                    return root.editor.topologyToolHint(root.editor.activeTopologyTool)
                           + qsTr(" · Esc 退出")
                return qsTr("工具自动高亮可操作元素；合并/删除对当前选择执行")
            }
            color: root.toolActive || root.canMerge || root.canDelete ? Ui.info : Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            horizontalAlignment: Text.AlignRight
        }
    }
}
