import QtQuick
import "../ui"
import "../js/theme.js" as Ui

Item {
    id: root
    property var editor: null

    Rectangle {
        anchors.fill: parent
        color: "#0A0C0F"
        Rectangle {
            width: parent.width
            height: 1
            color: Ui.borderSoft
        }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Text {
            text: {
                var e = root.editor
                if (!e) return ""
                if (e.placingJoint) return qsTr("创建关节  ·  单击放置，连续点击创建关节链，Esc 退出")
                if (e.placingAnnotation) return qsTr("注记  ·  点击模型附着，点击空白处固定在世界空间，Esc 退出")
                if (e.activeTopologyTool === "face")
                    return qsTr("生成面  ·  %1/4 点，Enter 确认三角面，第四点自动完成，退格撤回，Esc 退出")
                           .arg(e.faceCreateActive ? e.selectedVertices.length : e.draftPoints.length)
                if (e.activeTopologyTool)
                    return e.topologyToolLabel(e.activeTopologyTool) + "  ·  " + e.topologyToolHint(e.activeTopologyTool) + qsTr("，Esc 退出")
                if (e.activeAnnotationId) return qsTr("注记  ·  双击编辑，W 移动，F 聚焦")
                var tool = {select: qsTr("选择"), move: qsTr("移动"), rotate: qsTr("旋转"), scale: qsTr("缩放")}
                return tool[e.transformTool] + (e.componentMode
                    ? qsTr("  ·  直接点击切换网格，Shift 加选，Ctrl 切换，右键更多操作")
                    : qsTr("  ·  Shift 加选，Ctrl 切换，拖动框选，右键更多操作"))
            }
            color: Ui.textSecondary
            font.family: Ui.fontFamily
            font.pixelSize: Ui.captionSize
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Text {
            text: root.editor ? qsTr("%1 对象").arg(root.editor.objectCount) : ""
            color: Ui.textFaint
            font.family: Ui.monoFamily
            font.pixelSize: Ui.captionSize
        }
        Text {
            text: root.editor ? qsTr("%1 关节").arg(root.editor.boneCount) : ""
            color: Ui.textFaint
            font.family: Ui.monoFamily
            font.pixelSize: Ui.captionSize
        }
        Rectangle { width: 1; height: 11; color: Ui.borderSoft }
        Text {
            text: root.editor && root.editor.snapEnabled
                  ? qsTr("吸附 %1 m").arg(root.editor.snapTranslate.toFixed(2))
                  : qsTr("自由变换")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: Ui.captionSize
        }
        Rectangle { width: 1; height: 11; color: Ui.borderSoft }
        Text {
            text: "v" + Qt.application.version
            color: Ui.textFaint
            font.family: Ui.monoFamily
            font.pixelSize: Ui.captionSize
        }
    }
}
