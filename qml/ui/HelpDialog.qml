import QtQuick
import QtQuick.Controls
import "../js/theme.js" as Ui

Popup {
    id: root
    property string mode: "shortcuts" // shortcuts | about | license
    property var fileIo: null
    property string noticesText: ""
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
        radius: 12
        border.width: 1
        border.color: Ui.borderStrong
    }

    function showMode(next) {
        mode = next
        if (next === "license")
            loadNotices()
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
        if (mode === "license")
            loadNotices()
    }
    onOpened: {
        if (mode === "license")
            loadNotices()
    }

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
                    text: root.mode === "about" ? qsTr("关于 Mimic")
                          : root.mode === "license" ? qsTr("开源软件许可证")
                          : qsTr("操作与快捷键")
                    color: Ui.text
                    font.family: Ui.fontDisplay
                    font.pixelSize: 18
                    font.weight: 500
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

        // Shortcuts -----------------------------------------------------
        Item {
            id: shortcutsViewport
            visible: root.mode === "shortcuts"
            width: parent.width
            height: Math.min(shortcutsColumn.implicitHeight,
                             root.parent ? Math.max(260, root.parent.height - 290) : 420)

            Flickable {
                id: shortcutsFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: shortcutsColumn.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: shortcutsColumn
                    width: shortcutsFlick.width - 10
                    spacing: 13

                    Repeater {
                        model: [
                            { title: qsTr("工具与选择"),
                              rows: [
                                  { key: "Q / W / E / R", label: qsTr("选择 / 移动 / 旋转 / 缩放") },
                                  { key: qsTr("右键"), label: qsTr("上下文菜单 · 拖动切换模式") },
                                  { key: "F8", label: qsTr("对象 / 组件") },
                                  { key: "F9 / F10 / F11", label: qsTr("顶点 / 边 / 面") },
                                  { key: "4 / 5 / 6", label: qsTr("线框 / 实体 / 材质") },
                                  { key: "F / A", label: qsTr("聚焦 / 全部") },
                                  { key: "M", label: qsTr("合并顶点") },
                                  { key: "Ctrl + E", label: qsTr("挤出") },
                                  { key: "Ctrl + R", label: qsTr("环切") },
                                  { key: qsTr("多切割"), label: qsTr("拖拽切割") },
                                  { key: "Shift / Ctrl", label: qsTr("加选 / 切换") },
                                  { key: qsTr("左键拖拽"), label: qsTr("框选") },
                                  { key: "Enter / Backspace", label: qsTr("生成面确认 / 撤回") },
                                  { key: qsTr("双击注记"), label: qsTr("编辑 · Ctrl+Enter 确认") },
                                  { key: "Esc", label: qsTr("取消 / 退出") }
                              ] },
                            { title: qsTr("视口"),
                              rows: [
                                  { key: "Alt + 左键", label: qsTr("旋转") },
                                  { key: "Alt + 中键", label: qsTr("平移") },
                                  { key: "Alt + 右键 / 滚轮", label: qsTr("缩放") }
                              ] },
                            { title: qsTr("编辑"),
                              rows: [
                                  { key: "Ctrl + Z", label: qsTr("撤销") },
                                  { key: "Ctrl + Shift + Z", label: qsTr("重做") },
                                  { key: "Del / Backspace", label: qsTr("删除") },
                                  { key: "Ctrl + D", label: qsTr("复制对象") },
                                  { key: "Ctrl + G", label: qsTr("分组") },
                                  { key: "Ctrl + Shift + G", label: qsTr("取消分组") },
                                  { key: "Ctrl + A / Esc", label: qsTr("全选 / 取消") }
                              ] },
                            { title: qsTr("文件"),
                              rows: [
                                  { key: "Ctrl + N / O", label: qsTr("新建 / 打开") },
                                  { key: "Ctrl + S", label: qsTr("保存") },
                                  { key: "Ctrl + Shift + S", label: qsTr("另存为") },
                                  { key: "Ctrl + Q", label: qsTr("退出") }
                              ] }
                        ]
                        delegate: Column {
                            width: parent.width
                            spacing: 5
                            Text {
                                text: modelData.title
                                color: Ui.textMuted
                                font.family: Ui.fontFamily
                                font.pixelSize: 10
                                font.letterSpacing: 0.6
                                font.capitalization: Font.AllUppercase
                            }
                            Repeater {
                                model: modelData.rows
                                delegate: Item {
                                    width: parent.width
                                    height: 22
                                    Text {
                                        anchors.left: parent.left
                                        text: modelData.label
                                        color: Ui.textSecondary
                                        font.family: Ui.fontFamily
                                        font.pixelSize: 11
                                    }
                                    Text {
                                        anchors.right: parent.right
                                        text: modelData.key
                                        color: Ui.accent
                                        font.family: Ui.monoFamily
                                        font.pixelSize: 9
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: shortcutsFlick.contentHeight > shortcutsFlick.height
                z: 5
                width: 4
                radius: 2
                x: shortcutsViewport.width - width - 3
                height: Math.max(26, shortcutsViewport.height * shortcutsViewport.height
                                     / shortcutsFlick.contentHeight)
                y: (shortcutsViewport.height - height)
                   * Math.max(0, Math.min(1, shortcutsFlick.contentY
                       / Math.max(1, shortcutsFlick.contentHeight - shortcutsFlick.height)))
                color: Ui.alpha(Ui.accent, 0.42)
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
                text: qsTr("轻量 3D 建模工具")
                color: Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                text: qsTr("版本 v%1").arg(Qt.application.version)
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 11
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
                    font.pixelSize: 10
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
