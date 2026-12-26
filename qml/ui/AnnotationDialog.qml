import QtQuick
import QtQuick.Controls
import "../theme"
import "../js/annotations.js" as Notes
import "../js/math3d.js" as M

Popup {
    id: dialog
    property var editor
    property var draft: null
    property string errorText: ""
    property bool loading: false
    modal: true
    focus: true
    anchors.centerIn: parent
    width: 508
    height: Math.min(parent.height - 40, form.height + 118)
    padding: 18
    closePolicy: Popup.CloseOnEscape
    background: Rectangle { color: Ui.surfaceRaised; radius: Ui.corner(12); border.color: Ui.borderStrong }

    function localTime(stamp) {
        return stamp ? Qt.formatDateTime(new Date(stamp.at), "yyyy-MM-ddTHH:mm:ss.zzz") : ""
    }

    function utcTime(value) {
        var date = value ? new Date(value) : new Date()
        if (!isFinite(date.getTime())) throw new Error(qsTr("时间格式无效"))
        return date.toISOString()
    }

    function showNote(note) {
        loading = true
        // Qt may deliver QML sequences through the signal. Detach the JSON
        // record so coordinates are ordinary arrays, just as in scene files.
        note = JSON.parse(JSON.stringify(note))
        draft = note
        errorText = ""
        content.text = note.content
        reply.text = note.reply
        kind.currentIndex = ["point", "vector", "sphere"].indexOf(note.type)
        radius.text = String(note.radius || 0.25)
        var v = note.vector || M.mul(note.normal || [0, 1, 0], 0.25)
        vx.text = String(v[0])
        vy.text = String(v[1])
        vz.text = String(v[2])
        attached.active = !!note.objectId
        readBy.text = note.read ? note.read.by : ""
        readAt.text = localTime(note.read)
        handledBy.text = note.resolution ? note.resolution.by : ""
        handledAt.text = localTime(note.resolution)
        outcome.currentIndex = note.resolution ? Notes.outcomes.indexOf(note.resolution.type) + 1 : 0
        response.text = note.resolution ? note.resolution.response : ""
        loading = false
        open()
        scroll.contentItem.contentY = 0
        if (note.origin === "agent") reply.forceActiveFocus()
        else content.forceActiveFocus()
    }

    function resetResolution() {
        outcome.currentIndex = 0
        handledBy.text = handledAt.text = response.text = ""
    }

    function reopen() {
        readBy.text = readAt.text = ""
        resetResolution()
    }

    Shortcut {
        sequences: ["Ctrl+Return", "Ctrl+Enter"]
        enabled: dialog.visible
        onActivated: dialog.submit()
    }

    function submit() {
        Qt.inputMethod.commit()
        try { saveChanges() }
        catch (e) { errorText = e.message }
    }

    function saveChanges() {
        var a = Object.assign({}, draft)
        a.content = content.text
        a.reply = reply.text
        a.type = ["point", "vector", "sphere"][kind.currentIndex]
        a.radius = Number(radius.text)
        a.vector = [Number(vx.text), Number(vy.text), Number(vz.text)]
        if (!attached.active) a.objectId = ""
        a.read = readBy.text.trim() ? { by: readBy.text, at: utcTime(readAt.text) } : null
        a.resolution = null
        if (outcome.currentIndex > 0) {
            a.resolution = { type: Notes.outcomes[outcome.currentIndex-1],
                             by: handledBy.text || qsTr("用户"), at: utcTime(handledAt.text),
                             response: response.text }
            if (!a.read) a.read = { by: a.resolution.by, at: a.resolution.at }
        }
        if (draft.id && JSON.stringify(editor.annotation(draft.id)) !== JSON.stringify(draft))
            throw new Error(qsTr("注记已变更，请重新打开"))
        var changed = a.type !== draft.type || a.objectId !== draft.objectId
            || (a.type === "sphere" && a.radius !== draft.radius)
            || (a.type === "vector" && JSON.stringify(a.vector) !== JSON.stringify(draft.vector))
        var saved = editor.saveAnnotation(a, true)
        close()
        if (changed && saved.resolution && draft.resolution) editor.annotationMoved(saved.id)
    }

    component Caption: Text {
        color: Ui.textSecondary
        font.family: Ui.fontFamily
        font.pixelSize: Ui.bodySize
        textFormat: Text.PlainText
    }
    component Field: TextField {
        height: 30
        color: Ui.text
        placeholderTextColor: Ui.inactive(Ui.textMuted)
        font.family: Ui.fontFamily
        font.pixelSize: Ui.bodySize
        selectByMouse: true
        background: Rectangle {
            color: Ui.bgSoft; radius: Ui.corner(5)
            border.color: parent.activeFocus ? Ui.accent : Ui.border
        }
    }
    component Paragraph: TextArea {
        width: form.width
        wrapMode: TextEdit.Wrap
        textFormat: TextEdit.PlainText
        color: Ui.text
        padding: 9
        selectByMouse: true
        font.family: Ui.fontFamily
        font.pixelSize: Ui.headingSize
        background: Rectangle {
            color: Ui.bgSoft; radius: Ui.corner(6)
            border.color: parent.activeFocus ? Ui.accent : Ui.border
        }
    }

    contentItem: Item {
        Caption {
            width: parent.width
            elide: Text.ElideRight
            font.pixelSize: Ui.titleSize
            color: Ui.text
            text: !draft || !draft.id ? qsTr("添加注记")
                : qsTr("注记 #%1    ·    %2 发起").arg(draft.id.slice(4)).arg(draft.author)
        }
        ScrollView {
            id: scroll
            anchors.fill: parent
            anchors.topMargin: 32
            anchors.bottomMargin: 44
            clip: true
            contentWidth: availableWidth
            Column {
                id: form
                width: scroll.availableWidth - 12
                spacing: 8
                Row {
                    spacing: 10
                    SegmentedControl {
                        id: kind
                        model: [{label: qsTr("点")}, {label: qsTr("矢量")}, {label: qsTr("范围")}]
                        onActivated: function(index) { currentIndex = index }
                    }
                    FlatButton {
                        id: attached
                        objectName: "annotationAttachment"
                        visible: !!draft && !!draft.objectId
                        text: active ? qsTr("跟随对象") : qsTr("固定在世界空间")
                        onClicked: active = !active
                    }
                }
                Row {
                    visible: kind.currentIndex === 1
                    spacing: 6
                    Caption { text: qsTr("世界矢量 XYZ"); anchors.verticalCenter: parent.verticalCenter }
                    Field { id: vx; width: 108 }
                    Field { id: vy; width: 108 }
                    Field { id: vz; width: 108 }
                }
                Row {
                    visible: kind.currentIndex === 2
                    spacing: 8
                    Caption { text: qsTr("球形半径 (m)"); anchors.verticalCenter: parent.verticalCenter }
                    Field { id: radius; width: 120 }
                }
                Caption { text: qsTr("注记内容") }
                Paragraph {
                    id: content
                    height: Math.max(78, implicitHeight)
                    onTextChanged: if (!dialog.loading && draft && draft.id) dialog.reopen()
                }
                Caption { text: qsTr("用户回复") }
                Paragraph { id: reply; height: Math.max(46, implicitHeight) }
                Row {
                    spacing: 6
                    Caption { text: qsTr("已阅"); width: 48; anchors.verticalCenter: parent.verticalCenter }
                    Field { id: readBy; width: 112; placeholderText: qsTr("已阅人") }
                    Field { id: readAt; width: 200; placeholderText: qsTr("时间 · ISO 8601") }
                    FlatButton { compact: true; height: Ui.cards ? 30 : implicitHeight; text: qsTr("清除"); onClicked: dialog.reopen() }
                }
                Row {
                    spacing: 6
                    Caption { text: qsTr("处理"); width: 48; anchors.verticalCenter: parent.verticalCenter }
                    Field { id: handledBy; width: 112; placeholderText: qsTr("处理人") }
                    Field { id: handledAt; width: 200; placeholderText: qsTr("时间 · ISO 8601") }
                    FlatButton { compact: true; height: Ui.cards ? 30 : implicitHeight; text: qsTr("清除"); onClicked: dialog.resetResolution() }
                }
                Row {
                    spacing: 12
                    ComboBox {
                        id: outcome
                        width: 150
                        height: 30
                        palette.button: Ui.bgSoft
                        palette.buttonText: Ui.text
                        palette.text: Ui.text
                        palette.base: Ui.surface
                        palette.window: Ui.surface
                        palette.dark: Ui.cards ? Ui.textSecondary : undefined
                        Binding { target: outcome.background; property: "radius"; value: Ui.corner(0) }
                        Binding { target: outcome.background; property: "border.width"; value: 1; when: Ui.cards && !outcome.visualFocus }
                        Binding { target: outcome.background; property: "border.color"; value: Ui.border; when: Ui.cards && !outcome.visualFocus }
                        model: [qsTr("待处理")].concat(Notes.outcomes.map(function(t) {
                            return Notes.label({resolution: {type: t}})
                        }))
                    }
                    FlatButton { text: qsTr("重新打开"); onClicked: dialog.reopen() }
                }
                Paragraph {
                    id: response
                    height: Math.max(55, implicitHeight)
                    placeholderText: qsTr("处理结果、回答或原因")
                    placeholderTextColor: Ui.inactive(Ui.textMuted)
                    onTextChanged: if (!dialog.loading && text && !outcome.currentIndex) outcome.currentIndex = 2
                }
            }
        }
        Row {
            anchors.bottom: parent.bottom
            spacing: 6
            FlatButton {
                text: qsTr("删除")
                visible: !!draft && !!draft.id
                danger: true
                onClicked: { editor.deleteAnnotations([draft.id]); dialog.close() }
            }
            Caption {
                width: 220; elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
                color: errorText ? Ui.danger : Ui.textMuted
                text: errorText || (draft && draft.id && draft.content !== content.text
                      ? qsTr("修改正文将清除回执") : qsTr("Ctrl+Enter 确认"))
            }
        }
        Row {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            spacing: 6
            FlatButton { text: qsTr("取消"); onClicked: dialog.close() }
            FlatButton { text: qsTr("确定"); accent: true; enabled: !!content.text.trim(); onClicked: dialog.submit() }
        }
    }
}
