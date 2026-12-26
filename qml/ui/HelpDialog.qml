import QtQuick
import QtQuick.Controls
import "../theme"
import "../js/shortcuts.js" as Shortcuts

Popup {
    id: root
    property string mode: "shortcuts" // shortcuts | about | license
    property var fileIo: null
    property string noticesText: ""
    readonly property string aboutTitle: Ui.whack ? qsTr("关于 Whack") : qsTr("关于 Mimic")
    readonly property var sections: Shortcuts.sections(Ui.whack)
    signal closeRequested()

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 520
    padding: 22
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle {
        color: Ui.surfaceRaised
        radius: Ui.corner(12)
        border.width: 1
        border.color: Ui.borderStrong
    }

    function showMode(next) {
        if (mode === next && next === "license")
            loadNotices()
        mode = next
    }

    function loadNotices() {
        if (!fileIo) {
            noticesText = qsTr("许可信息不可用。")
            return
        }
        var text = fileIo.readText(Qt.resolvedUrl("qrc:/THIRD_PARTY_NOTICES.txt"))
        if (fileIo.lastError !== "")
            noticesText = fileIo.lastError
        else
            noticesText = text
    }

    onModeChanged: {
        if (mode === "license") {
            licenseFlick.contentY = 0
            loadNotices()
        }
    }
    onAboutToShow: shortcutsFlick.contentY = 0

    contentItem: Column {
        spacing: 14

        Item {
            width: parent.width
            height: 34
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                BrandMark { visible: root.mode === "about"; width: 34; height: 34 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mode === "about" ? root.aboutTitle
                          : root.mode === "license" ? qsTr("开源软件许可证")
                          : qsTr("操作与快捷键")
                    color: Ui.text
                    font.family: Ui.fontDisplay
                    font.pixelSize: Ui.titleSize
                    font.weight: Ui.actionWeight
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                tooltip: qsTr("关闭")
                buttonSize: 28
                onClicked: root.closeRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Ui.borderSoft
        }

        Flickable {
            id: shortcutsFlick
            objectName: "shortcutList"
            visible: root.mode === "shortcuts"
            width: parent.width
            height: Math.min(contentHeight,
                             root.parent ? Math.max(240, root.parent.height - 240) : 420)
            contentWidth: width
            contentHeight: shortcutsColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: shortcutsColumn
                width: shortcutsFlick.width - 12
                spacing: 16
                Repeater {
                    model: root.sections
                    delegate: Column {
                        id: section
                        required property var modelData
                        required property int index
                        width: shortcutsColumn.width

                        Text {
                            height: 28
                            leftPadding: 10
                            verticalAlignment: Text.AlignVCenter
                            text: section.modelData.title
                            color: Ui.text
                            font.family: Ui.fontFamily
                            font.pixelSize: Ui.headingSize
                            font.weight: Ui.headingWeight
                        }
                        Repeater {
                            model: section.modelData.rows
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                objectName: "shortcutRow-" + section.index + "-" + index
                                width: section.width
                                height: Math.max(30, action.implicitHeight + 10, key.implicitHeight + 10)
                                radius: Ui.rowRadius
                                color: index % 2 === 0 ? Ui.surface : Ui.cards ? Ui.bgSoft : Ui.surfaceHigh
                                Text {
                                    id: action
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    anchors.right: key.left
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData[0]
                                    wrapMode: Text.Wrap
                                    color: Ui.text
                                    font.family: Ui.fontFamily
                                    font.pixelSize: Ui.bodySize
                                }
                                Text {
                                    id: key
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData[1]
                                    width: Math.min(implicitWidth, parent.width * .46)
                                    horizontalAlignment: Text.AlignRight
                                    wrapMode: Text.Wrap
                                    color: Ui.accentBright
                                    font.family: Ui.monoFamily
                                    font.pixelSize: Ui.bodySize
                                }
                            }
                        }
                    }
                }
            }
        }

        // About ---------------------------------------------------------
        Column {
            visible: root.mode === "about"
            width: parent.width
            spacing: 10

            Item {
                width: parent.width
                height: 58
                BrandLogo {
                    anchors.centerIn: parent
                    width: 190
                    height: 52
                }
            }
            Text {
                width: parent.width
                text: Ui.whack ? qsTr("轻量 3D 动画编辑器") : qsTr("轻量 3D 建模工具")
                color: Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: Ui.bodySize
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                text: qsTr("版本 v%1").arg(Qt.application.version)
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: Ui.captionSize
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Ui.bodySize
                color: Ui.textSecondary
                text: qsTr("AI 开发协作") + "  ·  DeepSeek  ·  Codex / GPT"
            }
        }

        // Licenses ------------------------------------------------------
        Item {
            id: licenseViewport
            visible: root.mode === "license"
            width: parent.width
            height: Math.min(licenseText.implicitHeight,
                             root.parent ? Math.max(260, root.parent.height - 290) : 420)

            Flickable {
                id: licenseFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: licenseText.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: licenseText
                    width: licenseFlick.width - 10
                    text: root.noticesText
                    textFormat: Text.PlainText
                    color: Ui.textSecondary
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.captionSize
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: 1.3
                }
            }

            Rectangle {
                visible: licenseFlick.contentHeight > licenseFlick.height
                z: 5
                width: 4
                radius: 2
                x: licenseViewport.width - width - 3
                height: Math.max(26, licenseViewport.height * licenseViewport.height
                                     / licenseFlick.contentHeight)
                y: (licenseViewport.height - height)
                   * Math.max(0, Math.min(1, licenseFlick.contentY
                       / Math.max(1, licenseFlick.contentHeight - licenseFlick.height)))
                color: Ui.alpha(Ui.accent, 0.42)
            }
        }

        Item {
            width: parent.width
            height: 32
            FlatButton {
                visible: root.mode === "about"
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("开源软件许可证")
                compact: true
                onClicked: root.showMode("license")
            }
            FlatButton {
                visible: root.mode === "license"
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("返回")
                icon: "chevronLeft"
                compact: true
                onClicked: root.showMode("about")
            }
            FlatButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("关闭")
                onClicked: root.closeRequested()
            }
        }
    }
}
