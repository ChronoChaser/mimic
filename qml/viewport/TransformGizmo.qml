import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/math3d.js" as M
import "../js/mesh.js" as Mesh
import "../js/theme.js" as Ui

// Screen-space sized Maya-style manipulator. Geometry is rendered in Quick3D;
// hit testing and drag maths deliberately stay in QML so the gizmo behaves the
// same in the viewport, in screenshots and in future view presets.
Node {
    id: root
    property var editor: null
    property var view3d: null
    property var camera: null
    property string projectionMode: "perspective"
    property real orthoHeight: 6
    property var drag: null
    property string hoverAxis: ""
    property string activeAxis: ""

    visible: editor ? editor.gizmoVisible : false
    position: editor ? editor.gizmoPivot : Qt.vector3d(0, 0, 0)

    property real visualScale: {
        if (!editor || !camera || !view3d)
            return 1
        var p = editor.gizmoPivot
        var dx = camera.position.x - p.x
        var dy = camera.position.y - p.y
        var dz = camera.position.z - p.z
        var dist = Math.sqrt(dx * dx + dy * dy + dz * dz)
        var wpp = root.projectionMode === "orthographic"
                  ? root.orthoHeight / Math.max(240, view3d.height)
                  : 2 * Math.max(0.1, dist)
                    * Math.tan(camera.fieldOfView * Math.PI / 360)
                    / Math.max(240, view3d.height)
        return Math.max(0.18, Math.min(5.0, wpp * 90))
    }

    Component.onCompleted: buildGeometries()

    function buildGeometries() {
        var arrow = Mesh.buildGizmoArrowData()
        arrowGeometry.setTriangleData(arrow.data, arrow.indices, arrow.min, arrow.max)
        var center = Mesh.buildCubeData(0.16)
        centerGeometry.setTriangleData(center.data, center.indices, center.min, center.max)
        var handle = Mesh.buildCubeData(0.18)
        scaleHandleGeometry.setTriangleData(handle.data, handle.indices,
                                             handle.min, handle.max)
        var ringMesh = Mesh.create("torus", { radius: 1.0, minorRadius: 0.012 })
        var ringBounds = ringMesh.bounds
        var ringData = Mesh.triangleVertexData(ringMesh)
        ringGeometry.setTriangleData(ringData.buffer, ringMesh.indices.buffer,
                                     Qt.vector3d(ringBounds.min[0], ringBounds.min[1], ringBounds.min[2]),
                                     Qt.vector3d(ringBounds.max[0], ringBounds.max[1], ringBounds.max[2]))
    }

    readonly property var basisRotation: editor ? editor.axisRotation : M.quatIdentity()
    function axisVector(axis) {
        return M.quatRotate(basisRotation, axis === "x" ? [1,0,0] : axis === "y" ? [0,1,0] : [0,0,1])
    }

    function pivotArray() {
        return [editor.gizmoPivot.x, editor.gizmoPivot.y, editor.gizmoPivot.z]
    }

    function projectPoint(p) {
        return M.project(root.view3d, p)
    }

    function ringPoints(axis) {
        var pivot = pivotArray()
        var u, v
        if (axis === "x") {
            u = [0, 1, 0]; v = [0, 0, 1]
        } else if (axis === "y") {
            u = [1, 0, 0]; v = [0, 0, 1]
        } else {
            u = [1, 0, 0]; v = [0, 1, 0]
        }
        u = M.quatRotate(basisRotation, u)
        v = M.quatRotate(basisRotation, v)
        var points = []
        var count = 48
        for (var i = 0; i <= count; ++i) {
            var a = Math.PI * 2 * i / count
            var offset = M.add(M.mul(u, Math.cos(a)), M.mul(v, Math.sin(a)))
            points.push(M.add(pivot, M.mul(offset, visualScale)))
        }
        return points
    }

    function hitTest(sx, sy) {
        if (!visible || !editor || !view3d || !editor.gizmoVisible)
            return ""
        var mouse = { x: sx, y: sy }
        var pivot = pivotArray()
        var pivotScreen = projectPoint(pivot)
        var tool = editor.transformTool

        if (tool === "rotate") {
            var bestAxis = ""
            var bestDistance = 10.0
            var axes = ["x", "y", "z"]
            for (var a = 0; a < axes.length; ++a) {
                var pts = ringPoints(axes[a])
                var prev = projectPoint(pts[0])
                for (var i = 1; i < pts.length; ++i) {
                    var curr = projectPoint(pts[i])
                    var d = M.screenSegmentDistance(mouse, prev, curr)
                    if (d < bestDistance) {
                        bestDistance = d
                        bestAxis = axes[a]
                    }
                    prev = curr
                }
            }
            return bestAxis
        }

        if (M.screenDistance(mouse, pivotScreen) < 12)
            return "screen"

        var best = ""
        var threshold = 9.0
        for (var n = 0; n < 3; ++n) {
            var axis = ["x", "y", "z"][n]
            var dir = axisVector(axis)
            var tip = M.add(pivot, M.mul(dir, visualScale * 1.04))
            var tipScreen = projectPoint(tip)
            var distance = M.screenSegmentDistance(mouse, pivotScreen, tipScreen)
            if (distance < threshold) {
                threshold = distance
                best = axis
            }
        }
        return best
    }

    function updateHover(sx, sy) {
        if (drag)
            return
        hoverAxis = hitTest(sx, sy)
    }

    function beginDrag(axis, sx, sy) {
        if (!editor || drag)
            return false
        if (!editor.canTransformSelection()) {
            editor.notify(editor.whySelectionCannotTransform(), "warning")
            return false
        }
        if (editor.selectionMode === "bone" && editor.transformTool === "scale") {
            editor.notify(qsTr("骨骼不支持缩放，请使用移动或旋转"), "warning")
            return false
        }
        drag = {
            axis: axis,
            tool: editor.transformTool,
            lastX: sx,
            lastY: sy,
            started: false,
            accUnits: 0,
            appliedUnits: 0,
            accAngle: 0,
            appliedAngle: 0,
            accPixels: 0,
            appliedFactor: 1.0,
            lastAngle: _angleAroundPivot(sx, sy)
        }
        activeAxis = axis
        return true
    }

    function _angleAroundPivot(sx, sy) {
        var pivot = projectPoint(pivotArray())
        return Math.atan2(sy - pivot.y, sx - pivot.x)
    }

    function _beginTransactionIfNeeded() {
        if (!drag || drag.started)
            return
        if (editor.bonePreviewActive && editor.selectionMode === "bone") {
            // Preview transforms are transient and must not enter document
            // history or mark the scene dirty.
            drag.started = true
            return
        }
        var label = drag.tool === "move" ? qsTr("移动")
                    : drag.tool === "rotate" ? qsTr("旋转") : qsTr("缩放")
        editor.beginUserEdit(label)
        drag.started = true
    }

    function dragTo(sx, sy) {
        if (!drag || !editor)
            return
        var dx = sx - drag.lastX
        var dy = sy - drag.lastY
        if (dx === 0 && dy === 0)
            return
        var tool = drag.tool
        var axis = drag.axis

        if (tool === "move") {
            if (axis === "screen") {
                var pivot = pivotArray()
                var cam = [camera.position.x, camera.position.y, camera.position.z]
                var distance = M.distance(cam, pivot)
                var wpp = root.projectionMode === "orthographic"
                          ? root.orthoHeight / Math.max(240, view3d.height)
                          : M.worldPerPixel(editor.cameraFov, view3d.height, distance)
                var basis = M.cameraBasis(editor.cameraYaw, editor.cameraPitch)
                var delta = M.sub(M.mul(basis.right, dx * wpp), M.mul(basis.up, dy * wpp))
                _beginTransactionIfNeeded()
                editor.translateSelection(delta)
            } else {
                var dir = axisVector(axis)
                var pivotScreen = projectPoint(pivotArray())
                var tipScreen = projectPoint(M.add(pivotArray(), M.mul(dir, visualScale)))
                var sxAxis = tipScreen.x - pivotScreen.x
                var syAxis = tipScreen.y - pivotScreen.y
                var screenLength = Math.sqrt(sxAxis * sxAxis + syAxis * syAxis)
                if (screenLength < 2.0) {
                    // Axis is nearly parallel to the view direction. Fall back
                    // to a stable vertical drag so the gesture still works.
                    sxAxis = 0
                    syAxis = -1
                    screenLength = 1
                }
                var dirX = sxAxis / screenLength
                var dirY = syAxis / screenLength
                var pixelDelta = dx * dirX + dy * dirY
                var units = visualScale / screenLength
                drag.accUnits += pixelDelta * units
                var snapped = drag.accUnits
                if (editor.snapEnabled) {
                    var step = Math.max(0.001, editor.snapTranslate)
                    snapped = Math.round(drag.accUnits / step) * step
                }
                var apply = snapped - drag.appliedUnits
                if (Math.abs(apply) > 1e-9) {
                    _beginTransactionIfNeeded()
                    editor.translateSelection(M.mul(dir, apply))
                    drag.appliedUnits = snapped
                }
            }
        } else if (tool === "rotate") {
            var screenPivot = projectPoint(pivotArray())
            var angle = Math.atan2(sy - screenPivot.y, sx - screenPivot.x)
            var deltaAngle = (angle - drag.lastAngle) * 180 / Math.PI
            while (deltaAngle > 180) deltaAngle -= 360
            while (deltaAngle < -180) deltaAngle += 360
            drag.accAngle += deltaAngle
            var appliedAngle = drag.accAngle
            if (editor.snapEnabled)
                appliedAngle = Math.round(drag.accAngle / editor.snapRotate) * editor.snapRotate
            var rotateBy = appliedAngle - drag.appliedAngle
            if (Math.abs(rotateBy) > 1e-7) {
                var rotateAxis = axis === "screen"
                                 ? M.cameraBasis(editor.cameraYaw, editor.cameraPitch).forward
                                 : axisVector(axis)
                // Screen dragging uses atan2 in Qt's Y-down coordinate system:
                // positive is clockwise on screen. A right-handed rotation
                // appears counter-clockwise when the axis points toward the
                // camera, so flip the sign for axes facing the viewer.
                var toCamera = M.sub([camera.position.x, camera.position.y,
                                      camera.position.z], pivotArray())
                var facing = M.dot(rotateAxis, toCamera)
                var handedness = facing >= 0 ? -1 : 1
                _beginTransactionIfNeeded()
                editor.rotateSelection(rotateAxis, rotateBy * handedness)
                drag.appliedAngle = appliedAngle
            }
            drag.lastAngle = angle
        } else if (tool === "scale") {
            var factor = 1.0
            if (axis === "screen") {
                drag.accPixels += dx - dy
                factor = Math.max(0.02, 1 + drag.accPixels / 150)
                var uniformFactors = [factor / drag.appliedFactor,
                                      factor / drag.appliedFactor,
                                      factor / drag.appliedFactor]
                if (Math.abs(uniformFactors[0] - 1) > 1e-7) {
                    _beginTransactionIfNeeded()
                    editor.scaleSelection(uniformFactors)
                    drag.appliedFactor = factor
                }
            } else {
                var sdir = axisVector(axis)
                var ps = projectPoint(pivotArray())
                var ts = projectPoint(M.add(pivotArray(), M.mul(sdir, visualScale)))
                var ax = ts.x - ps.x
                var ay = ts.y - ps.y
                var len = Math.sqrt(ax * ax + ay * ay)
                if (len < 2.0) {
                    ax = 0
                    ay = -1
                    len = 1
                }
                var pixel = dx * (ax / len) + dy * (ay / len)
                drag.accPixels += pixel
                factor = Math.max(0.02, 1 + drag.accPixels / 170)
                if (editor.snapEnabled) {
                    var step = Math.max(0.01, editor.snapScale)
                    factor = Math.max(step, Math.round(factor / step) * step)
                }
                var ratio = factor / drag.appliedFactor
                if (Math.abs(ratio - 1) > 1e-7) {
                    var factors = [1, 1, 1]
                    if (axis === "x") factors[0] = ratio
                    else if (axis === "y") factors[1] = ratio
                    else factors[2] = ratio
                    _beginTransactionIfNeeded()
                    editor.scaleSelection(factors)
                    drag.appliedFactor = factor
                }
            }
        }

        drag.lastX = sx
        drag.lastY = sy
    }

    function endDrag() {
        if (drag && drag.started
                && !(editor.bonePreviewActive && editor.selectionMode === "bone")) {
            editor.endUserEdit()
            var id = editor.activeAnnotationId
            if (id && editor.annotation(id).resolution) editor.annotationMoved(id)
        }
        drag = null
        activeAxis = ""
        hoverAxis = ""
    }

    // ------------------------------------------------------------------
    // Shared geometry

    MeshGeometry { id: arrowGeometry }
    MeshGeometry { id: centerGeometry }
    MeshGeometry { id: ringGeometry }
    MeshGeometry { id: scaleHandleGeometry }

    PrincipledMaterial {
        id: xMaterial
        lighting: PrincipledMaterial.NoLighting
        baseColor: (root.hoverAxis === "x" || root.activeAxis === "x") ? Ui.accentBright : Ui.axisX
        opacity: 1.0
        cullMode: PrincipledMaterial.NoCulling
    }
    PrincipledMaterial {
        id: yMaterial
        lighting: PrincipledMaterial.NoLighting
        baseColor: (root.hoverAxis === "y" || root.activeAxis === "y") ? Ui.accentBright : Ui.axisY
        opacity: 1.0
        cullMode: PrincipledMaterial.NoCulling
    }
    PrincipledMaterial {
        id: zMaterial
        lighting: PrincipledMaterial.NoLighting
        baseColor: (root.hoverAxis === "z" || root.activeAxis === "z") ? Ui.accentBright : Ui.axisZ
        opacity: 1.0
        cullMode: PrincipledMaterial.NoCulling
    }
    PrincipledMaterial {
        id: centerMaterial
        lighting: PrincipledMaterial.NoLighting
        baseColor: root.hoverAxis === "screen" ? Ui.accentBright : Ui.text
        opacity: 1.0
        cullMode: PrincipledMaterial.NoCulling
    }

    Node {
        id: scaled
        rotation: M.qtQuaternion(root.basisRotation)
        scale: Qt.vector3d(root.visualScale, root.visualScale, root.visualScale)

        Node {
            id: xAxis
            rotation: Qt.quaternion(0.70710678, 0, 0, -0.70710678)
            Model {
                geometry: arrowGeometry
                materials: xMaterial
                visible: root.editor ? (root.editor.transformTool !== "rotate"
                                        && root.editor.transformTool !== "scale") : true
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
            Model {
                geometry: scaleHandleGeometry
                materials: xMaterial
                position: Qt.vector3d(0, 1.0, 0)
                visible: root.editor ? root.editor.transformTool === "scale" : false
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
            Model {
                geometry: ringGeometry
                materials: xMaterial
                visible: root.editor ? root.editor.transformTool === "rotate" : false
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
        }

        Node {
            id: yAxis
            Model {
                geometry: arrowGeometry
                materials: yMaterial
                visible: root.editor ? (root.editor.transformTool !== "rotate"
                                        && root.editor.transformTool !== "scale") : true
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
            Model {
                geometry: scaleHandleGeometry
                materials: yMaterial
                position: Qt.vector3d(0, 1.0, 0)
                visible: root.editor ? root.editor.transformTool === "scale" : false
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
            Model {
                geometry: ringGeometry
                materials: yMaterial
                visible: root.editor ? root.editor.transformTool === "rotate" : false
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
        }

        Node {
            id: zAxis
            rotation: Qt.quaternion(0.70710678, 0.70710678, 0, 0)
            Model {
                geometry: arrowGeometry
                materials: zMaterial
                visible: root.editor ? (root.editor.transformTool !== "rotate"
                                        && root.editor.transformTool !== "scale") : true
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
            Model {
                geometry: scaleHandleGeometry
                materials: zMaterial
                position: Qt.vector3d(0, 1.0, 0)
                visible: root.editor ? root.editor.transformTool === "scale" : false
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
            Model {
                geometry: ringGeometry
                materials: zMaterial
                visible: root.editor ? root.editor.transformTool === "rotate" : false
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -1.0
            }
        }

        Model {
            geometry: centerGeometry
            materials: centerMaterial
            visible: root.editor ? root.editor.transformTool !== "rotate" : true
            pickable: false
            castsShadows: false
            receivesShadows: false
            depthBias: -1.0
        }
    }
}
