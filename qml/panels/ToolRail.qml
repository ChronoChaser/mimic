import QtQuick
import "../ui"
import "../theme"

Rectangle {
    id: root
    property var editor
    signal shortcutsRequested()
    color: Ui.surface
    radius: Ui.cardRadius
    border.width: Ui.cards ? 1 : 0
    border.color: Ui.borderSoft
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 10
        spacing: 4
        Repeater {
            model: [
                ["select", "select", qsTr("选择 (Q)")],
                ["move", "move", qsTr("移动 (W)")],
                ["rotate", "rotate", qsTr("旋转 (E)")],
                ["scale", "scale", qsTr("缩放 (R)")],
                [],
                ["split", "split", qsTr("插入顶点 · 点击边")],
                ["extrude", "extrude", qsTr("交互挤出 · 拖动边或面")],
                ["loopcut", "loopCut", qsTr("环切 (Ctrl+R)")],
                ["multicut", "multiCut", qsTr("多切割 · 拖动画线")],
                ["face", "newFace", qsTr("生成面 · 指定 3–4 个点")],
                [],
                ["joint", "joint", qsTr("创建关节")],
                ["annotation", "annotation", qsTr("添加注记")]
            ]
            delegate: Item {
                property string key: modelData[0] || ""
                width: 34
                height: key ? 34 : 12
                Rectangle {
                    anchors.centerIn: parent
                    width: 22; height: 1; color: Ui.border
                    visible: !parent.key
                }
                IconButton {
                    visible: !!parent.key
                    tool: true
                    buttonSize: 34
                    iconSize: 18
                    icon: modelData[1] || ""
                    tooltip: modelData[2] || ""
                    tipSide: "right"
                    active: root.editor && root.editor.currentTool === parent.key
                    enabled: !!root.editor && !(root.editor.activeAnnotationId && (parent.key === "rotate" || parent.key === "scale"))
                             && !(root.editor.selectionMode === "bone" && parent.key === "scale")
                             && !(root.editor.bonePreviewActive && parent.key === "joint")
                    onClicked: {
                        var k = parent.key
                        if (["select","move","rotate","scale"].indexOf(k) >= 0) root.editor.setTransformTool(k)
                        else if (k === "annotation" || k === "joint") root.editor.armPlacement(k)
                        else root.editor.setTopologyTool(k)
                    }
                }
            }
        }
    }
    IconButton {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        icon: "help"
        tool: true
        tooltip: qsTr("快捷键")
        tipSide: "right"
        buttonSize: 32
        iconSize: 16
        onClicked: root.shortcutsRequested()
    }
}
