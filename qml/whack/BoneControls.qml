import QtQuick
import "../ui"
import "../js/theme.js" as Ui

Column {
    id: root
    required property var studio
    readonly property var anim: studio.animator
    readonly property var pose: anim.bonePose()
    readonly property var chain: {
        anim.boneTarget
        return anim.joint ? anim.editor.ikChain("") : []
    }
    width: parent.width
    spacing: 9
    enabled: !anim.playing && !anim.rigidDraft
    Text {
        text: qsTr("FK · 拖动旋转环或输入局部角度")
        color: Ui.textSecondary
        font.pixelSize: Ui.captionSize
    }
    TransformRow {
        visible: root.pose && !root.pose.parentId
        width: parent.width
        label: qsTr("位置")
        values: root.pose ? root.pose.position : [0,0,0]
        onEdited: function(axis,value) { root.fk("position",axis,value) }
    }
    TransformRow {
        width: parent.width
        label: qsTr("旋转")
        step: 1
        values: root.pose ? root.pose.rotation : [0,0,0]
        onEdited: function(axis,value) { root.fk("rotation",axis,value) }
    }
    function fk(field,axis,value) {
        studio.channel = field+"."+"xyz"[axis]
        studio.check(anim.setFK(anim.boneTarget,studio.channel,value))
    }
    Text {
        text: qsTr("IK · 拖动末端或输入世界坐标")
        color: Ui.textSecondary
        font.pixelSize: Ui.captionSize
    }
    TransformRow {
        width: parent.width
        label: qsTr("目标")
        values: {
            root.anim.revision
            root.anim.editor.skeletonRevision
            return root.pose ? root.anim.editor.boneTailWorld(root.pose.id) : [0,0,0]
        }
        onEdited: function(axis,value) {
            var p = values.slice()
            p[axis] = value
            root.studio.check(root.anim.setIK(root.anim.boneTarget,p,root.anim.chainRoot,root.anim.bend))
        }
    }
    Row {
        spacing: 6
        FlatButton {
            id: chainButton
            width: 148
            text: qsTr("链根 · %1").arg(root.anim.chainRoot
                  ? root.anim.rig.rest[root.anim.chainRoot].name.slice(0,9) : qsTr("全部"))
            onClicked: roots.open()
            MenuPopup {
                id: roots
                target: chainButton
                items: [{id:"",label:qsTr("整条骨链")}].concat(root.chain.map(function(b){
                    return {id:b.uuid,label:b.name}
                }))
                onTriggered: function(id) { root.anim.chainRoot=id }
            }
        }
        FlatButton {
            id: bendButton
            text: qsTr("弯曲 · %1").arg(root.anim.bend || qsTr("自动"))
            onClicked: bends.open()
            MenuPopup {
                id: bends
                alignRight: true
                target: bendButton
                items: ["","+X","-X","+Y","-Y","+Z","-Z"].map(function(k){
                    return {id:k,label:k || qsTr("自动")}
                })
                onTriggered: function(id) { root.anim.bend=id }
            }
        }
    }
}
