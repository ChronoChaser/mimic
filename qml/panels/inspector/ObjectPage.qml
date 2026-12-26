import QtQuick
import "../../ui"
import "../../theme"

Column {
    id: root
    property var editor: null
    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property bool skinned: obj && obj.skin && obj.skin.enabled
    readonly property bool editable: obj && !obj.locked && !skinned
    readonly property bool originEditable: editable && !editor.bonePreviewActive
                                            && !editor.faceCreateActive && !editor.transactionActive
    readonly property var originWorld: {
        rev
        return obj ? editor.objectWorldTransform(obj).position : [0, 0, 0]
    }
    readonly property var position: { rev; return obj ? obj.position.slice() : [0, 0, 0] }
    readonly property var eulerRotation: { rev; return obj ? obj.rotation.slice() : [0, 0, 0] }
    readonly property var objectScale: { rev; return obj ? obj.scale.slice() : [1, 1, 1] }
    readonly property int uniqueVerts: { rev; return obj && obj.mesh ? obj.mesh.uniqueToVertices.length : 0 }
    readonly property int faces: { rev; return obj && obj.mesh ? obj.mesh.faces.length : 0 }
    readonly property string typeLabel: editor ? editor.objectTypeLabel(obj) : ""
    readonly property string parentName: {
        rev
        if (!obj || !obj.parentId || !editor || !editor.objectById[obj.parentId])
            return qsTr("无父级")
        return editor.objectById[obj.parentId].name
    }
    readonly property var parentItems: {
        rev
        var result = [{ id: "", label: qsTr("无父级"), checked: !obj || !obj.parentId }]
        if (!editor || !obj)
            return result
        for (var i = 0; i < editor.objects.length; ++i) {
            var candidate = editor.objects[i]
            if (candidate.id === obj.id || editor.isObjectAncestor(obj.id, candidate.id))
                continue
            result.push({ id: candidate.id, label: candidate.name,
                          checked: candidate.id === obj.parentId })
        }
        return result
    }

    width: parent ? parent.width : 278
    x: 0
    spacing: 10

    function setVec(kind, axis, value) {
        if (!obj || !editable)
            return
        var arr = (obj[kind] || [0, 0, 0]).slice()
        arr[axis] = value
        var patch = {}
        patch[kind] = arr
        editor.setObjectTransform(obj.id, patch)
    }

    // ------------------------------------------------------------------
    // Empty state

    Rectangle {
        visible: !root.obj
        width: parent.width
        height: 112
        radius: Ui.corner(8)
        color: Ui.bgSoft
        border.width: 1
        border.color: Ui.borderSoft

        Column {
            anchors.centerIn: parent
            width: parent.width - 30
            spacing: 7
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "select"
                size: 22
                color: Ui.textFaint
            }
            Text {
                width: parent.width
                text: qsTr("没有选中的对象")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.bodySize
                horizontalAlignment: Text.AlignHCenter
            }
            FlatButton {
                anchors.horizontalCenter: parent.horizontalCenter
                compact: true
                text: qsTr("添加立方体")
                icon: "plus"
                visible: editor && editor.objectCount === 0
                onClicked: editor.addPrimitive("box")
            }
        }
    }

    // ------------------------------------------------------------------
    // Object meta

    Rectangle {
        visible: !!root.obj
        width: parent.width
        height: 64
        radius: Ui.corner(8)
        color: Ui.bgSoft
        border.width: 1
        border.color: Ui.borderSoft

        Rectangle {
            x: 10
            y: 10
            width: 42
            height: 42
            radius: Ui.corner(7)
            color: root.obj && root.obj.material ? Ui.alpha(root.obj.material.color, 0.22)
                                                  : Ui.surfaceHigh
            border.width: 1
            border.color: Ui.alpha(root.obj && root.obj.material
                                   ? root.obj.material.color : "#FFFFFF", 0.35)
            Icon {
                anchors.centerIn: parent
                name: root.obj && editor ? editor.kindIcon(root.obj.kind) : "mesh"
                size: 21
                color: Ui.text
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
                text: root.obj ? root.obj.name : ""
                enabled: !!root.obj && !root.obj.locked
                textPixelSize: Ui.bodySize
                onEdited: function(text) {
                    if (root.obj)
                        root.editor.renameObject(root.obj.id, text)
                }
            }
            Text {
                text: root.obj
                      ? root.typeLabel + "  ·  " + root.uniqueVerts + " " + qsTr("顶点")
                        + "  ·  " + root.faces + " " + qsTr("面")
                      : ""
                color: Ui.textFaint
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
                elide: Text.ElideRight
            }
        }
    }

    // ------------------------------------------------------------------
    // Transform

    SectionHeader {
        visible: !!root.obj
        width: parent.width
        title: qsTr("变换")
        hint: root.obj && root.obj.parentId ? qsTr("相对父级") : qsTr("世界坐标")
        line: true
    }

    TransformRow {
        visible: !!root.obj
        width: parent.width
        label: qsTr("位置")
        values: root.position
        decimals: 3
        step: 0.05
        enabled: root.editable
        onEdited: function(axis, value) { root.setVec("position", axis, value) }
    }
    TransformRow {
        visible: !!root.obj
        width: parent.width
        label: qsTr("旋转")
        values: root.eulerRotation
        decimals: 2
        step: 0.5
        minimum: -3600
        maximum: 3600
        enabled: root.editable
        onEdited: function(axis, value) { root.setVec("rotation", axis, value) }
    }
    TransformRow {
        visible: !!root.obj
        width: parent.width
        label: qsTr("缩放")
        values: root.objectScale
        decimals: 3
        step: 0.05
        minimum: 0.001
        enabled: root.editable
        onEdited: function(axis, value) { root.setVec("scale", axis, value) }
    }

    Item {
        visible: !!root.obj
        width: parent.width
        height: 30
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("父级")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: Ui.bodySize
        }
        FlatButton {
            id: parentButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(178, parent.width - 56)
            compact: true
            text: root.parentName
            baseColor: Ui.textSecondary
            onClicked: parentMenu.open()
        }
        MenuPopup {
            id: parentMenu
            target: parentButton
            alignRight: true
            menuWidth: 220
            items: root.parentItems
            onTriggered: function(id) {
                if (root.obj)
                    root.editor.setObjectParent(root.obj.id, id, true)
            }
        }
    }

    Rectangle {
        visible: !!root.obj && root.skinned
        width: parent.width
        height: skinHint.implicitHeight + 16
        radius: Ui.corner(6)
        color: Ui.alpha(Ui.accent, 0.08)
        border.width: 1
        border.color: Ui.alpha(Ui.accent, 0.22)
        Text {
            id: skinHint
            anchors.fill: parent
            anchors.margins: 8
            text: qsTr("已蒙皮 · 变换已锁定")
            color: Ui.accent
            font.family: Ui.fontFamily
            font.pixelSize: Ui.captionSize
            wrapMode: Text.WordWrap
            lineHeight: 1.35
        }
    }

    Row {
        visible: !!root.obj
        width: parent.width
        spacing: 12
        ToggleSwitch {
            width: Math.floor((parent.width - 12) / 2)
            label: qsTr("可见")
            checked: root.obj ? root.obj.visible : true
            onToggled: function(value) {
                if (root.obj)
                    root.editor.setObjectVisible(root.obj.id, value)
            }
        }
        ToggleSwitch {
            width: Math.floor((parent.width - 12) / 2)
            label: qsTr("锁定")
            checked: root.obj ? root.obj.locked : false
            onToggled: function(value) {
                if (root.obj)
                    root.editor.setObjectLocked(root.obj.id, value)
            }
        }
    }

    SectionHeader {
        visible: !!root.obj
        width: parent.width
        title: qsTr("对象轴心")
        hint: qsTr("世界坐标 · 保持几何位置")
        line: true
    }

    TransformRow {
        visible: !!root.obj
        width: parent.width
        label: qsTr("轴心")
        values: root.originWorld
        enabled: root.originEditable
        onEdited: function(axis, value) {
            var point = root.originWorld.slice()
            point[axis] = value
            root.editor.setObjectOrigin(root.obj.id, point)
        }
    }

    Row {
        visible: !!root.obj
        width: parent.width
        spacing: 6
        FlatButton {
            compact: true
            text: qsTr("包围盒中心")
            enabled: root.originEditable
            onClicked: root.editor.centerObjectOrigin(root.obj.id)
        }
        FlatButton {
            compact: true
            text: qsTr("所选组件中心")
            tooltip: qsTr("选中顶点、边或面后，将轴心移到所选顶点的平均位置")
            enabled: root.originEditable && !!root.obj.mesh && root.editor.componentMode
                     && (root.editor.selectedVertices.length > 0 || root.editor.selectedEdges.length > 0
                         || root.editor.selectedFaces.length > 0)
            onClicked: root.editor.originToComponents()
        }
    }

    // ------------------------------------------------------------------
    // Mesh

    SectionHeader {
        visible: !!root.obj && !!root.obj.mesh
        width: parent.width
        title: qsTr("网格")
        hint: root.obj && root.obj.skin && root.obj.skin.enabled
              ? qsTr("蒙皮已绑定") : qsTr("可编辑")
        line: true
    }

    Row {
        visible: !!root.obj && !!root.obj.mesh
        width: parent.width
        spacing: 6
        FlatButton {
            text: qsTr("编辑网格")
            icon: "vertex"
            compact: true
            enabled: root.editable
            onClicked: root.editor.setSelectionMode("vertex")
        }
        FlatButton {
            text: qsTr("复制")
            icon: "duplicate"
            compact: true
            onClicked: root.editor.duplicateSelectedObjects()
        }
        FlatButton {
            text: qsTr("删除")
            icon: "trash"
            compact: true
            danger: true
            onClicked: root.editor.deleteSelectedObjects()
        }
    }

    Item { width: 1; height: 4 }
}
