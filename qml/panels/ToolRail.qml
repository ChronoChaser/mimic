import QtQuick
import "../ui"
import "../js/theme.js" as Ui

Item {
    id: root
    property var editor: null
    signal shortcutsRequested()

    Rectangle {
        anchors.fill: parent
        color: Ui.surface
        Rectangle {
            width: 1
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: Ui.borderSoft
        }
    }

    Column {
        anchors.top: parent.top
        anchors.topMargin: 11
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 4

        IconButton {
            icon: "select"
            tooltip: qsTr("选择 (Q)")
            tipSide: "right"
            active: root.editor && root.editor.transformTool === "select"
                    && root.editor.activeTopologyTool === "" && !root.editor.placingAnnotation
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setTransformTool("select")
        }
        IconButton {
            icon: "move"
            tooltip: qsTr("移动 (W)")
            tipSide: "right"
            active: root.editor && root.editor.transformTool === "move"
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setTransformTool("move")
        }
        IconButton {
            enabled: root.editor && !root.editor.activeAnnotationId
            icon: "rotate"
            tooltip: qsTr("旋转 (E)")
            tipSide: "right"
            active: root.editor && root.editor.transformTool === "rotate"
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setTransformTool("rotate")
        }
        IconButton {
            icon: "scale"
            tooltip: qsTr("缩放 (R)")
            tipSide: "right"
            active: root.editor && root.editor.transformTool === "scale"
            buttonSize: 34
            iconSize: 18
            enabled: root.editor ? root.editor.selectionMode !== "bone" && !root.editor.activeAnnotationId : false
            onClicked: root.editor.setTransformTool("scale")
        }

        Item {
            width: 30
            height: 12
            Rectangle {
                anchors.centerIn: parent
                width: 20
                height: 1
                color: Ui.borderSoft
            }
        }

        IconButton {
            icon: "cube"
            tooltip: qsTr("对象模式（F8 切换）")
            tipSide: "right"
            active: root.editor && root.editor.selectionMode === "object"
            buttonSize: 34
            iconSize: 17
            onClicked: root.editor.setSelectionMode("object")
        }
        IconButton {
            icon: "vertex"
            tooltip: qsTr("顶点模式 (F9)")
            tipSide: "right"
            active: root.editor && root.editor.selectionMode === "vertex"
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setSelectionMode("vertex")
        }
        IconButton {
            icon: "edge"
            tooltip: qsTr("边模式 (F10)")
            tipSide: "right"
            active: root.editor && root.editor.selectionMode === "edge"
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setSelectionMode("edge")
        }
        IconButton {
            icon: "face"
            tooltip: qsTr("面模式 (F11)")
            tipSide: "right"
            active: root.editor && root.editor.selectionMode === "face"
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setSelectionMode("face")
        }
        IconButton {
            icon: "bone"
            tooltip: qsTr("骨骼模式")
            tipSide: "right"
            active: root.editor && root.editor.selectionMode === "bone"
            buttonSize: 34
            iconSize: 18
            onClicked: root.editor.setSelectionMode("bone")
        }

        Item {
            width: 30
            height: 12
            Rectangle {
                anchors.centerIn: parent
                width: 20
                height: 1
                color: Ui.borderSoft
            }
        }

        IconButton {
            icon: "annotation"
            buttonSize: 34
            tooltip: qsTr("注记工具 · 点击表面或空白处放置")
            tipSide: "right"
            active: root.editor && root.editor.placingAnnotation
            onClicked: {
                var next = !root.editor.placingAnnotation
                root.editor.setTransformTool("select")
                root.editor.placingAnnotation = next
            }
        }
        IconButton {
            icon: "wireframe"
            tooltip: qsTr("切换线框显示")
            tipSide: "right"
            active: root.editor && root.editor.wireframeOverlay
            buttonSize: 34
            iconSize: 17
            onClicked: root.editor.wireframeOverlay = !root.editor.wireframeOverlay
        }
        IconButton {
            icon: "eye"
            tooltip: qsTr("显示 / 隐藏骨架")
            tipSide: "right"
            active: root.editor && root.editor.showSkeleton
            buttonSize: 34
            iconSize: 17
            onClicked: root.editor.showSkeleton = !root.editor.showSkeleton
        }
    }

    IconButton {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        icon: "help"
        tooltip: qsTr("快捷键")
        tipSide: "right"
        buttonSize: 32
        iconSize: 16
        onClicked: root.shortcutsRequested()
    }
}
