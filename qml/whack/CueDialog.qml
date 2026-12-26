import QtQuick
import QtQuick.Controls
import "../ui"
import "../theme"

Popup {
    id: dialog
    required property var studio
    readonly property var anim: studio.animator
    property var draft: ({start:0,end:0,from:[0,0,0],to:[0,0,0],target:""})
    property string problem
    modal: true
    focus: true
    anchors.centerIn: parent
    width: 474
    height: form.implicitHeight + 36
    padding: 18
    closePolicy: Popup.CloseOnEscape
    background: Rectangle { color: Ui.surfaceRaised; radius: Ui.corner(10); border.color: Ui.borderStrong }

    function edit(note, source) {
        anim.pause()
        var obj = source && anim.editor.objectById[source.objectId]
        var target = source ? (obj ? obj.uuid : "") : studio.noteAnchor
        var p = source ? source.position : target ? [0,0,0] : [anim.editor.cameraTarget.x,
                      anim.editor.cameraTarget.y,anim.editor.cameraTarget.z]
        draft = note ? Object.assign({},note) : {sourceId:source ? source.id : "",target:target,
                from:p.slice(),to:p.slice(),start:anim.frame,end:anim.frame}
        content.text = note ? note.content : source ? source.content : ""
        problem = ""
        open()
        content.forceActiveFocus()
    }

    function change(field,value) {
        var obj = Object.assign({},draft)
        obj[field] = value
        draft = obj
    }

    component Caption: Text { color:Ui.textSecondary; font.pixelSize:Ui.bodySize }
    Column {
        id: form
        width: parent.width
        spacing: 12
        Caption {
            text: qsTr("动作注记 · %1").arg(dialog.anim.clip ? dialog.anim.clip.name : "")
                  + (dialog.draft.sourceId ? "  /  Mimic "+dialog.draft.sourceId : "")
            font.weight: Ui.headingWeight; color: Ui.text
        }
        ScrollView {
            width: parent.width; height: 105
            TextArea {
                id: content
                wrapMode: TextEdit.Wrap
                font.pixelSize: Ui.bodySize
                color: Ui.text
                placeholderText: qsTr("描述这段动作的意图…")
                placeholderTextColor: Ui.inactive(Ui.textMuted)
                background: Rectangle { radius: Ui.corner(5); color:Ui.bg; border.color:Ui.border }
            }
        }
        Row {
            spacing: 9
            Caption { text:qsTr("起始帧"); anchors.verticalCenter:parent.verticalCenter }
            NumberField {
                width: 94; minimum:0; step:1; decimals:0; value:dialog.draft.start
                onEdited:function(v){ dialog.change("start",Math.round(v)) }
            }
            Caption { text:qsTr("结束帧"); anchors.verticalCenter:parent.verticalCenter }
            NumberField {
                width: 94; minimum:0; step:1; decimals:0; value:dialog.draft.end
                onEdited:function(v){ dialog.change("end",Math.round(v)) }
            }
        }
        Caption {
            width: parent.width; elide:Text.ElideRight
            text: dialog.draft.target ? qsTr("跟随 · %1   /   局部坐标").arg(dialog.studio.objectFor(dialog.draft.target)?.name || "")
                                      : qsTr("世界坐标")
        }
        Row {
            spacing: 8
            FlatButton {
                text: qsTr("跟随所选目标")
                enabled: !!dialog.studio.noteAnchor
                onClicked: dialog.change("target",dialog.studio.noteAnchor)
            }
            FlatButton { text:qsTr("固定在场景"); onClicked:dialog.change("target","") }
            FlatButton { text:qsTr("终点同起点"); onClicked:dialog.change("to",dialog.draft.from.slice()) }
        }
        Repeater {
            model: ["from","to"]
            TransformRow {
                width: form.width
                label: index ? qsTr("终点") : qsTr("起点")
                values: dialog.draft[modelData]
                onEdited: function(i,v) {
                    var point = values.slice()
                    point[i] = v
                    dialog.change(modelData,point)
                }
            }
        }
        Caption { visible: !!text; text:dialog.problem; color:Ui.accent }
        Row {
            spacing: 8
            FlatButton {
                visible: !!dialog.draft.uuid
                text: qsTr("删除")
                onClicked: if (dialog.studio.check(dialog.anim.removeNote(dialog.draft.uuid))) dialog.close()
            }
            FlatButton { text:qsTr("取消"); onClicked: dialog.close() }
            FlatButton {
                text:qsTr("保存注记"); accent:true
                onClicked: {
                    content.forceActiveFocus()
                    if (dialog.anim.saveNote(Object.assign({},dialog.draft,{content:content.text}))) dialog.close()
                    else dialog.problem = dialog.anim.error
                }
            }
        }
    }
}
