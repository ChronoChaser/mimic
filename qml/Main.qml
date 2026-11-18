import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Dialogs
import Mimic.Core 1.0
import "ui"
import "panels"
import "viewport"
import "js/theme.js" as Ui
import "js/mcptools.js" as McpTools
import "js/fileformats.js" as FileFormats

ApplicationWindow {
    id: window
    visible: true
    width: Math.min(1440, Screen.desktopAvailableWidth - 60)
    height: Math.min(900, Screen.desktopAvailableHeight - 90)
    minimumWidth: 1180
    minimumHeight: 720
    color: Ui.bg
    font.family: Ui.fontFamily
    title: "Mimic — " + editor.sceneName + (editor.dirty ? " •" : "")

    property bool textEntryActive: false
    property bool forceClose: false
    property bool welcomeActive: true
    property string pendingAction: ""
    property string pendingOpenPath: ""
    property var recentFiles: []
    property string viewportLayout: "single"
    property string layoutBeforeUV: "single"
    property int startupMcpPort: MIMIC_MCP_PORT
    property bool fileDialogOpen: openDialog.visible || saveDialog.visible
                                  || importMeshDialog.visible
                                  || exportObjDialog.visible || exportFbxDialog.visible
                                  || exportGlbDialog.visible
    property bool shortcutsEnabled: !textEntryActive && !helpDialog.opened
                                      && !settingsDialog.opened && !unsavedDialog.opened
                                      && !fileDialogOpen

    Editor {
        id: editor
    }

    McpServer {
        id: mcp
        toolDefinitions: []
    }

    FileIo {
        id: fileIo
    }

    FileDialog {
        id: openDialog
        title: qsTr("打开 Mimic 场景")
        fileMode: FileDialog.OpenFile
        nameFilters: [
            qsTr("Mimic 场景 (*.mimic)"),
            qsTr("JSON 文件 (*.json)"),
            qsTr("所有文件 (*)")
        ]
        onAccepted: window.openScenePath(fileIo.toLocalPath(selectedFile))
        onRejected: window.pendingAction = ""
    }

    FileDialog {
        id: saveDialog
        title: qsTr("保存 Mimic 场景")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "mimic"
        nameFilters: [
            qsTr("Mimic 场景 (*.mimic)"),
            qsTr("JSON 文件 (*.json)"),
            qsTr("所有文件 (*)")
        ]
        onAccepted: {
            var path = fileIo.toLocalPath(selectedFile)
            if (window.saveToPath(path)) {
                if (window.pendingAction !== "") {
                    var action = window.pendingAction
                    window.pendingAction = ""
                    window.executeAction(action)
                }
            } else {
                window.pendingAction = ""
            }
        }
        onRejected: {
            window.pendingAction = ""
            window.pendingOpenPath = ""
        }
    }

    FileDialog {
        id: importMeshDialog
        title: qsTr("导入 OBJ / FBX / GLB")
        fileMode: FileDialog.OpenFile
        nameFilters: [
            qsTr("3D 模型 (*.obj *.fbx *.glb)"),
            qsTr("Wavefront OBJ (*.obj)"),
            qsTr("Autodesk FBX (*.fbx)"),
            qsTr("glTF 二进制 (*.glb)"),
            qsTr("所有文件 (*)")
        ]
        onAccepted: window.importMeshFile(selectedFile)
    }

    FileDialog {
        id: exportObjDialog
        title: qsTr("导出 Wavefront OBJ")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "obj"
        nameFilters: [qsTr("Wavefront OBJ (*.obj)"), qsTr("所有文件 (*)")]
        onAccepted: window.exportMeshFile("obj", selectedFile)
    }

    FileDialog {
        id: exportFbxDialog
        title: qsTr("导出 Autodesk FBX (ASCII)")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "fbx"
        nameFilters: [qsTr("Autodesk FBX (*.fbx)"), qsTr("所有文件 (*)")]
        onAccepted: window.exportMeshFile("fbx", selectedFile)
    }

    FileDialog {
        id: exportGlbDialog
        title: qsTr("导出 glTF 二进制 (GLB)")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "glb"
        nameFilters: [qsTr("glTF 二进制 (*.glb)"), qsTr("所有文件 (*)")]
        onAccepted: window.exportGlbFile(selectedFile)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        TopBar {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            editor: editor
            mcp: mcp
            mcpPort: window.startupMcpPort > 0 ? window.startupMcpPort : 6712
            recentFiles: window.recentFiles
            onNewSceneRequested: window.requestAction("new")
            onOpenRequested: window.requestAction("open")
            onImportRequested: importMeshDialog.open()
            onExportObjRequested: exportObjDialog.open()
            onExportFbxRequested: exportFbxDialog.open()
            onExportGlbRequested: exportGlbDialog.open()
            onSaveRequested: window.saveCurrent()
            onSaveAsRequested: window.openSaveDialog()
            onExampleRequested: window.requestAction("example")
            onQuitRequested: window.requestAction("quit")
            onShortcutsRequested: window.showHelp("shortcuts")
            onAboutRequested: window.showHelp("about")
            onRecentFileRequested: function(path) { window.openRecentFile(path) }
            onSystemSettingsRequested: {
                settingsDialog.mode = "system"
                settingsDialog.open()
            }
            onPreferencesRequested: {
                settingsDialog.mode = "preferences"
                settingsDialog.open()
            }
        }

        TopologyToolBar {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            editor: editor
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            ToolRail {
                Layout.preferredWidth: 52
                Layout.fillHeight: true
                editor: editor
                onShortcutsRequested: window.showHelp("shortcuts")
            }

            OutlinerPanel {
                id: outliner
                Layout.preferredWidth: 246
                Layout.fillHeight: true
                editor: editor
            }

            GridLayout {
                id: viewportGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: window.viewportLayout === "single" ? 1 : 2
                rowSpacing: 1
                columnSpacing: 1

                ScenePane {
                    id: frontPane
                    visible: window.viewportLayout === "dual"
                             || window.viewportLayout === "quad"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    editor: editor
                    viewMode: "front"
                    projectionMode: "orthographic"
                }

                ScenePane {
                    id: topPane
                    visible: window.viewportLayout === "quad"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    editor: editor
                    viewMode: "top"
                    projectionMode: "orthographic"
                }

                ScenePane {
                    id: leftPane
                    visible: window.viewportLayout === "quad"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    editor: editor
                    viewMode: "left"
                    projectionMode: "orthographic"
                }

                Viewport {
                    id: mainViewport
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    editor: editor
                    layoutMode: window.viewportLayout
                    welcomeActive: window.welcomeActive
                    onLayoutRequested: function(mode) { window.setViewportLayout(mode) }
                    onWelcomeDismissed: window.welcomeActive = false
                    onWelcomeExampleRequested: {
                        window.welcomeActive = false
                        window.requestAction("example")
                    }
                    onWelcomeOpenRequested: window.requestAction("open")
                }

                UVEditorPane {
                    visible: window.viewportLayout === "uv"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    editor: editor
                    objectId: editor.activeObjectId
                    onCloseRequested: window.closeUVEditor()
                }
            }

            InspectorPanel {
                id: inspector
                Layout.preferredWidth: 306
                Layout.fillHeight: true
                editor: editor
                fileIo: fileIo
                onUvEditRequested: window.openUVEditor()
            }
        }

        StatusBar {
            Layout.fillWidth: true
            Layout.preferredHeight: 27
            editor: editor
        }
    }

    Toast {
        id: toast
        z: 1200
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 96
    }

    HelpDialog {
        id: helpDialog
        onCloseRequested: close()
    }

    SettingsDialog {
        id: settingsDialog
        editor: editor
        mcp: mcp
        onCloseRequested: close()
    }

    ConfirmDialog {
        id: unsavedDialog
        title: qsTr("保存更改？")
        message: qsTr("“%1”有尚未保存的更改。").arg(editor.sceneName)
        acceptText: qsTr("保存并继续")
        rejectText: qsTr("取消")
        alternateText: qsTr("不保存")
        showReject: true
        showAlternate: true
        onAccepted: window.saveBeforePendingAction()
        onAlternated: window.discardAndContinue()
        onRejected: {
            window.pendingAction = ""
            window.pendingOpenPath = ""
        }
    }

    Connections {
        target: editor
        function onToastRequested(text, level) {
            toast.show(text, level)
        }
    }

    Connections {
        target: mcp
        function onToolCallRequested(callId, toolName, args) {
            var result
            try {
                result = McpTools.call(editor, toolName, args)
            } catch (error) {
                result = {
                    content: [{ type: "text", text: String(error) }],
                    structuredContent: { error: String(error) },
                    isError: true
                }
            }
            mcp.replyToolCall(callId, result)
        }
    }

    Shortcut {
        sequence: "Ctrl+N"
        enabled: window.shortcutsEnabled
        onActivated: window.requestAction("new")
    }
    Shortcut {
        sequence: "Ctrl+O"
        enabled: window.shortcutsEnabled
        onActivated: window.requestAction("open")
    }
    Shortcut {
        sequence: "Ctrl+S"
        enabled: window.shortcutsEnabled
        onActivated: window.saveCurrent()
    }
    Shortcut {
        sequence: "Ctrl+Shift+S"
        enabled: window.shortcutsEnabled
        onActivated: window.openSaveDialog()
    }
    Shortcut {
        sequence: "Ctrl+Q"
        enabled: window.shortcutsEnabled
        onActivated: window.requestAction("quit")
    }
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: window.shortcutsEnabled
        onActivated: editor.undo()
    }
    Shortcut {
        sequence: "Ctrl+Shift+Z"
        enabled: window.shortcutsEnabled
        onActivated: editor.redo()
    }
    Shortcut {
        sequence: "Ctrl+Y"
        enabled: window.shortcutsEnabled
        onActivated: editor.redo()
    }
    Shortcut {
        sequence: "Ctrl+D"
        enabled: window.shortcutsEnabled
        onActivated: window.duplicateSelection()
    }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: window.shortcutsEnabled
        onActivated: window.selectAllAction()
    }
    Shortcut {
        sequence: "Delete"
        enabled: window.shortcutsEnabled
        onActivated: window.deleteSelection()
    }
    Shortcut {
        sequence: "Backspace"
        enabled: window.shortcutsEnabled
        onActivated: window.deleteSelection()
    }
    Shortcut {
        sequence: "Q"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("select")
    }
    Shortcut {
        sequence: "W"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("move")
    }
    Shortcut {
        sequence: "E"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("rotate")
    }
    Shortcut {
        sequence: "R"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("scale")
    }
    // Maya component editing and display shortcuts.
    Shortcut {
        sequence: "Return"
        enabled: window.shortcutsEnabled
                 && (editor.faceCreateActive || editor.loopCutActive)
        onActivated: {
            if (editor.loopCutActive)
                editor.endLoopCut()
            else
                editor.finishFaceCreation()
        }
    }
    Shortcut {
        sequence: "F1"
        enabled: window.shortcutsEnabled
        onActivated: window.showHelp("shortcuts")
    }
    Shortcut {
        sequence: "F8"
        enabled: window.shortcutsEnabled
        onActivated: editor.toggleObjectComponentMode()
    }
    Shortcut {
        sequence: "F9"
        enabled: window.shortcutsEnabled
        onActivated: editor.setSelectionMode("vertex")
    }
    Shortcut {
        sequence: "F10"
        enabled: window.shortcutsEnabled
        onActivated: editor.setSelectionMode("edge")
    }
    Shortcut {
        sequence: "F11"
        enabled: window.shortcutsEnabled
        onActivated: editor.setSelectionMode("face")
    }
    Shortcut {
        sequence: "4"
        enabled: window.shortcutsEnabled
        onActivated: window.setShadingMode("wireframe")
    }
    Shortcut {
        sequence: "5"
        enabled: window.shortcutsEnabled
        onActivated: window.setShadingMode("solid")
    }
    Shortcut {
        sequence: "6"
        enabled: window.shortcutsEnabled
        onActivated: window.setShadingMode("material")
    }
    Shortcut {
        sequence: "M"
        enabled: window.shortcutsEnabled
        onActivated: editor.mergeSelectedVertices()
    }
    Shortcut {
        sequence: "Ctrl+E"
        enabled: window.shortcutsEnabled
        onActivated: editor.extrudeSelectedComponents()
    }
    Shortcut {
        sequence: "Ctrl+R"
        enabled: window.shortcutsEnabled
        onActivated: editor.toggleLoopCutTool()
    }
    Shortcut {
        sequence: "F"
        enabled: window.shortcutsEnabled
        onActivated: editor.frameSelection()
    }
    Shortcut {
        sequence: "A"
        enabled: window.shortcutsEnabled
        onActivated: editor.frameAll()
    }
    Shortcut {
        sequence: "Escape"
        enabled: window.shortcutsEnabled
        onActivated: window.escapeAction()
    }

    Connections {
        target: editor
        function onSceneReloaded() { window.welcomeActive = false }
        function onObjectAdded(id) { window.welcomeActive = false }
    }

    Component.onCompleted: {
        recentFiles = fileIo.recentFiles()
        mcp.toolDefinitions = McpTools.definitions()
        if (startupMcpPort > 0) {
            if (!mcp.start(startupMcpPort))
                editor.notify(mcp.errorString, "error")
        }
    }

    onClosing: function(close) {
        if (forceClose) {
            mcp.stop()
            return
        }
        if (editor.dirty) {
            close.accepted = false
            requestAction("quit")
        } else {
            mcp.stop()
        }
    }

    function requestAction(action) {
        if (editor.dirty) {
            pendingAction = action
            unsavedDialog.openWith({
                title: qsTr("保存更改？"),
                message: qsTr("“%1”有尚未保存的更改。").arg(editor.sceneName),
                acceptText: qsTr("保存并继续"),
                rejectText: qsTr("取消"),
                alternateText: qsTr("不保存"),
                showReject: true,
                showAlternate: true
            })
        } else {
            executeAction(action)
        }
    }

    function executeAction(action) {
        pendingAction = ""
        if (action === "new") {
            editor.newScene()
            window.welcomeActive = false
            outliner.tab = 0
            inspector.tab = 0
            editor.notify(qsTr("已新建空白场景"), "info")
        } else if (action === "open") {
            openDialog.open()
        } else if (action === "openRecent") {
            var recentPath = pendingOpenPath
            pendingOpenPath = ""
            if (recentPath !== "")
                openScenePath(recentPath)
        } else if (action === "example") {
            editor.loadDemo()
            window.welcomeActive = false
            outliner.tab = 0
            inspector.tab = 0
            editor.notify(qsTr("已加载宝箱怪示例场景"), "info")
        } else if (action === "quit") {
            forceClose = true
            mcp.stop()
            window.close()
        }
    }

    function saveBeforePendingAction() {
        if (editor.filePath !== "") {
            if (saveToPath(editor.filePath))
                discardAndContinue()
            else
                pendingAction = ""
        } else {
            openSaveDialog()
        }
    }

    function discardAndContinue() {
        var action = pendingAction
        pendingAction = ""
        executeAction(action)
    }

    function openSaveDialog() {
        if (editor.filePath !== "") {
            saveDialog.currentFile = fileIo.fromLocalPath(editor.filePath)
        }
        saveDialog.open()
    }

    function saveCurrent() {
        pendingAction = ""
        if (editor.filePath !== "")
            saveToPath(editor.filePath)
        else
            openSaveDialog()
    }

    function saveToPath(path) {
        var text = editor.serializeScene(editor.sceneNameForPath(path))
        if (!fileIo.writeText(fileIo.fromLocalPath(path), text)) {
            editor.notify(fileIo.lastError, "error")
            return false
        }
        editor.markSaved(path)
        addRecentFile(path)
        return true
    }

    function addRecentFile(path) {
        fileIo.addRecentFile(path)
        recentFiles = fileIo.recentFiles()
    }

    function openRecentFile(path) {
        pendingOpenPath = path
        requestAction("openRecent")
    }

    function openScenePath(path) {
        var text = fileIo.readText(fileIo.fromLocalPath(path))
        if (fileIo.lastError !== "") {
            editor.notify(fileIo.lastError, "error")
            return false
        }
        if (!editor.loadScene(text, path)) {
            editor.notify(editor.lastError, "error")
            return false
        }
        outliner.tab = 0
        inspector.tab = 0
        addRecentFile(path)
        editor.notify(qsTr("已打开 %1").arg(fileIo.fileName(fileIo.fromLocalPath(path))),
                      "success")
        return true
    }

    function setViewportLayout(mode) {
        if (mode !== "single" && mode !== "dual" && mode !== "quad"
                && mode !== "uv")
            return
        if (mode === "uv") {
            openUVEditor()
            return
        }
        viewportLayout = mode
    }

    function openUVEditor() {
        if (!editor.activeObjectData || !editor.activeObjectData.mesh) {
            editor.notify(qsTr("请先选择网格对象再编辑 UV"), "info")
            return
        }
        if (editor.activeObjectData.locked || editor.isSkinned(editor.activeObjectData)) {
            editor.notify(qsTr("锁定或已蒙皮的对象不能编辑 UV"), "warning")
            return
        }
        if (viewportLayout !== "uv")
            layoutBeforeUV = viewportLayout
        viewportLayout = "uv"
    }

    function closeUVEditor() {
        viewportLayout = layoutBeforeUV === "uv" ? "single" : layoutBeforeUV
    }

    function resolveLocalRelative(rawPath, baseFile) {
        var p = String(rawPath || "").replace(/\\/g, "/")
        if (p === "")
            return ""
        if (p.charAt(0) === "/" || /^[A-Za-z]:\//.test(p))
            return p
        if (p.indexOf("./") === 0)
            p = p.substring(2)
        var base = String(baseFile || "").replace(/\\/g, "/")
        return base.substring(0, base.lastIndexOf("/") + 1) + p
    }

    function resolveImportedTexture(rawPath, baseFile) {
        var path = resolveLocalRelative(rawPath, baseFile)
        if (path === "")
            return ""
        var url = fileIo.fromLocalPath(path)
        var info = fileIo.imageInfo(url)
        return info && info.valid ? url.toString() : ""
    }

    function prepareImportedMaterials(parts, baseFile) {
        for (var i = 0; i < parts.length; ++i) {
            var material = parts[i].material
            if (!material)
                continue
            var raw = material.texturePath || ""
            material.texture = raw !== "" ? resolveImportedTexture(raw, baseFile) : (material.texture || "")
            delete material.texturePath
        }
    }

    function importMeshFile(url) {
        var path = fileIo.toLocalPath(url)
        var extension = path.toLowerCase().substring(path.lastIndexOf(".") + 1)
        var parts = null
        var importOptions = {}
        try {
            if (extension === "obj") {
                var text = fileIo.readText(url)
                if (fileIo.lastError !== "")
                    throw new Error(fileIo.lastError)
                var mtlTexts = []
                var libraries = FileFormats.objMaterialLibraries(text)
                for (var ml = 0; ml < libraries.length; ++ml) {
                    var mtlPath = resolveLocalRelative(libraries[ml], path)
                    var mtlUrl = fileIo.fromLocalPath(mtlPath)
                    if (!fileIo.fileExists(mtlUrl))
                        continue
                    var mtlText = fileIo.readText(mtlUrl)
                    if (mtlText !== "")
                        mtlTexts.push(mtlText)
                }
                parts = FileFormats.parseOBJ(text, editor.sceneNameForPath(path),
                                             mtlTexts.join("\n"))
            } else if (extension === "glb") {
                var glb = fileIo.readBinaryGlb(url)
                if (!glb.valid)
                    throw new Error(glb.error || "无法解析 GLB")
                parts = FileFormats.partsFromBinaryGlb(glb)
            } else if (extension === "fbx") {
                // Binary FBX uses the C++ zlib-backed reader; ASCII files are
                // parsed by fileformats.js after the binary probe declines.
                var binary = fileIo.readBinaryFbx(url)
                if (binary.binary === true) {
                    if (!binary.valid)
                        throw new Error(binary.error || "无法解析二进制 FBX")
                    parts = FileFormats.partsFromBinaryFbx(binary)
                    importOptions.nodes = binary.nodes || []
                    importOptions.bones = binary.bones || []
                } else {
                    var ascii = fileIo.readText(url)
                    if (fileIo.lastError !== "")
                        throw new Error(fileIo.lastError)
                    parts = FileFormats.parseFBX(ascii, editor.sceneNameForPath(path))
                    importOptions.nodes = parts.nodes || []
                    importOptions.bones = parts.bones || []
                }
            } else {
                throw new Error(qsTr("不支持的模型格式：%1").arg(extension))
            }
            prepareImportedMaterials(parts, path)
        } catch (error) {
            editor.notify(String(error.message || error), "error")
            return
        }
        var objectsBefore = editor.objectCount
        var bonesBefore = editor.boneCount
        editor.importMeshParts(parts, extension.toUpperCase(), importOptions)
        if (editor.objectCount > objectsBefore || editor.boneCount > bonesBefore) {
            window.welcomeActive = false
            outliner.tab = editor.objectCount > objectsBefore ? 0 : 1
            inspector.tab = 0
        }
    }

    function exportMeshFile(format, url) {
        var path = fileIo.toLocalPath(url)
        var text = editor.exportMeshText(format)
        if (!text) {
            editor.notify(qsTr("没有可导出的网格对象"), "warning")
            return
        }
        if (!fileIo.writeText(url, text)) {
            editor.notify(fileIo.lastError, "error")
            return
        }
        editor.notify(qsTr("已导出 %1").arg(fileIo.fileName(url)), "success")
    }

    function exportGlbFile(url) {
        var parts = editor.exportBinaryParts()
        if (!parts || parts.length === 0) {
            editor.notify(qsTr("没有可导出的网格对象"), "warning")
            return
        }
        if (!fileIo.writeBinaryGlb(url, parts)) {
            editor.notify(fileIo.lastError, "error")
            return
        }
        editor.notify(qsTr("已导出 %1").arg(fileIo.fileName(url)), "success")
    }

    function showHelp(mode) {
        helpDialog.mode = mode
        helpDialog.open()
    }

    function setShadingMode(mode) {
        if (editor.shadingMode !== mode)
            editor.shadingMode = mode
    }

    function duplicateSelection() {
        if (editor.selectionMode === "object")
            editor.duplicateSelectedObjects()
        else
            editor.notify(qsTr("切换到对象模式后才能复制对象"), "info")
    }

    function deleteSelection() {
        if (editor.faceCreateActive) {
            editor.removeLastFaceVertex()
            return
        }
        if (editor.activeTopologyTool !== "" && editor.selectionMode === "object") {
            editor.deactivateTopologyTool()
            return
        }
        if (editor.selectionMode === "bone") {
            if (editor.activeBoneId !== "")
                editor.deleteBone(editor.activeBoneId)
        } else if (editor.selectionMode === "vertex"
                   || editor.selectionMode === "edge"
                   || editor.selectionMode === "face") {
            editor.deleteSelectedComponents()
        } else {
            editor.deleteSelectedObjects()
        }
    }

    function selectAllAction() {
        if (editor.faceCreateActive || editor.loopCutActive)
            return
        if (editor.selectionMode === "object")
            editor.selectAllObjects()
        else if (editor.selectionMode === "vertex")
            editor.selectAllVertices()
        else if (editor.selectionMode === "edge")
            editor.selectAllEdges()
        else if (editor.selectionMode === "face")
            editor.selectAllFaces()
    }

    function escapeAction() {
        if (editor.activeTopologyTool !== "") {
            editor.deactivateTopologyTool()
            return
        }
        if (editor.loopCutActive) {
            editor.endLoopCut()
            return
        }
        if (editor.faceCreateActive) {
            editor.cancelFaceCreation()
            return
        }
        if (editor.selectionMode === "vertex")
            editor.clearVertexSelection()
        else if (editor.selectionMode === "edge")
            editor.clearEdgeSelection()
        else if (editor.selectionMode === "face")
            editor.clearFaceSelection()
        else if (editor.selectionMode === "bone")
            editor.selectBone("")
        else
            editor.clearSelection()
    }
}
