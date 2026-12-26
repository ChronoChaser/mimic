import QtQuick
import QtQuick.Controls
import Mimic.Core 1.0
import "../theme"
import "../js/mesh.js" as Mesh

// Keep the current document alive until all meshes are ready and validation
// succeeds. The worker handles I/O and JSON; only the UI thread owns QML data.
Popup {
    id: loader
    modal: true
    focus: true
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: 396
    height: contents.implicitHeight + 40
    padding: 20
    closePolicy: Popup.NoAutoClose
    background: Rectangle { color:Ui.surfaceRaised; radius:Ui.corner(10); border.color:Ui.borderStrong }

    property bool busy: false
    property bool animation: false
    property string filePath: ""
    property var project: null
    property var meshes: []
    property var building: null
    property int count: 0
    property int completed: 0
    property var install
    property string requestId: ""
    signal finished(string error, string callId)

    function begin(path, isAnimation, callback, callId) {
        if (busy) throw new Error(qsTr("项目正在加载"))
        requestId=callId || ""
        filePath=path
        animation=isAnimation
        install=callback
        completed=count=0
        busy=true
        open()
        reader.start(path,isAnimation)
    }
    function finish(error) {
        batch.stop()
        reader.clear()
        building=null
        project=null
        meshes=[]
        install=null
        close()
        busy=false
        finished(error, requestId)
    }
    function cancel() {
        if (busy) finish(qsTr("已取消加载"))
    }
    ProjectReader {
        id: reader
        onFailed: function(error) { loader.finish(error) }
        onReady: function(header, size) {
            var scene=loader.animation ? header.scene : header
            scene.objects=[]
            loader.project=header
            loader.count=size
            batch.start()
        }
    }
    Timer {
        id: batch
        interval: 1
        repeat: true
        onTriggered: {
            try {
                if (loader.completed===loader.count) {
                    loader.install(loader.project,loader.meshes)
                    loader.finish("")
                    return
                }
                var scene=loader.animation ? loader.project.scene : loader.project
                var until=Date.now()+12
                var i=loader.completed
                do {
                    if (!loader.building) {
                        var obj=reader.takeObject(i)
                        if (!obj || !obj.id) throw new Error(qsTr("对象数据不完整"))
                        scene.objects.push(obj)
                        if (obj.kind!=="group" && obj.mesh!==null)
                            loader.building=Mesh.restoreSteps(obj.mesh)
                    }
                    if (loader.building) {
                        var step=loader.building.next()
                        if (!step.done) continue
                        if (!step.value) {
                            var invalid=scene.objects[i]
                            throw new Error(qsTr("对象“%1”的网格无效").arg(invalid.name || invalid.id))
                        }
                        loader.meshes.push(step.value)
                        loader.building=null
                    } else loader.meshes.push(null)
                    ++i
                } while (i<loader.count && Date.now()<until)
                loader.completed=i
            } catch (e) {
                loader.finish(String(e.message || e))
            }
        }
    }
    contentItem: Column {
        id: contents
        spacing: 12
        Text {
            width:parent.width; text:loader.filePath.split(/[\\/]/).pop()
            color:Ui.text; elide:Text.ElideMiddle; textFormat:Text.PlainText
            font.pixelSize:Ui.headingSize; font.weight:Ui.headingWeight
        }
        Rectangle {
            id: track
            width:parent.width; height:6; radius:3
            color:Ui.cards ? Ui.surfaceHigh : Ui.borderStrong; clip:true
            readonly property bool waiting: !loader.project || (loader.count===1 && !loader.completed)
            property real offset: 0
            NumberAnimation on offset {
                running:loader.busy && track.waiting
                from:-track.width*.3; to:track.width; duration:850; loops:Animation.Infinite
            }
            Rectangle {
                x:track.waiting ? track.offset : 0
                width:track.width*(track.waiting ? .3 : loader.count ? loader.completed/loader.count : 1)
                height:track.height; radius:3; color:Ui.accent
            }
        }
        Item {
            width:parent.width; height:30
            Text {
                anchors.verticalCenter:parent.verticalCenter
                color:Ui.textSecondary; font.pixelSize:Ui.bodySize
                text:!loader.project ? qsTr("正在读取并解析项目…")
                    : loader.completed===loader.count ? qsTr("正在准备视口…")
                    : qsTr("正在构建对象  %1 / %2").arg(loader.completed).arg(loader.count)
            }
            FlatButton {
                anchors.right:parent.right
                text:qsTr("取消")
                onClicked:loader.cancel()
            }
        }
    }
}
