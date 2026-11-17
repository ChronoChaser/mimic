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
                                      && !(obj.skin && obj.skin.enabled)
    readonly property bool toolActive: editor && editor.activeTopologyTool !== ""

    function toolEnabled() {
        return !!editor && (canEdit || toolActive)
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
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 4

        Text {
            text: qsTr("拓扑")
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
            active: root.editor && root.editor.activeTopologyTool === "split"
            enabled: root.toolEnabled()
            tooltip: qsTr("添加顶点：点击边插入顶点")
            onClicked: root.editor.setTopologyTool("split")
        }
        FlatButton {
            text: qsTr("合并顶点")
            icon: "merge"
            compact: true
            active: root.editor && root.editor.activeTopologyTool === "merge"
            enabled: root.toolEnabled()
            tooltip: qsTr("合并顶点：依次点击两个顶点")
            onClicked: root.editor.setTopologyTool("merge")
        }
        FlatButton {
            text: qsTr("挤出")
            icon: "extrude"
            compact: true
            active: root.editor && root.editor.activeTopologyTool === "extrude"
            enabled: root.toolEnabled()
            tooltip: qsTr("挤出：点击面或边")
            onClicked: root.editor.setTopologyTool("extrude")
        }
        FlatButton {
            text: qsTr("环切")
            icon: "loopCut"
            compact: true
            active: root.editor && root.editor.activeTopologyTool === "loopcut"
            enabled: root.toolEnabled()
            tooltip: qsTr("环切：点击边开始定位切面")
            onClicked: root.editor.setTopologyTool("loopcut")
        }
        FlatButton {
            text: qsTr("生成面")
            icon: "face"
            compact: true
            active: root.editor && root.editor.activeTopologyTool === "face"
            enabled: root.toolEnabled()
            tooltip: qsTr("生成面：点选 3–4 个顶点")
            onClicked: root.editor.setTopologyTool("face")
        }
        FlatButton {
            text: qsTr("删除")
            icon: "trash"
            compact: true
            danger: true
            active: root.editor && root.editor.activeTopologyTool === "delete"
            enabled: root.toolEnabled()
            tooltip: qsTr("删除：点击顶点、边或面")
            onClicked: root.editor.setTopologyTool("delete")
        }

        Item { Layout.fillWidth: true }

        Text {
            text: {
                if (!root.editor)
                    return ""
                if (root.editor.loopCutActive)
                    return qsTr("移动鼠标定位 · 点击切面 · Esc 结束")
                if (root.editor.faceCreateActive)
                    return qsTr("已指定 %1/4 · 满 4 自动生成 · Esc 取消")
                           .arg(root.editor.selectedVertices.length)
                if (root.editor.activeTopologyTool !== "")
                    return root.editor.topologyToolHint(root.editor.activeTopologyTool)
                           + qsTr(" · Esc 退出")
                return qsTr("选择拓扑工具后，指向支持的元素会自动高亮")
            }
            color: root.toolActive ? Ui.info : Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            horizontalAlignment: Text.AlignRight
        }
    }
}
