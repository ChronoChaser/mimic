import QtQuick
import QtQuick3D
import "../viewport"
import "../ui"
import "../js/math3d.js" as M
import "../theme"

Rectangle {
    id: root
    required property var anim
    readonly property var scene: anim.editor
    required property int tab
    signal noteSelected(string uuid)
    readonly property bool editable: tab===0 && anim.canAnimate(scene.activeObjectData)
    property bool capture: false
    signal selected(string id)
    signal jointSelected(string uuid)
    Binding {
        target: root.scene
        property: "viewportAspect"
        value: root.width / Math.max(1,root.height)
    }
    readonly property color stageColor: Ui.stage(scene.backgroundColor)
    gradient: Gradient {
        GradientStop { position: 0; color: Ui.plainStage ? root.stageColor : Qt.lighter(root.stageColor,1.32) }
        GradientStop { position: .5; color: root.stageColor }
        GradientStop { position: 1; color: Ui.plainStage ? root.stageColor : Qt.darker(root.stageColor,1.65) }
    }

    View3D {
        id: view
        anchors.fill: parent
        camera: cam
        environment: StudioEnvironment { editor: root.scene }
        PerspectiveCamera {
            id: cam
            property vector3d center: root.scene.cameraTarget
            position: {
                var e = root.scene
                var p = M.cameraPosition([center.x, center.y, center.z],e.cameraYaw,e.cameraPitch,e.cameraDistance)
                return Qt.vector3d(p[0],p[1],p[2])
            }
            fieldOfView: root.scene.cameraFov
            clipNear: 0.03
            clipFar: 600
            onPositionChanged: lookAt(center)
            onCenterChanged: lookAt(center)
            Component.onCompleted: lookAt(center)
        }
        StudioLights { editor: root.scene }
        GroundPlane { editor: root.scene }
        MeshLayer { editor: root.scene }
        TransformGizmo {
            id: gizmo
            editor: root.scene
            view3d: view
            camera: cam
            visible: !root.capture && !root.anim.playing && root.editable && root.scene.gizmoVisible
        }
    }

    function cancelDrag() {
        if (!gizmo.drag) return
        if (gizmo.drag.started) scene.endUserEdit(false)
        gizmo.drag = null
        gizmo.activeAxis = gizmo.hoverAxis = ""
        mouse.mode = ""
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        property string mode
        property real px
        property real py
        onPressed: function(m) {
            forceActiveFocus()
            px = m.x
            py = m.y
            if (m.modifiers & Qt.AltModifier) {
                mode = m.button === Qt.LeftButton ? "orbit" : m.button === Qt.RightButton ? "dolly" : "pan"
            } else if (m.button === Qt.LeftButton) {
                root.anim.pause()
                if (root.tab===2) return
                if (root.tab===1) {
                    if (!view.pick(px,py).objectHit) root.jointSelected("")
                    return
                }
                var axis = gizmo.visible ? gizmo.hitTest(px,py) : ""
                if (axis && gizmo.beginDrag(axis,px,py)) mode = "drag"
                else {
                    var hit = view.pick(px,py).objectHit
                    root.selected(hit && hit.objectName.startsWith("mesh:") ? hit.objectName.slice(5) : "")
                }
            }
        }
        onPositionChanged: function(m) {
            var dx=m.x-px, dy=m.y-py
            px=m.x
            py=m.y
            if (mode === "drag") gizmo.dragTo(px,py)
            else if (mode === "orbit") root.scene.orbitCamera(dx,dy)
            else if (mode === "pan") root.scene.panCamera(dx,dy,height)
            else if (mode === "dolly") root.scene.dollyCamera(dy)
            else if (gizmo.visible) gizmo.updateHover(px,py)
        }
        onReleased: {
            if (mode === "drag") {
                var changed = gizmo.drag && gizmo.drag.started
                gizmo.endDrag()
                if (changed) root.anim.finishGizmo()
            }
            mode = ""
        }
        onCanceled: { root.cancelDrag(); mode = "" }
        onWheel: function(w) { root.scene.zoomCamera(w.angleDelta.y/120) }
        onDoubleClicked: if (root.tab===0) root.scene.frameSelection()
    }
    BoneHandles {
        id: handles
        anim:root.anim; view:view
        visible: !root.capture && root.tab===1
        onSelected: function(uuid) { root.jointSelected(uuid) }
    }
    Item {
        anchors.fill: parent; clip: true; visible: !root.capture
        Repeater {
            model: root.anim.showNotes && !root.capture ? root.anim.visibleNotes : []
            delegate: Rectangle {
                required property var modelData
                readonly property var projected: handles.project(modelData.point)
                x: projected.x; y: projected.y-height
                visible: projected.z>0
                width: Math.min(220,caption.implicitWidth+16); height:caption.height+10
                radius: Ui.corner(6); color:Ui.alpha(Ui.surfaceRaised,.9); border.color:Ui.info
                MouseArea {
                    anchors.fill:parent
                    enabled:root.tab===2
                    cursorShape:Qt.PointingHandCursor
                    onClicked:root.noteSelected(modelData.uuid)
                }
                Text {
                    id:caption; x:8; y:5; width:parent.width-16
                    text: modelData.content; textFormat:Text.PlainText; color:Ui.text
                    maximumLineCount:3; wrapMode:Text.Wrap; elide:Text.ElideRight
                    font.pixelSize:Ui.bodySize
                }
            }
        }
    }
    AxisIndicator { visible: !root.capture; editor: root.scene; x: 12; y: parent.height-height-12 }
    Row {
        visible: !root.capture && root.tab!==2
        x: 12; y: 12; spacing: 5
        Repeater {
            model: root.tab===1 ? [] : [["select",qsTr("选择 (Q)")],["move",qsTr("移动 (W)")],["rotate",qsTr("旋转 (E)")],["scale",qsTr("缩放 (R)")]]
            delegate: IconButton {
                icon: modelData[0]; tooltip: modelData[1]; tool: true
                active: root.scene.transformTool === modelData[0]
                onClicked: root.scene.setTransformTool(modelData[0])
            }
        }
        FlatButton {
            icon: "orbit"
            text: active ? qsTr("局部") : qsTr("世界")
            enabled: !root.anim.draggingBone
            active: root.scene.localAxes
            onClicked: root.scene.localAxes = !root.scene.localAxes
        }
    }
    ViewActions {
        editor: root.scene
        visible: !root.capture
        anchors.right: parent.right
        anchors.rightMargin: 14
        y: 12
    }
    Text {
        visible: !root.capture
        anchors { right: parent.right; bottom: parent.bottom; margins: 16 }
        text: root.anim.poseModified ? qsTr("临时姿势 · 按 S 记录，切帧会丢弃") : qsTr("透视  ·  Alt + 鼠标调整视角")
        font.pixelSize: Ui.captionSize
        color: root.anim.poseModified ? Ui.accent : Ui.textMuted
    }
    CardFrame { visible: Ui.cards && !root.capture }
}
