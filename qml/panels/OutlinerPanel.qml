import QtQuick
import QtQuick.Controls
import "../ui"
import "../theme"
import "../js/mesh.js" as Mesh

Item {
    id: root
    property var editor: null
    property int tab: 0 // 0 = objects, 1 = skeleton
    property string panelId: "outliner"
    property bool floating: false
    signal panelDragStarted(string panelId, real globalX, real globalY)
    signal panelDragMoved(string panelId, real globalX, real globalY)
    signal panelDragFinished(string panelId, real globalX, real globalY)
    signal panelToggleRequested(string panelId)
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    property var primitiveItems: {
        var result = []
        for (var i = 0; i < Mesh.PRIMITIVES.length; ++i) {
            var p = Mesh.PRIMITIVES[i]
            result.push({ id: p.kind, label: p.name, icon: p.icon })
        }
        result.push({ id: "group", label: qsTr("空组"), icon: "layer" })
        return result
    }

    Rectangle {
        anchors.fill: parent
        color: Ui.surface
        radius: Ui.cardRadius
        border.width: Ui.cards ? 1 : 0
        border.color: Ui.borderSoft
        Rectangle {
            visible: !Ui.cards
            width: 1
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: Ui.borderSoft
        }
    }

    Column {
        anchors.fill: parent
        spacing: 0

        Item {
            id: header
            width: parent.width
            height: 43
            Rectangle {
                anchors.fill: parent
                anchors.margins: Ui.rowInset
                radius: Ui.pill(6)
                color: Ui.headerFill
            }
            PanelDockHandle {
                x: 2 + Ui.rowInset
                y: 0
                floating: root.floating
                onDragStarted: function(gx, gy) { root.panelDragStarted(root.panelId, gx, gy) }
                onDragMoved: function(gx, gy) { root.panelDragMoved(root.panelId, gx, gy) }
                onDragFinished: function(gx, gy) { root.panelDragFinished(root.panelId, gx, gy) }
                onDoubleClicked: root.panelToggleRequested(root.panelId)
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 24 + Ui.rowInset
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("大纲")
                color: Ui.onHeader(Ui.text)
                font.family: Ui.fontFamily
                font.pixelSize: Ui.headingSize
                font.weight: Ui.headingWeight
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 58 + Ui.rowInset
                anchors.verticalCenter: parent.verticalCenter
                text: root.editor ? (root.tab === 0 ? root.editor.objectCount
                                                     : root.editor.boneCount) : 0
                color: Ui.onHeader(Ui.textFaint)
                font.family: Ui.monoFamily
                font.pixelSize: Ui.captionSize
            }
            IconButton {
                anchors.right: topAddButton.left
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                icon: root.floating ? "minimize" : "maximize"
                onHeader: true
                tooltip: root.floating ? qsTr("停靠面板") : qsTr("浮动面板")
                buttonSize: 24
                iconSize: 12
                onClicked: root.panelToggleRequested(root.panelId)
            }
            IconButton {
                id: topAddButton
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                icon: "plus"
                onHeader: true
                tooltip: root.tab === 0 ? qsTr("添加对象") : qsTr("添加关节")
                buttonSize: 26
                iconSize: 15
                onClicked: {
                    if (root.tab === 0)
                        topAddMenu.open()
                    else
                        root.editor.addBone({})
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Ui.barLine
        }

        Row {
            x: Ui.rowInset
            width: parent.width - Ui.rowInset * 2
            height: 36
            Item {
                width: parent.width / 2
                height: parent.height
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: Ui.cards ? 5 : 0
                    anchors.bottomMargin: Ui.cards ? 5 : 0
                    radius: Ui.cards ? 13 : 0
                    color: root.tab !== 0 ? "transparent"
                                           : Ui.cards ? Ui.accentSoft : Ui.alpha(Ui.accent, 0.04)
                }
                Rectangle {
                    visible: !Ui.cards && root.tab === 0
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    height: 2
                    radius: 1
                    color: Ui.accent
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Icon { name: "cube"; size: 13; color: root.tab === 0 ? Ui.accentBright : Ui.textMuted }
                    Text {
                        text: qsTr("场景")
                        color: root.tab === 0 ? Ui.text : Ui.textMuted
                        font.family: Ui.fontFamily
                        font.pixelSize: Ui.bodySize
                        font.weight: root.tab === 0 ? Ui.actionWeight : Ui.bodyWeight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = 0
                }
            }
            Item {
                width: parent.width / 2
                height: parent.height
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: Ui.cards ? 5 : 0
                    anchors.bottomMargin: Ui.cards ? 5 : 0
                    radius: Ui.cards ? 13 : 0
                    color: root.tab !== 1 ? "transparent"
                                           : Ui.cards ? Ui.accentSoft : Ui.alpha(Ui.accent, 0.04)
                }
                Rectangle {
                    visible: !Ui.cards && root.tab === 1
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    height: 2
                    radius: 1
                    color: Ui.accent
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Icon { name: "bone"; size: 13; color: root.tab === 1 ? Ui.accentBright : Ui.textMuted }
                    Text {
                        text: qsTr("骨架")
                        color: root.tab === 1 ? Ui.text : Ui.textMuted
                        font.family: Ui.fontFamily
                        font.pixelSize: Ui.bodySize
                        font.weight: root.tab === 1 ? Ui.actionWeight : Ui.bodyWeight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = 1
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Ui.barLine
        }

        // -------------------------------------------------------------
        // Object list

        Item {
            width: parent.width
            height: parent.height - 43 - 1 - 36 - 1 - 48
            visible: root.tab === 0

            ListView {
                id: objectView
                anchors.fill: parent
                clip: true
                model: root.editor ? root.editor.objectList : null
                spacing: 1
                topMargin: 6
                bottomMargin: 6
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: objectRow
                    required property string objectId
                    required property string name
                    required property string icon
                    required property bool isVisible
                    required property bool locked
                    required property bool hasSkin
                    required property string swatch
                    required property string parentId
                    required property int depth
                    required property bool hasChildren
                    required property bool expanded

                    width: objectView.width
                    height: 34
                    property real indent: depth * 13 + Ui.rowInset
                    property bool dropTarget: root.editor && root.editor.materialDropTarget === objectId
                    property bool selected: root.editor && root.editor.isObjectSelected(objectId)
                    property bool active: root.editor && root.editor.activeObjectId === objectId

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: Ui.rowInset
                        anchors.rightMargin: Ui.rowInset
                        radius: Ui.rowRadius
                        border.color: objectRow.dropTarget ? Ui.info : "transparent"
                        color: objectRow.dropTarget ? Ui.alpha(Ui.info, 0.24)
                               : objectRow.active ? Ui.rowActive
                               : objectRow.selected ? Ui.rowSelected
                               : rowHover.hovered ? Ui.surfaceHover : "transparent"
                    }
                    Rectangle {
                        visible: !Ui.cards
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: objectRow.active ? 2 : 0
                        color: Ui.accent
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: function(mouse) {
                            if (root.editor.componentMode && root.editor.targetMesh(objectRow.objectId))
                                return
                            root.editor.selectObject(objectRow.objectId,
                                                     (mouse.modifiers & Qt.ShiftModifier) !== 0,
                                                     (mouse.modifiers & Qt.ControlModifier) !== 0)
                        }
                    }
                    HoverHandler { id: rowHover }

                    Item {
                        x: 6 + objectRow.indent
                        width: 15
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        visible: objectRow.hasChildren
                        Icon {
                            anchors.centerIn: parent
                            name: objectRow.expanded ? "chevronDown" : "chevronRight"
                            size: 9
                            color: Ui.textMuted
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.editor.toggleObjectExpanded(objectRow.objectId)
                        }
                    }

                    Rectangle {
                        x: 23 + objectRow.indent
                        width: 18
                        height: 18
                        radius: Ui.corner(4)
                        anchors.verticalCenter: parent.verticalCenter
                        color: Ui.bgSoft
                        Icon {
                            anchors.centerIn: parent
                            name: objectRow.icon
                            size: 12
                            color: objectRow.active ? Ui.accentBright : Ui.textMuted
                        }
                    }
                    Rectangle {
                        x: 47 + objectRow.indent
                        width: 5
                        height: 5
                        radius: 2.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: objectRow.swatch
                        border.width: 1
                        border.color: Ui.hairlineAt(0.18)
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 58 + objectRow.indent
                        anchors.right: iconsRow.left
                        anchors.rightMargin: 7
                        anchors.verticalCenter: parent.verticalCenter
                        text: objectRow.name
                        color: objectRow.isVisible ? (objectRow.active ? Ui.text : Ui.textSecondary)
                                                 : Ui.inactive(Ui.textFaint)
                        font.family: Ui.fontFamily
                        font.pixelSize: Ui.bodySize
                        elide: Text.ElideRight
                    }

                    Row {
                        id: iconsRow
                        anchors.right: parent.right
                        anchors.rightMargin: 7 + Ui.rowInset
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Icon {
                            visible: objectRow.hasSkin
                            name: "bone"
                            size: 12
                            color: Ui.accent
                            opacity: 0.8
                        }
                        Icon {
                            visible: objectRow.locked
                            name: "lock"
                            size: 11
                            color: Ui.textFaint
                        }
                        Icon {
                            visible: !objectRow.isVisible || rowHover.hovered
                            name: objectRow.isVisible ? "eye" : "eyeOff"
                            size: 13
                            color: objectRow.isVisible ? Ui.textMuted : Ui.inactive(Ui.textFaint)
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -5
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.editor.setObjectVisible(objectRow.objectId,
                                                                       !objectRow.isVisible)
                            }
                        }
                    }
                }

                MaterialDropArea {
                    parent: objectView
                    editor: root.editor
                    targetAt: function(x, y) {
                        var row = objectView.itemAt(x + objectView.contentX, y + objectView.contentY)
                        return row ? row.objectId : ""
                    }
                }

                Rectangle {
                    visible: objectView.contentHeight > objectView.height + 4
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    y: objectView.visibleArea.yPosition * objectView.height
                    width: 3
                    height: Math.max(26, objectView.visibleArea.heightRatio * objectView.height)
                    radius: 1.5
                    color: Ui.alpha(Ui.text, 0.13)
                }
            }

            Column {
                visible: root.editor && root.editor.objectCount === 0
                anchors.centerIn: parent
                width: parent.width - 36
                spacing: 8
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "layer"
                    size: 24
                    color: Ui.textFaint
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("场景中还没有对象")
                    color: Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.bodySize
                }
                FlatButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("添加立方体")
                    icon: "plus"
                    compact: true
                    onClicked: root.editor.addPrimitive("box")
                }
            }
        }

        // -------------------------------------------------------------
        // Skeleton list

        Item {
            width: parent.width
            height: parent.height - 43 - 1 - 36 - 1
            visible: root.tab === 1

            ListView {
                id: boneView
                anchors.fill: parent
                clip: true
                model: root.editor ? root.editor.boneList : null
                spacing: 1
                topMargin: 6
                bottomMargin: 52
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: boneRow
                    required property string boneId
                    required property string name
                    required property int depth
                    width: boneView.width
                    height: 32
                    property bool active: root.editor && root.editor.activeBoneId === boneId

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: Ui.rowInset
                        anchors.rightMargin: Ui.rowInset
                        radius: Ui.rowRadius
                        color: boneRow.active ? Ui.rowActive
                               : boneHover.hovered ? Ui.surfaceHover : "transparent"
                    }
                    Rectangle {
                        visible: !Ui.cards && boneRow.active
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 2
                        color: Ui.accent
                    }
                    Item {
                        x: 12 + boneRow.depth * 14
                        width: 18
                        height: 18
                        anchors.verticalCenter: parent.verticalCenter
                        Icon {
                            anchors.centerIn: parent
                            name: "joint"
                            size: 13
                            color: boneRow.active ? Ui.accentBright : Ui.textMuted
                        }
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 35 + boneRow.depth * 14
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: boneRow.name
                        color: boneRow.active ? Ui.text : Ui.textSecondary
                        font.family: Ui.fontFamily
                        font.pixelSize: Ui.bodySize
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: boneHit
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.editor.selectBone(boneRow.boneId)
                    }
                    HoverHandler { id: boneHover }
                }
            }

            Column {
                visible: root.editor && root.editor.boneCount === 0
                anchors.centerIn: parent
                width: parent.width - 36
                spacing: 8
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "bone"
                    size: 24
                    color: Ui.textFaint
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("还没有骨架")
                    color: Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.bodySize
                    wrapMode: Text.WordWrap
                }
                FlatButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("添加关节")
                    icon: "plus"
                    compact: true
                    onClicked: root.editor.addBone({})
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 46
                color: Ui.cards ? "transparent" : Ui.surface
                Rectangle {
                    anchors.top: parent.top
                    width: parent.width
                    height: 1
                    color: Ui.borderSoft
                }
                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6
                    FlatButton {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("绑定蒙皮")
                        icon: "bone"
                        compact: true
                        accent: false
                        enabled: root.editor && root.editor.boneCount > 0
                                 && root.editor.selectedObjectIds.length > 0
                        onClicked: root.editor.bindSkin()
                    }
                    Item { width: 1; height: 1 }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "plus"
                        tooltip: qsTr("添加关节")
                        buttonSize: 27
                        iconSize: 15
                        onClicked: root.editor.addBone({})
                    }
                    IconButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "trash"
                        tooltip: qsTr("删除选中关节")
                        buttonSize: 27
                        iconSize: 15
                        enabled: root.editor && root.editor.activeBoneId !== ""
                        onClicked: root.editor.deleteBone(root.editor.activeBoneId)
                    }
                }
            }
        }

        // -------------------------------------------------------------
        // Object footer

        Item {
            width: parent.width
            height: visible ? 48 : 0
            visible: root.tab === 0
            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: Ui.borderSoft
            }
            Row {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 4
                FlatButton {
                    id: addButton
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("添加对象")
                    icon: "plus"
                    compact: true
                    onClicked: addMenu.open()
                }
                Item { width: 1; height: 1 }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "duplicate"
                    tooltip: qsTr("复制 (Ctrl+D)")
                    buttonSize: 27
                    iconSize: 15
                    enabled: root.editor && root.editor.selectedObjectIds.length > 0
                    onClicked: root.editor.duplicateSelectedObjects()
                }
                IconButton {
                    id: groupButton
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "layer"
                    tooltip: qsTr("分组")
                    buttonSize: 27
                    iconSize: 15
                    enabled: root.editor && root.editor.selectedObjectIds.length > 0
                    onClicked: groupMenu.open()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "trash"
                    tooltip: qsTr("删除 (Del)")
                    buttonSize: 27
                    iconSize: 15
                    enabled: root.editor && root.editor.selectedObjectIds.length > 0
                    onClicked: root.editor.deleteSelectedObjects()
                }
            }
        }
    }

    Connections {
        target: root.editor
        enabled: root.editor !== null
        function onSelectionModeChanged() {
            if (root.editor.selectionMode === "bone")
                root.tab = 1
            else if (root.tab === 1)
                root.tab = 0
        }
    }

    MenuPopup {
        id: topAddMenu
        target: topAddButton
        header: qsTr("添加对象")
        menuWidth: 210
        items: root.primitiveItems
        onTriggered: function(id) {
            if (id === "group")
                root.editor.addGroup()
            else
                root.editor.addPrimitive(id)
        }
    }

    MenuPopup {
        id: addMenu
        target: addButton
        dropUp: true
        header: qsTr("添加对象")
        menuWidth: 210
        items: root.primitiveItems
        onTriggered: function(id) {
            if (id === "group")
                root.editor.addGroup()
            else
                root.editor.addPrimitive(id)
        }
    }

    MenuPopup {
        id: groupMenu
        target: groupButton
        dropUp: true
        header: qsTr("分组")
        menuWidth: 220
        items: [
            { id: "group", label: qsTr("分组所选"), icon: "layer",
              shortcut: "Ctrl+G", enabled: root.editor && root.editor.canGroupSelection },
            { id: "ungroup", label: qsTr("取消分组"), icon: "minus",
              shortcut: "Ctrl+Shift+G", enabled: root.editor && root.editor.canUngroupSelection }
        ]
        onTriggered: function(id) {
            if (!root.editor)
                return
            if (id === "group")
                root.editor.groupSelectedObjects()
            else if (id === "ungroup")
                root.editor.ungroupSelectedObjects()
        }
    }
}
