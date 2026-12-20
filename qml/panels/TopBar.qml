import QtQuick
import QtQuick.Controls
import "../ui"
import "../js/theme.js" as Ui

Item {
    id: root
    property var editor: null
    property var mcp: null
    property int mcpPort: 6712
    property var recentFiles: []
    readonly property real barBaseline: 30
    signal newSceneRequested()
    signal openRequested()
    signal importRequested()
    signal exportObjRequested()
    signal exportFbxRequested()
    signal exportGlbRequested()
    signal saveRequested()
    signal saveAsRequested()
    signal exampleRequested()
    signal quitRequested()
    signal shortcutsRequested()
    signal aboutRequested()
    signal systemSettingsRequested()
    signal preferencesRequested()
    signal recentFileRequested(string path)

    Rectangle {
        anchors.fill: parent
        color: Ui.surface
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Ui.borderSoft
        }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.top: parent.top
        height: parent.height
        spacing: 8

        Item {
            id: brandButton
            width: brandText.x + brandText.implicitWidth
            height: 50

            Rectangle {
                x: -7
                y: 10
                width: parent.width + 14
                height: 30
                radius: 7
                color: brandMouse.containsMouse ? Ui.surfaceHover : "transparent"
            }
            BrandMark {
                x: 0
                y: brandText.y + (brandText.height - height) / 2
                width: 27
                height: 27
            }
            Text {
                id: brandText
                x: 35
                y: root.barBaseline - baselineOffset
                text: "Mimic"
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: 16
                font.weight: 600
                font.letterSpacing: 0.1
            }
            MouseArea {
                id: brandMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.closeMenus(programMenu)
                    programMenu.open()
                }
            }
        }

        Item { width: 5; height: 1 }

        TopMenuButton {
            id: fileButton
            text: qsTr("文件")
            baselineY: root.barBaseline
            onClicked: {
                root.closeMenus(fileMenu)
                fileMenu.open()
            }
        }
        TopMenuButton {
            id: editButton
            text: qsTr("编辑")
            baselineY: root.barBaseline
            onClicked: {
                root.closeMenus(editMenu)
                editMenu.open()
            }
        }
        TopMenuButton {
            id: helpButton
            text: qsTr("帮助")
            baselineY: root.barBaseline
            onClicked: {
                root.closeMenus(helpMenu)
                helpMenu.open()
            }
        }

        Item { width: 5; height: 1 }

        IconButton {
            y: root.barBaseline - 4 - 14
            icon: "undo"
            tooltip: editor && editor.undoLabel !== ""
                     ? qsTr("撤销 %1").arg(editor.undoLabel) : qsTr("撤销")
            enabled: editor ? editor.undoStack.length > 0 : false
            buttonSize: 28
            onClicked: editor.undo()
        }
        IconButton {
            y: root.barBaseline - 4 - 14
            icon: "redo"
            tooltip: editor && editor.redoLabel !== ""
                     ? qsTr("重做 %1").arg(editor.redoLabel) : qsTr("重做")
            enabled: editor ? editor.redoStack.length > 0 : false
            buttonSize: 28
            onClicked: editor.redo()
        }
    }

    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: sceneTitle.width + 12
        height: 50

        Text {
            id: sceneTitle
            x: 0
            y: root.barBaseline - baselineOffset
            text: root.editor ? root.editor.sceneName : ""
            color: Ui.textSecondary
            font.family: Ui.fontFamily
            font.pixelSize: 12
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 280)
        }
        Rectangle {
            x: sceneTitle.width + 7
            y: sceneTitle.y + sceneTitle.height / 2 - 2.5
            width: 5
            height: 5
            radius: 2.5
            color: Ui.accent
            opacity: root.editor && root.editor.dirty ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.top: parent.top
        height: parent.height
        spacing: 10

        Item {
            id: mcpButton
            width: mcpText.implicitWidth + 30
            height: 50

            Rectangle {
                x: 0
                y: 10
                width: parent.width
                height: 30
                radius: 7
                color: mcpMouse.containsMouse ? Ui.surfaceHover : Ui.bgSoft
                border.width: 1
                border.color: root.mcp && root.mcp.errorString !== "" ? Ui.alpha(Ui.danger, 0.45)
                              : root.mcp && root.mcp.running ? Ui.alpha(Ui.success, 0.32)
                              : Ui.borderSoft
            }
            Rectangle {
                x: 9
                y: mcpText.y + mcpText.height / 2 - 3
                width: 6
                height: 6
                radius: 3
                color: root.mcp && root.mcp.errorString !== "" ? Ui.danger
                       : root.mcp && root.mcp.running ? Ui.success : Ui.textFaint
            }
            Text {
                id: mcpText
                x: 21
                y: root.barBaseline - baselineOffset
                text: root.mcp && root.mcp.running
                      ? "MCP :" + root.mcp.port : "MCP " + qsTr("关闭")
                color: Ui.textSecondary
                font.family: Ui.monoFamily
                font.pixelSize: 10
            }
            MouseArea {
                id: mcpMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mcpPopup.open()
            }
        }

        Rectangle {
            y: 16
            width: 1
            height: 18
            color: Ui.borderSoft
        }

        Item {
            id: languageButton
            width: languageText.x + languageText.implicitWidth + 9
            height: 50

            Rectangle {
                x: 0
                y: 11
                width: parent.width
                height: 28
                radius: 6
                color: Ui.bgSoft
            }
            Text {
                id: languageGlyph
                x: 7
                y: root.barBaseline - baselineOffset
                text: "文"
                color: Ui.accent
                font.family: Ui.fontFamily
                font.pixelSize: 10
                font.weight: 600
            }
            Text {
                id: languageText
                x: languageGlyph.x + languageGlyph.implicitWidth + 5
                y: root.barBaseline - baselineOffset
                text: qsTr("简体中文")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 10
            }
        }

        IconButton {
            y: root.barBaseline - 4 - 14
            icon: "help"
            tooltip: qsTr("快捷键")
            buttonSize: 28
            onClicked: root.shortcutsRequested()
        }
    }

    function closeMenus(except) {
        if (fileMenu !== except) fileMenu.close()
        if (editMenu !== except) editMenu.close()
        if (helpMenu !== except) helpMenu.close()
        if (programMenu !== except) programMenu.close()
    }

    function recentLabel(path) {
        var parts = String(path || "").split(/[\\/]/)
        return parts.length > 0 ? parts[parts.length - 1] : path
    }

    MenuPopup {
        id: fileMenu
        target: fileButton
        header: qsTr("文件")
        menuWidth: 246
        items: [
            { id: "new", label: qsTr("新建场景"), icon: "newFile", shortcut: "Ctrl+N" },
            { id: "open", label: qsTr("打开场景…"), icon: "folder", shortcut: "Ctrl+O" },
            { id: "recent", label: qsTr("最近打开的文件"), icon: "folder",
              children: root.recentFiles && root.recentFiles.length > 0
                        ? root.recentFiles.map(function(path) {
                              return { id: "recent:" + path, label: root.recentLabel(path),
                                       icon: "file" }
                          })
                        : [{ label: qsTr("无最近文件"), enabled: false }] },
            { id: "example", label: qsTr("示例场景"), icon: "spark" },
            { separator: true },
            { id: "save", label: qsTr("保存"), icon: "save", shortcut: "Ctrl+S" },
            { id: "saveAs", label: qsTr("另存为…"), shortcut: "Ctrl+Shift+S" },
            { separator: true },
            { id: "importMesh", label: qsTr("导入…"), icon: "file" },
            { id: "export", label: qsTr("导出"), children: [
                { id: "exportObj", label: qsTr("OBJ…"), icon: "save" },
                { id: "exportFbx", label: qsTr("FBX (ASCII)…"), icon: "save" },
                { id: "exportGlb", label: qsTr("GLB…"), icon: "save" }
            ] },
            { separator: true },
            { id: "quit", label: qsTr("退出"), shortcut: "Ctrl+Q" }
        ]
        onTriggered: function(id) {
            if (id.indexOf("recent:") === 0) root.recentFileRequested(id.substring(7))
            else if (id === "new") root.newSceneRequested()
            else if (id === "open") root.openRequested()
            else if (id === "importMesh") root.importRequested()
            else if (id === "exportObj") root.exportObjRequested()
            else if (id === "exportFbx") root.exportFbxRequested()
            else if (id === "exportGlb") root.exportGlbRequested()
            else if (id === "save") root.saveRequested()
            else if (id === "saveAs") root.saveAsRequested()
            else if (id === "example") root.exampleRequested()
            else if (id === "quit") root.quitRequested()
        }
    }

    MenuPopup {
        id: programMenu
        target: brandButton
        menuWidth: 220
        items: [
            { id: "system", label: qsTr("系统设置…"), icon: "settings" },
            { id: "preferences", label: qsTr("用户偏好设置…"), icon: "settings" },
            { separator: true },
            { id: "about", label: qsTr("关于 Mimic"), icon: "info" }
        ]
        onTriggered: function(id) {
            if (id === "system") root.systemSettingsRequested()
            else if (id === "preferences") root.preferencesRequested()
            else if (id === "about") root.aboutRequested()
        }
    }

    MenuPopup {
        id: editMenu
        target: editButton
        header: qsTr("编辑")
        menuWidth: 230
        items: [
            { id: "undo", label: root.editor && root.editor.undoLabel
                                 ? qsTr("撤销 %1").arg(root.editor.undoLabel) : qsTr("撤销"),
              icon: "undo", shortcut: "Ctrl+Z", enabled: root.editor ? root.editor.undoStack.length > 0 : false },
            { id: "redo", label: root.editor && root.editor.redoLabel
                                 ? qsTr("重做 %1").arg(root.editor.redoLabel) : qsTr("重做"),
              icon: "redo", shortcut: "Ctrl+Shift+Z", enabled: root.editor ? root.editor.redoStack.length > 0 : false },
            { separator: true },
            { id: "duplicate", label: qsTr("复制对象"), icon: "duplicate", shortcut: "Ctrl+D" },
            { id: "group", label: qsTr("分组"), icon: "layer", shortcut: "Ctrl+G",
              enabled: root.editor ? root.editor.canGroupSelection : false },
            { id: "ungroup", label: qsTr("取消分组"), icon: "minus", shortcut: "Ctrl+Shift+G",
              enabled: root.editor ? root.editor.canUngroupSelection : false },
            { id: "delete", label: qsTr("删除"), icon: "trash", shortcut: "Del" },
            { separator: true },
            { id: "selectAll", label: qsTr("全选"), shortcut: "Ctrl+A" },
            { id: "deselect", label: qsTr("取消选择"), shortcut: "Esc" }
        ]
        onTriggered: function(id) {
            if (!root.editor)
                return
            if (id === "undo") root.editor.undo()
            else if (id === "redo") root.editor.redo()
            else if (id === "duplicate") root.editor.duplicateSelectedObjects()
            else if (id === "group") root.editor.groupSelectedObjects()
            else if (id === "ungroup") root.editor.ungroupSelectedObjects()
            else if (id === "delete") {
                if (root.editor.selectionMode === "bone")
                    root.editor.deleteBone(root.editor.activeBoneId)
                else
                    root.editor.deleteSelectedObjects()
            } else if (id === "selectAll") {
                if (root.editor.selectionMode === "vertex")
                    root.editor.selectAllVertices()
                else if (root.editor.selectionMode === "object")
                    root.editor.selectAllObjects()
            } else if (id === "deselect") {
                if (root.editor.selectionMode === "vertex")
                    root.editor.clearVertexSelection()
                else
                    root.editor.clearSelection()
            }
        }
    }

    MenuPopup {
        id: helpMenu
        target: helpButton
        header: qsTr("帮助")
        items: [
            { id: "shortcuts", label: qsTr("快捷键与鼠标"), icon: "help" },
            { id: "mcp", label: qsTr("MCP 接入信息"), icon: "plug" }
        ]
        onTriggered: function(id) {
            if (id === "shortcuts") root.shortcutsRequested()
            else if (id === "mcp") mcpPopup.open()
        }
    }

    Popup {
        id: mcpPopup
        parent: mcpMouse
        x: -width + mcpMouse.width
        y: mcpMouse.height + 8
        width: 360
        padding: 16
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        background: Rectangle {
            color: Ui.surfaceRaised
            radius: 9
            border.width: 1
            border.color: Ui.borderStrong
        }

        contentItem: Column {
            spacing: 11

            Item {
                width: parent.width
                height: 22
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Icon {
                        name: "plug"
                        size: 16
                        color: root.mcp && root.mcp.running ? Ui.success : Ui.textMuted
                    }
                    Text {
                        text: qsTr("MCP 服务")
                        color: Ui.text
                        font.family: Ui.fontDisplay
                        font.pixelSize: 14
                        font.weight: 500
                    }
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mcp && root.mcp.running ? qsTr("运行中") : qsTr("已停止")
                    color: root.mcp && root.mcp.running ? Ui.success : Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: 10
                }
            }

            Text {
                width: parent.width
                text: qsTr("Streamable HTTP · 仅本机")
                color: Ui.textFaint
                font.family: Ui.fontFamily
                font.pixelSize: 10
            }

            Rectangle {
                width: parent.width
                height: 32
                radius: 5
                color: Ui.bgSoft
                border.width: 1
                border.color: Ui.borderSoft
                TextEdit {
                    id: endpointText
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 35
                    anchors.topMargin: 8
                    text: root.mcp ? root.mcp.endpoint : ""
                    readOnly: true
                    selectByMouse: true
                    color: Ui.accentBright
                    selectionColor: Ui.alpha(Ui.accent, 0.4)
                    font.family: Ui.monoFamily
                    font.pixelSize: 10
                    clip: true
                }
                IconButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "duplicate"
                    tooltip: qsTr("复制地址")
                    buttonSize: 26
                    iconSize: 13
                    onClicked: {
                        endpointText.selectAll()
                        endpointText.copy()
                        if (root.editor)
                            root.editor.notify(qsTr("MCP 地址已复制"), "success")
                    }
                }
            }

            Item {
                width: parent.width
                height: 28
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("%1 个工具").arg(root.mcp ? root.mcp.toolDefinitions.length : 0)
                    color: Ui.textMuted
                    font.family: Ui.fontFamily
                    font.pixelSize: 10
                }
                FlatButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    compact: true
                    text: root.mcp && root.mcp.running ? qsTr("停止服务") : qsTr("启动服务")
                    onClicked: {
                        if (!root.mcp)
                            return
                        if (root.mcp.running) {
                            root.mcp.stop()
                            if (root.editor)
                                root.editor.notify(qsTr("MCP 服务已停止"), "info")
                        } else {
                            if (root.mcp.start(root.mcpPort)) {
                                if (root.editor)
                                    root.editor.notify(qsTr("MCP 服务已启动：%1")
                                                       .arg(root.mcp.endpoint), "success")
                            } else if (root.editor) {
                                root.editor.notify(root.mcp.errorString, "error")
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: root.mcp && root.mcp.errorString !== ""
                width: parent.width
                height: errorLabel.implicitHeight + 14
                radius: 5
                color: Ui.alpha(Ui.danger, 0.1)
                border.width: 1
                border.color: Ui.alpha(Ui.danger, 0.3)
                Text {
                    id: errorLabel
                    anchors.fill: parent
                    anchors.margins: 7
                    text: root.mcp ? root.mcp.errorString : ""
                    color: Ui.danger
                    font.family: Ui.fontFamily
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
