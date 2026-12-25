import QtQuick
import "../js/math3d.js" as M
import "../js/theme.js" as Ui

// Draw projected joints above the meshes, including occluded controls.
Item {
    id: handlesRoot
    required property var anim
    required property var view
    readonly property var scene: anim.editor
    property int revision: 0
    anchors.fill: parent
    clip: true
    signal selected(string uuid)
    onWidthChanged: revision++
    onHeightChanged: revision++
    onVisibleChanged: revision++
    Connections {
        target: handlesRoot.view.camera
        function onSceneTransformChanged() { handlesRoot.revision++ }
        function onFieldOfViewChanged() { handlesRoot.revision++ }
    }
    function project(p) {
        revision
        return M.project(view,p)
    }
    Repeater {
        model: handlesRoot.visible ? handlesRoot.scene.boneVisuals.length : 0
        delegate: Item {
            required property int index
            readonly property var modelData: handlesRoot.scene.boneVisuals[index]
            readonly property var start: handlesRoot.project([modelData.startX,modelData.startY,modelData.startZ])
            readonly property var end: handlesRoot.project([modelData.endX,modelData.endY,modelData.endZ])
            readonly property bool active: handlesRoot.anim.joint && handlesRoot.anim.joint.id===modelData.id
            x: start.x; y: start.y
            visible: start.z>0 && end.z>0
            Rectangle {
                height: 3; y: -1.5
                color: parent.active ? Ui.accentBright : Ui.info
                width: M.screenDistance(parent.start,parent.end)
                transformOrigin: Item.Left
                rotation: Math.atan2(parent.end.y-parent.start.y,parent.end.x-parent.start.x)*180/Math.PI
                MouseArea {
                    anchors.fill:parent; anchors.topMargin:-4; anchors.bottomMargin:-4
                    onClicked:handlesRoot.selected(handlesRoot.scene.boneById[modelData.id].uuid)
                }
            }
            Rectangle {
                width: 12; height: 12; radius: 6; x: -6; y: -6
                color: parent.active ? Ui.accent : Ui.info
                border.color: Ui.bg
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    onClicked: handlesRoot.selected(handlesRoot.scene.boneById[modelData.id].uuid)
                }
            }
        }
    }
    Rectangle {
        id: ring
        readonly property var center: {
            handlesRoot.scene.skeletonRevision
            var b = handlesRoot.scene.activeBoneData
            return b ? handlesRoot.project(b.head) : {x:0,y:0,z:0}
        }
        visible: center.z>0 && !handlesRoot.anim.playing
        width: 108; height: width; radius: width/2
        x: center.x-radius; y: center.y-radius
        color: "transparent"
        border.width: 2; border.color: Ui.accent
        MouseArea {
            anchors.fill: parent
            anchors.margins: -7
            enabled: !handlesRoot.anim.rigidDraft
            property real start
            property real degrees
            property var previous
            property var axis
            onPressed: function(m) {
                if (Math.abs(Math.hypot(m.x-width/2,m.y-height/2)-ring.radius)>7) {
                    m.accepted = false
                    return
                }
                start = Math.atan2(m.y-height/2,m.x-width/2)
                previous = null
                axis = M.cameraBasis(handlesRoot.scene.cameraYaw,handlesRoot.scene.cameraPitch).forward
                handlesRoot.anim.draggingBone = true
            }
            onPositionChanged: function(m) {
                if (!handlesRoot.anim.draggingBone) return
                degrees = (Math.atan2(m.y-height/2,m.x-width/2)-start)*180/Math.PI
                previous = handlesRoot.anim.turnBone(axis,degrees,previous,true)
            }
            onReleased: {
                if (!handlesRoot.anim.draggingBone) return
                handlesRoot.anim.draggingBone = false
                if (previous) handlesRoot.anim.turnBone(axis,degrees,previous,false)
            }
            onCanceled: if (handlesRoot.anim.draggingBone) handlesRoot.anim.seek(handlesRoot.anim.frame)
        }
    }
    // Keep the handle alive across boneVisuals rebuilds. Project at the depth
    // of the starting tip, so camera-relative mouse movement stays continuous.
    Rectangle {
        id: tip
        readonly property var point: {
            handlesRoot.scene.skeletonRevision
            return handlesRoot.anim.joint ? handlesRoot.project(handlesRoot.scene.boneTailWorld(handlesRoot.anim.joint.id)) : {x:0,y:0,z:0}
        }
        visible: point.z > 0 && !handlesRoot.anim.playing
        width: 18; height: 18; radius: 9; x:point.x-9; y:point.y-9
        border.width: 3; border.color: Ui.accentBright
        color: Ui.bg
        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: !handlesRoot.anim.rigidDraft
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real depth
            property var goal
            onPressed: {
                goal = null
                depth = tip.point.z
                handlesRoot.anim.draggingBone = true
            }
            onPositionChanged: function(m) {
                if (!handlesRoot.anim.draggingBone) return
                var p = mapToItem(handlesRoot.view,m.x,m.y)
                var v = handlesRoot.view.mapTo3DScene(Qt.vector3d(p.x,p.y,depth))
                goal = [v.x,v.y,v.z]
                handlesRoot.anim.setIK(handlesRoot.anim.boneTarget,goal,handlesRoot.anim.chainRoot,handlesRoot.anim.bend,true)
            }
            onReleased: {
                if (!handlesRoot.anim.draggingBone) return
                handlesRoot.anim.draggingBone = false
                if (goal) handlesRoot.anim.setIK(handlesRoot.anim.boneTarget,goal,handlesRoot.anim.chainRoot,handlesRoot.anim.bend)
            }
            onCanceled: if (handlesRoot.anim.draggingBone) handlesRoot.anim.seek(handlesRoot.anim.frame)
        }
    }
}
