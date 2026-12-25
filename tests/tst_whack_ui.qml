import QtQuick
import QtTest
import "../qml/js/math3d.js" as M
import "../qml/whack" as Whack

Item {
    id: shell
    width: 940
    height: 560

    Whack.Animator { id: animator }
    readonly property alias animator: animator
    property int tab: 0
    property string target: ""
    property string channel: "rotation.z"
    readonly property bool editable: !!target
    readonly property var currentKey: animator.keysFor(target,channel).find(function(k) {
        return k.frame === animator.frame
    }) || null
    function channelName(value) { return value }
    function objectFor(uuid) { return animator.scene.objects[0] }
    function choose(id) { animator.editor.selectObject(id,false,false) }
    function check(success) { return success }

    Flickable {
        width: 255
        height: 240
        clip: true
        contentHeight: 420
        Whack.Curves { id: curves; width: 255; studio: shell }
    }
    Whack.Timeline {
        id: timeline
        y: 260; width: parent.width; height: 240
        studio: shell; anim: animator
    }

    Whack.RotationRings {
        id: rings
        x: 330; y: 20
        cameraBasis: M.cameraBasis(0,0)
        orientation: M.quatIdentity()
        property var previous
        onBegan: previous=null
        onRotated: function(axis,degrees,preview) {
            previous=animator.turnBone(axis,degrees,previous,preview)
        }
    }
    SignalSpy { id: turns; target:rings; signalName:"rotated" }

    TestCase {
        name: "WhackUI"
        when: windowShown
        function init() {
            shell.tab = 0
            animator.editor.newScene()
            var box = animator.editor.addPrimitive("box")
            verify(animator.captureScene())
            shell.target = box.uuid
            verify(animator.setKeyframes(box.uuid, shell.channel, [
                {frame:0,value:0,interpolation:"bezier",controlPoints:[.42,0,.58,1]},
                {frame:30,value:360}
            ]))
            waitForRendering(timeline)
        }

        function test_rotationRings() {
            var joint=animator.editor.addBone({head:[0,0,0],length:1,limit:180})
            verify(animator.captureScene())
            verify(animator.selectJoint(joint.uuid))
            animator.autoKey=false
            waitForRendering(rings)
            mouseMove(rings,83,55)
            tryCompare(rings,"highlight","X")
            mouseMove(rings,110,83)
            tryCompare(rings,"highlight","Y")
            mouseMove(rings,122,44)
            tryCompare(rings,"highlight","Z")
            mousePress(rings,122,44)
            mouseMove(rings,44,44)
            compare(rings.highlight,"Z")
            mouseRelease(rings,44,44)
            verify(animator.poseModified)
            compare(animator.clip.tracks.length,0)
            verify(animator.keySelection())
            compare(animator.clip.tracks.length,1)
            compare(animator.clip.tracks[0].channel,"rotation.z")
            fuzzyCompare(animator.clip.tracks[0].keys[0].value,90,.01)
            verify(animator.undo())

            // From the front, X is edge-on. Turning the local frame by 90°
            // around Z puts its X axis on world Y.
            rings.orientation=M.quatFromEuler([0,0,90])
            mouseMove(rings,110,83)
            tryCompare(rings,"highlight","X")
            mouseDrag(rings,110,83,-20,0,Qt.LeftButton)
            var last=turns.signalArguments[turns.count-1]
            fuzzyCompare(last[0][1],1,.001)
            fuzzyCompare(last[1],-20*180/(Math.PI*55),.1)
            verify(!last[2])
            verify(animator.seek(0))
            rings.orientation=M.quatIdentity()
            mouseMove(rings,156,83)
            tryCompare(rings,"highlight","view")
            mousePress(rings,156,83)
            mouseMove(rings,83,156)
            mouseRelease(rings,83,156)
            fuzzyCompare(animator.bonePose().rotation[2],-90,.01)
            mouseMove(rings,100,100)
            tryCompare(rings,"highlight","")
        }

        function test_trackModes() {
            var joint = animator.editor.addBone({head:[0,0,0],length:1,limit:180})
            verify(animator.captureScene())
            verify(animator.setKeyframes(shell.target,"rotation.x",[{frame:8,value:30}]))
            verify(animator.setKeyframes(joint.uuid,"rotation.z",[{frame:3,value:25}]))
            compare(timeline.visibleTracks.length,1)
            compare(timeline.visibleTracks[0].target,shell.target)
            shell.tab = 1
            compare(timeline.visibleTracks.length,1)
            compare(timeline.visibleTracks[0].target,joint.uuid)
            verify(animator.seek(0))
            timeline.gotoKey(1)
            compare(animator.frame,3)
            shell.tab = 2
            compare(timeline.visibleTracks.length,0)
        }

        function test_dragKey() {
            mouseDrag(timeline, timeline.pos(30), 86, timeline.unit*5, 0, Qt.LeftButton)
            compare(animator.frame,35)
            compare(shell.currentKey.value,360)
            verify(animator.undo())
            compare(animator.frame,30)
        }

        function test_dragBezierInsideScroller() {
            compare(curves.mode,"bezier")
            var x = 16 + (curves.width - 32)*.42
            var y = curves.height - 21
            mouseDrag(curves,x,y,-40,-64,Qt.LeftButton)
            var points = shell.currentKey.controlPoints
            verify(Math.abs(points[0]-.24)<.02 && Math.abs(points[1]-.72)<.02,JSON.stringify(points))
            verify(animator.undo())
            compare(shell.currentKey.controlPoints[0],.42)
        }
    }
}
