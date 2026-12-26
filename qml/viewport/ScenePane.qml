import QtQuick
import QtQuick3D
import "../ui"
import "../theme"

// Configurable companion view for split layouts. It is read-only for scene
// editing, but each pane owns its view direction, projection and free orbit.
Item {
    id: root
    property var editor: null
    property string viewMode: "front" // persp | front | back | left | right | top | bottom
    property string projectionMode: "orthographic" // perspective | orthographic
    property real cameraYaw: 33
    property real cameraPitch: 17
    property real cameraDistance: 6.6
    property vector3d cameraTarget: Qt.vector3d(0, 1, 0)
    property string dragMode: ""
    property real lastX: 0
    property real lastY: 0
    property bool cameraReady: false

    readonly property color stageColor: Ui.stage(editor ? editor.backgroundColor : "#15191F")
    readonly property bool freeView: viewMode === "persp"
    readonly property real viewDistance: freeView ? cameraDistance : cameraDistance * 2.2
    readonly property real fov: freeView ? 34 : 24
    readonly property string viewTitle: viewMode === "persp" ? qsTr("自由视角")
                                       : viewMode === "front" ? qsTr("前视图")
                                       : viewMode === "back" ? qsTr("后视图")
                                       : viewMode === "left" ? qsTr("左视图")
                                       : viewMode === "right" ? qsTr("右视图")
                                       : viewMode === "top" ? qsTr("顶视图")
                                       : qsTr("底视图")
    readonly property string projectionTitle: projectionMode === "orthographic"
                                              ? qsTr("平行") : qsTr("透视")
    readonly property real orthoHeight: 2 * viewDistance * Math.tan(fov * Math.PI / 360)

    clip: true
    Component.onCompleted: syncFromEditor()
    onEditorChanged: syncFromEditor()

    function syncFromEditor() {
        if (!editor)
            return
        cameraYaw = editor.cameraYaw
        cameraPitch = editor.cameraPitch
        cameraDistance = editor.cameraDistance
        cameraTarget = editor.cameraTarget
        cameraReady = true
    }

    function setViewMode(mode) {
        viewMode = mode
        if (mode === "persp")
            cameraYaw = Math.max(-85, Math.min(85, cameraYaw))
    }

    function setProjection(mode) {
        projectionMode = mode
    }

    function cameraPositionFor(distance) {
        var target = cameraTarget
        if (freeView) {
            var yaw = cameraYaw * Math.PI / 180
            var pitch = cameraPitch * Math.PI / 180
            return Qt.vector3d(target.x + distance * Math.cos(pitch) * Math.sin(yaw),
                                target.y + distance * Math.sin(pitch),
                                target.z + distance * Math.cos(pitch) * Math.cos(yaw))
        }
        if (viewMode === "top")
            return Qt.vector3d(target.x, target.y + distance, target.z + 0.005)
        if (viewMode === "bottom")
            return Qt.vector3d(target.x, target.y - distance, target.z + 0.005)
        if (viewMode === "front")
            return Qt.vector3d(target.x, target.y, target.z + distance)
        if (viewMode === "back")
            return Qt.vector3d(target.x, target.y, target.z - distance)
        if (viewMode === "left")
            return Qt.vector3d(target.x - distance, target.y, target.z)
        return Qt.vector3d(target.x + distance, target.y, target.z)
    }

    function orbit(dx, dy) {
        if (!freeView)
            return
        cameraYaw -= dx * 0.32
        cameraPitch = Math.max(-88, Math.min(88, cameraPitch + dy * 0.28))
    }

    function pan(dx, dy) {
        var right = [1, 0, 0]
        var up = [0, 1, 0]
        if (freeView) {
            var yaw = cameraYaw * Math.PI / 180
            var pitch = cameraPitch * Math.PI / 180
            right = [Math.cos(yaw), 0, -Math.sin(yaw)]
            up = [-Math.sin(pitch) * Math.sin(yaw), Math.cos(pitch),
                  -Math.sin(pitch) * Math.cos(yaw)]
        } else if (viewMode === "back") {
            right = [-1, 0, 0]
        } else if (viewMode === "left") {
            right = [0, 0, 1]
        } else if (viewMode === "right") {
            right = [0, 0, -1]
        } else if (viewMode === "top") {
            up = [0, 0, -1]
        } else if (viewMode === "bottom") {
            up = [0, 0, 1]
        }
        var scale = orthoHeight / Math.max(120, height)
        var target = cameraTarget
        cameraTarget = Qt.vector3d(target.x - right[0] * dx * scale + up[0] * dy * scale,
                                    target.y - right[1] * dx * scale + up[1] * dy * scale,
                                    target.z - right[2] * dx * scale + up[2] * dy * scale)
    }

    function dolly(delta) {
        cameraDistance = Math.max(0.35, Math.min(80, cameraDistance * Math.pow(1.012, delta)))
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Ui.plainStage ? root.stageColor : Qt.lighter(root.stageColor, 1.28) }
            GradientStop { position: 0.55; color: root.stageColor }
            GradientStop { position: 1.0; color: Ui.plainStage ? root.stageColor : Qt.darker(root.stageColor, 1.6) }
        }
    }

    View3D {
        id: sceneView
        anchors.fill: parent
        camera: root.projectionMode === "orthographic" ? orthoCamera : perspectiveCamera

        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.Medium
            tonemapMode: SceneEnvironment.TonemapModeFilmic
            aoEnabled: true
            aoStrength: 40
            specularAAEnabled: true
            depthPrePassEnabled: true
        }

        PerspectiveCamera {
            id: perspectiveCamera
            position: {
                root.viewMode; root.cameraTarget; root.cameraDistance
                root.cameraYaw; root.cameraPitch; root.cameraReady
                return root.cameraPositionFor(root.viewDistance)
            }
            fieldOfView: root.fov
            clipNear: 0.03
            clipFar: 600
            function updateLook() { lookAt(root.cameraTarget) }
            onPositionChanged: updateLook()
            Component.onCompleted: updateLook()
            Connections {
                target: root
                function onCameraTargetChanged() { perspectiveCamera.updateLook() }
            }
        }

        OrthographicCamera {
            id: orthoCamera
            position: {
                root.viewMode; root.cameraTarget; root.cameraDistance
                root.cameraYaw; root.cameraPitch; root.cameraReady
                return root.cameraPositionFor(root.viewDistance)
            }
            verticalMagnification: Math.max(1, root.height) / Math.max(0.01, root.orthoHeight)
            horizontalMagnification: Math.max(1, root.height) / Math.max(0.01, root.orthoHeight)
            clipNear: 0.03
            clipFar: 600
            function updateLook() { lookAt(root.cameraTarget) }
            onPositionChanged: updateLook()
            Component.onCompleted: updateLook()
            Connections {
                target: root
                function onCameraTargetChanged() { orthoCamera.updateLook() }
            }
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(-42, -27, 0)
            color: "#FFF0D6"
            brightness: 1.05 * (root.editor ? root.editor.keyLightIntensity
                                              * root.editor.exposure : 1)
            castsShadow: false
        }
        DirectionalLight {
            eulerRotation: Qt.vector3d(-24, 138, 0)
            color: "#8EAAD2"
            brightness: 0.55 * (root.editor ? root.editor.exposure : 1)
            castsShadow: false
        }
        PointLight {
            position: Qt.vector3d(-3.6, 3.2, -2.8)
            color: "#D9A969"
            brightness: 0.8 * (root.editor ? root.editor.exposure : 1)
            quadraticFade: 1.4
        }

        GroundPlane { editor: root.editor }
        MeshLayer { editor: root.editor }
    }

    AnnotationOverlay { editor: root.editor; view: sceneView; visible: !!editor && editor.showAnnotations && editor.annotations.length > 0 }

    Rectangle {
        id: viewButton
        z: 2
        x: 9
        y: 9
        height: 26
        width: viewLabel.implicitWidth + 24
        radius: Ui.pill(6)
        color: Ui.alpha(Ui.surfaceRaised, 0.88)
        border.width: 1
        border.color: Ui.hairlineAt(0.09)
        Text {
            id: viewLabel
            anchors.centerIn: parent
            text: root.viewTitle + " · " + root.projectionTitle
            color: Ui.textSecondary
            font.family: Ui.fontFamily
            font.pixelSize: Ui.captionSize
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: viewMenu.open()
        }
    }

    Connections {
        target: root.editor
        enabled: root.editor !== null
        function onSceneReloaded() { root.syncFromEditor() }
    }

    MenuPopup {
        id: viewMenu
        target: viewButton
        menuWidth: 188
        items: [
            { id: "persp", label: qsTr("自由视角"), icon: "camera",
              checked: root.viewMode === "persp" },
            { id: "front", label: qsTr("前视图"), checked: root.viewMode === "front" },
            { id: "back", label: qsTr("后视图"), checked: root.viewMode === "back" },
            { id: "left", label: qsTr("左视图"), checked: root.viewMode === "left" },
            { id: "right", label: qsTr("右视图"), checked: root.viewMode === "right" },
            { id: "top", label: qsTr("顶视图"), checked: root.viewMode === "top" },
            { id: "bottom", label: qsTr("底视图"), checked: root.viewMode === "bottom" },
            { separator: true },
            { id: "perspective", label: qsTr("透视投影"),
              checked: root.projectionMode === "perspective" },
            { id: "orthographic", label: qsTr("平行投影"),
              checked: root.projectionMode === "orthographic" }
        ]
        onTriggered: function(id) {
            if (id === "perspective" || id === "orthographic")
                root.setProjection(id)
            else
                root.setViewMode(id)
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        onPressed: function(mouse) {
            var alt = (mouse.modifiers & Qt.AltModifier) !== 0
            if (!alt)
                return
            lastX = mouse.x
            lastY = mouse.y
            if (mouse.button === Qt.LeftButton)
                dragMode = root.freeView ? "orbit" : ""
            else if (mouse.button === Qt.MiddleButton)
                dragMode = "pan"
            else if (mouse.button === Qt.RightButton)
                dragMode = "dolly"
        }
        onPositionChanged: function(mouse) {
            if (dragMode === "") return
            var dx = mouse.x - lastX
            var dy = mouse.y - lastY
            if (dragMode === "orbit")
                root.orbit(dx, dy)
            else if (dragMode === "pan")
                root.pan(dx, dy)
            else if (dragMode === "dolly")
                root.dolly(dy)
            lastX = mouse.x
            lastY = mouse.y
        }
        onReleased: dragMode = ""
        onWheel: function(wheel) {
            // Wheel up must zoom in. dolly() uses a positive delta to move
            // the camera farther away (which is what Alt+right drag does).
            root.dolly(-wheel.angleDelta.y / 60 * 5)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1
        border.color: Ui.borderSoft
    }

    CardFrame {}
}
