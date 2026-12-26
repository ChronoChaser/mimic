import QtQuick
import QtQuick.Controls
import "../ui"
import "../theme"

Column {
    id: root
    required property var anim
    required property var dialog
    property bool sources: false
    spacing: 7
    Row {
        x: Ui.cards ? Ui.rowInset : 9; spacing: 6
        FlatButton {
            text:qsTr("当前动作"); compact:true; tool:true; active:!root.sources
            onClicked: root.sources=false
        }
        FlatButton {
            text:qsTr("Mimic 原注记"); compact:true; tool:true; active:root.sources
            onClicked: root.sources=true
        }
    }
    Row {
        x: Ui.cards ? Ui.rowInset : 10; spacing: 6
        FlatButton {
            width:root.width-(Ui.cards ? 48 : 58); icon:"plus"
            text: qsTr("在当前帧添加注记")
            enabled: !root.anim.poseModified
            onClicked: root.dialog.edit(null,null)
        }
        IconButton {
            icon: "annotation"
            tool: true
            active: root.anim.showNotes
            tooltip: qsTr("显示动作注记")
            onClicked: root.anim.showNotes = !root.anim.showNotes
        }
    }
    ListView {
        id: list
        x: Ui.rowInset
        width: parent.width - 2*x
        height: Math.max(0,root.height-y)
        clip: true
        model: root.sources ? (root.anim.scene?.annotations || []) : root.anim.annotations
        ScrollBar.vertical: ScrollBar {}
        delegate: Rectangle {
            id: entry
            width: list.width; height: 66; radius: Ui.rowRadius
            property var note: modelData
            color: !root.sources && root.anim.frame>=note.start && root.anim.frame<=note.end
                   ? Ui.accentSoft : index%2 ? Ui.bgSoft : Ui.surface
            Text {
                x: 12; y:6; width: parent.width-42; elide: Text.ElideRight
                text: root.sources ? entry.note.id+" · "+entry.note.author
                                   : entry.note.start+"–"+entry.note.end+" f"
                font.pixelSize:Ui.captionSize; color:Ui.accentBright
            }
            Text {
                x: 12; y:25; width: parent.width-42; maximumLineCount:2
                textFormat:Text.PlainText; wrapMode:Text.Wrap; elide:Text.ElideRight
                text:entry.note.content; font.pixelSize: Ui.bodySize; color:Ui.text
            }
            MouseArea {
                anchors.fill:parent
                onClicked: {
                    if (root.sources) root.dialog.edit(null,entry.note)
                    else root.anim.seek(entry.note.start)
                }
            }
            IconButton {
                anchors.right:parent.right; anchors.verticalCenter:parent.verticalCenter
                icon:root.sources ? "plus" : "annotation"
                tooltip:root.sources ? qsTr("转为动作注记") : qsTr("编辑注记")
                onClicked: root.dialog.edit(root.sources ? null : entry.note,root.sources ? entry.note : null)
            }
        }
    }
}
