import QtQuick
import "../js/math3d.js" as M
import "../theme"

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
    // The view projects with the size of its last frame, so a resize (or a theme
    // that moves the panels) has to be followed once that frame is drawn.
    property bool resized: false
    onWidthChanged: resized = true
    onHeightChanged: resized = true
    Connections {
        target: handlesRoot.Window.window
        enabled: handlesRoot.resized
        function onFrameSwapped() {
            handlesRoot.resized = false
            handlesRoot.revision++
        }
    }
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
                color: parent.active ? Ui.pickedBright : Ui.info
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
                color: parent.active ? Ui.picked : Ui.info
                border.color: Ui.bg
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -3
                    onClicked: handlesRoot.selected(handlesRoot.scene.boneById[modelData.id].uuid)
                }
            }
        }
    }
    RotationRings {
        id: ring
        readonly property var bone: {
            handlesRoot.scene.skeletonRevision
            return handlesRoot.scene.activeBoneData
        }
        readonly property var center: {
            handlesRoot.scene.skeletonRevision
            return bone ? handlesRoot.project(bone.head) : {x:0,y:0,z:0}
        }
        property var previous
        cameraBasis: M.cameraBasis(handlesRoot.scene.cameraYaw,handlesRoot.scene.cameraPitch)
        orientation: {
            if (!handlesRoot.scene.localAxes || !bone) return M.quatIdentity()
            handlesRoot.scene.skeletonRevision
            return bone.quat
        }
        visible: center.z>0 && !handlesRoot.anim.playing
        enabled: !handlesRoot.anim.rigidDraft
        x: center.x-width/2; y: center.y-height/2
        onBegan: {
            previous=null
            handlesRoot.anim.draggingBone=true
        }
        onRotated: function(axis,degrees,preview) {
            if (!handlesRoot.anim.draggingBone) return
            if (preview || previous) previous=handlesRoot.anim.turnBone(axis,degrees,previous,preview)
            if (!preview) handlesRoot.anim.draggingBone=false
        }
        onCancelled: if (handlesRoot.anim.draggingBone) handlesRoot.anim.seek(handlesRoot.anim.frame)
        Connections {
            target: handlesRoot.anim
            function onDraggingBoneChanged() {
                if (!handlesRoot.anim.draggingBone && ring.drag) ring.resetDrag()
            }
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
        border.width: 3; border.color: Ui.pickedBright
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
