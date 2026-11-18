import QtQuick
import "../../ui"
import "../../js/theme.js" as Ui

Column {
    id: root
    property var editor: null
    property int rev: editor ? editor.dataRevision + editor.skeletonRevision : 0
    readonly property var bone: editor ? editor.activeBoneData : null
    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property var parentBone: bone && bone.parentId && editor ? editor.boneById[bone.parentId]
                                                                    : null
    readonly property var head: { rev; return bone ? bone.head.slice() : [0, 0, 0] }
    readonly property var euler: { rev; return bone && editor ? editor.boneLocalEuler(bone.id)
                                                              : [0, 0, 0] }
    readonly property bool skinned: obj && obj.skin && obj.skin.enabled
    readonly property int selectedCount: editor ? editor.selectedObjectIds.length : 0
    readonly property bool previewActive: editor ? editor.bonePreviewActive : false
    readonly property var bindTargets: {
        rev
        if (!editor)
            return []
        var targets = editor.selectedObjects().filter(function(object) {
            return object && object.mesh
        })
        if (targets.length === 0 && root.obj && root.obj.mesh)
            targets = [root.obj]
        return targets
    }
    readonly property real boneLimit: {
        rev
        return root.bone && root.bone.limit !== undefined ? root.bone.limit : 75
    }

    // The inspector is a fixed 306 px side panel; content column is 278 px.
    width: 278
    x: 0
    spacing: 10

    function setHeadAxis(axis, value) {
        if (!bone)
            return
        var h = bone.head.slice()
        h[axis] = value
        editor.setBoneHead(bone.id, h)
    }

    function setRotationAxis(axis, value) {
        if (!bone || !editor)
            return
        var e = editor.boneLocalEuler(bone.id)
        e[axis] = value
        editor.setBoneLocalRotationEuler(bone.id, e)
    }

    Rectangle {
        visible: !!root.editor && root.editor.boneCount > 0
        width: parent.width
        height: previewColumn.implicitHeight + 18
        radius: 8
        color: root.previewActive ? Ui.alpha(Ui.accent, 0.09) : Ui.bgSoft
        border.width: 1
        border.color: root.previewActive ? Ui.alpha(Ui.accent, 0.38) : Ui.borderSoft

        Column {
            id: previewColumn
            x: 10
            y: 9
            width: parent.width - 20
            spacing: 7
            Row {
                width: parent.width
                spacing: 7
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "bone"
                    size: 15
                    color: root.previewActive ? Ui.accentBright : Ui.textMuted
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("骨骼预览 / 测试")
                    color: root.previewActive ? Ui.accentBright : Ui.text
                    font.family: Ui.fontFamily
                    font.pixelSize: 11
                    font.weight: 500
                }
                Item { width: 1; height: 1 }
            }
            Text {
                width: parent.width
                text: root.previewActive
                      ? qsTr("预览中：拖动关节头/尾端/旋转环摆姿势，旋转受约束角度限制；也可拖动青色 IK 控制点测试蒙皮。退出会恢复进入前的姿态。")
                      : qsTr("进入临时姿态测试：拖动关节头/尾端/旋转环，或用 IK 控制点；退出时完整恢复原姿态且不写入文档历史。")
                color: root.previewActive ? Ui.textSecondary : Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 9
                wrapMode: Text.WordWrap
                lineHeight: 1.35
            }
            FlatButton {
                width: parent.width
                text: root.previewActive ? qsTr("退出预览并恢复") : qsTr("进入预览 / 测试")
                icon: root.previewActive ? "undo" : "bone"
                compact: true
                danger: root.previewActive
                accent: !root.previewActive
                onClicked: root.editor.toggleBonePreview()
            }
        }
    }

    Rectangle {
        visible: !root.bone
        width: parent.width
        height: 152
        radius: 8
        color: Ui.bgSoft
        border.width: 1
        border.color: Ui.borderSoft
        Column {
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 8
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "bone"
                size: 24
                color: Ui.textFaint
            }
            Text {
                width: parent.width
                text: qsTr("选择一个关节，或创建新的骨架")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                text: qsTr("新建关节会按选中对象的位置落点；选中关节后再添加会创建子关节。")
                color: Ui.textFaint
                font.family: Ui.fontFamily
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeight: 1.3
            }
            FlatButton {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("创建第一个关节")
                icon: "plus"
                compact: true
                onClicked: editor.addBone({})
            }
        }
    }

    // ------------------------------------------------------------------
    // Joint meta

    Rectangle {
        visible: !!root.bone
        width: parent.width
        height: 64
        radius: 8
        color: Ui.bgSoft
        border.width: 1
        border.color: Ui.borderSoft
        Rectangle {
            x: 10
            y: 10
            width: 42
            height: 42
            radius: 7
            color: Ui.accentSoft
            Icon {
                anchors.centerIn: parent
                name: "bone"
                size: 21
                color: Ui.accentBright
            }
        }
        Column {
            anchors.left: parent.left
            anchors.leftMargin: 62
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            TextInputField {
                width: parent.width
                text: root.bone ? root.bone.name : ""
                onEdited: function(text) {
                    if (root.bone)
                        root.editor.renameBone(root.bone.id, text)
                }
            }
            Text {
                text: root.parentBone ? qsTr("子关节 · 父级 %1").arg(root.parentBone.name)
                                      : qsTr("根关节")
                color: Ui.textFaint
                font.family: Ui.fontFamily
                font.pixelSize: 10
            }
        }
    }

    SectionHeader {
        visible: !!root.bone
        width: parent.width
        title: qsTr("关节变换")
        hint: qsTr("关节：世界坐标 · 旋转：相对父级")
        line: true
    }

    TransformRow {
        visible: !!root.bone
        width: parent.width
        label: qsTr("关节")
        values: root.head
        decimals: 3
        step: 0.05
        enabled: !root.previewActive
        onEdited: function(axis, value) { root.setHeadAxis(axis, value) }
    }
    TransformRow {
        visible: !!root.bone
        width: parent.width
        label: qsTr("局部旋转")
        values: root.euler
        decimals: 2
        step: 0.5
        minimum: -3600
        maximum: 3600
        onEdited: function(axis, value) { root.setRotationAxis(axis, value) }
    }


    SliderField {
        visible: !!root.bone
        width: parent.width
        label: qsTr("约束角度")
        from: 0
        to: 180
        value: root.boneLimit
        valueText: Math.round(root.boneLimit) + "°"
        enabled: !root.previewActive
        onEditStarted: root.editor.beginUserEdit(qsTr("设置骨骼约束"))
        onEdited: function(value) {
            if (root.bone)
                root.editor.setBoneLimit(root.bone.id, value)
        }
        onEditFinished: root.editor.endUserEdit()
    }

    Row {
        visible: !!root.bone
        width: parent.width
        spacing: 6
        FlatButton {
            text: qsTr("添加子关节")
            icon: "plus"
            compact: true
            enabled: !root.previewActive
            onClicked: root.editor.addBone({})
        }
        FlatButton {
            text: qsTr("删除关节")
            icon: "trash"
            compact: true
            danger: true
            enabled: !root.previewActive
            onClicked: root.editor.deleteBone(root.bone.id)
        }
    }

    Text {
        visible: !!root.bone
        width: parent.width
        text: qsTr("移动或旋转关节会带动全部子关节。关节层级用于蒙皮变形，暂不包含动画。")
        color: Ui.textFaint
        font.family: Ui.fontFamily
        font.pixelSize: 10
        wrapMode: Text.WordWrap
        lineHeight: 1.35
    }

    // ------------------------------------------------------------------
    // Skin binding

    SectionHeader {
        width: parent.width
        title: qsTr("蒙皮绑定")
        hint: root.editor && root.editor.boneCount > 0
              ? qsTr("%1 关节").arg(root.editor.boneCount) : qsTr("未建立骨架")
        line: true
    }

    Rectangle {
        width: parent.width
        height: targetText.implicitHeight + 18
        radius: 6
        color: root.skinned ? Ui.alpha(Ui.accent, 0.08) : Ui.bgSoft
        border.width: 1
        border.color: root.skinned ? Ui.alpha(Ui.accent, 0.24) : Ui.borderSoft
        Text {
            id: targetText
            anchors.fill: parent
            anchors.margins: 9
            text: {
                if (root.bindTargets.length === 0)
                    return qsTr("先在视口或大纲中选择网格，再到「骨架」标签选择任意关节；网格选择会保留。")
                if (root.bindTargets.length > 1)
                    return qsTr("已选 %1 个网格；绑定会作用于全部选中网格并记录当前骨架姿态。")
                           .arg(root.bindTargets.length)
                var target = root.bindTargets[0]
                if (target.locked)
                    return qsTr("“%1”已锁定，解锁后才能绑定蒙皮。").arg(target.name)
                if (target.skin && target.skin.enabled)
                    return qsTr("“%1”已绑定到 %2 个关节。").arg(target.name)
                           .arg(target.skin.boneIds.length)
                return qsTr("目标网格：%1。绑定会记录当前骨架为绑定姿态。").arg(target.name)
            }
            color: root.skinned ? Ui.accent : Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }
    }

    Row {
        width: parent.width
        spacing: 6
        FlatButton {
            text: root.skinned ? qsTr("重新绑定") : qsTr("绑定选中网格")
            icon: "bone"
            compact: true
            accent: !!root.obj && !root.skinned
            enabled: root.editor && root.editor.boneCount > 0
                     && root.bindTargets.length > 0
                     && !root.bindTargets.some(function(object) { return object.locked })
                     && !root.previewActive
            onClicked: root.editor.bindSkin()
        }
        FlatButton {
            text: qsTr("解除蒙皮")
            compact: true
            danger: true
            enabled: root.skinned && !root.previewActive
            onClicked: root.editor.unbindSkin()
        }
    }

    Text {
        width: parent.width
        text: qsTr("绑定以对象局部空间存储，并锁定对象变换。手动绑定会自动计算权重；FBX 导入会保留原有权重。对象选择与骨骼选择可以同时存在。")
        color: Ui.textFaint
        font.family: Ui.fontFamily
        font.pixelSize: 10
        wrapMode: Text.WordWrap
        lineHeight: 1.35
    }

    Item { width: 1; height: 4 }
}
