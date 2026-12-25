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
    property bool recentEnabled: true
    signal duplicateRequested()
    signal deleteRequested()
    signal selectAllRequested()
    signal deselectRequested()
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

    StudioHeader {
        id: header
        anchors.fill: parent
        server: root.mcp
        port: root.mcpPort
        documentTitle: root.editor ? root.editor.sceneName : ""
        modified: !!root.editor && root.editor.dirty
        canUndo: !!root.editor && root.editor.undoStack.length > 0 && !root.editor.transactionActive
        canRedo: !!root.editor && root.editor.redoStack.length > 0 && !root.editor.transactionActive
        onOpenRequested: root.openRequested()
        onSaveRequested: root.saveRequested()
        onUndoRequested: root.editor.undo()
        onRedoRequested: root.editor.redo()
        onNotify: function(message,level) { if (root.editor) root.editor.notify(message,level) }
        menus: [
            FlatButton { id: fileButton; text: qsTr("文件"); active: fileMenu.visible; onClicked: root.showMenu(fileMenu) },
            FlatButton { id: editButton; text: qsTr("编辑"); active: editMenu.visible; onClicked: root.showMenu(editMenu) },
            FlatButton { id: helpButton; text: qsTr("帮助"); active: helpMenu.visible; onClicked: root.showMenu(helpMenu) }
        ]
        accessories: [
            IconButton {
                id: settingsButton
                icon: "settings"
                active: settingsMenu.visible
                tooltip: qsTr("设置")
                onClicked: root.showMenu(settingsMenu)
            }
        ]
    }

    // A nested submenu temporarily disables outside-click dismissal.
    // Close the old branch before switching top-level menus.
    function showMenu(menu) {
        for (var other of [fileMenu, editMenu, helpMenu, settingsMenu]) {
            if (other !== menu) other.close()
        }
        menu.open()
    }

    function recentLabel(path) {
        var parts = String(path || "").split(/[\\/]/)
        return parts.length > 0 ? parts[parts.length - 1] : path
    }

    MenuPopup {
        id: fileMenu
        objectName: "fileMenu"
        target: fileButton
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
            { id: "export", label: qsTr("导出"), icon: "export", children: [
                { id: "exportObj", label: qsTr("OBJ…"), icon: "export" },
                { id: "exportFbx", label: qsTr("FBX (ASCII)…"), icon: "export" },
                { id: "exportGlb", label: qsTr("GLB…"), icon: "export" }
            ] },
            { separator: true },
            { id: "quit", label: qsTr("退出"), shortcut: "Ctrl+Q" }
        ].filter(function(item) { return item.id !== "recent" || root.recentEnabled })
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
        id: settingsMenu
        objectName: "settingsMenu"
        target: settingsButton
        alignRight: true
        menuWidth: 220
        items: [
            { id: "system", label: qsTr("系统设置…"), icon: "settings" },
            { id: "preferences", label: qsTr("用户偏好设置…"), icon: "sliders" }
        ]
        onTriggered: function(id) {
            if (id === "system") root.systemSettingsRequested()
            else if (id === "preferences") root.preferencesRequested()
        }
    }

    MenuPopup {
        id: editMenu
        objectName: "editMenu"
        target: editButton
        menuWidth: 230
        items: [
            { id: "undo", label: root.editor && root.editor.undoLabel
                                 ? qsTr("撤销 %1").arg(root.editor.undoLabel) : qsTr("撤销"),
              icon: "undo", shortcut: "Ctrl+Z", enabled: header.canUndo },
            { id: "redo", label: root.editor && root.editor.redoLabel
                                 ? qsTr("重做 %1").arg(root.editor.redoLabel) : qsTr("重做"),
              icon: "redo", shortcut: "Ctrl+Shift+Z", enabled: header.canRedo },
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
            else if (id === "duplicate") root.duplicateRequested()
            else if (id === "group") root.editor.groupSelectedObjects()
            else if (id === "ungroup") root.editor.ungroupSelectedObjects()
            else if (id === "delete") root.deleteRequested()
            else if (id === "selectAll") root.selectAllRequested()
            else if (id === "deselect") root.deselectRequested()
        }
    }

    HelpMenu {
        id: helpMenu
        target: helpButton
        onTriggered: function(id) {
            if (id === "shortcuts") root.shortcutsRequested()
            else if (id === "mcp") header.showConnection()
            else if (id === "about") root.aboutRequested()
        }
    }

}
