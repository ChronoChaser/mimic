import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Dialogs
import Mimic.Core 1.0
import "ui"
import "panels"
import "viewport"
import "theme"
import "js/startup.js" as Startup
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
    readonly property alias projectFiles: fileIo
    property bool welcomeActive: true
    property string pendingAction: ""
    property string pendingOpenPath: ""

    property string viewportLayout: "single"
    property string layoutBeforeUV: "single"
    property int startupMcpPort: MIMIC_MCP_PORT
    // Set briefly by render_viewport so transient global overlays (toasts)
    // stay out of clean captures.
    property bool captureHidingOverlays: false
    property bool fileDialogOpen: openDialog.visible || saveDialog.visible
                                  || importMeshDialog.visible
                                  || exportObjDialog.visible || exportFbxDialog.visible
                                  || exportGlbDialog.visible
    property bool shortcutsEnabled: !loader.busy && !textEntryActive && !annotationDialog.visible && !reopenDialog.visible
                                      && !helpDialog.opened
                                      && !settingsDialog.opened && !unsavedDialog.opened
                                      && !fileDialogOpen
                                      && !(outlinerWindow.textEntryActive
                                           || inspectorWindow.textEntryActive)

    // Panel docking state. A side can host at most one panel; the other panel
    // either takes the opposite side or floats in its own window.
    property string outlinerDock: "left"
    property string inspectorDock: "right"
    property string outlinerLastDock: "left"
    property string inspectorLastDock: "right"
    property real outlinerPanelWidth: 246
    property real inspectorPanelWidth: 306
    property real outlinerFloatX: -1
    property real outlinerFloatY: -1
    property real outlinerFloatWidth: 320
    property real outlinerFloatHeight: 640
    property real inspectorFloatX: -1
    property real inspectorFloatY: -1
    property real inspectorFloatWidth: 330
    property real inspectorFloatHeight: 660
    property bool panelLayoutReady: false
    property bool restoringPanelLayout: false
    property string draggingPanelKey: ""
    property string panelDropTarget: ""
    property string resizingPanelKey: ""
    property string resizeSide: ""
    property real resizeStartGlobalX: 0
    property real resizeStartWidth: 0
    readonly property bool panelWindowsSuspended: helpDialog.opened || settingsDialog.opened
                                                  || unsavedDialog.opened || fileDialogOpen
    readonly property string leftDockKey: outlinerDock === "left" ? "outliner"
                                         : inspectorDock === "left" ? "inspector" : ""
    readonly property string rightDockKey: outlinerDock === "right" ? "outliner"
                                          : inspectorDock === "right" ? "inspector" : ""
    readonly property real leftDockWidth: leftDockKey === "outliner" ? outlinerPanelWidth
                                         : leftDockKey === "inspector" ? inspectorPanelWidth : 0
    readonly property real rightDockWidth: rightDockKey === "outliner" ? outlinerPanelWidth
                                          : rightDockKey === "inspector" ? inspectorPanelWidth : 0

    TextureStore { id: textures }
    Editor {
        id: editor
        textureStore: textures
        viewportAspect: mainViewport.height > 0 ? mainViewport.width / mainViewport.height : 1.7
    }

    McpServer {
        id: mcp
        toolDefinitions: []
    }

    FileIo {
        id: fileIo
    }

    ViewportCapture {
        id: viewportCapture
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
            Layout.preferredHeight: Ui.topBarHeight
            editor: editor
            mcp: mcp
            mcpPort: window.startupMcpPort > 0 ? window.startupMcpPort : 6712
            recentFiles: fileIo.recentProjects
            recentEnabled: fileIo.recentEnabled
            onDuplicateRequested: window.duplicateSelection()
            onDeleteRequested: window.deleteSelection()
            onSelectAllRequested: window.selectAllAction()
            onDeselectRequested: window.escapeAction()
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

        SelectionBar {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            editor: editor
        }

        Item {
            id: workspace
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            RowLayout {
                id: workspaceRow
                anchors.fill: parent
                anchors.leftMargin: Ui.margin
                anchors.rightMargin: Ui.margin
                spacing: Ui.gap

                ToolRail {
                    Layout.preferredWidth: 52
                    Layout.fillHeight: true
                    editor: editor
                    onShortcutsRequested: window.showHelp("shortcuts")
                }

                Item {
                    id: leftDock
                    visible: window.panelLayoutReady && window.leftDockKey !== ""
                    Layout.preferredWidth: window.panelLayoutReady ? window.leftDockWidth : 0
                    Layout.fillHeight: true

                    PanelResizeHandle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 6
                        z: 20
                        onResizeStarted: function(globalX) {
                            window.beginPanelResize("left", globalX)
                        }
                        onResizeMoved: function(globalX) { window.updatePanelResize(globalX) }
                        onResizeFinished: window.finishPanelResize()
                    }
                }

                GridLayout {
                    id: viewportGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: window.viewportLayout === "single" ? 1 : 2
                    rowSpacing: Math.max(1, Ui.gap)
                    columnSpacing: Math.max(1, Ui.gap)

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
                        welcomeActive: window.welcomeActive && !loader.busy
                        recentFiles: fileIo.recentProjects
                        onWelcomeRecentRequested: function(path) { window.openRecentFile(path) }
                        onDeleteRequested: window.deleteSelection()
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

                Item {
                    id: rightDock
                    visible: window.panelLayoutReady && window.rightDockKey !== ""
                    Layout.preferredWidth: window.panelLayoutReady ? window.rightDockWidth : 0
                    Layout.fillHeight: true

                    PanelResizeHandle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 6
                        z: 20
                        onResizeStarted: function(globalX) {
                            window.beginPanelResize("right", globalX)
                        }
                        onResizeMoved: function(globalX) { window.updatePanelResize(globalX) }
                        onResizeFinished: window.finishPanelResize()
                    }
                }
            }

            PanelDropOverlay {
                id: panelDropOverlay
                anchors.fill: parent
                visible: window.draggingPanelKey !== ""
                target: window.panelDropTarget
            }
        }

        StatusBar {
            Layout.fillWidth: true
            Layout.preferredHeight: 27
            editor: editor
        }
    }

    OutlinerPanel {
        id: outliner
        visible: false
        panelId: "outliner"
        floating: window.outlinerDock === "float"
        editor: editor
        onPanelToggleRequested: function(panelId) { window.togglePanelDock(panelId) }
        onPanelDragStarted: function(panelId, globalX, globalY) {
            window.beginPanelDrag(panelId, globalX, globalY)
        }
        onPanelDragMoved: function(panelId, globalX, globalY) {
            window.updatePanelDrag(panelId, globalX, globalY)
        }
        onPanelDragFinished: function(panelId, globalX, globalY) {
            window.finishPanelDrag(panelId, globalX, globalY)
        }
    }

    InspectorPanel {
        id: inspector
        visible: false
        panelId: "inspector"
        floating: window.inspectorDock === "float"
        editor: editor
        fileIo: fileIo
        onUvEditRequested: window.openUVEditor()
        onPanelToggleRequested: function(panelId) { window.togglePanelDock(panelId) }
        onPanelDragStarted: function(panelId, globalX, globalY) {
            window.beginPanelDrag(panelId, globalX, globalY)
        }
        onPanelDragMoved: function(panelId, globalX, globalY) {
            window.updatePanelDrag(panelId, globalX, globalY)
        }
        onPanelDragFinished: function(panelId, globalX, globalY) {
            window.finishPanelDrag(panelId, globalX, globalY)
        }
    }

    Window {
        id: outlinerWindow
        contentItem.enabled: !loader.busy
        property bool textEntryActive: false
        visible: window.panelLayoutReady && !window.panelWindowsSuspended
                 && window.outlinerDock === "float"
        title: qsTr("Mimic — 大纲")
        color: Ui.bg
        flags: Qt.Window
        transientParent: window
        onClosing: function(close) {
            if (window.forceClose) {
                close.accepted = true
                return
            }
            close.accepted = false
            window.setPanelDock("outliner", window.outlinerLastDock)
        }
        onXChanged: {
            if (window.panelLayoutReady && window.outlinerDock === "float"
                    && !window.restoringPanelLayout) {
                window.outlinerFloatX = x
                window.schedulePanelLayoutSave()
            }
        }
        onYChanged: {
            if (window.panelLayoutReady && window.outlinerDock === "float"
                    && !window.restoringPanelLayout) {
                window.outlinerFloatY = y
                window.schedulePanelLayoutSave()
            }
        }
        onWidthChanged: {
            if (window.panelLayoutReady && window.outlinerDock === "float"
                    && !window.restoringPanelLayout) {
                window.outlinerFloatWidth = width
                window.schedulePanelLayoutSave()
            }
        }
        onHeightChanged: {
            if (window.panelLayoutReady && window.outlinerDock === "float"
                    && !window.restoringPanelLayout) {
                window.outlinerFloatHeight = height
                window.schedulePanelLayoutSave()
            }
        }
    }

    Window {
        id: inspectorWindow
        contentItem.enabled: !loader.busy
        property bool textEntryActive: false
        visible: window.panelLayoutReady && !window.panelWindowsSuspended
                 && window.inspectorDock === "float"
        title: qsTr("Mimic — 属性")
        color: Ui.bg
        flags: Qt.Window
        transientParent: window
        onClosing: function(close) {
            if (window.forceClose) {
                close.accepted = true
                return
            }
            close.accepted = false
            window.setPanelDock("inspector", window.inspectorLastDock)
        }
        onXChanged: {
            if (window.panelLayoutReady && window.inspectorDock === "float"
                    && !window.restoringPanelLayout) {
                window.inspectorFloatX = x
                window.schedulePanelLayoutSave()
            }
        }
        onYChanged: {
            if (window.panelLayoutReady && window.inspectorDock === "float"
                    && !window.restoringPanelLayout) {
                window.inspectorFloatY = y
                window.schedulePanelLayoutSave()
            }
        }
        onWidthChanged: {
            if (window.panelLayoutReady && window.inspectorDock === "float"
                    && !window.restoringPanelLayout) {
                window.inspectorFloatWidth = width
                window.schedulePanelLayoutSave()
            }
        }
        onHeightChanged: {
            if (window.panelLayoutReady && window.inspectorDock === "float"
                    && !window.restoringPanelLayout) {
                window.inspectorFloatHeight = height
                window.schedulePanelLayoutSave()
            }
        }
    }

    Timer {
        id: panelLayoutSaveTimer
        interval: 250
        onTriggered: window.savePanelLayout()
    }

    Toast {
        id: toast
        z: 1200
        visible: !window.captureHidingOverlays && opacity > 0.01
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Ui.cards ? 148 : 96
    }

    ConfirmDialog {
        id: reopenDialog
        property string noteId
        title: qsTr("重新打开注记？")
        message: qsTr("注记的位置或范围已改变。需要清除已阅和处理记录吗？")
        acceptText: qsTr("重新打开")
        rejectText: qsTr("保留记录")
        onAccepted: {
            var a = editor.annotation(noteId)
            if (a) {
                a.read = a.resolution = null
                editor.saveAnnotation(a, false)
            }
        }
    }

    AnnotationDialog {
        id: annotationDialog
        editor: editor
    }

    HelpDialog {
        id: helpDialog
        fileIo: fileIo
        onCloseRequested: close()
    }

    SettingsDialog {
        id: settingsDialog
        fileIo: window.projectFiles
        editor: editor
        mcp: mcp
        onCloseRequested: close()
        onThemeRequested: function(name) { Ui.choose(name) }
        onResetPanelLayoutRequested: {
            settingsDialog.close()
            window.resetPanelLayout()
        }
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
                if (loader.busy) throw new Error("Project is loading.")
                result = McpTools.call(editor, toolName, args, {
                    window: window,
                    callId: callId,
                    viewport: mainViewport,
                    capture: viewportCapture,
                    fileIo: fileIo
                })
            } catch (error) {
                result = {
                    content: [{ type: "text", text: String(error) }],
                    structuredContent: { error: String(error) },
                    isError: true
                }
            }
            if (result !== null) mcp.replyToolCall(callId, result)
        }
    }

    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+N"
        enabled: window.shortcutsEnabled
        onActivated: window.requestAction("new")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+O"
        enabled: window.shortcutsEnabled
        onActivated: window.requestAction("open")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+S"
        enabled: window.shortcutsEnabled
        onActivated: window.saveCurrent()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Shift+S"
        enabled: window.shortcutsEnabled
        onActivated: window.openSaveDialog()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Q"
        enabled: window.shortcutsEnabled
        onActivated: window.requestAction("quit")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Z"
        enabled: window.shortcutsEnabled
        onActivated: editor.undo()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Shift+Z"
        enabled: window.shortcutsEnabled
        onActivated: editor.redo()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Y"
        enabled: window.shortcutsEnabled
        onActivated: editor.redo()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+D"
        enabled: window.shortcutsEnabled
        onActivated: window.duplicateSelection()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+G"
        enabled: window.shortcutsEnabled
        onActivated: editor.groupSelectedObjects()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+Shift+G"
        enabled: window.shortcutsEnabled
        onActivated: editor.ungroupSelectedObjects()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+A"
        enabled: window.shortcutsEnabled
        onActivated: window.selectAllAction()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Delete"
        enabled: window.shortcutsEnabled
        onActivated: window.deleteSelection()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Backspace"
        enabled: window.shortcutsEnabled
        onActivated: window.deleteSelection()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Q"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("select")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "W"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("move")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "E"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("rotate")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "R"
        enabled: window.shortcutsEnabled
        onActivated: editor.setTransformTool("scale")
    }
    // Maya component editing and display shortcuts.
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Return"
        enabled: window.shortcutsEnabled
                 && (editor.faceCreateActive || editor.activeTopologyTool === "loopcut" || editor.draftPoints.length > 0)
        onActivated: {
            if (editor.draftPoints.length) editor.commitDraftFace()
            else if (editor.activeTopologyTool === "loopcut")
                editor.deactivateTopologyTool()
            else
                editor.finishFaceCreation()
        }
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "F1"
        enabled: window.shortcutsEnabled
        onActivated: window.showHelp("shortcuts")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "F8"
        enabled: window.shortcutsEnabled
        onActivated: editor.toggleObjectComponentMode()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "F9"
        enabled: window.shortcutsEnabled
        onActivated: editor.setSelectionMode("vertex")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "F10"
        enabled: window.shortcutsEnabled
        onActivated: editor.setSelectionMode("edge")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "F11"
        enabled: window.shortcutsEnabled
        onActivated: editor.setSelectionMode("face")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "4"
        enabled: window.shortcutsEnabled
        onActivated: window.setShadingMode("wireframe")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "5"
        enabled: window.shortcutsEnabled
        onActivated: window.setShadingMode("solid")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "6"
        enabled: window.shortcutsEnabled
        onActivated: window.setShadingMode("material")
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "M"
        enabled: window.shortcutsEnabled
        onActivated: editor.mergeSelectedVertices()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+E"
        enabled: window.shortcutsEnabled
        onActivated: editor.extrudeSelectedComponents()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Ctrl+R"
        enabled: window.shortcutsEnabled
        onActivated: editor.toggleLoopCutTool()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "F"
        enabled: window.shortcutsEnabled
        onActivated: editor.frameSelection()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "A"
        enabled: window.shortcutsEnabled
        onActivated: editor.frameAll()
    }
    Shortcut {
        context: Qt.ApplicationShortcut
        sequence: "Escape"
        enabled: window.shortcutsEnabled
        onActivated: window.escapeAction()
    }

    Connections {
        target: editor
        function onSceneReloaded() { window.welcomeActive = false }
        function onAnnotationMoved(id) {
            reopenDialog.noteId = id
            reopenDialog.openWith({})
        }
        function onAnnotationRequested(draft) { annotationDialog.showNote(draft) }
        function onAnnotationsChanged() {
            if (editor.annotations.length) window.welcomeActive = false
        }
        function onActiveTopologyToolChanged() {
            if (editor.activeTopologyTool === "face") window.welcomeActive = false
        }
        function onPlacingJointChanged() {
            if (editor.placingJoint) window.welcomeActive = false
        }
        function onPlacingAnnotationChanged() {
            if (editor.placingAnnotation) window.welcomeActive = false
        }
        function onObjectAdded(id) { window.welcomeActive = false }
    }

    Component.onCompleted: {
        mcp.toolDefinitions = McpTools.definitions()
        if (startupMcpPort > 0) {
            if (!mcp.start(startupMcpPort))
                editor.notify(mcp.errorString, "error")
        }
        Qt.callLater(function() { window.restorePanelLayout() })
    }

    onClosing: function(close) {
        if (loader.busy) loader.cancel()
        if (forceClose) {
            savePanelLayout()
            panelLayoutReady = false
            mcp.stop()
            Qt.quit()
            return
        }
        if (editor.dirty) {
            close.accepted = false
            requestAction("quit")
        } else {
            savePanelLayout()
            panelLayoutReady = false
            // Qt.quit closes auxiliary windows; let them accept their close
            // events while this main-window close is being accepted.
            forceClose = true
            mcp.stop()
            Qt.quit()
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
            editor.notify(qsTr("已加载 Mimi & Mimic 示例场景"), "info")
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
        var text = editor.serializeScene(editor.sceneNameForPath(path), path)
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
    }

    function openRecentFile(path) {
        pendingOpenPath = path
        requestAction("openRecent")
    }

    ProjectLoader {
        id: loader
        onFinished: function(error,callId) {
            if (callId) mcp.replyToolCall(callId,error ? McpTools.errorResult(error)
                                          : McpTools.call(editor,"get_scene",{},{window:window}))
            else if (error) editor.notify(error,"warning")
        }
    }

    function openScenePath(path,callId) {
        loader.begin(path,false,function(data,meshes) {
            if (callId) Startup.checkTextures(fileIo,data)
            if (!editor.loadScene(data,path,null,meshes)) throw new Error(editor.lastError)
            if (!callId) window.sceneOpened(path)
        },callId)
    }

    function sceneOpened(path) {
        outliner.tab = 0
        inspector.tab = 0
        addRecentFile(path)
        var missing = editor.missingTextures()
        if (missing.length)
            editor.notify(qsTr("%1 张贴图无法读取，请在材质面板重新指定。%2").arg(missing.length).arg(missing[0].name), "warning")
        else
            editor.notify(qsTr("已打开 %1").arg(fileIo.fileName(fileIo.fromLocalPath(path))), "success")
        return true
    }

    function panelWindow(panelKey) {
        return panelKey === "outliner" ? outlinerWindow : inspectorWindow
    }

    function panelDock(panelKey) {
        return panelKey === "outliner" ? outlinerDock : inspectorDock
    }

    function setPanelDockState(panelKey, dock) {
        if (panelKey === "outliner")
            outlinerDock = dock
        else
            inspectorDock = dock
    }

    function panelLastDock(panelKey) {
        return panelKey === "outliner" ? outlinerLastDock : inspectorLastDock
    }

    function setPanelLastDock(panelKey, dock) {
        if (panelKey === "outliner")
            outlinerLastDock = dock
        else
            inspectorLastDock = dock
    }

    function panelWidthValue(panelKey) {
        return panelKey === "outliner" ? outlinerPanelWidth : inspectorPanelWidth
    }

    function setPanelWidthValue(panelKey, width) {
        if (panelKey === "outliner")
            outlinerPanelWidth = width
        else
            inspectorPanelWidth = width
    }

    function clampPanelWidth(panelKey, width) {
        var minimum = panelKey === "outliner" ? 190 : 220
        var maximum = panelKey === "outliner" ? 460 : 480
        return Math.max(minimum, Math.min(maximum, Number(width)))
    }

    function preparePanelFloatGeometry(panelKey) {
        var win = panelWindow(panelKey)
        var w = Number(panelKey === "outliner" ? outlinerFloatWidth : inspectorFloatWidth)
        var h = Number(panelKey === "outliner" ? outlinerFloatHeight : inspectorFloatHeight)
        var x = Number(panelKey === "outliner" ? outlinerFloatX : inspectorFloatX)
        var y = Number(panelKey === "outliner" ? outlinerFloatY : inspectorFloatY)
        if (!isFinite(w) || w < 240)
            w = 320
        if (!isFinite(h) || h < 320)
            h = 640
        w = Math.min(760, w)
        h = Math.min(980, h)
        if (!isFinite(x) || x === -1)
            x = Math.round(window.x + (window.width - w) / 2
                           + (panelKey === "outliner" ? -24 : 24))
        if (!isFinite(y) || y === -1)
            y = Math.round(window.y + (window.height - h) / 2)
        if (panelKey === "outliner") {
            outlinerFloatX = x
            outlinerFloatY = y
            outlinerFloatWidth = w
            outlinerFloatHeight = h
        } else {
            inspectorFloatX = x
            inspectorFloatY = y
            inspectorFloatWidth = w
            inspectorFloatHeight = h
        }
        win.x = Math.round(x)
        win.y = Math.round(y)
        win.width = Math.round(w)
        win.height = Math.round(h)
    }

    function applyPanelPlacement() {
        var outlinerParent = outlinerDock === "float" ? outlinerWindow.contentItem
                            : outlinerDock === "left" ? leftDock : rightDock
        var inspectorParent = inspectorDock === "float" ? inspectorWindow.contentItem
                             : inspectorDock === "left" ? leftDock : rightDock
        if (outlinerDock === "float")
            preparePanelFloatGeometry("outliner")
        if (inspectorDock === "float")
            preparePanelFloatGeometry("inspector")
        if (outliner.parent !== outlinerParent)
            outliner.parent = outlinerParent
        if (inspector.parent !== inspectorParent)
            inspector.parent = inspectorParent
        outliner.visible = true
        inspector.visible = true
    }

    function setPanelDock(panelKey, dock) {
        if (panelKey !== "outliner" && panelKey !== "inspector")
            return
        if (dock !== "left" && dock !== "right" && dock !== "float")
            return
        var current = panelDock(panelKey)
        if (current === dock)
            return
        if (dock === "float")
            preparePanelFloatGeometry(panelKey)
        if (dock !== "float") {
            var otherKey = panelKey === "outliner" ? "inspector" : "outliner"
            if (panelDock(otherKey) === dock) {
                if (current === "left" || current === "right") {
                    setPanelDockState(otherKey, current)
                    setPanelLastDock(otherKey, current)
                } else {
                    preparePanelFloatGeometry(otherKey)
                    setPanelDockState(otherKey, "float")
                }
            }
            setPanelLastDock(panelKey, dock)
        }
        setPanelDockState(panelKey, dock)
        applyPanelPlacement()
        schedulePanelLayoutSave()
    }

    function togglePanelDock(panelKey) {
        if (panelDock(panelKey) === "float")
            setPanelDock(panelKey, panelLastDock(panelKey))
        else
            setPanelDock(panelKey, "float")
    }

    function panelDropTargetAt(globalX, globalY) {
        var p = workspace.mapFromGlobal(globalX, globalY)
        if (p.x < 0 || p.y < 0 || p.x > workspace.width || p.y > workspace.height)
            return "float"
        if (p.x < workspace.width * 0.28)
            return "left"
        if (p.x > workspace.width * 0.72)
            return "right"
        return "float"
    }

    function beginPanelDrag(panelKey, globalX, globalY) {
        draggingPanelKey = panelKey
        panelDropTarget = panelDropTargetAt(globalX, globalY)
    }

    function updatePanelDrag(panelKey, globalX, globalY) {
        if (draggingPanelKey !== panelKey)
            return
        panelDropTarget = panelDropTargetAt(globalX, globalY)
    }

    function finishPanelDrag(panelKey, globalX, globalY) {
        if (draggingPanelKey !== panelKey)
            return
        var target = panelDropTargetAt(globalX, globalY)
        draggingPanelKey = ""
        panelDropTarget = ""
        if (panelDock(panelKey) !== target)
            setPanelDock(panelKey, target)
    }

    function beginPanelResize(side, globalX) {
        var key = side === "left" ? leftDockKey : rightDockKey
        if (key === "")
            return
        resizingPanelKey = key
        resizeSide = side
        resizeStartGlobalX = globalX
        resizeStartWidth = panelWidthValue(key)
    }

    function updatePanelResize(globalX) {
        if (resizingPanelKey === "")
            return
        var delta = globalX - resizeStartGlobalX
        if (resizeSide === "right")
            delta = -delta
        setPanelWidthValue(resizingPanelKey,
                           clampPanelWidth(resizingPanelKey, resizeStartWidth + delta))
    }

    function finishPanelResize() {
        if (resizingPanelKey === "")
            return
        resizingPanelKey = ""
        resizeSide = ""
        schedulePanelLayoutSave()
    }

    function panelLayoutData() {
        return {
            "outlinerDock": outlinerDock,
            "inspectorDock": inspectorDock,
            "outlinerLastDock": outlinerLastDock,
            "inspectorLastDock": inspectorLastDock,
            "outlinerPanelWidth": outlinerPanelWidth,
            "inspectorPanelWidth": inspectorPanelWidth,
            "outlinerFloatX": outlinerFloatX,
            "outlinerFloatY": outlinerFloatY,
            "outlinerFloatWidth": outlinerFloatWidth,
            "outlinerFloatHeight": outlinerFloatHeight,
            "inspectorFloatX": inspectorFloatX,
            "inspectorFloatY": inspectorFloatY,
            "inspectorFloatWidth": inspectorFloatWidth,
            "inspectorFloatHeight": inspectorFloatHeight
        }
    }

    function savePanelLayout() {
        if (!panelLayoutReady)
            return
        fileIo.savePanelLayout(panelLayoutData())
    }

    function schedulePanelLayoutSave() {
        if (panelLayoutReady && !restoringPanelLayout)
            panelLayoutSaveTimer.restart()
    }

    function resetPanelLayout() {
        outlinerDock = "left"
        inspectorDock = "right"
        outlinerLastDock = "left"
        inspectorLastDock = "right"
        outlinerPanelWidth = 246
        inspectorPanelWidth = 306
        outlinerFloatX = -1
        outlinerFloatY = -1
        outlinerFloatWidth = 320
        outlinerFloatHeight = 640
        inspectorFloatX = -1
        inspectorFloatY = -1
        inspectorFloatWidth = 330
        inspectorFloatHeight = 660
        applyPanelPlacement()
        savePanelLayout()
    }

    function restorePanelLayout() {
        restoringPanelLayout = true
        var saved = fileIo.loadPanelLayout()
        var hasSaved = saved && Object.keys(saved).length > 0
        if (hasSaved) {
            var od = String(saved.outlinerDock || "left")
            var id = String(saved.inspectorDock || "right")
            outlinerDock = (od === "left" || od === "right" || od === "float") ? od : "left"
            inspectorDock = (id === "left" || id === "right" || id === "float") ? id : "right"
            var old = String(saved.outlinerLastDock || "left")
            var ild = String(saved.inspectorLastDock || "right")
            outlinerLastDock = old === "right" ? "right" : "left"
            inspectorLastDock = ild === "left" ? "left" : "right"
            if (isFinite(Number(saved.outlinerPanelWidth)))
                outlinerPanelWidth = clampPanelWidth("outliner", Number(saved.outlinerPanelWidth))
            if (isFinite(Number(saved.inspectorPanelWidth)))
                inspectorPanelWidth = clampPanelWidth("inspector", Number(saved.inspectorPanelWidth))
            var numeric = ["outlinerFloatX", "outlinerFloatY", "outlinerFloatWidth",
                           "outlinerFloatHeight", "inspectorFloatX", "inspectorFloatY",
                           "inspectorFloatWidth", "inspectorFloatHeight"]
            for (var i = 0; i < numeric.length; ++i) {
                if (saved[numeric[i]] !== undefined && isFinite(Number(saved[numeric[i]])))
                    window[numeric[i]] = Number(saved[numeric[i]])
            }
        }
        if (outlinerDock === inspectorDock && outlinerDock !== "float") {
            var alternate = outlinerDock === "left" ? "right" : "left"
            inspectorDock = alternate
            inspectorLastDock = alternate
        }
        applyPanelPlacement()
        panelLayoutReady = true
        restoringPanelLayout = false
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
        if (editor.draftPoints.length) {
            editor.draftPoints = editor.draftPoints.slice(0,-1)
            return
        }
        if (editor.activeAnnotationId) {
            editor.deleteAnnotations([editor.activeAnnotationId])
            return
        }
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
        if (mainViewport.cancelGesture()) return
        if (editor.placingAnnotation || editor.placingJoint) {
            editor.setTransformTool("select")
            return
        }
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
