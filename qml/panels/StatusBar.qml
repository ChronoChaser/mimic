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
            text: qsTr("Alt+左键 旋转  ·  Alt+中键 平移  ·  Alt+右键 / 滚轮 缩放  ·  左键拖拽 框选")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 10
        }
        Rectangle { width: 1; height: 11; color: Ui.borderSoft }
        Text {
            text: root.editor
                  ? (root.editor.transformTool === "select" ? qsTr("选择工具")
                     : root.editor.transformTool === "move" ? qsTr("移动工具")
                     : root.editor.transformTool === "rotate" ? qsTr("旋转工具")
                     : qsTr("缩放工具"))
                  : ""
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 10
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
            font.pixelSize: 9
        }
        Text {
            text: root.editor ? qsTr("%1 关节").arg(root.editor.boneCount) : ""
            color: Ui.textFaint
            font.family: Ui.monoFamily
            font.pixelSize: 9
        }
        Rectangle { width: 1; height: 11; color: Ui.borderSoft }
        Text {
            text: root.editor && root.editor.snapEnabled
                  ? qsTr("吸附 %1 m").arg(root.editor.snapTranslate.toFixed(2))
                  : qsTr("自由变换")
            color: Ui.textFaint
            font.family: Ui.fontFamily
            font.pixelSize: 9
        }
        Rectangle { width: 1; height: 11; color: Ui.borderSoft }
        Text {
            text: "v" + Qt.application.version
            color: Ui.textFaint
            font.family: Ui.monoFamily
            font.pixelSize: 9
        }
    }
}
