import QtQuick
import QtQuick3D
import "../ui"
import "../js/math3d.js" as M
import "../js/annotations.js" as Notes
import "../js/mesh.js" as Mesh
import "../js/theme.js" as Ui

Item {
    id: viewport
    clip: true
    property var editor: null
    property string layoutMode: "single"
    property string projectionMode: "perspective"
    readonly property real orthoHeight: editor
        ? 2 * editor.cameraDistance * Math.tan(editor.cameraFov * Math.PI / 360)
        : 6
    property bool welcomeActive: false
    // MCP viewport captures temporarily turn this off for a clean image.
    property bool showAnnotations: true
    property bool showHud: true
    signal deleteRequested()
    signal layoutRequested(string mode)
    signal welcomeDismissed()
    signal welcomeExampleRequested()
    signal welcomeOpenRequested()
    property string dragMode: ""
    property string boneDragMode: ""
    property string boneDragBoneId: ""
    property bool boneDragTransaction: false
    property real boneDragStartAngle: 0
    property vector3d boneDragPlanePoint: Qt.vector3d(0, 0, 0)
    property vector3d boneDragPlaneNormal: Qt.vector3d(0, 0, 1)
    property real boneDragHeadX: 0
    property real boneDragHeadY: 0
    property real pressX: 0
    property real pressY: 0
    property real lastX: 0
    property real lastY: 0
    property int pressModifiers: 0
    property int pressButton: Qt.NoButton
    property bool marqueeActive: false
    property string extrudePendingType: ""
    property int extrudePendingIndex: -1
    property var multiCutPoints: []
    property bool multiCutDrawing: false
    property var ikPlanePoint: [0, 0, 0]
    property var ikPlaneNormal: [0, 0, 1]
    property real marqueeStartX: 0
    property real marqueeStartY: 0
    property real marqueeEndX: 0
    property real marqueeEndY: 0
    property string modeLabel: ""
    property string detailLabel: ""
    property string statsLabel: ""

    function refreshLabels() {
        if (!editor)
            return
        if (editor.placingJoint) {
            modeLabel = qsTr("创建关节")
            detailLabel = qsTr("点击放置 · Esc 退出")
        } else if (editor.placingAnnotation || editor.activeAnnotationId) {
            modeLabel = qsTr("注记")
            detailLabel = editor.placingAnnotation ? qsTr("点击放置 · Esc 取消") : editor.activeAnnotationId
        } else if (editor.extrudeDragActive) {
            modeLabel = qsTr("挤出")
            detailLabel = qsTr("拖动中 · %1 m").arg(editor.extrudeDragDistance.toFixed(2))
        } else if (editor.loopCutActive) {
            modeLabel = qsTr("环切")
            detailLabel = qsTr("位置 %1% · 点击切面 · Esc 结束")
                          .arg(Math.round(editor.loopCutOffset * 100))
        } else if (editor.faceCreateActive) {
            modeLabel = qsTr("生成面")
            detailLabel = qsTr("已指定 %1/4 · 满 4 自动生成 · Esc 取消")
                          .arg(editor.selectedVertices.length)
        } else if (editor.activeTopologyTool !== "") {
            modeLabel = editor.topologyToolLabel(editor.activeTopologyTool)
            detailLabel = editor.topologyToolHint(editor.activeTopologyTool)
        } else if (editor.selectionMode === "vertex") {
            modeLabel = qsTr("顶点模式")
            detailLabel = editor.activeObjectData
                          ? qsTr("%1 · 已选 %2 个顶点")
                            .arg(editor.activeObjectData.name).arg(editor.selectedVertices.length)
                          : qsTr("未选择网格")
        } else if (editor.selectionMode === "edge") {
            modeLabel = qsTr("边模式")
            detailLabel = editor.activeObjectData
                          ? qsTr("%1 · 已选 %2 条边")
                            .arg(editor.activeObjectData.name).arg(editor.selectedEdges.length)
                          : qsTr("未选择网格")
        } else if (editor.selectionMode === "face") {
            modeLabel = qsTr("面模式")
            detailLabel = editor.activeObjectData
                          ? qsTr("%1 · 已选 %2 个面")
                            .arg(editor.activeObjectData.name).arg(editor.selectedFaces.length)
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
        if (editor.loopCutActive)
            statsLabel = qsTr("环切 · 已添加 %1 刀 · 位置 %2%")
                         .arg(editor.loopCutApplied)
                         .arg(Math.round(editor.loopCutOffset * 100))
        else if (editor.faceCreateActive)
            statsLabel = qsTr("生成面 · 已指定 %1 个顶点（3–4 个）")
                         .arg(editor.selectedVertices.length)
        else if (editor.selectionMode === "vertex" && object && object.mesh)
            statsLabel = qsTr("%1 顶点 · %2 面 · %3 个已选")
                         .arg(object.mesh.uniqueToVertices.length)
                         .arg(object.mesh.faces.length)
                         .arg(editor.selectedVertices.length)
        else if (editor.selectionMode === "edge" && object && object.mesh)
            statsLabel = qsTr("%1 边 · %2 个已选")
                         .arg(object.mesh.edges.length / 2)
                         .arg(editor.selectedEdges.length)
        else if (editor.selectionMode === "face" && object && object.mesh)
            statsLabel = qsTr("%1 面 · %2 个已选")
                         .arg(object.mesh.faces.length)
                         .arg(editor.selectedFaces.length)
        else if (editor.selectionMode === "bone")
            statsLabel = qsTr("%1 个关节 · 蒙皮网格 %2").arg(editor.boneCount)
                         .arg(editor.objects.filter(function(o) {
                             return o.skin && o.skin.enabled
                         }).length)
        else if (object)
            statsLabel = object.mesh
                         ? qsTr("%1 顶点 · %2 面").arg(object.mesh.uniqueToVertices.length)
                           .arg(object.mesh.faces.length)
                         : qsTr("组 / 空节点")
        else
            statsLabel = qsTr("%1 个对象").arg(editor.objectCount)
    }

    Component.onCompleted: refreshLabels()
    onEditorChanged: refreshLabels()

    Connections {
        target: viewport.editor
        enabled: viewport.editor !== null
        function onPlacingJointChanged() { viewport.refreshLabels() }
        function onPlacingAnnotationChanged() { viewport.refreshLabels() }
        function onSelectionChanged() { viewport.refreshLabels() }
        function onSelectionModeChanged() { viewport.refreshLabels() }
        function onFaceCreateActiveChanged() { viewport.refreshLabels() }
        function onLoopCutActiveChanged() { viewport.refreshLabels() }
        function onLoopCutOffsetChanged() { viewport.refreshLabels() }
        function onLoopCutAppliedChanged() { viewport.refreshLabels() }
        function onActiveTopologyToolChanged() { viewport.refreshLabels() }
        function onActiveObjectIdChanged() { viewport.refreshLabels() }
        function onActiveBoneIdChanged() { viewport.refreshLabels() }
        function onDataRevisionChanged() { viewport.refreshLabels() }
        function onSkeletonChanged() { viewport.refreshLabels() }
        function onSceneReloaded() { viewport.refreshLabels() }
    }

    function _marqueeRect() {
        return {
            x1: Math.min(marqueeStartX, marqueeEndX),
            y1: Math.min(marqueeStartY, marqueeEndY),
            x2: Math.max(marqueeStartX, marqueeEndX),
            y2: Math.max(marqueeStartY, marqueeEndY)
        }
    }

    function _insideMarquee(worldPoint, rect) {
        var s = overlayView.mapFrom3DScene(Qt.vector3d(worldPoint[0], worldPoint[1],
                                                       worldPoint[2]))
        return s.x >= rect.x1 && s.x <= rect.x2 && s.y >= rect.y1 && s.y <= rect.y2
    }

    function _objectScreenRect(object) {
        if (!object || !object.mesh)
            return { x1: 1e9, y1: 1e9, x2: -1e9, y2: -1e9 }
        var points = Mesh.boundsCorners(object.mesh.bounds)
        var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9
        for (var i = 0; i < points.length; ++i) {
            var world = editor.objectWorldPoint(object, points[i])
            var s = overlayView.mapFrom3DScene(Qt.vector3d(world[0], world[1], world[2]))
            minX = Math.min(minX, s.x)
            minY = Math.min(minY, s.y)
            maxX = Math.max(maxX, s.x)
            maxY = Math.max(maxY, s.y)
        }
        return { x1: minX, y1: minY, x2: maxX, y2: maxY }
    }

    function applyMarqueeSelection() {
        if (!editor)
            return
        var rect = _marqueeRect()
        if (rect.x2 - rect.x1 < 3 || rect.y2 - rect.y1 < 3)
            return
        var additive = (pressModifiers & Qt.ShiftModifier) !== 0
        var toggle = (pressModifiers & Qt.ControlModifier) !== 0

        if (editor.selectionMode === "object" || editor.activeAnnotationId) {
            var ids = []
            for (var o = 0; o < editor.objects.length; ++o) {
                var obj = editor.objects[o]
                if (!obj.mesh || !editor.isObjectEffectiveVisible(obj))
                    continue
                var box = _objectScreenRect(obj)
                if (!(box.x2 < rect.x1 || box.x1 > rect.x2
                      || box.y2 < rect.y1 || box.y1 > rect.y2))
                    ids.push(obj.id)
            }
            editor.selectObjectsBulk(ids, additive, toggle)
            return
        }

        if (editor.componentMode) {
            var id = hitObjectId(pressX,pressY) || hitObjectId((rect.x1+rect.x2)/2,(rect.y1+rect.y2)/2)
            if (!id && !editor.activeEditableObject()) {
                // A marquee started on empty space may contain an entire mesh.
                for (var candidate of editor.objects) {
                    if (!editor.canPickComponents(candidate)) continue
                    var bounds = _objectScreenRect(candidate)
                    if (bounds.x1 <= rect.x2 && bounds.x2 >= rect.x1 &&
                            bounds.y1 <= rect.y2 && bounds.y2 >= rect.y1) {
                        id = candidate.id
                        break
                    }
                }
            }
            if (id && !editor.targetMesh(id)) return
            if (!editor.activeEditableObject()) return
        }
        if (editor.selectionMode === "bone") {
            for (var bone of editor.bones) {
                if (_insideMarquee(bone.head,rect)) {
                    editor.selectBone(bone.id)
                    break
                }
            }
            return
        }
        var object = editor.activeEditableObject()
        if (!object) return
        var mesh = object.mesh
        if (editor.selectionMode === "vertex") {
            var verts = []
            for (var v = 0; v < mesh.uniqueToVertices.length; ++v) {
                var local = Mesh.uniqueVertexPosition(mesh, v)
                var world = editor.objectWorldPoint(object, local)
                if (_insideMarquee(world, rect))
                    verts.push(v)
            }
            editor.selectVerticesBulk(verts, additive, toggle)
        } else if (editor.selectionMode === "edge") {
            var edgeList = []
            for (var e = 0; e < mesh.edges.length; e += 2) {
                var la = Mesh.uniqueVertexPosition(mesh, mesh.edges[e])
                var lb = Mesh.uniqueVertexPosition(mesh, mesh.edges[e + 1])
                var mid = [(la[0] + lb[0]) * 0.5, (la[1] + lb[1]) * 0.5,
                           (la[2] + lb[2]) * 0.5]
                var wmid = editor.objectWorldPoint(object, mid)
                if (_insideMarquee(wmid, rect))
                    edgeList.push(e / 2)
            }
            editor.selectEdgesBulk(edgeList, additive, toggle)
        } else if (editor.selectionMode === "face") {
            var faceList = []
            for (var f = 0; f < mesh.faces.length; ++f) {
                var center = Mesh.faceCenter(mesh, f)
                var wcenter = editor.objectWorldPoint(object, center)
                if (_insideMarquee(wcenter, rect))
                    faceList.push(f)
            }
            editor.selectFaces(faceList, additive, toggle)
        }
    }

    function _viewRay(mx, my) {
        if (!editor || !overlayView)
            return null
        // Let Quick3D build the exact screen-to-world ray; this also respects
        // the camera's actual field-of-view orientation and viewport aspect.
        var near = overlayView.mapTo3DScene(Qt.vector3d(mx, my, 0))
        var far = overlayView.mapTo3DScene(Qt.vector3d(mx, my, 1))
        var origin = [near.x, near.y, near.z]
        var farPoint = [far.x, far.y, far.z]
        var dir = M.normalize(M.sub(farPoint, origin))
        if (M.lengthSquared(dir) < 1e-12)
            return null
        return { origin: origin, dir: dir }
    }

    function _ikScreenPoint() {
        if (!editor || !editor.bonePreviewActive || !editor.ikTargetActive)
            return null
        return overlayView.mapFrom3DScene(editor.ikTargetWorld)
    }

    function _nearIKHandle(sx, sy) {
        var point = _ikScreenPoint()
        if (!point)
            return false
        var dx = point.x - sx
        var dy = point.y - sy
        return dx * dx + dy * dy <= 22 * 22
    }

    function _rayPlanePoint(ray, point, normal) {
        if (!ray || !point || !normal)
            return null
        var denom = M.dot(ray.dir, normal)
        if (Math.abs(denom) < 1e-6)
            return null
        var t = M.dot(M.sub(point, ray.origin), normal) / denom
        if (!isFinite(t) || t <= 0.001)
            return null
        return M.add(ray.origin, M.mul(ray.dir, t))
    }

    function _surfaceHitWorld(mx, my, object) {
        var hit = view3d.pick(mx, my)
        if (!hit || !hit.objectHit)
            return null
        if ((hit.objectHit.objectName || "") !== "mesh:" + object.id)
            return null
        var p = hit.scenePosition
        return [p.x, p.y, p.z]
    }

    function faceConstructionPoint(mx, my) {
        if (!editor || !editor.faceCreateActive || !editor.activeObjectData)
            return null
        var object = editor.activeObjectData
        if (!editor.isEditable(object))
            return null
        var ray = _viewRay(mx, my)
        if (!ray)
            return null
        var selectedWorld = []
        for (var i = 0; i < editor.selectedVertices.length; ++i) {
            var lp = Mesh.uniqueVertexPosition(object.mesh, editor.selectedVertices[i])
            selectedWorld.push(editor.objectWorldPoint(object, lp))
        }
        var size = Mesh.boundsCorners(object.mesh.bounds)
        var min = [1e9, 1e9, 1e9], max = [-1e9, -1e9, -1e9]
        for (var c = 0; c < size.length; ++c) {
            for (var a = 0; a < 3; ++a) {
                min[a] = Math.min(min[a], size[c][a])
                max[a] = Math.max(max[a], size[c][a])
            }
        }
        var center = M.mul(M.add(min, max), 0.5)
        var centerWorld = editor.objectWorldPoint(object, center)
        var objectSize = Math.max(0.1, M.length(M.sub(max, min)))
        var point = null
        // Three selected vertices define the polygon's plane; a new fourth
        // vertex should lie on it so the generated quad stays planar.
        if (selectedWorld.length >= 3) {
            var normal = [0, 0, 0]
            for (var n = 0; n < selectedWorld.length; ++n) {
                var p0 = selectedWorld[n]
                var p1 = selectedWorld[(n + 1) % selectedWorld.length]
                normal[0] += (p0[1] - p1[1]) * (p0[2] + p1[2])
                normal[1] += (p0[2] - p1[2]) * (p0[0] + p1[0])
                normal[2] += (p0[0] - p1[0]) * (p0[1] + p1[1])
            }
            var nl = M.length(normal)
            if (nl > 1e-8) {
                normal = M.mul(normal, 1 / nl)
                var planeCenter = [0, 0, 0]
                for (var j = 0; j < selectedWorld.length; ++j)
                    planeCenter = M.add(planeCenter, selectedWorld[j])
                planeCenter = M.mul(planeCenter, 1 / selectedWorld.length)
                point = _rayPlanePoint(ray, planeCenter, normal)
            }
        }
        // With fewer than three points, a click on the active mesh is the
        // most predictable visible location. Empty-space clicks use a
        // camera-facing construction plane through the selection/object.
        if (!point)
            point = _surfaceHitWorld(mx, my, object)
        if (!point) {
            var planePoint = centerWorld
            if (selectedWorld.length > 0) {
                planePoint = [0, 0, 0]
                for (var sw = 0; sw < selectedWorld.length; ++sw)
                    planePoint = M.add(planePoint, selectedWorld[sw])
                planePoint = M.mul(planePoint, 1 / selectedWorld.length)
            }
            point = _rayPlanePoint(ray, planePoint, ray.dir)
        }
        if (!point)
            return null
        // Reject wildly distant intersections (grazing construction planes).
        var camDistance = M.length(M.sub(point, ray.origin))
        if (camDistance > editor.cameraDistance * 12 + objectSize * 12) {
            point = _surfaceHitWorld(mx, my, object)
            if (!point)
                return null
        }
        return editor.objectWorldToLocalPoint(object, point)
    }

    function _multiCutProjectorFor(object, local) {
        if (!editor || !object)
            return null
        var world = editor.objectWorldPoint(object, local)
        var screen = overlayView.mapFrom3DScene(
                    Qt.vector3d(world[0], world[1], world[2]))
        return { x: screen.x, y: screen.y }
    }

    function extrudeDistanceFromMouse(mx, my) {
        if (!editor || !editor.extrudeDragActive || !editor.activeObjectData)
            return 0
        var object = editor.activeObjectData
        var pivot = editor.extrudeDragPivot
        var normal = editor.extrudeDragNormal
        var wp = editor.objectWorldPoint(object, pivot)
        var wt = editor.objectWorldPoint(object, [pivot[0] + normal[0], pivot[1] + normal[1],
                                   pivot[2] + normal[2]])
        var sp = overlayView.mapFrom3DScene(Qt.vector3d(wp[0], wp[1], wp[2]))
        var st = overlayView.mapFrom3DScene(Qt.vector3d(wt[0], wt[1], wt[2]))
        var vx = st.x - sp.x
        var vy = st.y - sp.y
        var len2 = vx * vx + vy * vy
        var dragLen = Math.sqrt((mx - pressX) * (mx - pressX)
                                + (my - pressY) * (my - pressY))
        var distance
        if (len2 > 9) {
            // Move the new top by the dragged screen distance, along the
            // projected extrusion normal. Using magnitude (instead of only
            // the signed projection) keeps the drag responsive when the
            // normal is close to the view direction.
            distance = dragLen / Math.sqrt(len2)
        } else {
            var wpp = viewport.projectionMode === "orthographic"
                      ? viewport.orthoHeight / Math.max(120, height)
                      : M.worldPerPixel(editor.cameraFov, height, editor.cameraDistance)
            var worldScale = editor.objectWorldTransform(object).scale
            var scale = Math.max(0.0001, (Math.abs(worldScale[0])
                                          + Math.abs(worldScale[1])
                                          + Math.abs(worldScale[2])) / 3)
            distance = dragLen * wpp / scale
        }
        return Math.max(0.0005, distance)
    }

    // At most one projected mesh is retained. Hover never switches selection.
    property var projectedMesh: null
    property var previewHit: null
    function invalidatePick() {
        projectedMesh = null
        clearPreview()
        if (draftCanvas) draftCanvas.requestPaint()
    }
    function clearPreview() {
        previewHit = null
        if (!editor) return
        editor.hoveredObjectId = ""
        editor.hoveredBoneId = ""
    }
    onWidthChanged: invalidatePick()
    onHeightChanged: invalidatePick()
    Connections {
        target: viewport.editor
        function onDataRevisionChanged() { viewport.invalidatePick() }
        function onCurrentToolChanged() { viewport.clearPreview() }
        function onSelectionModeChanged() { viewport.clearPreview() }
        function onDraftPointsChanged() { draftCanvas.requestPaint() }
    }
    Connections {
        target: overlayView.camera
        ignoreUnknownSignals: true
        function onSceneTransformChanged() { viewport.invalidatePick() }
        function onVerticalMagnificationChanged() { viewport.invalidatePick() }
        function onFieldOfViewChanged() { viewport.invalidatePick() }
    }
    Connections {
        target: overlayView
        function onCameraChanged() { viewport.invalidatePick() }
    }

    function projections(obj) {
        if (projectedMesh && projectedMesh.object === obj) return projectedMesh
        var mesh = obj.mesh, t = editor.objectWorldTransform(obj)
        var points = []
        for (var i = 0; i < mesh.uniqueToVertices.length; ++i) {
            var v = M.hadamard(t.scale, Mesh.uniqueVertexPosition(mesh, i))
            points.push(M.project(overlayView, M.add(t.position, M.quatRotate(t.quaternion, v))))
        }
        projectedMesh = { object: obj, points: points, edges: null }
        return projectedMesh
    }

    function hitObjectId(x, y) {
        var hit = view3d.pick(x, y)
        var name = hit.objectHit ? hit.objectHit.objectName : ""
        return name.indexOf("mesh:") === 0 ? name.slice(5) : ""
    }

    function componentHit(x, y, mode) {
        var point = {x:x, y:y}
        var id = hitObjectId(x,y)
        var obj = editor.objectById[id]
        if (editor.faceCreateActive) obj = editor.activeEditableObject()
        // Silhouettes are selectable from either side of the mesh boundary.
        if (!obj && mode !== "face") {
            for (var d of [[-7,0],[7,0],[0,-7],[0,7]]) {
                obj = editor.objectById[hitObjectId(x+d[0],y+d[1])]
                if (obj) break
            }
            if (!obj) obj = editor.activeEditableObject()
        }
        if (!editor.canPickComponents(obj)) return null
        var mesh = obj.mesh
        var cache = projections(obj), pts = cache.points
        var best = -1, distance = mode === "vertex" ? 13 : 10
        if (mode === "vertex") {
            for (var i = 0; i < pts.length; ++i) {
                var p = pts[i]
                if (p.z <= 0 || Math.abs(p.x-x) > distance) continue
                var delta = M.screenDistance(point,p)
                if (delta < distance || (delta === distance && best >= 0 && p.z < pts[best].z)) {
                    distance = delta
                    best = i
                }
            }
            return best < 0 ? null : {object:obj, type:mode, index:best, points:[pts[best]]}
        }
        if (mode !== "face") {
            if (!cache.edges) cache.edges = Mesh.buildEdgeFaces(mesh)
            for (var j = 0; j < mesh.edges.length; j += 2) {
                var ai = mesh.edges[j], bi = mesh.edges[j+1]
                var a = pts[ai], b = pts[bi]
                if (a.z <= 0 || b.z <= 0 || Math.min(a.x,b.x) > x+distance
                    || Math.max(a.x,b.x) < x-distance) continue
                var dist = M.screenSegmentDistance(point,a,b)
                if (dist >= distance) continue
                var neighbors = cache.edges[Mesh.edgeKey(ai,bi)] || []
                var front = !neighbors.length
                for (var f of neighbors) {
                    var face = mesh.faces[f]
                    var u = pts[face[0]], v = pts[face[1]], w = pts[face[2]]
                    if ((v.x-u.x)*(w.y-u.y) < (v.y-u.y)*(w.x-u.x)) { front = true; break }
                }
                if (front) { distance = dist; best = j }
            }
            if (best >= 0) {
                var pair = [pts[mesh.edges[best]], pts[mesh.edges[best+1]]]
                var hit = {object:obj, type:"edge", index:best/2, points:pair}
                if (mode === "loopcut") {
                    var dx = pair[1].x-pair[0].x, dy = pair[1].y-pair[0].y
                    var len = dx*dx+dy*dy
                    if (len < 16) return null
                    hit.offset = editor.fixedCutOffset ? editor.cutFraction : M.clamp(((x-pair[0].x)*dx+(y-pair[0].y)*dy)/len,0.02,0.98)
                    var plan = Mesh.previewEdgeLoopCut(mesh,mesh.edges[best],mesh.edges[best+1],hit.offset)
                    if (!plan || !plan.segments.length) return null
                    hit.plan = plan
                    hit.lines = plan.segments.map(function(s) {
                        return [M.project(overlayView,editor.objectWorldPoint(obj,s.a)),
                                M.project(overlayView,editor.objectWorldPoint(obj,s.b))]
                    })
                }
                return hit
            }
            if (mode !== "extrude") return null
        }
        var world = _surfaceHitWorld(x,y,obj)
        if (!world) return null
        var index = Mesh.faceAtPoint(mesh,editor.objectWorldToLocalPoint(obj,world))
        if (index < 0) return null
        return {object:obj, type:"face", index:index,
                points:mesh.faces[index].map(function(i) { return pts[i] })}
    }

    function updatePreview(x,y) {
        var tool = editor.activeTopologyTool
        if (notes.hovered || editor.placingAnnotation || editor.placingJoint || gizmo.hoverAxis
                || editor.draftPoints.length || tool === "multicut") {
            clearPreview()
            return
        }
        if (!tool && !editor.componentMode) {
            if (editor.selectionMode === "bone") editor.hoveredBoneId = nearestBone(x,y)
            else editor.hoveredObjectId = hitObjectId(x,y)
            return
        }
        var hit = componentHit(x,y,tool === "face" ? "vertex" : tool || editor.selectionMode)
        if (hit && previewHit && hit.object === previewHit.object && hit.type === previewHit.type
                && hit.index === previewHit.index && hit.offset === previewHit.offset) return
        previewHit = hit
    }

    function constructionPoint(x,y) {
        var target = editor.cameraTarget
        var plane = [target.x,target.y,target.z]
        var center = _viewRay(width/2,height/2)
        if (!center) return null
        return _rayPlanePoint(_viewRay(x,y),editor.draftPoints[0] || plane,center.dir)
    }

    function cancelGesture() {
        if (boneDragMode !== "") {
            if (boneDragTransaction) editor.endUserEdit(false)
            boneDragTransaction = false
            _endBoneControlDrag()
            dragMode = ""
            return true
        }
        if (!dragMode) return false
        if (dragMode === "gizmo") {
            if (gizmo.drag && gizmo.drag.started && editor.transactionActive) editor.endUserEdit(false)
            gizmo.drag = null
            gizmo.activeAxis = ""
        } else if (dragMode === "extrude") editor.endExtrudeDrag(false)
        else if (dragMode === "ik") editor.endIKDrag()
        marqueeActive = false
        multiCutDrawing = false
        multiCutPoints = []
        dragMode = ""
        return true
    }

    function nearestBone(mx, my) {
        if (!editor || !editor.showSkeleton)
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

    function _boneControlScreenData() {
        if (!editor || !editor.activeBoneData || editor.selectionMode !== "bone"
                || !editor.showSkeleton)
            return null
        var bone = editor.activeBoneData
        var head = bone.head.slice()
        var tail = editor.boneTailWorld(bone.id)
        var hs = overlayView.mapFrom3DScene(Qt.vector3d(head[0], head[1], head[2]))
        var ts = overlayView.mapFrom3DScene(Qt.vector3d(tail[0], tail[1], tail[2]))
        var ringRadius = 22
        var ringAngle = -Math.PI / 4
        return {
            boneId: bone.id,
            head: head,
            tail: tail,
            headX: hs.x,
            headY: hs.y,
            tailX: ts.x,
            tailY: ts.y,
            ringRadius: ringRadius,
            ringX: hs.x + Math.cos(ringAngle) * ringRadius,
            ringY: hs.y + Math.sin(ringAngle) * ringRadius
        }
    }

    function _boneControlAt(mx, my) {
        var data = _boneControlScreenData()
        if (!data)
            return ""
        function near(x, y, radius) {
            var dx = x - mx
            var dy = y - my
            return dx * dx + dy * dy <= radius * radius
        }
        if (near(data.headX, data.headY, 10))
            return "head"
        if (near(data.tailX, data.tailY, 10))
            return "tail"
        if (near(data.ringX, data.ringY, 9))
            return "rotate"
        var rhx = mx - data.headX
        var rhy = my - data.headY
        var radius = Math.sqrt(rhx * rhx + rhy * rhy)
        if (Math.abs(radius - data.ringRadius) <= 3.5)
            return "rotate"
        return ""
    }

    function _beginBoneControlDrag(control, mx, my) {
        if (!editor || !editor.activeBoneData || control === "")
            return false
        boneDragMode = control
        boneDragBoneId = editor.activeBoneData.id
        boneDragTransaction = false
        boneDragStartAngle = Math.atan2(my - _boneControlScreenData().headY,
                                        mx - _boneControlScreenData().headX)
        boneDragHeadX = _boneControlScreenData().headX
        boneDragHeadY = _boneControlScreenData().headY
        var head = editor.activeBoneData.head
        boneDragPlanePoint = Qt.vector3d(head[0], head[1], head[2])
        var basis = M.cameraBasis(editor.cameraYaw, editor.cameraPitch)
        boneDragPlaneNormal = Qt.vector3d(-basis.forward[0], -basis.forward[1],
                                         -basis.forward[2])
        dragMode = "bone" + control.substring(0, 1).toUpperCase() + control.substring(1)
        gizmo.hoverAxis = ""
        boneHandleCanvas.requestPaint()
        return true
    }

    function _updateBoneControlDrag(mx, my) {
        if (!editor || boneDragBoneId === "")
            return
        if (!boneDragTransaction && !editor.bonePreviewActive) {
            boneDragTransaction = editor.beginUserEdit(qsTr("编辑骨骼控制点"))
        }
        if (boneDragMode === "rotate") {
            var angle = Math.atan2(my - boneDragHeadY, mx - boneDragHeadX)
            var delta = (angle - boneDragStartAngle) * 180 / Math.PI
            while (delta > 180) delta -= 360
            while (delta < -180) delta += 360
            var axis = M.cameraBasis(editor.cameraYaw, editor.cameraPitch).forward
            // The camera-forward axis points away from the viewer, so a
            // positive screen angle (Y-down) is a positive right-hand turn.
            editor.rotateBoneFromControl(boneDragBoneId, axis, delta)
            boneDragStartAngle = angle
            boneDragHeadX = _boneControlScreenData().headX
            boneDragHeadY = _boneControlScreenData().headY
        } else {
            var ray = _viewRay(mx, my)
            if (!ray)
                return
            var point = _rayPlanePoint(ray, [boneDragPlanePoint.x, boneDragPlanePoint.y,
                                             boneDragPlanePoint.z],
                                       [boneDragPlaneNormal.x, boneDragPlaneNormal.y,
                                        boneDragPlaneNormal.z])
            if (!point)
                return
            if (boneDragMode === "head")
                editor.moveBoneHeadFromControl(boneDragBoneId, point)
            else if (boneDragMode === "tail")
                editor.rotateBoneTailFromControl(boneDragBoneId, point)
        }
        boneHandleCanvas.requestPaint()
    }

    function _endBoneControlDrag() {
        if (boneDragTransaction) {
            editor.endUserEdit()
            boneDragTransaction = false
        }
        boneDragMode = ""
        boneDragBoneId = ""
        boneHandleCanvas.requestPaint()
    }

    function handleClick(mx, my, modifiers) {
        var tool = editor.activeTopologyTool
        var additive = (modifiers & Qt.ShiftModifier) !== 0
        var toggle = (modifiers & Qt.ControlModifier) !== 0
        if (tool === "face" || editor.faceCreateActive) {
            if (!editor.faceCreateActive) {
                var id = hitObjectId(mx,my)
                if (editor.draftPoints.length || !id) {
                    var point = constructionPoint(mx,my)
                    if (point) editor.appendDraftPoint(point)
                    return
                }
                if (!editor.targetMesh(id)) return
                if (!editor.faceCreateActive) editor.beginFaceCreation(true)
            }
            var vertex = componentHit(mx,my,"vertex")
            if (vertex) editor.selectVertex(vertex.index,false,false)
            else {
                var local = faceConstructionPoint(mx,my)
                if (local) editor.addFaceVertex(local)
            }
            return
        }
        if (tool || editor.componentMode) {
            var hit = componentHit(mx,my,tool || editor.selectionMode)
            if (!hit) {
                var blocked = editor.objectById[hitObjectId(mx,my)]
                if (blocked && !editor.canPickComponents(blocked)) {
                    editor.notify(qsTr("无法编辑已锁定或蒙皮的网格"),"info")
                    return
                }
                if (!tool && !additive && !toggle) {
                    editor.clearVertexSelection()
                    editor.clearEdgeSelection()
                    editor.clearFaceSelection()
                }
                return
            }
            if (!editor.targetMesh(hit.object.id)) return
            if (tool === "split") editor.splitEdgeAt(hit.index)
            else if (tool === "loopcut") {
                if (editor.previewLoopCutAt(hit.index,hit.offset,hit.plan)) editor.applyLoopCut()
            } else if (hit.type === "vertex") editor.selectVertex(hit.index,additive,toggle)
            else if (hit.type === "edge") editor.selectEdge(hit.index,additive,toggle)
            else editor.selectFaces([hit.index],additive,toggle)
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
        camera: viewport.projectionMode === "orthographic" ? orthoCamera : camera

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

        OrthographicCamera {
            id: orthoCamera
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
            verticalMagnification: Math.max(1, viewport.height) / Math.max(0.01, viewport.orthoHeight)
            horizontalMagnification: Math.max(1, viewport.height) / Math.max(0.01, viewport.orthoHeight)
            clipNear: 0.03
            clipFar: 600
            function updateLook() { lookAt(targetPoint) }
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
        camera: viewport.projectionMode === "orthographic" ? overlayOrthoCamera : overlayCamera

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

        OrthographicCamera {
            id: overlayOrthoCamera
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
            verticalMagnification: Math.max(1, viewport.height) / Math.max(0.01, viewport.orthoHeight)
            horizontalMagnification: Math.max(1, viewport.height) / Math.max(0.01, viewport.orthoHeight)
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

        TopologyOverlay {
            editor: viewport.editor
        }

        TransformGizmo {
            id: gizmo
            visible: !!editor && editor.showManipulator && editor.gizmoVisible && (viewport.showAnnotations || !editor.activeAnnotationId)
            editor: viewport.editor
            view3d: overlayView
            camera: overlayCamera
            projectionMode: viewport.projectionMode
            orthoHeight: viewport.orthoHeight
        }
    }

    Rectangle {
        visible: viewport.showHud && (editor ? editor.bonePreviewActive : false)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 58
        height: 28
        width: previewLabel.implicitWidth + 24
        radius: 7
        color: Ui.alpha(Ui.accent, 0.16)
        border.width: 1
        border.color: Ui.alpha(Ui.accent, 0.48)
        z: 30
        Text {
            id: previewLabel
            anchors.centerIn: parent
            text: qsTr("骨骼预览")
            color: Ui.accentBright
            font.family: Ui.fontFamily
            font.pixelSize: 10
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

    Canvas {
        id: multiCutCanvas
        anchors.fill: parent
        z: 30
        visible: viewport.multiCutDrawing || viewport.multiCutPoints.length > 1
        antialiasing: true
        renderStrategy: Canvas.Immediate
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var pts = viewport.multiCutPoints
            if (pts.length < 2)
                return
            ctx.strokeStyle = Ui.info
            ctx.lineWidth = 2
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            ctx.moveTo(pts[0].x, pts[0].y)
            for (var i = 1; i < pts.length; ++i)
                ctx.lineTo(pts[i].x, pts[i].y)
            ctx.stroke()
            ctx.fillStyle = Ui.accentBright
            ctx.beginPath()
            ctx.arc(pts[pts.length - 1].x, pts[pts.length - 1].y, 2.4, 0, Math.PI * 2)
            ctx.fill()
        }
    }

    Canvas {
        id: boneHandleCanvas
        anchors.fill: parent
        z: 31
        visible: viewport.editor && viewport.editor.selectionMode === "bone"
                 && viewport.editor.activeBoneData !== null
                 && viewport.editor.showSkeleton
        antialiasing: true
        renderStrategy: Canvas.Immediate
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var data = viewport._boneControlScreenData()
            if (!data)
                return
            ctx.save()
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            // Subtle guide from pivot to controlled tip.
            ctx.strokeStyle = Ui.alpha(Ui.info, 0.38)
            ctx.lineWidth = 1
            ctx.beginPath()
            ctx.moveTo(data.headX, data.headY)
            ctx.lineTo(data.tailX, data.tailY)
            ctx.stroke()
            // Rotation ring around the joint head.
            ctx.strokeStyle = Ui.alpha(Ui.textMuted, 0.55)
            ctx.lineWidth = 1
            ctx.beginPath()
            ctx.arc(data.headX, data.headY, data.ringRadius, 0, Math.PI * 2)
            ctx.stroke()
            // Head handle.
            ctx.fillStyle = Ui.info
            ctx.strokeStyle = Ui.alpha("#0B1118", 0.85)
            ctx.lineWidth = 1.5
            ctx.beginPath()
            ctx.arc(data.headX, data.headY, 5.2, 0, Math.PI * 2)
            ctx.fill()
            ctx.stroke()
            // Tail / rotation handle at the bone tip.
            ctx.fillStyle = Ui.accent
            ctx.strokeStyle = Ui.alpha("#0B1118", 0.85)
            ctx.beginPath()
            ctx.arc(data.tailX, data.tailY, 4.8, 0, Math.PI * 2)
            ctx.fill()
            ctx.stroke()
            // Dedicated screen-plane rotation handle.
            ctx.fillStyle = Ui.textSecondary
            ctx.strokeStyle = Ui.alpha("#0B1118", 0.9)
            ctx.beginPath()
            ctx.arc(data.ringX, data.ringY, 3.6, 0, Math.PI * 2)
            ctx.fill()
            ctx.stroke()
            ctx.restore()
        }
    }

    Connections {
        target: viewport
        function onProjectionModeChanged() { boneHandleCanvas.requestPaint() }
    }

    Connections {
        target: viewport.editor
        enabled: viewport.editor !== null
        function onSkeletonChanged() { boneHandleCanvas.requestPaint() }
        function onActiveBoneIdChanged() { boneHandleCanvas.requestPaint() }
        function onSelectionModeChanged() { boneHandleCanvas.requestPaint() }
        function onShowSkeletonChanged() { boneHandleCanvas.requestPaint() }
        function onCameraYawChanged() { boneHandleCanvas.requestPaint() }
        function onCameraPitchChanged() { boneHandleCanvas.requestPaint() }
        function onCameraDistanceChanged() { boneHandleCanvas.requestPaint() }
        function onCameraTargetChanged() { boneHandleCanvas.requestPaint() }
    }

    onMultiCutPointsChanged: multiCutCanvas.requestPaint()

    Connections {
        target: editor
        enabled: editor !== null
        function onActiveTopologyToolChanged() {
            if (editor.activeTopologyTool !== "multicut") {
                viewport.multiCutPoints = []
                viewport.multiCutDrawing = false
                if (viewport.dragMode === "multicut")
                    viewport.dragMode = ""
            }
        }
    }

    AnnotationOverlay {
        id: notes
        editor: viewport.editor
        view: view3d
        visible: viewport.showAnnotations && !!editor && editor.showAnnotations && editor.annotations.length > 0
    }
    Rectangle {
        visible: viewport.showAnnotations && editor && editor.placingAnnotation && interaction.containsMouse && !dragMode
        x: interaction.hoverX - 6; y: interaction.hoverY - 6
        width: 12; height: 12; radius: 6
        color: Ui.alpha(Ui.accent, 0.3); border.color: Ui.accent
    }

    function placeNote(x, y) {
        var hit = view3d.pick(x, y)
        var name = hit.objectHit ? hit.objectHit.objectName : ""
        editor.placingAnnotation = false
        if (name.indexOf("mesh:") === 0) {
            var p = hit.scenePosition
            var n = hit.sceneNormal
            var normal = n && [n.x, n.y, n.z]
            if (!Notes.triple(normal) || !M.lengthSquared(normal)) normal = null
            editor.annotationRequested(editor.annotationDraft([p.x, p.y, p.z], name.slice(5), normal))
            return
        }
        var t = editor.cameraTarget
        var center = _viewRay(width / 2, height / 2)
        var point = center && _rayPlanePoint(_viewRay(x, y), [t.x, t.y, t.z], center.dir)
        if (point) editor.annotationRequested(editor.annotationDraft(point))
    }

    MenuPopup {
        id: displayMenu
        target: displayButton
        alignRight: true
        items: editor ? [
            {id:"showGrid", label:qsTr("地面网格"), checked:editor.showGrid},
            {id:"wireframeOverlay", label:qsTr("线框叠加"), checked:editor.wireframeOverlay},
            {id:"showSkeleton", label:qsTr("骨架"), checked:editor.showSkeleton},
            {id:"showAnnotations", label:qsTr("注记"), checked:editor.showAnnotations},
            {id:"pickAnnotations", label:qsTr("允许拾取注记"), checked:editor.pickAnnotations},
            {id:"showManipulator", label:qsTr("变换操纵器"), checked:editor.showManipulator},
            {id:"showAxes", label:qsTr("坐标指示器"), checked:editor.showAxes}
        ] : []
        onTriggered: function(id) { editor[id] = !editor[id] }
    }

    MenuPopup {
        id: contextMenu
        target: interaction
        property var point: null
        items: {
            var menu = []
            if (!editor) return menu
            var mode = editor.selectionMode
            var count = mode === "vertex" ? editor.selectedVertices.length
                      : mode === "edge" ? editor.selectedEdges.length
                      : mode === "face" ? editor.selectedFaces.length
                      : mode === "bone" ? (editor.activeBoneId ? 1 : 0)
                      : mode === "annotation" ? 1 : editor.selectedObjectIds.length
            if (mode === "object" && count)
                menu.push({id:"copy",label:qsTr("复制对象"),shortcut:"Ctrl+D"})
            if (!editor.bonePreviewActive && editor.isEditable(editor.activeObjectData)) {
                if (mode === "object" && count === 1 && point)
                    menu.push({id:"origin",label:qsTr("轴心移到此处")})
                if (editor.componentMode && count && !editor.faceCreateActive)
                    menu.push({id:"selectionOrigin",label:qsTr("轴心移到所选组件")})
            }
            if (mode === "annotation")
                menu.push({id:"edit",label:qsTr("编辑注记")})
            if (mode === "vertex" && count > 1)
                menu.push({id:"merge",label:qsTr("合并顶点"),shortcut:"M"})
            if (count && (mode === "edge" || mode === "face"))
                menu.push({id:"extrude",label:qsTr("挤出所选"),shortcut:"Ctrl+E"},
                          {id:"vertex",label:qsTr("转换为顶点选择")})
            if (count && (mode === "face" || mode === "vertex"))
                menu.push({id:"edge",label:qsTr("转换为边选择")})
            if (count) menu.push({id:"focus",label:qsTr("聚焦"),shortcut:"F"})
            menu.push({id:"note",label:qsTr("添加注记"),icon:"annotation"})
            if (count) menu.push({id:"delete",label:qsTr("删除"),danger:true,shortcut:"Del"})
            return menu
        }
        onTriggered: function(id) {
            if (id === "copy") editor.duplicateSelectedObjects()
            else if (id === "origin") editor.setObjectOrigin(editor.activeObjectId,point)
            else if (id === "selectionOrigin") editor.originToComponents()
            else if (id === "edit") editor.annotationRequested(editor.annotation(editor.activeAnnotationId))
            else if (id === "merge") editor.mergeSelectedVertices()
            else if (id === "extrude") editor.extrudeSelectedComponents()
            else if (id === "vertex" || id === "edge") editor.convertSelection(id)
            else if (id === "focus") editor.frameSelection()
            else if (id === "note") editor.annotateSelection()
            else if (id === "delete") viewport.deleteRequested()
        }
    }

    onPreviewHitChanged: if (draftCanvas) draftCanvas.requestPaint()
    Canvas {
        id: draftCanvas
        anchors.fill: parent
        visible: viewport.showHud && !!editor && (!!viewport.previewHit || editor.draftPoints.length > 0)
        renderStrategy: Canvas.Immediate
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0,0,width,height)
            var hit = viewport.previewHit
            var pts = hit ? hit.points : editor.draftPoints.map(function(p) { return M.project(overlayView,p) })
            if (!pts.length) return
            ctx.lineWidth = 2
            ctx.strokeStyle = hit ? Ui.info : Ui.accent
            ctx.fillStyle = Ui.alpha(hit ? Ui.info : Ui.accent,0.32)
            ctx.beginPath()
            ctx.moveTo(pts[0].x,pts[0].y)
            for (var i = 1; i < pts.length; ++i) ctx.lineTo(pts[i].x,pts[i].y)
            if (pts.length >= 3) { ctx.closePath(); ctx.fill() }
            ctx.stroke()
            if (!hit || pts.length === 1) {
                ctx.fillStyle = hit ? Ui.info : Ui.accent
                for (var p of pts) {
                    ctx.beginPath()
                    ctx.arc(p.x,p.y,5,0,2*Math.PI)
                    ctx.fill()
                }
            }
            if (hit && hit.lines) {
                ctx.strokeStyle = Ui.accent
                ctx.beginPath()
                for (var line of hit.lines) {
                    ctx.moveTo(line[0].x,line[0].y)
                    ctx.lineTo(line[1].x,line[1].y)
                }
                ctx.stroke()
            }
        }
    }

    function annotationAt(x,y) {
        return editor.pickAnnotations ? notes.hit(x,y) : ""
    }

    ModeWheel {
        id: wheel
        x: pressX
        y: pressY
        dx: dragMode === "context" ? interaction.hoverX - pressX : 0
        dy: dragMode === "context" ? interaction.hoverY - pressY : 0
    }

    MouseArea {
        id: interaction
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        hoverEnabled: true
        property real hoverX: 0
        property real hoverY: 0
        cursorShape: {
            if (editor && (editor.placingAnnotation || editor.placingJoint)) return Qt.CrossCursor
            if (notes.hovered) return Qt.PointingHandCursor
            if (dragMode === "orbit")
                return Qt.ClosedHandCursor
            if (dragMode === "pan")
                return Qt.SizeAllCursor
            if (dragMode === "dolly")
                return Qt.SizeVerCursor
            if (dragMode === "marquee")
                return Qt.CrossCursor
            if (editor && editor.bonePreviewActive
                    && _nearIKHandle(hoverX, hoverY))
                return Qt.SizeAllCursor
            if (editor && editor.selectionMode === "bone"
                    && _boneControlAt(hoverX, hoverY) !== "")
                return Qt.CrossCursor
            if (editor && (editor.loopCutActive || editor.activeTopologyTool !== ""))
                return Qt.CrossCursor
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
            marqueeActive = false
            marqueeStartX = mouse.x
            marqueeStartY = mouse.y
            marqueeEndX = mouse.x
            marqueeEndY = mouse.y
            var alt = (mouse.modifiers & Qt.AltModifier) !== 0
            clearPreview()
            if (!alt && mouse.button === Qt.RightButton) {
                hoverX = pressX
                hoverY = pressY
                dragMode = "context"
                return
            }
            if (!alt && mouse.button === Qt.LeftButton && editor.placingJoint) {
                var joint = constructionPoint(mouse.x,mouse.y)
                if (joint) editor.addBone({head:joint})
                return
            }
            if (!alt && mouse.button === Qt.LeftButton && editor && !editor.activeTopologyTool
                    && (editor.placingAnnotation || annotationAt(mouse.x, mouse.y))) {
                dragMode = "annotation"
                return
            }
            if (editor && editor.bonePreviewActive && editor.ikTargetActive
                    && !alt && mouse.button === Qt.LeftButton
                    && _nearIKHandle(mouse.x, mouse.y)) {
                if (editor.beginIKDrag()) {
                    ikPlanePoint = [editor.ikTargetWorld.x,
                                    editor.ikTargetWorld.y,
                                    editor.ikTargetWorld.z]
                    var startRay = _viewRay(mouse.x, mouse.y)
                    ikPlaneNormal = startRay
                                     ? M.normalize([-startRay.dir[0],
                                                    -startRay.dir[1],
                                                    -startRay.dir[2]])
                                     : [0, 0, 1]
                    dragMode = "ik"
                    gizmo.hoverAxis = ""
                    return
                }
            }
            if (editor && editor.selectionMode === "bone"
                    && !alt && mouse.button === Qt.LeftButton) {
                var boneControl = _boneControlAt(mouse.x, mouse.y)
                if (boneControl !== "" && _beginBoneControlDrag(boneControl, mouse.x, mouse.y))
                    return
            }
            if (editor && editor.activeTopologyTool === "multicut" && !alt
                    && mouse.button === Qt.LeftButton) {
                multiCutPoints = [{ x: mouse.x, y: mouse.y }]
                multiCutDrawing = true
                dragMode = "multicut"
                gizmo.hoverAxis = ""
                return
            }
            if (editor.activeTopologyTool && !alt && mouse.button === Qt.LeftButton) {
                if (editor.activeTopologyTool === "extrude") {
                    var hit = componentHit(mouse.x,mouse.y,"extrude")
                    if (hit && editor.targetMesh(hit.object.id)) {
                        extrudePendingType = hit.type
                        extrudePendingIndex = hit.index
                        dragMode = "extrudePending"
                    }
                } else dragMode = "click"
                gizmo.hoverAxis = ""
                return
            }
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
            notes.hovered = dragMode || editor.activeTopologyTool ? "" : annotationAt(mouse.x, mouse.y)
            hoverX = mouse.x
            hoverY = mouse.y
            var dx = mouse.x - lastX
            var dy = mouse.y - lastY
            if (boneDragMode !== "") {
                _updateBoneControlDrag(mouse.x, mouse.y)
                lastX = mouse.x
                lastY = mouse.y
                return
            }
            if (dragMode === "multicut") {
                var trail = multiCutPoints
                var lastPoint = trail.length > 0 ? trail[trail.length - 1] : null
                if (!lastPoint
                        || Math.abs(lastPoint.x - mouse.x) + Math.abs(lastPoint.y - mouse.y) > 1.5) {
                    trail = trail.concat([{ x: mouse.x, y: mouse.y }])
                    multiCutPoints = trail
                }
                lastX = mouse.x
                lastY = mouse.y
                return
            }
            if (dragMode === "extrudePending") {
                var moved = Math.sqrt((mouse.x - pressX) * (mouse.x - pressX)
                                      + (mouse.y - pressY) * (mouse.y - pressY))
                if ((mouse.buttons & Qt.LeftButton) && moved > 3) {
                    if (editor.beginExtrudeDrag(extrudePendingType, extrudePendingIndex)) {
                        dragMode = "extrude"
                        editor.updateExtrudeDrag(extrudeDistanceFromMouse(mouse.x, mouse.y))
                    } else {
                        dragMode = ""
                    }
                }
                lastX = mouse.x
                lastY = mouse.y
                return
            }
            if (dragMode === "extrude") {
                editor.updateExtrudeDrag(extrudeDistanceFromMouse(mouse.x, mouse.y))
                lastX = mouse.x
                lastY = mouse.y
                return
            }
            if (dragMode === "context") return
            if (!dragMode) {
                gizmo.updateHover(mouse.x,mouse.y)
                updatePreview(mouse.x,mouse.y)
                return
            }
            if (dragMode === "orbit") {
                editor.orbitCamera(dx, dy)
            } else if (dragMode === "pan") {
                editor.panCamera(dx, dy, height)
            } else if (dragMode === "dolly") {
                editor.dollyCamera(dy)
            } else if (dragMode === "ik") {
                var ray = _viewRay(mouse.x, mouse.y)
                var point = _rayPlanePoint(ray, ikPlanePoint, ikPlaneNormal)
                if (point)
                    editor.moveIKTarget(point)
            } else if (dragMode === "gizmo") {
                gizmo.dragTo(mouse.x, mouse.y)
            } else if (dragMode === "click") {
                var moved = Math.sqrt((mouse.x - pressX) * (mouse.x - pressX)
                                      + (mouse.y - pressY) * (mouse.y - pressY))
                if ((mouse.buttons & Qt.LeftButton) && moved > 4
                        && editor && !editor.faceCreateActive && !editor.loopCutActive
                        && editor.activeTopologyTool === "") {
                    dragMode = "marquee"
                    marqueeActive = true
                    marqueeEndX = Math.max(0, Math.min(width, mouse.x))
                    marqueeEndY = Math.max(0, Math.min(height, mouse.y))
                } else {
                    gizmo.updateHover(mouse.x, mouse.y)
                }
            } else if (dragMode === "marquee") {
                marqueeEndX = Math.max(0, Math.min(width, mouse.x))
                marqueeEndY = Math.max(0, Math.min(height, mouse.y))
            } else {
                gizmo.updateHover(mouse.x, mouse.y)
            }
            lastX = mouse.x
            lastY = mouse.y
        }

        onReleased: function(mouse) {
            if (dragMode === "context") {
                var mode = wheel.choice
                dragMode = ""
                if (mode === "annotation") editor.armPlacement(mode)
                else if (mode) editor.setSelectionMode(mode)
                else if (editor.activeTopologyTool) editor.deactivateTopologyTool()
                else {
                    var pick = view3d.pick(mouse.x,mouse.y)
                    var p = pick.scenePosition
                    contextMenu.point = pick.objectHit ? [p.x,p.y,p.z] : constructionPoint(mouse.x,mouse.y)
                    contextMenu.x = mouse.x
                    contextMenu.y = mouse.y
                    contextMenu.open()
                }
                return
            }
            if (dragMode === "annotation") {
                dragMode = ""
                if (editor.placingAnnotation) placeNote(mouse.x, mouse.y)
                else editor.selectAnnotation(annotationAt(mouse.x, mouse.y))
                return
            }
            if (boneDragMode !== "") {
                _endBoneControlDrag()
                dragMode = ""
                return
            }
            if (dragMode === "multicut") {
                var stroke = multiCutPoints
                multiCutPoints = []
                multiCutDrawing = false
                if (stroke.length >= 2 && editor)
                    editor.applyFreeformCut(stroke, _multiCutProjectorFor)
                dragMode = ""
            } else if (dragMode === "extrude") {
                editor.endExtrudeDrag(true)
                dragMode = ""
            } else if (dragMode === "extrudePending") {
                dragMode = ""
            } else if (dragMode === "ik") {
                if (editor)
                    editor.endIKDrag()
                dragMode = ""
            } else if (dragMode === "gizmo") {
                gizmo.endDrag()
            } else if (dragMode === "marquee") {
                marqueeEndX = Math.max(0, Math.min(width, mouse.x))
                marqueeEndY = Math.max(0, Math.min(height, mouse.y))
                applyMarqueeSelection()
                marqueeActive = false
            } else if (dragMode === "click") {
                var moved = Math.sqrt((mouse.x - pressX) * (mouse.x - pressX)
                                      + (mouse.y - pressY) * (mouse.y - pressY))
                if (moved < 5) {
                    handleClick(mouse.x, mouse.y, pressModifiers)
                }
            }
            dragMode = ""
        }

        onDoubleClicked: function(mouse) {
            if (mouse.button !== Qt.LeftButton) return
            var id = annotationAt(mouse.x, mouse.y)
            if (id && !(mouse.modifiers & Qt.AltModifier)) {
                dragMode = ""
                editor.selectAnnotation(id)
                editor.annotationRequested(editor.annotation(id))
            } else if (!(mouse.modifiers & Qt.AltModifier))
                editor.frameSelection()
        }

        onWheel: function(wheel) {
            editor.zoomCamera(wheel.angleDelta.y / 120)
            wheel.accepted = true
        }

        onCanceled: viewport.cancelGesture()
        onExited: {
            clearPreview()
            notes.hovered = ""
            gizmo.hoverAxis = ""
        }
    }

    // ------------------------------------------------------------------
    // Selection / mode readout

    Rectangle {
        visible: viewport.showHud && viewport.width >= 640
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
                      : editor.selectionMode === "edge" ? "edge"
                      : editor.selectionMode === "face" ? "face"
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
        visible: viewport.showHud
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
                tooltip: qsTr("着色方式 (4 / 5 / 6)")
                buttonSize: 30
                iconSize: 16
                onClicked: shadingMenu.open()
            }
            IconButton {
                id: displayButton
                icon: "eye"
                tooltip: qsTr("显示选项")
                buttonSize: 30
                iconSize: 16
                onClicked: displayMenu.open()
            }
            IconButton {
                icon: "frame"
                tooltip: qsTr("聚焦选中 (F)")
                buttonSize: 30
                iconSize: 16
                onClicked: editor.frameSelection()
            }
            IconButton {
                id: layoutButton
                icon: "grid"
                tooltip: qsTr("视图布局")
                active: viewport.layoutMode !== "single"
                buttonSize: 30
                iconSize: 16
                onClicked: layoutMenu.open()
            }
            IconButton {
                icon: "frame"
                tooltip: viewport.projectionMode === "orthographic"
                         ? qsTr("平行投影（点击切换透视）")
                         : qsTr("透视投影（点击切换平行）")
                active: viewport.projectionMode === "orthographic"
                buttonSize: 30
                iconSize: 16
                onClicked: viewport.projectionMode =
                           viewport.projectionMode === "orthographic"
                           ? "perspective" : "orthographic"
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
        id: layoutMenu
        target: layoutButton
        alignRight: true
        header: qsTr("视图布局")
        menuWidth: 238
        items: [
            { id: "single", label: qsTr("单视图"), icon: "cube",
              checked: viewport.layoutMode === "single" },
            { id: "dual", label: qsTr("双视图 · 前视 + 透视"), icon: "grid",
              checked: viewport.layoutMode === "dual" },
            { id: "quad", label: qsTr("四视图 · 前 / 顶 / 侧 + 透视"), icon: "grid",
              checked: viewport.layoutMode === "quad" },
            { separator: true },
            { id: "uv", label: qsTr("UV 编辑 · 透视 + UV"), icon: "material",
              checked: viewport.layoutMode === "uv" }
        ]
        onTriggered: function(id) { viewport.layoutRequested(id) }
    }

    MenuPopup {
        id: shadingMenu
        target: shadingButton
        alignRight: true
        header: qsTr("着色")
        items: [
            { id: "material", label: qsTr("材质预览"), icon: "material",
              shortcut: "6", checked: editor.shadingMode === "material" },
            { id: "solid", label: qsTr("实体"), icon: "cube",
              shortcut: "5", checked: editor.shadingMode === "solid" },
            { id: "wireframe", label: qsTr("线框"), icon: "wireframe",
              shortcut: "4", checked: editor.shadingMode === "wireframe" }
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
            { id: "frameAll", label: qsTr("显示全部"), icon: "frame" },
            { separator: true },
            { id: "projectionPerspective", label: qsTr("透视投影"),
              checked: viewport.projectionMode === "perspective" },
            { id: "projectionOrthographic", label: qsTr("平行投影"),
              checked: viewport.projectionMode === "orthographic" }
        ]
        onTriggered: function(id) {
            if (id === "focus")
                editor.frameSelection()
            else if (id === "frameAll")
                editor.frameAll()
            else if (id === "projectionPerspective")
                viewport.projectionMode = "perspective"
            else if (id === "projectionOrthographic")
                viewport.projectionMode = "orthographic"
            else
                editor.setCameraPreset(id)
        }
    }

    // ------------------------------------------------------------------
    // Bottom readouts

    Item {
        visible: viewport.showHud
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.bottomMargin: 15
        width: 74
        height: 74
        AxisIndicator { visible: !!viewport.editor && viewport.editor.showAxes; anchors.fill: parent; editor: viewport.editor }
    }

    Rectangle {
        visible: viewport.showHud && viewport.width >= 640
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

    // Marquee selection overlay
    Rectangle {
        visible: viewport.showHud && viewport.marqueeActive
        x: Math.min(viewport.marqueeStartX, viewport.marqueeEndX)
        y: Math.min(viewport.marqueeStartY, viewport.marqueeEndY)
        width: Math.abs(viewport.marqueeEndX - viewport.marqueeStartX)
        height: Math.abs(viewport.marqueeEndY - viewport.marqueeStartY)
        color: Ui.alpha(Ui.accent, 0.07)
        border.width: 1
        border.color: Ui.accentBright
        z: 30
    }

    // ------------------------------------------------------------------
    // Startup welcome. After it is dismissed the viewport stays clean; the
    // outliner and inspector provide the normal empty-state affordances.

    WelcomeOverlay {
        anchors.fill: parent
        active: viewport.showHud && viewport.welcomeActive && editor.objectCount === 0
        onStartBlank: viewport.welcomeDismissed()
        onOpenExample: viewport.welcomeExampleRequested()
        onOpenProject: viewport.welcomeOpenRequested()
    }

}
