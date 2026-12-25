import QtQuick
import QtQuick.Controls
import "../js/theme.js" as Ui

Popup {
    id: popup
    property string title: qsTr("确认")
    property string message: ""
    property string detail: ""
    property string acceptText: qsTr("确定")
    property string rejectText: qsTr("取消")
    property string alternateText: ""
    property bool destructive: false
    property bool showReject: true
    property bool showAlternate: false

    signal accepted()
    signal rejected()
    signal alternated()

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 430
    padding: 22
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape

    background: Rectangle {
        color: Ui.surfaceRaised
        radius: 12
        border.width: 1
        border.color: Ui.borderStrong
    }

    contentItem: Column {
        spacing: 12

        Text {
            width: parent.width
            text: popup.title
            color: Ui.text
            font.family: Ui.fontDisplay
            font.pixelSize: Ui.titleSize
            font.weight: Ui.actionWeight
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            visible: popup.message !== ""
            text: popup.message
            color: Ui.textSecondary
            font.family: Ui.fontFamily
            font.pixelSize: Ui.bodySize
            lineHeight: 1.5
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            visible: popup.detail !== ""
            text: popup.detail
            color: Ui.textMuted
            font.family: Ui.monoFamily
            font.pixelSize: Ui.captionSize
            wrapMode: Text.WrapAnywhere
        }

        Item {
            width: parent.width
            height: buttonRow.implicitHeight
            Row {
                id: buttonRow
                anchors.right: parent.right
                spacing: 8
                FlatButton {
                    visible: popup.showReject
                    text: popup.rejectText
                    onClicked: {
                        popup.rejectedCalled = true
                        popup.close()
                        popup.rejected()
                    }
                }
                FlatButton {
                    visible: popup.showAlternate
                    text: popup.alternateText
                    danger: true
                    onClicked: {
                        popup.alternateCalled = true
                        popup.close()
                        popup.alternated()
                    }
                }
                FlatButton {
                    text: popup.acceptText
                    accent: !popup.destructive
                    onClicked: {
                        popup.acceptedCalled = true
                        popup.close()
                        popup.accepted()
                    }
                }
            }
        }
    }

    onClosed: {
        // CloseOnEscape behaves like Cancel.
        if (!acceptedCalled && !rejectedCalled && !alternateCalled && popup.showReject)
            popup.rejected()
        acceptedCalled = false
        rejectedCalled = false
        alternateCalled = false
    }

    property bool acceptedCalled: false
    property bool rejectedCalled: false
    property bool alternateCalled: false

    function openWith(config) {
        if (config.title !== undefined) title = config.title
        if (config.message !== undefined) message = config.message
        if (config.detail !== undefined) detail = config.detail
        if (config.acceptText !== undefined) acceptText = config.acceptText
        if (config.rejectText !== undefined) rejectText = config.rejectText
        if (config.alternateText !== undefined) alternateText = config.alternateText
        if (config.destructive !== undefined) destructive = config.destructive
        if (config.showReject !== undefined) showReject = config.showReject
        if (config.showAlternate !== undefined) showAlternate = config.showAlternate
        acceptedCalled = false
        rejectedCalled = false
        alternateCalled = false
        open()
    }
}
