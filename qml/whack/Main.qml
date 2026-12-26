import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "." as Whack
import Mimic.Core 1.0
import "../ui"
import "../theme"
import "../viewport" as Viewport
import "DioramaClips.js" as Demo
import "Project.js" as Project
import "../js/startup.js" as Startup
import "Tools.js" as Tools
import "Export.js" as Export

ApplicationWindow {
    id: studio
    readonly property var shell: studio
    width: 1440; height: 900; minimumWidth: 1160; minimumHeight: 740
    visible: true; color: Ui.cards ? Ui.bg : Ui.borderSoft
    title: "Whack — "+projectName+(anim.dirty ? " •" : "")
    property bool textEntryActive: false
    property url savedUrl
    property bool allowClose: false
    property string pending: ""
    property string recentPath: ""
    property string channel: "rotation.z"
    readonly property alias animator: anim
    readonly property var scene: anim.editor
    readonly property string projectName: !anim.loaded ? "" : String(savedUrl) ? io.fileName(savedUrl) : scene.sceneName
    property int tab: 0
    property string noteAnchor: ""
    readonly property string target: tab===1 ? anim.boneTarget : tab===0 && scene.activeObjectData ? scene.activeObjectData.uuid : ""
    readonly property bool editable: tab===1 ? !!anim.joint : tab===0 && anim.canAnimate(scene.activeObjectData)
    readonly property var currentKey: anim.keysFor(target,channel).find(function(k){return k.frame===anim.frame}) || null
    readonly property bool canOpenDialog: !loader.busy && !textEntryActive && !preferences.visible && !textures.visible && !cueDialog.visible && !anim.draggingBone && !helpDialog.visible && !discard.visible
                                          && !removeClip.visible && !scene.transactionActive
                                          && !openDialog.visible && !saveDialog.visible && !exportDialog.visible
    readonly property bool keysEnabled: canOpenDialog && anim.loaded

    Whack.Animator {
        id: anim
        onSceneChanged: { studio.tab = 0; studio.noteAnchor = "" }
    }
    CueDialog { id: cueDialog; studio: shell }
    FileIo { id: io }
    SettingsDialog {
        id: preferences
        fileIo: io
        mode: "preferences"
        onCloseRequested: close()
        onThemeRequested: function(name) { Ui.choose(name) }
    }
    TextureStore { id: assets }
    TextureDialog { id: textures; anim:studio.animator; store:assets }
    function textureMcp(id,fileName) {
        if (typeof id!=="string" || !scene.materialById[id] || typeof fileName!=="string")
            throw new Error("Provide a valid materialId and fileName.")
        var url=""
        if (fileName) {
            if (!/^[^\\/:]+\.(png|psd|jpe?g|bmp|webp|tiff?|tga)$/i.test(fileName))
                throw new Error("Expected a plain image filename in the Whack MCP directory.")
            var path=io.resolveMcpOutputPath(fileName)
            if (!path) throw new Error(io.lastError)
            url=assets.importImage(path)
            if (!url) throw new Error(assets.error())
        }
        return anim.setTexture(id,url)
    }
    ViewportCapture { id: capture }
    McpServer {
        id: mcp
        onToolCallRequested: function(callId, name, args) {
            try {
                if (loader.busy) throw new Error("Project is loading.")
                if (studio.scene.transactionActive || anim.draggingBone || cueDialog.visible || textures.visible) throw new Error("Finish the current transform first.")
                var result=Tools.call(anim,name,args,studio,callId)
                if (result!==null) replyToolCall(callId,result)
            } catch (err) {
                replyToolCall(callId, {isError:true,content:[{type:"text",text:String(err)}]})
            }
        }
    }

    function objectFor(uuid) { return anim.rig.rest[uuid] || scene.objects.find(function(o){return o.uuid===uuid}) }
    function channelName(key) {
        var labels={position:qsTr("位置"),rotation:qsTr("旋转"),scale:qsTr("缩放")}
        return labels[key.split(".")[0]]+" "+key.slice(-1).toUpperCase()
    }
    function switchTab(index) {
        if (index===tab || scene.transactionActive || anim.draggingBone) return
        if (anim.poseModified) {
            toast.show(qsTr("请先记录或放弃临时姿势"),"warning")
            return
        }
        noteAnchor=index===2 ? target : ""
        scene.clearSelection()
        anim.selectJoint("")
        tab=index
        scene.showSkeleton=tab===1
    }
    function chooseJoint(uuid) {
        if (tab!==1) return
        if (anim.rigidDraft || (!uuid && anim.boneDraft)) {
            toast.show(qsTr("请先记录或放弃临时姿势"),"warning")
            return
        }
        if (!anim.selectJoint(uuid)) return
        if (!uuid) return
        var track=anim.clip.tracks.find(function(t){return t.target===uuid})
        channel=track ? track.channel : "rotation.z"
    }
    function choose(id) {
        if (tab!==0 || (id && !anim.canAnimate(scene.objectById[id]))) return
        if (anim.rigidDraft && id!==scene.activeObjectId) {
            toast.show(qsTr("请先记录或放弃临时姿势"),"warning")
            return
        }
        if (!id) scene.clearSelection()
        else {
            scene.selectObject(id,false,false)
            var track = anim.clip.tracks.find(function(t) {return t.target===scene.objectById[id].uuid})
            if (track) channel=track.channel
        }
    }
    function check(ok) {
        if (!ok) toast.show(anim.error,"error")
        return ok
    }
    function record() { if(check(anim.keySelection())) toast.show(qsTr("已记录第 %1 帧的姿势").arg(anim.frame),"success") }
    function deleteKey() { if (currentKey) check(anim.deleteKeyframes(target,channel,[anim.frame])) }
    function togglePlay() { if(anim.playing) anim.pause(); else check(anim.play()) }
    function addClip() { check(anim.createClip()) }
    function startMcp(args,callId) {
        if (anim.loaded || !canOpenDialog) throw new Error("Requires an idle welcome screen.")
        if (args.source==="example" && args.fileName===undefined) {
            if (!Demo.load(anim,assets)) throw new Error(anim.error)
            channel="rotation.x"
        } else if (args.source==="file") {
            var doc=Startup.resolve(io,args,["mimic","whack"])
            studio.open(doc.url,callId)
            return true
        } else throw new Error("Choose example or file with fileName.")
    }
    function saveMcp(name) {
        if (typeof name!=="string" || !name.trim() || !name.endsWith(".whack"))
            throw new Error("Use a plain .whack filename.")
        var path = io.resolveMcpOutputPath(name)
        if (!path || !io.writeText(io.fromLocalPath(path),Project.serialize(anim,assets))) throw new Error(io.lastError)
        return path
    }
    function exportMcp(name) {
        if (typeof name!=="string" || !name.endsWith(".glb"))
            throw new Error("Use a plain .glb filename.")
        var path = io.resolveMcpOutputPath(name)
        if (!path || !io.writeBinaryGlb(io.fromLocalPath(path),Export.parts(anim))) throw new Error(io.lastError)
        return path
    }
    function contactSheet(images,frames) { return capture.contactSheet(images,frames) }
    function renderFrame(at) {
        if (anim.poseModified) throw new Error("Record or discard temporary edits before rendering.")
        var prior=anim.frame, running=anim.playing
        if (!anim.seek(at)) throw new Error(anim.error)
        try {
            stage.capture=true
            var image=capture.grabPng(studio,stage)
            if(image.error) throw new Error(image.error)
            return image.base64
        } finally {
            stage.capture=false
            anim.seek(prior)
            if(running) anim.play()
        }
    }
    function save(url) {
        if (anim.poseModified) {
            toast.show(qsTr("请按 S 记录姿势，或按 Esc 还原后保存"),"warning")
            return
        }
        try {
            if (!String(url)) { saveDialog.open(); return }
            if (!String(url).toLowerCase().endsWith(".whack")) throw new Error(qsTr("请使用 .whack 扩展名"))
            if (!io.writeText(url,Project.serialize(anim,assets))) throw new Error(io.lastError)
            savedUrl=url
            io.addRecentFile(io.toLocalPath(url))
            anim.markSaved()
            toast.show(qsTr("已保存项目"),"success")
        } catch (err) { toast.show(err.message,"error") }
    }
    ProjectLoader {
        id: loader
        onFinished: function(error,callId) {
            if (callId) mcp.replyToolCall(callId,error ? {isError:true,content:[{type:"text",text:error}]}
                                          : Tools.call(anim,"get_project",{},studio))
            else if (error) toast.show(error,"warning")
            if (studio.starting) studio.startServer()
        }
    }
    function open(url,callId) {
        var path=io.toLocalPath(url)
        var importing=path.toLowerCase().endsWith(".mimic")
        loader.begin(path,!importing,function(data,meshes) {
            if (callId && importing) Startup.checkTextures(io,data)
            var missing=Project.open(anim,assets,data,importing,path,meshes)
            savedUrl=importing || missing ? "" : url
            if (callId) return
            io.addRecentFile(path)
            if (missing) toast.show(qsTr("%1 个材质缺少贴图，可在「文件 → 管理贴图」中修复").arg(missing),"warning")
            else if (importing) toast.show(qsTr("已导入场景副本，源模型保持不变"),"success")
        },callId)
    }
    function request(action) {
        anim.pause()
        pending=action
        if(anim.dirty || anim.poseModified) discard.open()
        else proceed()
    }
    function proceed() {
        if(pending==="quit") { allowClose=true; close() }
        else if(pending==="recent") open(io.fromLocalPath(recentPath))
        else if(pending==="demo") {
            savedUrl=""
            check(Demo.load(anim,assets))
            channel="rotation.x"
        } else openDialog.open()
    }
    onClosing: function(ev) {
        if (loader.busy) loader.cancel()
        if (!allowClose && (anim.dirty || anim.poseModified)) {
            ev.accepted=false
            request("quit")
        }
    }
    property bool starting: true
    function startServer() {
        starting=false
        if (MIMIC_MCP_PORT>0 && !mcp.start(MIMIC_MCP_PORT)) toast.show(mcp.errorString,"error")
    }
    Component.onCompleted: {
        mcp.toolDefinitions=Tools.definitions()
        if (WHACK_PATH) open(io.fromLocalPath(WHACK_PATH))
        else {
            if (WHACK_EXAMPLE) request("demo")
            startServer()
        }
    }

    Viewport.WelcomeOverlay {
        anchors.fill: parent
        anchors.topMargin: Ui.topBarHeight
        active: !anim.loaded && !loader.busy
        animationMode: true
        recentFiles: io.recentProjects
        onOpenRecent: function(path) { studio.recentPath=path; studio.request("recent") }
        onStartBlank: studio.request("import")
        onOpenExample: studio.request("demo")
        onOpenProject: studio.request("open")
    }

    FileDialog {
        id:openDialog
        title:qsTr("打开项目或导入 Mimic 场景副本")
        nameFilters:studio.pending==="import" ? [qsTr("Mimic 场景 (*.mimic)")] : [qsTr("项目与模型 (*.whack *.mimic)")]
        onAccepted:studio.open(selectedFile)
    }
    FileDialog {
        id:saveDialog
        fileMode:FileDialog.SaveFile; defaultSuffix:"whack"
        nameFilters:[qsTr("Whack 动画项目 (*.whack)")]
        onAccepted:studio.save(selectedFile)
    }
    FileDialog {
        id:exportDialog
        fileMode:FileDialog.SaveFile; defaultSuffix:"glb"
        nameFilters:[qsTr("glTF 二进制动画 (*.glb)")]
        onAccepted: {
            try {
                if (!io.writeBinaryGlb(selectedFile,Export.parts(anim))) throw new Error(io.lastError)
                toast.show(qsTr("已导出动画"),"success")
            } catch(err) { toast.show(err.message,"error") }
        }
    }
    ConfirmDialog {
        id:discard
        title:qsTr("放弃未保存的改动？")
        message:qsTr("当前项目有未保存的关键帧或临时姿势。取消后可先记录并保存。")
        acceptText:qsTr("放弃改动"); destructive:true
        onAccepted:studio.proceed()
    }
    ConfirmDialog {
        id:removeClip; title:qsTr("删除当前动作？")
        message:anim.clip ? anim.clip.name : ""
        acceptText:qsTr("删除"); destructive:true
        onAccepted:studio.check(anim.deleteClip())
    }
    HelpDialog {
        id: helpDialog
        fileIo: io
        onCloseRequested: close()
        function showPage(page) {
            anim.pause()
            showMode(page)
            open()
        }
    }
    Toast { id:toast; y:64; visible:!stage.capture && opacity > .01 }
    component LabelText: Text { color:Ui.textSecondary; font.pixelSize: Ui.bodySize; elide:Text.ElideRight }
    component Heading: LabelText { color:Ui.text; font.weight: Ui.headingWeight; font.pixelSize: Ui.headingSize }
    component Panel: Rectangle { color:Ui.surface; radius:Ui.cardRadius; border.width:Ui.cards ? 1 : 0; border.color:Ui.borderSoft }
    component Rule: Rectangle { color:Ui.border; width:parent.width; height:1 }

    ColumnLayout {
        anchors.fill:parent; spacing:Ui.cards ? 0 : 1
        StudioHeader {
            id: header
            Layout.fillWidth: true
            documentTitle: studio.projectName
            modified: anim.dirty || anim.poseModified
            canSave: anim.loaded
            server: mcp
            port: MIMIC_MCP_PORT || 6713
            canUndo: anim.canUndo && !scene.transactionActive && !anim.draggingBone
            canRedo: anim.canRedo && !scene.transactionActive && !anim.draggingBone
            onOpenRequested: studio.request("open")
            onSaveRequested: studio.save(studio.savedUrl)
            onUndoRequested: anim.undo()
            onRedoRequested: anim.redo()
            onNotify: function(message,level) { toast.show(message,level) }

            menus: [
                FlatButton { id: fileButton; text: qsTr("文件"); active: files.visible; onClicked: files.open() },
                FlatButton { id: editButton; text: qsTr("编辑"); active: edits.visible; onClicked: edits.open() },
                FlatButton { id: helpButton; text: qsTr("帮助"); active: help.visible; onClicked: help.open() }
            ]
            accessories: [
                IconButton {
                    icon: "settings"
                    tooltip: qsTr("用户偏好设置")
                    active: preferences.visible
                    onClicked: { anim.pause(); preferences.open() }
                },
                FlatButton {
                    enabled: anim.loaded && studio.tab!==2 && !anim.poseModified
                    tool: true
                    active: anim.autoKey
                    text: qsTr("自动关键帧")
                    tooltip: qsTr("编辑变换后自动记录")
                    onClicked: anim.autoKey = !anim.autoKey
                }
            ]
            MenuPopup {
                id: files
                target: fileButton
                menuWidth: 270
                items: [
                    {id:"open", label:qsTr("打开项目 / 导入场景副本…"), icon:"folder", shortcut:"Ctrl+O"},
                    {id:"recent",label:qsTr("最近打开的文件"),icon:"folder",
                     children: io.recentProjects.length ? io.recentProjects.map(function(path) {
                         return {id:"recent:"+path,label:io.fileName(io.fromLocalPath(path)),icon:"file"}
                     }) : [{label:qsTr("无最近文件"), enabled:false}]},
                    {id:"demo", label:qsTr("Mimi & Mimic · 示例"), icon:"spark"},
                    {separator:true},
                    {id:"save", label:qsTr("保存项目"), icon:"save", shortcut:"Ctrl+S", enabled:anim.loaded},
                    {id:"as", label:qsTr("另存为…"), shortcut:"Ctrl+Shift+S", enabled:anim.loaded},
                    {separator:true},
                    {id:"textures", label:qsTr("管理贴图…"), icon:"folder", enabled:anim.loaded && !anim.poseModified},
                    {id:"glb", label:qsTr("导出 GLB 动画…"), icon:"export", enabled:anim.loaded}
                ].filter(function(item){return item.id!=="recent" || io.recentEnabled})
                onTriggered: function(id) {
                    if (id.startsWith("recent:")) { studio.recentPath=id.slice(7); studio.request("recent") }
                    else if (id==="save") studio.save(studio.savedUrl)
                    else if (id==="as") studio.save("")
                    else if (id==="textures") { anim.pause(); textures.open() }
                    else if (id==="glb") exportDialog.open()
                    else studio.request(id)
                }
            }
            MenuPopup {
                id: edits
                target: editButton
                menuWidth: 230
                items: [
                    {id:"undo",label:qsTr("撤销"),icon:"undo",shortcut:"Ctrl+Z",enabled:header.canUndo},
                    {id:"redo",label:qsTr("重做"),icon:"redo",shortcut:"Ctrl+Shift+Z",enabled:header.canRedo},
                    {separator:true},
                    {id:"record",label:qsTr("记录姿势"),icon:"keyframe",shortcut:"S",enabled:studio.editable},
                    {id:"delete",label:qsTr("删除当前关键帧"),icon:"trash",shortcut:"Del",enabled:!!studio.currentKey}
                ]
                onTriggered: function(id) {
                    if (id==="undo") anim.undo()
                    else if (id==="redo") anim.redo()
                    else if (id==="record") studio.record()
                    else studio.deleteKey()
                }
            }
            HelpMenu {
                id: help
                target: helpButton
                onTriggered: function(id) {
                    if (id === "mcp") header.showConnection()
                    else helpDialog.showPage(id)
                }
            }
        }
        RowLayout {
            enabled: anim.loaded
            Layout.fillWidth:true; Layout.fillHeight:true; spacing:Math.max(1,Ui.gap)
            Layout.leftMargin:Ui.margin; Layout.rightMargin:Ui.margin
            Panel {
                Layout.preferredWidth:232; Layout.fillHeight:true
                ColumnLayout {
                    anchors.fill:parent; spacing:0
                    SegmentedControl {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 8; Layout.bottomMargin: 8
                        model: [{label:qsTr("部件")},{label:qsTr("骨骼")},{label:qsTr("注记")}]
                        currentIndex: studio.tab
                        onActivated: function(index) { studio.switchTab(index) }
                    }
                    CueList {
                        visible: studio.tab===2
                        Layout.fillWidth:true; Layout.fillHeight:true
                        anim:studio.animator; dialog:cueDialog
                    }
                    ListView {
                        id: joints
                        visible: studio.tab===1
                        Layout.fillWidth:true; Layout.fillHeight:true; clip:true
                        Layout.leftMargin:Ui.rowInset; Layout.rightMargin:Ui.rowInset
                        model: anim.rig.ordered
                        ScrollBar.vertical: ScrollBar {}
                        currentIndex: anim.joint ? anim.rig.ordered.indexOf(anim.joint) : -1
                        LabelText {
                            visible: !joints.count
                            anchors.centerIn: parent
                            text: qsTr("此场景没有骨架")
                        }
                        delegate: Rectangle {
                            width:joints.width; height:30; radius:Ui.rowRadius
                            color: anim.boneTarget===modelData.uuid ? Ui.accentSoft : "transparent"
                            Icon { x:12; anchors.verticalCenter:parent.verticalCenter; name:"bone"; size:14; color:Ui.accentBright }
                            LabelText {
                                x:32; width:parent.width-42; anchors.verticalCenter:parent.verticalCenter
                                text: (modelData.parentId ? "↳  " : "")+modelData.name
                            }
                            MouseArea { anchors.fill:parent; onClicked:studio.chooseJoint(modelData.uuid) }
                        }
                    }
                    ListView {
                        id:tree; visible:studio.tab===0; Layout.fillWidth:true; Layout.fillHeight:true; clip:true
                        Layout.leftMargin:Ui.rowInset; Layout.rightMargin:Ui.rowInset
                        model:studio.scene.objectList
                        currentIndex: studio.scene.objectRow(studio.scene.activeObjectId)
                        highlightMoveDuration: 0
                        ScrollBar.vertical: ScrollBar {}
                        delegate: Rectangle {
                            required property string objectId
                            required property string name
                            required property int depth
                            required property bool hasChildren
                            required property bool expanded
                            required property string icon
                            required property bool locked
                            required property bool hasSkin
                            width:tree.width; height:29; radius:Ui.rowRadius
                            color:studio.scene.activeObjectId===objectId ? Ui.accentSoft : hit.containsMouse ? Ui.surfaceHover : "transparent"
                            Row {
                                x:8+14*parent.depth; anchors.verticalCenter:parent.verticalCenter; spacing:6
                                Icon { anchors.verticalCenter:parent.verticalCenter; size:12; opacity:hasChildren?1:0; name:expanded?"chevronDown":"chevronRight" }
                                Icon { anchors.verticalCenter:parent.verticalCenter; size:14; name:locked || hasSkin ? "lock" : icon; color:Ui.textMuted }
                                LabelText { text:name; width:Math.max(10,tree.width-parent.x-52); color:studio.scene.activeObjectId===objectId ? Ui.accentBright : Ui.textSecondary }
                            }
                            MouseArea {
                                id:hit; anchors.fill:parent; hoverEnabled:true
                                onClicked:function(m) {
                                    forceActiveFocus()
                                    if (hasChildren && m.x<27+14*depth) studio.scene.toggleObjectExpanded(objectId)
                                    else studio.choose(objectId)
                                }
                            }
                        }
                    }
                    Rule { Layout.fillWidth:true }
                    RowLayout {
                        Layout.fillWidth:true; Layout.preferredHeight:38; Layout.leftMargin:15; Layout.rightMargin:8
                        Heading { text:qsTr("动作"); Layout.fillWidth:true }
                        IconButton { icon:"plus"; buttonSize:24; tooltip:qsTr("新建动作"); onClicked:studio.addClip() }
                        IconButton { icon:"trash"; buttonSize:24; tooltip:qsTr("删除动作"); enabled:anim.clips.length>1; onClicked:removeClip.open() }
                    }
                    ListView {
                        id:clips; Layout.fillWidth:true; Layout.preferredHeight:Math.min(117,Math.max(66,contentHeight)); clip:true
                        Layout.leftMargin:Ui.rowInset; Layout.rightMargin:Ui.rowInset; Layout.bottomMargin:Ui.rowInset
                        model:anim.clips
                        ScrollBar.vertical: ScrollBar {}
                        delegate: Rectangle {
                            width:clips.width; height:32; radius:Ui.rowRadius; color:anim.activeClipId===modelData.id ? Ui.accentSoft : "transparent"
                            LabelText { x:16; anchors.verticalCenter:parent.verticalCenter; width:138; text:"◆   "+modelData.name; color:anim.activeClipId===modelData.id ? Ui.accentBright : Ui.text }
                            LabelText { anchors.right:parent.right; anchors.rightMargin:17; anchors.verticalCenter:parent.verticalCenter; text:modelData.duration+" f" }
                            MouseArea {anchors.fill:parent; onClicked:studio.check(anim.selectClip(modelData.id))}
                        }
                    }
                }
            }
            Stage {
                id:stage; Layout.fillWidth:true; Layout.fillHeight:true; anim:studio.animator
                tab:studio.tab
                onNoteSelected:function(uuid) {
                    anim.pause()
                    cueDialog.edit(anim.annotations.find(function(n){return n.uuid===uuid}),null)
                }
                onSelected:function(id){studio.choose(id)}
                onJointSelected:function(uuid){studio.chooseJoint(uuid)}
            }
            Panel {
                Layout.preferredWidth:285; Layout.fillHeight:true
                Flickable {
                    anchors.fill:parent; contentHeight:panel.implicitHeight+32; clip:true
                    ScrollBar.vertical:ScrollBar {}
                    Column {
                        id:panel; x:15; y:14; width:parent.width-30; spacing:10
                        Heading {
                            width:parent.width; color:Ui.onHeader(Ui.text); bottomPadding:Ui.rowInset
                            Rectangle {
                                z:-1; anchors.fill:parent; anchors.margins:-9; anchors.topMargin:-8; anchors.bottomMargin:-2
                                radius:Ui.pill(6); color:Ui.headerFill
                            }
                            text:studio.tab===2 ? qsTr("动作注记") : studio.tab===1 ? (anim.joint ? anim.joint.name : qsTr("选择骨骼")) : studio.target ? studio.scene.activeObjectData.name : qsTr("选择部件")
                        }
                        BoneControls { studio:shell; visible:!!anim.joint }
                        LabelText {
                            visible:studio.tab===0
                            width:parent.width; font.pixelSize: Ui.captionSize
                            text:studio.editable ? qsTr("局部变换") : qsTr("选择可编辑的刚体部件")
                        }
                        Repeater {
                            model:studio.tab===0 ? ["position","rotation","scale"] : []
                            TransformRow {
                                width:panel.width; enabled:studio.editable && !anim.playing
                                label:[qsTr("位置"),qsTr("旋转"),qsTr("缩放")][index]
                                values:{anim.revision; studio.scene.dataRevision; return studio.target ? studio.scene.activeObjectData[modelData].slice() : [0,0,0]}
                                step:index===1 ? 1 : .01
                                onEdited:function(axis,value) {
                                    studio.channel=modelData+"."+"xyz"[axis]
                                    studio.check(anim.setPose(studio.target,studio.channel,value))
                                }
                            }
                        }
                        Rule {}
                        LabelText {
                            visible:studio.tab===2
                            width:parent.width; wrapMode:Text.Wrap
                            text:studio.noteAnchor ? qsTr("新注记跟随 %1").arg(studio.objectFor(studio.noteAnchor)?.name || "")
                                                   : qsTr("在左侧添加注记，或点击画面中的注记进行编辑")
                        }
                        Curves { visible:studio.tab!==2; width:parent.width; studio:shell }
                        Rule {}
                        Heading { text:qsTr("动作设置") }
                        TextInputField {
                            width:parent.width; text:anim.clip ? anim.clip.name : ""
                            onEdited:function(name){studio.check(anim.updateClip({name:name}))}
                        }
                        Row {
                            spacing:9
                            LabelText { anchors.verticalCenter:parent.verticalCenter; text:qsTr("末帧") }
                            NumberField {
                                width:76; value:anim.clip ? anim.clip.duration : 60; step:1; minimum:1; maximum:1000000
                                onEdited:function(v){if(!studio.check(anim.updateClip({duration:Math.round(v)})))sync()}
                            }
                            LabelText { anchors.verticalCenter:parent.verticalCenter; text:qsTr("帧率") }
                            NumberField {
                                width:76; value:anim.clip ? anim.clip.fps : 30; step:1; minimum:1; maximum:240
                                onEdited:function(v){studio.check(anim.updateClip({fps:Math.round(v)}))}
                            }
                        }
                    }
                }
            }
        }
        Timeline { id:timeline; enabled:anim.loaded; anim:studio.animator; studio:shell; Layout.fillWidth:true; Layout.preferredHeight:Math.min(251,studio.height*.28)
                   Layout.leftMargin:Ui.margin; Layout.rightMargin:Ui.margin; Layout.topMargin:Ui.gap }
        Rectangle {
            color:Ui.cards ? Ui.statusFill : Ui.bgSoft; Layout.fillWidth:true; Layout.preferredHeight:25
            LabelText { x:14; anchors.verticalCenter:parent.verticalCenter; font.pixelSize: Ui.captionSize; text:qsTr("空格 播放    ← → 逐帧    Shift + ← → 跳至关键帧    S 记录姿势    拖动菱形调整时间") }
            LabelText { anchors.right:parent.right; anchors.rightMargin:14; anchors.verticalCenter:parent.verticalCenter; text:qsTr("嵌入副本    ·    Whack %1").arg(MIMIC_VERSION); font.pixelSize: Ui.captionSize }
        }
    }
    Shortcut { sequence:"Space"; enabled:studio.keysEnabled; onActivated:studio.togglePlay() }
    Shortcut { sequence:"Left"; enabled:studio.keysEnabled; onActivated:anim.seek(Math.max(0,anim.frame-1)) }
    Shortcut { sequence:"Right"; enabled:studio.keysEnabled; onActivated:anim.seek(Math.min(anim.clip.duration,anim.frame+1)) }
    Shortcut { sequence:"Shift+Left"; enabled:studio.keysEnabled; onActivated:timeline.gotoKey(-1) }
    Shortcut { sequence:"Shift+Right"; enabled:studio.keysEnabled; onActivated:timeline.gotoKey(1) }
    Shortcut { sequence:"S"; enabled:studio.keysEnabled && studio.editable; onActivated:studio.record() }
    Shortcut { sequence:"Delete"; enabled:studio.keysEnabled && !!studio.currentKey; onActivated:studio.deleteKey() }
    Shortcut { sequence:"Escape"; enabled:!loader.busy && !cueDialog.visible && !studio.textEntryActive && !helpDialog.visible && !discard.visible && !removeClip.visible; onActivated:{stage.cancelDrag();anim.seek(anim.frame)} }
    Shortcut { sequence:"F"; enabled:studio.keysEnabled; onActivated:studio.scene.frameSelection() }
    Shortcut { sequence:"A"; enabled:studio.keysEnabled; onActivated:studio.scene.frameAll() }
    Shortcut { sequence:"Q"; enabled:studio.keysEnabled && studio.tab===0; onActivated:studio.scene.setTransformTool("select") }
    Shortcut { sequence:"W"; enabled:studio.keysEnabled && studio.tab===0; onActivated:studio.scene.setTransformTool("move") }
    Shortcut { sequence:"E"; enabled:studio.keysEnabled && studio.tab===0; onActivated:studio.scene.setTransformTool("rotate") }
    Shortcut { sequence:"R"; enabled:studio.keysEnabled && studio.tab===0; onActivated:studio.scene.setTransformTool("scale") }
    Shortcut { sequence:"F1"; enabled:studio.canOpenDialog; onActivated:helpDialog.showPage("shortcuts") }
    Shortcut { sequence:"Ctrl+O"; enabled:studio.canOpenDialog; onActivated:studio.request("open") }
    Shortcut { sequence:"Ctrl+S"; enabled:studio.keysEnabled; onActivated:studio.save(studio.savedUrl) }
    Shortcut { sequence:"Ctrl+Shift+S"; enabled:studio.keysEnabled; onActivated:studio.save("") }
    Shortcut { sequence:"Ctrl+Z"; enabled:studio.keysEnabled && anim.canUndo; onActivated:anim.undo() }
    Shortcut { sequences:["Ctrl+Shift+Z","Ctrl+Y"]; enabled:studio.keysEnabled && anim.canRedo; onActivated:anim.redo() }
}
