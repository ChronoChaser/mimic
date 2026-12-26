import QtQuick
import QtQuick.Controls
import "../../ui"
import "../../theme"
import "../../js/annotations.js" as Notes

Column {
    id: page
    property var editor
    property int filter: 0
    property var notes: editor ? editor.annotations : []
    property var matches: notes.filter(function(a) {
        return (!filter || Notes.done(a) === (filter === 2))
            && (a.content + " " + a.author + " " + a.reply + " " + a.id).toLowerCase()
                .indexOf(search.text.trim().toLowerCase()) >= 0
    })
    signal reveal(real top, real bottom)
    spacing: 7
    function ids(doneOnly) {
        return notes.filter(function(a) { return !doneOnly || Notes.done(a) })
                    .map(function(a) { return a.id })
    }
    function follow() {
        if (!editor || !editor.activeAnnotationId) return
        for (var i = 0; i < rows.count; ++i) {
            var row = rows.itemAt(i)
            if (row && row.note.id === editor.activeAnnotationId) {
                reveal(row.y, row.y + row.height)
                return
            }
        }
        if (filter || search.text) {
            filter = 0
            search.clear()
            Qt.callLater(page.follow)
        }
    }
    Connections {
        target: page.editor
        function onActiveAnnotationIdChanged() { Qt.callLater(page.follow) }
    }
    Row {
        spacing: 4
        TextField {
            id: search
            width: page.width - 68
            height: 30
            selectByMouse: true
            color: Ui.text
            placeholderText: qsTr("搜索注记 (%1)").arg(page.notes.length)
            placeholderTextColor: Ui.inactive(Ui.textMuted)
            font.pixelSize: Ui.bodySize
            background: Rectangle { color: Ui.bgSoft; radius: Ui.corner(6); border.color: Ui.border }
            onActiveFocusChanged: if (Window.window) Window.window.textEntryActive = activeFocus
        }
        IconButton {
            icon: "plus"; buttonSize: 30
            tooltip: qsTr("在选择中心或相机目标处添加注记")
            onClicked: editor.annotateSelection()
        }
        IconButton {
            id: menuButton
            icon: "more"; buttonSize: 30
            tooltip: qsTr("管理注记")
            onClicked: menu.open()
        }
        MenuPopup {
            id: menu
            target: menuButton
            alignRight: true
            items: [
                { id: "all", label: qsTr("显示全部注记") },
                { id: "none", label: qsTr("隐藏全部注记") },
                { id: "hide", label: qsTr("隐藏已处理") },
                { id: "delete", label: qsTr("删除已处理"), danger: true }
            ]
            onTriggered: function(id) {
                if (id === "delete") editor.deleteAnnotations(page.ids(true))
                else editor.setAnnotationsVisible(page.ids(id === "hide"), id === "all")
            }
        }
    }
    SegmentedControl {
        currentIndex: page.filter
        model: [{label: qsTr("全部")}, {label: qsTr("待处理")}, {label: qsTr("已处理")}]
        onActivated: function(index) { page.filter = index }
    }
    Text {
        visible: !page.matches.length
        width: parent.width
        color: Ui.textMuted
        text: page.notes.length ? qsTr("没有匹配的注记") : qsTr("用注记工具在视口中点击放置")
        font.pixelSize: Ui.bodySize
    }
    Repeater {
        id: rows
        model: page.matches
        delegate: Rectangle {
            id: card
            property var note: modelData
            property bool selected: !!editor && editor.activeAnnotationId === note.id
            width: page.width
            height: 65
            color: selected ? Ui.accentSoft : hit.containsMouse ? Ui.surfaceHover : Ui.bgSoft
            radius: Ui.corner(6)
            border.color: selected ? Ui.accent : Ui.borderSoft
            Text {
                x: 10; y: 9; width: parent.width - 54
                text: "#" + card.note.id.slice(4) + "  ·  " + Notes.label(card.note)
                      + "  ·  " + (card.note.origin === "agent" ? "Agent" : qsTr("用户"))
                      + (card.note.objectId && editor && editor.objectById[card.note.objectId]
                         ? "  ·  " + editor.objectById[card.note.objectId].name : "")
                color: Notes.done(card.note) ? Ui.success : Ui.accent
                font.pixelSize: Ui.bodySize; elide: Text.ElideRight; textFormat: Text.PlainText
            }
            Text {
                x: 10; y: 33; width: parent.width - 54
                text: card.note.content.replace(/\s+/g, " ")
                font.pixelSize: Ui.headingSize; color: Ui.text; elide: Text.ElideRight; textFormat: Text.PlainText
            }
            MouseArea {
                id: hit
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(mouse) {
                    editor.selectAnnotation(card.note.id)
                    if (mouse.button === Qt.RightButton) rowMenu.open()
                }
                onDoubleClicked: editor.annotationRequested(editor.annotation(card.note.id))
            }
            MenuPopup {
                id: rowMenu
                target: card
                alignRight: true
                items: [
                    { id: "focus", label: qsTr("聚焦"), shortcut: "F" },
                    { id: "edit", label: qsTr("编辑") },
                    { id: "reopen", label: qsTr("重新打开"), enabled: !!card.note.read },
                    { id: "remove", label: qsTr("删除"), danger: true }
                ]
                onTriggered: function(id) {
                    var note = editor.annotation(card.note.id)
                    if (id === "focus") editor.frameSelection()
                    else if (id === "edit") editor.annotationRequested(note)
                    else if (id === "reopen") {
                        note.read = note.resolution = null
                        editor.saveAnnotation(note, false)
                    } else if (id === "remove") editor.deleteAnnotations([note.id])
                }
            }
            IconButton {
                anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                icon: editor && editor.hiddenAnnotations[card.note.id] ? "eyeOff" : "eye"
                tooltip: qsTr("显示或隐藏")
                onClicked: editor.setAnnotationsVisible([card.note.id], !!editor.hiddenAnnotations[card.note.id])
            }
        }
    }
}
