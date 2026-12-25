import QtQuick
import QtTest
import "../qml/ui"
import "../qml/panels"
import "../qml/viewport"

Item {
    width: 1180
    height: 680
    QtObject {
        id: scene
        property bool showGrid: false
        property string action
        function frameSelection() { action = "selected" }
        function frameAll() { action = "all" }
    }
    QtObject {
        id: server
        property bool running: true
        property int port: 6713
        property string endpoint: "http://127.0.0.1:6713/mcp"
        property string errorString: ""
        property var toolDefinitions: []
        function stop() { running = false }
    }
    StudioHeader {
        id: bar
        width: parent.width
        server: serverModel
        port: 6713
        canSave: false
        canUndo: false
        canRedo: false
        modified: true
        documentTitle: "A very long title ".repeat(80)
        menus: [FlatButton { text: "File" }]
    }
    readonly property alias serverModel: server
    ViewActions { id: actions; editor: scene; y: 60 }
    TopBar {
        id: mimic
        y: 100
        width: parent.width
        height: 50
        mcp: serverModel
    }
    WelcomeOverlay {
        id: welcome
        anchors.fill: parent
        active: false
        animationMode: true
    }
    SignalSpy { id: demo; target: welcome; signalName: "openExample" }
    SignalSpy { id: openProject; target: welcome; signalName: "openProject" }
    SignalSpy { id: openRecent; target: welcome; signalName: "openRecent" }
    SignalSpy { id: create; target: welcome; signalName: "startBlank" }

    TestCase {
        name: "StudioUI"
        when: windowShown
        function test_viewActions() {
            compare(actions.children.length,3)
            compare(actions.children[0].icon,"grid")
            mouseClick(actions.children[0])
            verify(scene.showGrid)
            scene.showGrid = false
            verify(!actions.children[0].active)
            compare(actions.children[1].icon,"focus")
            mouseClick(actions.children[1])
            compare(scene.action,"selected")
            compare(actions.children[2].icon,"frame")
            mouseClick(actions.children[2])
            compare(scene.action,"all")
        }
        function test_mcpDetailsDoNotToggleServer() {
            var button = findChild(bar,"mcpButton")
            compare(button.icon,"plug")
            mouseClick(button)
            tryCompare(button,"active",true)
            verify(server.running)
            keyClick(Qt.Key_Escape)
            tryCompare(button,"active",false)
        }
        function test_menus() {
            var file = findChild(mimic,"fileMenu")
            var edit = findChild(mimic,"editMenu")
            var help = findChild(mimic,"helpMenu")
            var settings = findChild(mimic,"settingsMenu")
            verify(!!file && !!edit && !!help && !!settings)
            mouseClick(file.target)
            tryCompare(file,"visible",true)
            file.showSubmenu(file.target, file.items[2])
            mimic.showMenu(edit)
            tryCompare(file,"visible",false)
            tryCompare(edit,"visible",true)
            edit.close()
            compare(settings.target.icon,"settings")
            verify(settings.items.some(function(i){return i.id==="preferences"}))
            verify(help.items.some(function(i){return i.id==="about"}))
        }
        function test_startOptions() {
            welcome.active = true
            waitForRendering(welcome)
            mouseClick(findChild(welcome,"welcome-new"))
            compare(create.count,1)
            mouseClick(findChild(welcome,"welcome-example"))
            compare(demo.count,1)
            mouseClick(findChild(welcome,"welcome-open"))
            compare(openProject.count,1)
            welcome.recentFiles = Array.from({length:12},function(_,i){return "/tmp/example"+i+".whack"})
            var list=findChild(welcome,"recentList")
            tryCompare(list,"count",12)
            waitForRendering(list)
            verify(list.height < list.contentHeight)
            mouseClick(list,65,18)
            compare(openRecent.signalArguments[0][0],welcome.recentFiles[0])
            welcome.recentFiles=[]
            welcome.active = false
        }
    }
}
