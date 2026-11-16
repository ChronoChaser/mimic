import QtQuick
import QtQuick3D
import "../ui"
import "../js/math3d.js" as M
import "../js/theme.js" as Ui

Item {
    id: viewport
    property var editor: null
    property string dragMode: ""
    property real pressX: 0
    property real pressY: 0
    property real lastX: 0
    property real lastY: 0
    property int pressModifiers: 0
    property int pressButton: Qt.NoButton
    property string modeLabel: ""
    property string detailLabel: ""
    property string statsLabel: ""

    function refreshLabels() {
        if (!editor)
            return
        if (editor.selectionMode === "vertex") {
            modeLabel = qsTr("顶点模式")
            detailLabel = editor.activeObjectData
                          ? qsTr("%1 · 已选 %2 个顶点")
                            .arg(editor.activeObjectData.name).arg(editor.selectedVertices.length)
                          : qsTr("未选择网格")
        } else if (editor.selectionMode === "bone") {
            modeLabel = qsTr("骨骼模式")
            detailLabel = editor.activeBoneData
                          ? editor.activeBoneData.name
                          : (editor.boneCount > 0 ? qsTr("选择一个关节") : qsTr("尚无关节"))
        } else {
            modeLabel = qsTr("对象模式")
            if (editor.activeObjectData) {
                var selected = editor.selectedObjectIds.length
                detailLabel = selected > 1
                              ? qsTr("%1 · 已选 %2 项").arg(editor.activeObjectData.name).arg(selected)
                              : editor.activeObjectData.name
            } else {
                detailLabel = editor.objectCount > 0 ? qsTr("未选择对象") : qsTr("空场景")
            }
        }

        var object = editor.activeObjectData
        if (editor.selectionMode === "vertex" && object)
            statsLabel = qsTr("%1 顶点 · %2 面 · %3 个已选")
                         .arg(object.mesh.uniqueToVertices.length)
                         .arg(object.mesh.triangleCount)
                         .arg(editor.selectedVertices.length)
        else if (editor.selectionMode === "bone")
            statsLabel = qsTr("%1 个关节 · 蒙皮网格 %2").arg(editor.boneCount)
                         .arg(editor.objects.filter(function(o) {
                             return o.skin && o.skin.enabled
                         }).length)
        else if (object)
            statsLabel = qsTr("%1 顶点 · %2 面").arg(object.mesh.uniqueToVertices.length)
                         .arg(object.mesh.triangleCount)
        else
            statsLabel = qsTr("%1 个对象").arg(editor.objectCount)
    }

    Component.onCompleted: refreshLabels()
    onEditorChanged: refreshLabels()

    Connections {
        target: viewport.editor
        enabled: viewport.editor !== null
        function onSelectionChanged() { viewport.refreshLabels() }
        function onSelectionModeChanged() { viewport.refreshLabels() }
        function onActiveObjectIdChanged() { viewport.refreshLabels() }
        function onActiveBoneIdChanged() { viewport.refreshLabels() }
        function onDataRevisionChanged() { viewport.refreshLabels() }
        function onSkeletonChanged() { viewport.refreshLabels() }
        function onSceneReloaded() { viewport.refreshLabels() }
    }

    function hitObjectId(mx, my) {
        var result = view3d.pick(mx, my)
        if (!result || !result.objectHit)
            return ""
        var name = result.objectHit.objectName || ""
        if (name.indexOf("mesh:") === 0)
            return name.substring(5)
        return ""
    }

    function nearestVertex(mx, my) {
        if (!editor)
            return -1
        var best = -1
        var bestDistance = 13
        var points = editor.vertexPointData
        for (var i = 0; i < points.length; ++i) {
            var visible = overlayView.mapFrom3DScene(Qt.vector3d(points[i].x, points[i].y, points[i].z))
            var d = Math.sqrt((visible.x - mx) * (visible.x - mx)
                              + (visible.y - my) * (visible.y - my))
            if (d < bestDistance) {
                bestDistance = d
                best = points[i].index
            }
        }
        return best
    }

    function nearestBone(mx, my) {
        if (!editor)
            return ""
        var best = ""
        var bestDistance = 16
        var visuals = editor.boneVisuals
        for (var i = 0; i < visuals.length; ++i) {
            var visible = overlayView.mapFrom3DScene(Qt.vector3d(visuals[i].x, visuals[i].y,
                                                                visuals[i].z))
            var d = Math.sqrt((visible.x - mx) * (visible.x - mx)
                              + (visible.y - my) * (visible.y - my))
            if (d < bestDistance) {
                bestDistance = d
                best = visuals[i].id
            }
        }
        return best
    }

    function handleClick(mx, my, modifiers) {
        var additive = (modifiers & Qt.ShiftModifier) !== 0
        var toggle = (modifiers & Qt.ControlModifier) !== 0
        if (editor.selectionMode === "vertex") {
            var vertex = nearestVertex(mx, my)
            if (vertex >= 0)
                editor.selectVertex(vertex, additive, toggle)
            else
                editor.clearVertexSelection()
            return
        }
        if (editor.selectionMode === "bone") {
            var bone = nearestBone(mx, my)
            editor.selectBone(bone)
            return
        }
        var objectId = hitObjectId(mx, my)
        if (objectId) {
            editor.selectObject(objectId, additive, toggle)
        } else if (!additive && !toggle) {
            editor.selectObject("", false, false)
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.lighter(editor ? editor.backgroundColor : "#15191F", 1.32) }
            GradientStop { position: 0.5; color: editor ? editor.backgroundColor : "#15191F" }
            GradientStop { position: 1.0; color: Qt.darker(editor ? editor.backgroundColor : "#15191F", 1.65) }
        }
    }

    View3D {
        id: view3d
        anchors.fill: parent
        camera: camera

        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.High
            tonemapMode: SceneEnvironment.TonemapModeFilmic
            aoEnabled: viewport.editor ? viewport.editor.ambientOcclusion : true
            aoStrength: 58
            aoDistance: 2.2
            aoSoftness: 42
            aoBias: 0.08
            aoSampleRate: 2
            aoDither: true
            specularAAEnabled: true
            depthPrePassEnabled: true
            fog: Fog {
                enabled: true
                color: editor ? Qt.darker(editor.backgroundColor, 1.4) : "#101419"
                density: 1.0
                depthEnabled: true
                depthNear: 10
                depthFar: 42
                depthCurve: 1.0
            }
        }

        PerspectiveCamera {
            id: camera
            property vector3d targetPoint: viewport.editor ? viewport.editor.cameraTarget
                                                          : Qt.vector3d(0, 1, 0)
            position: {
                if (!viewport.editor)
                    return Qt.vector3d(1, 2, 6)
                var target = viewport.editor.cameraTarget
                var yaw = viewport.editor.cameraYaw * Math.PI / 180
                var pitch = viewport.editor.cameraPitch * Math.PI / 180
                var distance = viewport.editor.cameraDistance
                return Qt.vector3d(
                    target.x + distance * Math.cos(pitch) * Math.sin(yaw),
                    target.y + distance * Math.sin(pitch),
                    target.z + distance * Math.cos(pitch) * Math.cos(yaw))
            }
            fieldOfView: viewport.editor ? viewport.editor.cameraFov : 38
            clipNear: 0.03
            clipFar: 600

            function updateLook() {
                lookAt(targetPoint)
            }

            onPositionChanged: updateLook()
            onTargetPointChanged: updateLook()
            Component.onCompleted: updateLook()
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(-42, -27, 0)
            color: "#FFF0D6"
            brightness: 1.12 * (viewport.editor ? viewport.editor.keyLightIntensity
                                                 * viewport.editor.exposure : 1)
            castsShadow: viewport.editor ? viewport.editor.shadows : true
            shadowMapFar: 30
            shadowFactor: 55
            shadowBias: 0.02
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(-24, 138, 0)
            color: "#8EAAD2"
            brightness: 0.55 * (viewport.editor ? viewport.editor.exposure : 1)
            castsShadow: false
        }

        PointLight {
            position: Qt.vector3d(-3.6, 3.2, -2.8)
            color: "#D9A969"
            brightness: 0.8 * (viewport.editor ? viewport.editor.exposure : 1)
            quadraticFade: 1.4
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(-18, 3, 0)
            color: "#FFF2DE"
            brightness: 0.22 * (viewport.editor ? viewport.editor.exposure : 1)
            castsShadow: false
        }

        GroundPlane {
            editor: viewport.editor
        }

        MeshLayer {
            id: meshLayer
            editor: viewport.editor
        }

    }

    // Overlay viewport: gizmos, skeleton and vertex handles are intentionally
    // rendered in a transparent second View3D so they stay visible through the
    // model, just like the manipulators in a DCC package.
    View3D {
        id: overlayView
        anchors.fill: parent
        camera: overlayCamera

        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.High
            tonemapMode: SceneEnvironment.TonemapModeNone
            depthPrePassEnabled: false
        }

        PerspectiveCamera {
            id: overlayCamera
            property vector3d targetPoint: viewport.editor ? viewport.editor.cameraTarget
                                                          : Qt.vector3d(0, 1, 0)
            position: {
                if (!viewport.editor)
                    return Qt.vector3d(1, 2, 6)
                var target = viewport.editor.cameraTarget
                var yaw = viewport.editor.cameraYaw * Math.PI / 180
                var pitch = viewport.editor.cameraPitch * Math.PI / 180
                var distance = viewport.editor.cameraDistance
                return Qt.vector3d(
                    target.x + distance * Math.cos(pitch) * Math.sin(yaw),
                    target.y + distance * Math.sin(pitch),
                    target.z + distance * Math.cos(pitch) * Math.cos(yaw))
            }
            fieldOfView: viewport.editor ? viewport.editor.cameraFov : 38
            clipNear: 0.03
            clipFar: 600
            function updateLook() { lookAt(targetPoint) }
            onPositionChanged: updateLook()
            onTargetPointChanged: updateLook()
            Component.onCompleted: updateLook()
        }

        SkeletonOverlay {
            editor: viewport.editor
        }

        VertexOverlay {
            editor: viewport.editor
        }

        TransformGizmo {
            id: gizmo
            editor: viewport.editor
            view3d: overlayView
            camera: overlayCamera
        }
    }

    // Soft vignette. The empty centre keeps materials clean and readable.
    Canvas {
        anchors.fill: parent
        antialiasing: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var g = ctx.createLinearGradient(0, 0, 0, height)
            g.addColorStop(0, "rgba(0,0,0,0.17)")
            g.addColorStop(0.25, "rgba(0,0,0,0)")
            g.addColorStop(0.72, "rgba(0,0,0,0)")
            g.addColorStop(1, "rgba(0,0,0,0.28)")
            ctx.fillStyle = g
            ctx.fillRect(0, 0, width, height)

            var radius = Math.max(width, height) * 0.72
            var r = ctx.createRadialGradient(width * 0.5, height * 0.43,
                                             Math.min(width, height) * 0.18,
                                             width * 0.5, height * 0.43, radius)
            r.addColorStop(0, "rgba(0,0,0,0)")
            r.addColorStop(0.68, "rgba(0,0,0,0.04)")
            r.addColorStop(1, "rgba(0,0,0,0.38)")
            ctx.fillStyle = r
            ctx.fillRect(0, 0, width, height)
        }
    }

    MouseArea {
        id: interaction
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: {
            if (dragMode === "orbit")
                return Qt.ClosedHandCursor
            if (dragMode === "pan")
                return Qt.SizeAllCursor
            if (dragMode === "dolly")
                return Qt.SizeVerCursor
            if (gizmo.hoverAxis === "screen")
                return Qt.SizeAllCursor
            if (gizmo.hoverAxis !== "")
                return Qt.CrossCursor
            return Qt.ArrowCursor
        }

        onPressed: function(mouse) {
            forceActiveFocus()
            pressX = mouse.x
            pressY = mouse.y
            lastX = mouse.x
            lastY = mouse.y
            pressModifiers = mouse.modifiers
            pressButton = mouse.button
            var alt = (mouse.modifiers & Qt.AltModifier) !== 0
            if (alt && mouse.button === Qt.LeftButton) {
                dragMode = "orbit"
                gizmo.hoverAxis = ""
            } else if (alt && mouse.button === Qt.MiddleButton) {
                dragMode = "pan"
            } else if (alt && mouse.button === Qt.RightButton) {
                dragMode = "dolly"
            } else if (mouse.button === Qt.LeftButton) {
                var axis = gizmo.hitTest(mouse.x, mouse.y)
                if (axis !== "" && gizmo.beginDrag(axis, mouse.x, mouse.y)) {
                    dragMode = "gizmo"
                } else {
                    dragMode = "click"
                }
                gizmo.hoverAxis = axis
            }
        }

        onPositionChanged: function(mouse) {
            var dx = mouse.x - lastX
            var dy = mouse.y - lastY
            if (dragMode === "orbit") {
                editor.orbitCamera(dx, dy)
            } else if (dragMode === "pan") {
                editor.panCamera(dx, dy, height)
            } else if (dragMode === "dolly") {
                editor.dollyCamera(dy)
            } else if (dragMode === "gizmo") {
                gizmo.dragTo(mouse.x, mouse.y)
            } else {
                gizmo.updateHover(mouse.x, mouse.y)
            }
            lastX = mouse.x
            lastY = mouse.y
        }

        onReleased: function(mouse) {
            if (dragMode === "gizmo") {
                gizmo.endDrag()
            } else if (dragMode === "click") {
                var moved = Math.sqrt((mouse.x - pressX) * (mouse.x - pressX)
                                      + (mouse.y - pressY) * (mouse.y - pressY))
                if (moved < 5)
                    handleClick(mouse.x, mouse.y, pressModifiers)
            }
            dragMode = ""
        }

        onDoubleClicked: function(mouse) {
            if (!(mouse.modifiers & Qt.AltModifier))
                editor.frameSelection()
        }

        onWheel: function(wheel) {
            editor.zoomCamera(wheel.angleDelta.y / 120)
            wheel.accepted = true
        }

        onExited: gizmo.hoverAxis = ""
    }

    // ------------------------------------------------------------------
    // Selection / mode readout

    Rectangle {
        x: 16
        y: 14
        width: Math.min(310, Math.max(182, modeText.implicitWidth + 45))
        height: 44
        radius: 9
        color: Ui.alpha(Ui.surfaceRaised, 0.82)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.07)

        Rectangle {
            width: 26
            height: 26
            radius: 6
            anchors.left: parent.left
            anchors.leftMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            color: Ui.accentSoft
            Icon {
                anchors.centerIn: parent
                name: editor.selectionMode === "vertex" ? "vertex"
                      : editor.selectionMode === "bone" ? "bone" : "select"
                size: 14
                color: Ui.accentBright
            }
        }
        Column {
            anchors.left: parent.left
            anchors.leftMargin: 44
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                id: modeText
                text: viewport.modeLabel
                color: Ui.text
                font.family: Ui.fontFamily
                font.pixelSize: 12
                font.weight: 600
            }
            Text {
                width: parent.width
                text: viewport.detailLabel
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }
    }

    // ------------------------------------------------------------------
    // View controls

    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.rightMargin: 14
        height: 36
        width: viewControls.implicitWidth + 10
        radius: 9
        color: Ui.alpha(Ui.surfaceRaised, 0.84)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.07)

        Row {
            id: viewControls
            anchors.centerIn: parent
            spacing: 2
            IconButton {
                id: shadingButton
                icon: editor.shadingMode === "material" ? "material"
                      : editor.shadingMode === "solid" ? "cube" : "wireframe"
                tooltip: qsTr("着色方式")
                buttonSize: 30
                iconSize: 16
                onClicked: shadingMenu.open()
            }
            IconButton {
                icon: "grid"
                tooltip: qsTr("显示网格")
                active: editor.showGrid
                buttonSize: 30
                iconSize: 16
                onClicked: editor.showGrid = !editor.showGrid
            }
            IconButton {
                icon: "magnet"
                tooltip: qsTr("吸附")
                active: editor.snapEnabled
                buttonSize: 30
                iconSize: 16
                onClicked: editor.snapEnabled = !editor.snapEnabled
            }
            IconButton {
                icon: "frame"
                tooltip: qsTr("聚焦选中 (F)")
                buttonSize: 30
                iconSize: 16
                onClicked: editor.frameSelection()
            }
            Item {
                width: 1
                height: 30
                Rectangle {
                    width: 1
                    height: 18
                    anchors.centerIn: parent
                    color: Ui.border
                }
            }
            FlatButton {
                id: viewButton
                text: qsTr("视角")
                icon: "camera"
                compact: true
                onClicked: cameraMenu.open()
            }
        }
    }

    MenuPopup {
        id: shadingMenu
        target: shadingButton
        alignRight: true
        header: qsTr("着色")
        items: [
            { id: "material", label: qsTr("材质预览"), icon: "material",
              checked: editor.shadingMode === "material" },
            { id: "solid", label: qsTr("实体"), icon: "cube",
              checked: editor.shadingMode === "solid" },
            { id: "wireframe", label: qsTr("线框"), icon: "wireframe",
              checked: editor.shadingMode === "wireframe" }
        ]
        onTriggered: function(id) { editor.shadingMode = id }
    }

    MenuPopup {
        id: cameraMenu
        target: viewButton
        alignRight: true
        header: qsTr("视角")
        menuWidth: 210
        items: [
            { id: "persp", label: qsTr("透视视图"), icon: "camera" },
            { id: "front", label: qsTr("前视图"), icon: "frame" },
            { id: "back", label: qsTr("后视图") },
            { id: "left", label: qsTr("左视图") },
            { id: "right", label: qsTr("右视图") },
            { id: "top", label: qsTr("顶视图") },
            { id: "bottom", label: qsTr("底视图") },
            { separator: true },
            { id: "focus", label: qsTr("聚焦选中"), icon: "focus", shortcut: "F" },
            { id: "frameAll", label: qsTr("显示全部"), icon: "frame" }
        ]
        onTriggered: function(id) {
            if (id === "focus")
                editor.frameSelection()
            else if (id === "frameAll")
                editor.frameAll()
            else
                editor.setCameraPreset(id)
        }
    }

    // ------------------------------------------------------------------
    // Bottom mode switcher

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        height: 38
        width: modeRow.implicitWidth + 16
        radius: 10
        color: Ui.alpha(Ui.surfaceRaised, 0.92)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.08)

        Row {
            id: modeRow
            anchors.centerIn: parent
            spacing: 2

            Repeater {
                model: [
                    { id: "object", label: qsTr("对象"), icon: "cube" },
                    { id: "vertex", label: qsTr("顶点"), icon: "vertex" },
                    { id: "bone", label: qsTr("骨骼"), icon: "bone" }
                ]
                delegate: Item {
                    width: 64
                    height: 30
                    id: modeItem
                    property bool act: viewport.editor.selectionMode === modelData.id

                    Rectangle {
                        anchors.fill: parent
                        radius: 7
                        color: modeItem.act ? Ui.accentSoft : (hover.hovered ? Ui.surfaceHover : "transparent")
                        border.width: modeItem.act ? 1 : 0
                        border.color: Ui.alpha(Ui.accent, 0.32)
                    }
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Icon {
                            name: modelData.icon
                            size: 14
                            color: modeItem.act ? Ui.accentBright : Ui.textMuted
                        }
                        Text {
                            text: modelData.label
                            color: modeItem.act ? Ui.accentBright : Ui.textMuted
                            font.family: Ui.fontFamily
                            font.pixelSize: 11
                            font.weight: modeItem.act ? 500 : 400
                        }
                    }
                    HoverHandler { id: hover }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: viewport.editor.setSelectionMode(modelData.id)
                    }
                }
            }

            Item {
                width: 1
                height: 30
                Rectangle {
                    width: 1
                    height: 18
                    anchors.centerIn: parent
                    color: Ui.border
                }
            }

            Item {
                id: snapItem
                width: 70
                height: 30
                property bool act: viewport.editor.snapEnabled
                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: snapItem.act ? Ui.accentSoft : (snapHover.hovered ? Ui.surfaceHover : "transparent")
                    border.width: snapItem.act ? 1 : 0
                    border.color: Ui.alpha(Ui.accent, 0.32)
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Icon {
                        name: "magnet"
                        size: 14
                        color: snapItem.act ? Ui.accentBright : Ui.textMuted
                    }
                    Text {
                        text: qsTr("吸附")
                        color: snapItem.act ? Ui.accentBright : Ui.textMuted
                        font.family: Ui.fontFamily
                        font.pixelSize: 11
                    }
                }
                HoverHandler { id: snapHover }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: viewport.editor.snapEnabled = !viewport.editor.snapEnabled
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Bottom readouts

    Item {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.bottomMargin: 15
        width: 74
        height: 74
        AxisIndicator { anchors.fill: parent; editor: viewport.editor }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 16
        anchors.bottomMargin: 16
        height: 28
        width: statsText.implicitWidth + 22
        radius: 7
        color: Ui.alpha("#0B0D11", 0.5)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.05)
        Text {
            id: statsText
            anchors.centerIn: parent
            text: viewport.statsLabel
            color: Ui.textMuted
            font.family: Ui.monoFamily
            font.pixelSize: 10
        }
    }

    // ------------------------------------------------------------------
    // Empty-scene invitation

    Rectangle {
        visible: editor.objectCount === 0
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -6
        width: 380
        height: 258
        radius: 14
        color: Ui.alpha(Ui.surfaceRaised, 0.94)
        border.width: 1
        border.color: Ui.alpha("#FFFFFF", 0.09)

        Column {
            anchors.centerIn: parent
            width: parent.width - 40
            spacing: 10
            Item {
                width: parent.width
                height: 56
                BrandMark { anchors.centerIn: parent; size: 54 }
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("雕出第一个形状")
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: 20
                font.weight: 500
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("从基础体开始，或通过 MCP 让 Agent 操作场景")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                FlatButton {
                    text: qsTr("立方体")
                    icon: "cube"
                    onClicked: editor.addPrimitive("box")
                }
                FlatButton {
                    text: qsTr("球体")
                    icon: "sphere"
                    onClicked: editor.addPrimitive("sphere")
                }
                FlatButton {
                    text: qsTr("圆角方块")
                    icon: "roundedCube"
                    onClicked: editor.addPrimitive("roundedBox")
                }
            }
        }
    }
}
