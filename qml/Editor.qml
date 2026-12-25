import QtQuick
import "js/identity.js" as Identity
import "js/diorama.js" as Diorama
import "js/annotations.js" as Notes
import "js/math3d.js" as M
import "js/mesh.js" as Mesh
import "js/skin.js" as Skin
import "js/materials.js" as Materials
import "js/fileformats.js" as FileFormats

// Editor is Mimic's document + interaction model. It intentionally lives in
// QML: the C++ side only owns render buffers, file IO and the MCP transport.
Item {
    id: editor
    visible: false
    width: 0
    height: 0

    // -----------------------------------------------------------------
    // Document state

    // Annotation records are replaced, never mutated. Editor API uses world coordinates.
    property var annotations: []
    property double nextAnnotationSerial: 1
    property var hiddenAnnotations: ({})
    property string selectedAnnotation: ""
    readonly property string activeAnnotationId: selectionMode === "annotation" ? selectedAnnotation : ""
    property bool placingAnnotation: false
    signal annotationRequested(var draft)
    signal annotationMoved(string id)

    function annotation(id) {
        for (var a of annotations)
            if (a.id === id) return Notes.world(editor, a)
        return null
    }

    function annotationDraft(point, objectId, normal) {
        return { id: "", origin: "user", author: qsTr("用户"), content: "", reply: "",
                 objectId: objectId || "", position: point, normal: normal || null,
                 type: "point", read: null, resolution: null }
    }

    function annotateSelection() {
        var p = [cameraTarget.x, cameraTarget.y, cameraTarget.z]
        if (activeAnnotationId) p = annotation(activeAnnotationId).position
        else if (activeObjectData || selectionMode === "bone") {
            var points = _selectionWorldPoints()
            if (points.length) {
                p = [0, 0, 0]
                for (var point of points) p = M.add(p, point)
                p = M.mul(p, 1 / points.length)
            }
        }
        annotationRequested(annotationDraft(p, selectionMode !== "bone" &&
                            selectedObjectIds.length === 1 ? activeObjectId : ""))
    }

    function selectAnnotation(id) {
        if (!annotation(id)) return
        if (bonePreviewActive) exitBonePreview()
        placingJoint = false
        placingAnnotation = false
        selectedAnnotation = id
        selectionMode = "annotation"
        activeTopologyTool = ""
        loopCutActive = faceCreateActive = false
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        if (transformTool !== "select") transformTool = "move"
        _setSelectedObjectIds([])
    }

    function saveAnnotation(draft, selectAfter) {
        var a = Object.assign({}, draft)
        var old = a.id ? annotation(a.id) : null
        if (a.id && !old) throw new Error(qsTr("注记不存在"))
        if (!old) a.id = "ann-" + nextAnnotationSerial
        if (old && old.content !== a.content) a.read = a.resolution = null
        var record = Notes.local(editor, a)
        if (old && JSON.stringify(old) === JSON.stringify(a)) {
            if (selectAfter) selectAnnotation(a.id)
            return old
        }
        performEdit(old ? qsTr("编辑注记") : qsTr("添加注记"), function() {
            if (!old) nextAnnotationSerial++
            annotations = old ? annotations.map(function(n) { return n.id === a.id ? record : n })
                              : annotations.concat([record])
            if (selectAfter) selectAnnotation(a.id)
            else _refreshInteraction()
        })
        return annotation(a.id)
    }

    function deleteAnnotations(ids) {
        var kept = annotations.filter(function(a) { return ids.indexOf(a.id) < 0 })
        if (kept.length === annotations.length) return
        performEdit(qsTr("删除注记"), function() {
            if (ids.indexOf(selectedAnnotation) >= 0 && previewPreviousSelectionMode === "annotation")
                previewPreviousSelectionMode = "object"
            if (ids.indexOf(activeAnnotationId) >= 0) clearSelection()
            annotations = kept
        })
    }

    function setAnnotationsVisible(ids, show) {
        var hidden = Object.assign({}, hiddenAnnotations)
        for (var id of ids) hidden[id] = !show
        hiddenAnnotations = hidden
        _refreshInteraction()
    }

    function detachAnnotations(removed) {
        annotations = annotations.map(function(a) {
            if (!removed[a.objectId]) return a
            var detached = Notes.world(editor, a)
            detached.objectId = ""
            delete detached.status
            return detached
        })
    }

    property var objects: []
    property var objectById: ({})
    property var objectCollapsedIds: ({})
    property var selectedObjectIds: []
    property string activeObjectId: ""
    property var activeObjectData: null
    property alias objectList: objectModel
    readonly property int objectCount: objects.length

    property var bones: []
    property var boneById: ({})
    property string activeBoneId: ""
    property bool bonePreviewActive: false
    property var previewBoneState: ({})
    property var previewRestLocal: ({})
    property vector3d ikTargetWorld: Qt.vector3d(0, 0, 0)
    property bool ikTargetActive: false
    property bool ikDragging: false
    // Preview controls are specific to the current effector, not rig data.
    property string ikRootId: ""
    property string ikBendAxis: ""
    onActiveBoneIdChanged: {
        ikRootId = ""
        ikBendAxis = ""
    }
    property string previewPreviousSelectionMode: "object"
    property string previewPreviousTransformTool: "move"
    property var activeBoneData: null
    property alias boneList: boneModel
    readonly property int boneCount: bones.length
    property var selectedVertices: []
    property var selectedEdges: []      // indices into mesh.edges / 2
    property var selectedFaces: []      // indices into mesh.faces
    property bool faceCreateActive: false
    property bool loopCutActive: false
    property string activeTopologyTool: ""
    property real loopCutOffset: 0.5
    property int loopCutSeedA: -1
    property int loopCutSeedB: -1
    property var loopCutStart: [0, 0, 0]
    property var loopCutEnd: [0, 0, 0]
    property var loopCutPreviewSegments: []
    property int loopCutApplied: 0
    property bool extrudeDragActive: false
    property string extrudeDragType: ""
    property string extrudeDragObjectId: ""
    property var extrudeDragTopVertices: []
    property var extrudeDragBasePositions: []
    property var extrudeDragNormal: [0, 1, 0]
    property var extrudeDragPivot: [0, 0, 0]
    property real extrudeDragBaseDistance: 0.001
    property real extrudeDragDistance: 0.001
    property var vertexPointData: []
    property var boneVisuals: []

    property string sceneUuid: Identity.uuid()
    property string sceneName: qsTr("未命名场景")
    property string filePath: ""
    property bool dirty: false
    property string lastError: ""

    // -----------------------------------------------------------------
    // Interaction state

    property string selectionMode: "object" // object | vertex | edge | face | bone
    property string lastComponentMode: "vertex"
    property string transformTool: "select"   // select | move | rotate | scale
    property string shadingMode: "material" // material | solid | wireframe

    property bool showAnnotations: true
    property bool pickAnnotations: true
    property bool localAxes: false
    readonly property var axisRotation: {
        dataRevision
        if (localAxes && activeObjectData && selectionMode !== "bone")
            return objectWorldTransform(activeObjectData).quaternion
        return M.quatIdentity()
    }

    function scaleOffset(offset, factors) {
        if (!localAxes) return M.hadamard(offset, factors)
        var local = M.quatRotate(M.quatConjugate(axisRotation), offset)
        return M.quatRotate(axisRotation, M.hadamard(local, factors))
    }

    property bool fixedCutOffset: false
    property real cutFraction: 0.5
    property bool centerPivot: false
    onCenterPivotChanged: _refreshInteraction()
    property bool showManipulator: true
    property string hoveredBoneId: ""
    property bool showAxes: true
    property string hoveredObjectId: ""
    property bool placingJoint: false
    property var draftPoints: []
    readonly property bool componentMode: ["vertex", "edge", "face"].indexOf(selectionMode) >= 0
    readonly property string currentTool: placingJoint ? "joint" : placingAnnotation ? "annotation"
                                          : activeTopologyTool || transformTool
    onActiveTopologyToolChanged: if (activeTopologyTool !== "face") draftPoints = []
    onPlacingAnnotationChanged: if (placingAnnotation) placingJoint = false
    property bool showGrid: true
    property bool showSkeleton: true
    property bool wireframeOverlay: true
    property bool snapEnabled: false
    property real snapTranslate: 0.25
    property real snapRotate: 15
    property real snapScale: 0.1

    property vector3d gizmoPivot: Qt.vector3d(0, 0, 0)
    property bool gizmoVisible: false
    property int dataRevision: 0
    property int skeletonRevision: 0
    property int overlayRevision: 0
    property int selectionRevision: 0
    readonly property bool canGroupSelection: {
        dataRevision
        selectionRevision
        return _topLevelObjectSelection(selectedObjectIds).length >= 2
    }
    readonly property bool canUngroupSelection: {
        dataRevision
        selectionRevision
        return _selectedGroupIds(selectedObjectIds).length > 0
    }

    // -----------------------------------------------------------------
    // Camera and render settings

    property vector3d cameraTarget: Qt.vector3d(0, 1.05, 0)
    property real cameraYaw: 33
    property real cameraPitch: 17
    property real cameraDistance: 6.4
    property real cameraFov: 38
    property real viewportAspect: 1.7

    property color backgroundColor: "#15191F"
    property real exposure: 1.0
    property real keyLightIntensity: 1.25
    property bool shadows: true
    property bool ambientOcclusion: true

    // -----------------------------------------------------------------
    // Topology tool modes

    function topologyToolLabel(tool) {
        if (tool === "split") return qsTr("添加顶点")
        if (tool === "extrude") return qsTr("挤出")
        if (tool === "loopcut") return qsTr("环切")
        if (tool === "face") return qsTr("生成面")
        if (tool === "multicut") return qsTr("多切割")
        return ""
    }

    function topologyToolHint(tool) {
        if (tool === "split") return qsTr("点击边插入顶点")
        if (tool === "extrude") return qsTr("拖动面或边挤出")
        if (tool === "loopcut") return qsTr("悬停边预览")
        if (tool === "face") return qsTr("点选顶点")
        if (tool === "multicut") return qsTr("拖动画线切割")
        return ""
    }

    function setTopologyTool(tool) {
        placingJoint = false
        placingAnnotation = false
        if (tool !== "" && tool !== "split" && tool !== "extrude"
                && tool !== "loopcut" && tool !== "face" && tool !== "multicut")
            return
        if (activeTopologyTool === tool) {
            deactivateTopologyTool()
            return
        }
        if (extrudeDragActive)
            endExtrudeDrag(true)
        if (loopCutActive)
            endLoopCut()
        if (faceCreateActive)
            cancelFaceCreation()
        activeTopologyTool = ""
        if (tool === "")
            return
        // Topology tools are mutually exclusive with move/rotate/scale. The
        // tool can be armed without an object; selecting an object later
        // activates its editing flow without dropping the tool.
        if (transformTool !== "select") {
            transformTool = "select"
            toolChanged()
        }
        activeTopologyTool = tool
        if (selectionMode === "annotation" || selectionMode === "bone")
            setSelectionMode("object", true)
        if (tool === "loopcut")
            loopCutApplied = 0
        var object = activeEditableObject()
        if (tool === "face" && object) {
            if (!beginFaceCreation(true)) {
                activeTopologyTool = ""
                _refreshInteraction()
                selectionChanged()
                return
            }
        }
        _refreshInteraction()
        selectionChanged()
        if (!object && tool === "face")
            notify(qsTr("点击空白处绘制新面，或点击网格开始编辑"), "info")
        else if (!object)
            notify(topologyToolLabel(tool) + qsTr("工具已启用；切换或选择一个网格对象即可开始"), "info")
        else
            notify(topologyToolLabel(tool) + qsTr("工具：") + topologyToolHint(tool), "info")
    }

    function deactivateTopologyTool() {
        if (extrudeDragActive)
            endExtrudeDrag(false)
        if (loopCutActive)
            endLoopCut()
        if (faceCreateActive)
            cancelFaceCreation()
        activeTopologyTool = ""
        _refreshInteraction()
        selectionChanged()
    }

    function splitEdgeAt(edgeIndex) {
        var object = activeEditableObject()
        if (!object || edgeIndex < 0
                || edgeIndex * 2 + 1 >= object.mesh.edges.length)
            return false
        if (selectionMode !== "edge")
            setSelectionMode("edge", true)
        if (selectionMode !== "edge")
            return false
        selectedEdges = [edgeIndex]
        selectedVertices = []
        selectedFaces = []
        selectionRevision++
        _refreshInteraction()
        return splitSelectedEdges()
    }

    function beginExtrudeDrag(type, index) {
        if (extrudeDragActive)
            endExtrudeDrag(true)
        var object = activeEditableObject()
        if (!object || (type !== "face" && type !== "edge"))
            return false
        var mesh = object.mesh
        var pair = null
        if (type === "face") {
            if (index < 0 || index >= mesh.faces.length)
                return false
        } else {
            if (index < 0 || index * 2 + 1 >= mesh.edges.length)
                return false
            pair = [mesh.edges[index * 2], mesh.edges[index * 2 + 1]]
        }
        var baseDistance = 0.001
        var probe = Mesh.clone(mesh)
        var probeResult = type === "face"
                          ? Mesh.extrudeFaces(probe, [index], baseDistance)
                          : Mesh.extrudeEdges(probe, [pair], baseDistance)
        if (!probeResult)
            return false
        beginUserEdit(qsTr("挤出"))
        var result = type === "face"
                     ? Mesh.extrudeFaces(mesh, [index], baseDistance)
                     : Mesh.extrudeEdges(mesh, [pair], baseDistance)
        if (!result) {
            endUserEdit(false)
            return false
        }
        var topIds = []
        var seen = Object.create(null)
        function addTop(id) {
            if (!seen[id]) {
                seen[id] = true
                topIds.push(id)
            }
        }
        if (type === "face") {
            for (var f = 0; f < result.newFaces.length; ++f) {
                var face = mesh.faces[result.newFaces[f]]
                if (!face)
                    continue
                for (var v = 0; v < face.length; ++v)
                    addTop(face[v])
            }
            selectionMode = "face"
            selectedFaces = result.newFaces.slice()
            selectedEdges = []
            selectedVertices = []
        } else {
            for (var e = 0; e < result.newEdges.length; ++e) {
                var at = result.newEdges[e] * 2
                if (at + 1 < mesh.edges.length) {
                    addTop(mesh.edges[at])
                    addTop(mesh.edges[at + 1])
                }
            }
            selectionMode = "edge"
            selectedEdges = result.newEdges.slice()
            selectedFaces = []
            selectedVertices = []
        }
        var bases = []
        var pivot = [0, 0, 0]
        for (var t = 0; t < topIds.length; ++t) {
            var p = Mesh.uniqueVertexPosition(mesh, topIds[t])
            bases.push(p.slice())
            pivot[0] += p[0]
            pivot[1] += p[1]
            pivot[2] += p[2]
        }
        if (topIds.length === 0) {
            endUserEdit(false)
            return false
        }
        pivot[0] /= topIds.length
        pivot[1] /= topIds.length
        pivot[2] /= topIds.length
        extrudeDragActive = true
        extrudeDragType = type
        extrudeDragObjectId = object.id
        extrudeDragTopVertices = topIds
        extrudeDragBasePositions = bases
        extrudeDragNormal = result.direction.slice()
        extrudeDragPivot = pivot
        extrudeDragBaseDistance = baseDistance
        extrudeDragDistance = baseDistance
        selectionRevision++
        _touchObject(object, "mesh")
        selectionChanged()
        return true
    }

    function updateExtrudeDrag(distance) {
        if (!extrudeDragActive)
            return false
        var object = objectById[extrudeDragObjectId]
        if (!object || object.locked || (object.skin && object.skin.enabled))
            return false
        var target = Math.max(0.0005, distance)
        var delta = target - extrudeDragBaseDistance
        var updates = []
        for (var i = 0; i < extrudeDragTopVertices.length; ++i) {
            var base = extrudeDragBasePositions[i]
            updates.push({
                index: extrudeDragTopVertices[i],
                position: [base[0] + extrudeDragNormal[0] * delta,
                           base[1] + extrudeDragNormal[1] * delta,
                           base[2] + extrudeDragNormal[2] * delta]
            })
        }
        extrudeDragDistance = target
        _writeUniquePositions(object, updates)
        return true
    }

    function _clearExtrudeDragState() {
        extrudeDragActive = false
        extrudeDragType = ""
        extrudeDragObjectId = ""
        extrudeDragTopVertices = []
        extrudeDragBasePositions = []
        extrudeDragNormal = [0, 1, 0]
        extrudeDragPivot = [0, 0, 0]
        extrudeDragBaseDistance = 0.001
        extrudeDragDistance = 0.001
    }

    function endExtrudeDrag(commit) {
        if (!extrudeDragActive)
            return false
        var wasTransaction = transactionActive
        var type = extrudeDragType
        var count = type === "face" ? selectedFaces.length : selectedEdges.length
        _clearExtrudeDragState()
        if (commit === false) {
            if (wasTransaction) {
                endUserEdit(false)
            }
            selectionChanged()
            return false
        }
        if (wasTransaction)
            endUserEdit()
        _refreshInteraction()
        selectionChanged()
        notify(type === "face"
               ? qsTr("已挤出 %1 个面").arg(count)
               : qsTr("已挤出 %1 条边").arg(count), "success")
        return true
    }

    function applyFreeformCut(screenPoints, projectorForObject) {
        if (!screenPoints || screenPoints.length < 2
                || typeof projectorForObject !== "function")
            return false
        if (Mesh.polylineSelfIntersects && Mesh.polylineSelfIntersects(screenPoints)) {
            notify(qsTr("多切割曲线自交或打结，无法形成单一连续切缝；请画一条不自交的连续曲线"),
                   "warning")
            return false
        }
        var candidates = topologyCandidateObjects()
        if (candidates.length === 0) {
            notify(qsTr("没有可切割的网格对象"), "info")
            return false
        }
        function projectorFor(object) {
            return function(local) { return projectorForObject(object, local) }
        }
        var jobs = []
        for (var c = 0; c < candidates.length; ++c) {
            var candidate = candidates[c]
            var project = projectorFor(candidate)
            var preview = null
            try {
                preview = Mesh.freeformCut(Mesh.clone(candidate.mesh), screenPoints, project)
            } catch (error) {
                preview = null
            }
            if (preview)
                jobs.push({ object: candidate, project: project })
        }
        if (jobs.length === 0) {
            notify(qsTr("曲线没有形成有效切缝：需要贯穿对象外边界，且每个面恰好有两个交点"), "warning")
            return false
        }
        var cutObjects = 0
        var cutFaces = 0
        var lastObject = null
        var lastEdges = []
        performEdit(qsTr("多切割"), function() {
            for (var j = 0; j < jobs.length; ++j) {
                var job = jobs[j]
                var result = null
                try {
                    result = Mesh.freeformCut(job.object.mesh, screenPoints, job.project)
                } catch (error) {
                    result = null
                }
                if (!result)
                    continue
                _touchObject(job.object, "mesh")
                cutObjects++
                cutFaces += result.cutFaces
                lastObject = job.object
                lastEdges = result.selectedEdges.slice()
            }
            if (!lastObject)
                return
            _setActiveObject(lastObject.id)
            selectionMode = "edge"
            selectedVertices = []
            selectedFaces = []
            selectedEdges = lastEdges
            selectionRevision++
            _refreshInteraction()
            selectionChanged()
        })
        if (!lastObject) {
            notify(qsTr("无法完成多切割"), "warning")
            return false
        }
        notify(qsTr("已沿曲线切割 %1 个对象、%2 个面")
               .arg(cutObjects).arg(cutFaces), "success")
        return true
    }

    // -----------------------------------------------------------------
    // History

    property var undoStack: []
    property var redoStack: []
    property bool transactionActive: false
    property var transactionLabel: ""
    readonly property string undoLabel: undoStack.length > 0
                                           ? undoStack[undoStack.length - 1].label : ""
    readonly property string redoLabel: redoStack.length > 0
                                           ? redoStack[redoStack.length - 1].label : ""

    property var idCursors: Object.create(null)
    property var materials: []
    property var materialById: ({})
    property string activeMaterialId: ""
    property string dragMaterialId: ""
    property string materialDropTarget: ""

    ListModel { id: objectModel }
    ListModel { id: boneModel }

    // -----------------------------------------------------------------
    // Small utilities

    function cloneMaterial(material) {
        return Materials.clone(material || {})
    }

    function cloneMaterialEntry(material) {
        var copy = Materials.clone(material || {})
        copy.uuid = material && material.uuid
        copy.id = material && material.id ? material.id : ""
        copy.name = material && material.name ? material.name : ""
        return copy
    }

    function _rebuildMaterialMap() {
        var map = Object.create(null)
        for (var i = 0; i < materials.length; ++i)
            map[materials[i].id] = materials[i]
        materialById = map
    }

    function _materialSignature(material) {
        var m = Materials.clone(material || {})
        return [m.shader, m.shadowTint, m.threshold, m.softness, m.rim,
                m.color || "#C48D68", m.roughness === undefined ? 0.55 : m.roughness,
                m.metalness === undefined ? 0 : m.metalness,
                m.opacity === undefined ? 1 : m.opacity,
                m.emissive === undefined ? 0 : m.emissive,
                m.emissiveColor || "#000000", m.texture || "",
                m.preset || ""].join("|")
    }

    function uniqueMaterialName(base) {
        var wanted = (base || qsTr("材质")).trim()
        if (wanted === "")
            wanted = qsTr("材质")
        var taken = Object.create(null)
        for (var i = 0; i < materials.length; ++i)
            taken[materials[i].name] = true
        if (!taken[wanted])
            return wanted
        var n = 2
        while (taken[wanted + " " + n])
            ++n
        return wanted + " " + n
    }

    function _materialNameForPayload(payload) {
        if (payload && payload.name)
            return payload.name
        if (payload && payload.preset) {
            var preset = Materials.byId(payload.preset)
            if (preset)
                return preset.name
        }
        return materials.length > 0 ? qsTr("材质 %1").arg(materials.length + 1) : qsTr("材质")
    }

    function _addMaterialEntry(payload, name, id) {
        var entry = Materials.clone(payload || {})
        entry.id = id || Identity.availableId(materialById, "mat", idCursors)
        entry.uuid = Identity.uuid()
        entry.name = uniqueMaterialName(name || _materialNameForPayload(payload))
        materials = materials.concat([entry])
        materialById[entry.id] = entry
        return entry
    }

    function _ensureMaterialLibrary() {
        var bySignature = Object.create(null)
        for (var m = 0; m < materials.length; ++m) {
            var existing = materials[m]
            if (!existing || !existing.id)
                continue
            bySignature[_materialSignature(existing)] = existing
        }
        for (var i = 0; i < objects.length; ++i) {
            var object = objects[i]
            if (object.materialId && materialById[object.materialId]) {
                object.material = materialById[object.materialId]
                bySignature[_materialSignature(object.material)] = object.material
                continue
            }
            var payload = object.material ? cloneMaterial(object.material)
                                          : Materials.defaultMaterial()
            var signature = _materialSignature(payload)
            var entry = bySignature[signature]
            if (!entry) {
                entry = _addMaterialEntry(payload, _materialNameForPayload(payload))
                bySignature[signature] = entry
            }
            object.materialId = entry.id
            object.material = entry
        }
        if (!activeMaterialId || !materialById[activeMaterialId]) {
            if (activeObjectData && activeObjectData.materialId)
                activeMaterialId = activeObjectData.materialId
            else if (materials.length > 0)
                activeMaterialId = materials[0].id
            else
                activeMaterialId = ""
        }
    }

    function _defaultMaterial() {
        if (activeMaterialId && materialById[activeMaterialId])
            return materialById[activeMaterialId]
        if (activeObjectData && activeObjectData.materialId && materialById[activeObjectData.materialId])
            return materialById[activeObjectData.materialId]
        if (materials.length > 0)
            return materials[0]
        return _addMaterialEntry(Materials.defaultMaterial(), qsTr("默认材质"))
    }

    function cloneObject(object) {
        return {
            id: object.id,
            uuid: object.uuid,
            name: object.name,
            kind: object.kind,
            parentId: object.parentId || "",
            visible: object.visible !== false,
            locked: object.locked === true,
            position: (object.position || [0, 0, 0]).slice(),
            rotation: (object.rotation || [0, 0, 0]).slice(),
            scale: (object.scale || [1, 1, 1]).slice(),
            materialId: object.materialId || "",
            material: object.material || null,
            mesh: object.mesh ? Mesh.clone(object.mesh) : null,
            skin: Skin.clone(object.skin)
        }
    }

    function cloneBone(bone) {
        return {
            id: bone.id,
            uuid: bone.uuid,
            name: bone.name,
            parentId: bone.parentId || "",
            head: bone.head.slice(),
            quat: bone.quat.slice(),
            length: bone.length === undefined ? 0.5 : bone.length,
            limit: bone.limit === undefined ? 75 : bone.limit
        }
    }

    function selectedObjects() {
        var result = []
        for (var i = 0; i < selectedObjectIds.length; ++i) {
            var object = objectById[selectedObjectIds[i]]
            if (object)
                result.push(object)
        }
        return result
    }

    function isObjectSelected(id) {
        return selectedObjectIds.indexOf(id) !== -1
    }

    function isSkinned(object) {
        return !!(object && object.skin && object.skin.enabled)
    }

    function isEditable(object) {
        return !!(object && !object.locked && !isSkinned(object))
    }

    function activeEditableObject() {
        return canPickComponents(activeObjectData) ? activeObjectData : null
    }

    function kindIcon(kind) {
        if (kind === "group")
            return "layer"
        if (kind === "imported")
            return "mesh"
        var def = Mesh.primitiveDef(kind)
        if (def)
            return def.icon
        if (kind === "barrelLid")
            return "roundedCube"
        if (kind === "eyePair")
            return "sphere"
        return "mesh"
    }

    function objectTypeLabel(object) {
        if (!object)
            return ""
        if (object.kind === "group" || !object.mesh)
            return qsTr("组 / 空节点")
        if (object.kind === "imported")
            return qsTr("导入网格")
        if (object.kind === "barrelLid")
            return qsTr("箱盖网格")
        if (object.kind === "eyePair")
            return qsTr("组合网格")
        var def = Mesh.primitiveDef(object.kind)
        return def ? def.name : qsTr("自定义网格")
    }

    function uniqueObjectName(base) {
        var taken = Object.create(null)
        for (var i = 0; i < objects.length; ++i)
            taken[objects[i].name] = true
        if (!taken[base])
            return base
        var n = 2
        while (taken[base + " " + n])
            ++n
        return base + " " + n
    }

    function uniqueBoneName(base) {
        var taken = Object.create(null)
        for (var i = 0; i < bones.length; ++i)
            taken[bones[i].name] = true
        if (!taken[base])
            return base
        var n = 2
        while (taken[base + " " + n])
            ++n
        return base + " " + n
    }

    function objectRow(id) {
        for (var i = 0; i < objectModel.count; ++i) {
            if (objectModel.get(i).objectId === id)
                return i
        }
        return -1
    }

    function boneRow(id) {
        for (var i = 0; i < boneModel.count; ++i) {
            if (boneModel.get(i).boneId === id)
                return i
        }
        return -1
    }

    function _rowData(object, depth) {
        return {
            objectId: object.id,
            name: object.name,
            kind: object.kind,
            icon: kindIcon(object.kind),
            isVisible: object.visible !== false,
            locked: object.locked === true,
            hasSkin: isSkinned(object),
            swatch: object.material ? object.material.color : "#8B92A0",
            parentId: object.parentId || "",
            depth: depth || 0,
            hasChildren: objectChildren(object.id).length > 0,
            expanded: objectCollapsedIds[object.id] !== true
        }
    }

    function _appendObjectRow(object, depth) {
        objectModel.append(_rowData(object, depth))
    }

    function _updateObjectRow(object) {
        var row = objectRow(object.id)
        if (row < 0)
            return
        var value = _rowData(object, objectModel.get(row).depth)
        for (var key in value)
            objectModel.setProperty(row, key, value[key])
    }

    function _rebuildObjectModel() {
        objectModel.clear()
        function appendTree(parentId, depth) {
            for (var i = 0; i < objects.length; ++i) {
                var object = objects[i]
                if ((object.parentId || "") !== parentId)
                    continue
                _appendObjectRow(object, depth)
                if (objectCollapsedIds[object.id] !== true)
                    appendTree(object.id, depth + 1)
            }
        }
        appendTree("", 0)
        // Orphans (e.g. a malformed legacy file) remain visible at root.
        for (var j = 0; j < objects.length; ++j) {
            var parentId = objects[j].parentId || ""
            if (parentId !== "" && objectById[parentId])
                continue
            if (objectRow(objects[j].id) < 0)
                _appendObjectRow(objects[j], 0)
        }
    }

    function objectChildren(id) {
        var result = []
        for (var i = 0; i < objects.length; ++i) {
            if ((objects[i].parentId || "") === id)
                result.push(objects[i])
        }
        return result
    }

    function topologyCandidateObjects() {
        if (!selectedObjectIds.length) return objects.filter(function(o) { return canPickComponents(o) })
        var source = selectedObjects()
        var result = []
        var seen = Object.create(null)
        for (var i = 0; i < source.length; ++i) {
            var meshes = meshObjectsUnder(source[i])
            for (var m = 0; m < meshes.length; ++m) {
                var object = meshes[m]
                if (!object || !object.mesh || seen[object.id])
                    continue
                if (!canPickComponents(object))
                    continue
                seen[object.id] = true
                result.push(object)
            }
        }
        return result
    }

    function meshObjectsUnder(objectOrId) {
        var object = objectOrId && objectOrId.id ? objectOrId : objectById[objectOrId]
        if (!object)
            return []
        var result = object.mesh ? [object] : []
        var children = objectChildren(object.id)
        for (var i = 0; i < children.length; ++i) {
            var nested = meshObjectsUnder(children[i])
            for (var n = 0; n < nested.length; ++n)
                result.push(nested[n])
        }
        return result
    }

    function objectDescendantIds(id) {
        var result = []
        var stack = objectChildren(id)
        while (stack.length > 0) {
            var child = stack.shift()
            result.push(child.id)
            var nested = objectChildren(child.id)
            for (var n = 0; n < nested.length; ++n)
                stack.push(nested[n])
        }
        return result
    }

    function toggleObjectExpanded(id) {
        if (objectCollapsedIds[id] === true)
            delete objectCollapsedIds[id]
        else
            objectCollapsedIds[id] = true
        _rebuildObjectModel()
    }

    function objectWorldTransform(objectOrId) {
        var object = objectOrId && objectOrId.id ? objectOrId : objectById[objectOrId]
        if (!object)
            return null
        var localQ = M.quatFromEuler(object.rotation || [0, 0, 0])
        var parent = object.parentId ? objectById[object.parentId] : null
        if (!parent) {
            return { position: object.position.slice(),
                     rotation: object.rotation.slice(),
                     quaternion: localQ,
                     scale: object.scale.slice() }
        }
        var pw = objectWorldTransform(parent)
        var q = M.quatMul(pw.quaternion, localQ)
        var position = M.add(pw.position, M.quatRotate(pw.quaternion,
                                                       M.hadamard(pw.scale, object.position)))
        return { position: position,
                 rotation: M.eulerFromQuat(q),
                 quaternion: q,
                 scale: M.hadamard(pw.scale, object.scale) }
    }

    function objectWorldPoint(object, local) {
        var world = objectWorldTransform(object)
        if (!world)
            return local
        return M.transformPoint(world.position, world.rotation, world.scale, local)
    }

    function objectWorldToLocalPoint(object, point) {
        var world = objectWorldTransform(object)
        if (!world)
            return point
        return M.inverseTransformPoint(world.position, world.rotation, world.scale, point)
    }

    function objectParentWorldTransform(object) {
        return object && object.parentId && objectById[object.parentId]
               ? objectWorldTransform(objectById[object.parentId]) : null
    }

    function isObjectEffectiveVisible(object) {
        var current = object
        var guard = 0
        while (current && guard++ < 128) {
            if (current.visible === false)
                return false
            current = current.parentId ? objectById[current.parentId] : null
        }
        return true
    }

    function isObjectAncestor(ancestorId, id) {
        var current = objectById[id]
        var guard = 0
        while (current && current.parentId && guard++ < 128) {
            if (current.parentId === ancestorId)
                return true
            current = objectById[current.parentId]
        }
        return false
    }

    function _reparentObjectPreservingWorld(object, parentId, keepWorld) {
        if (!object)
            return false
        var world = keepWorld !== false ? objectWorldTransform(object) : null
        object.parentId = parentId || ""
        if (!world)
            return true
        var parentWorld = parentId !== "" && objectById[parentId]
                          ? objectWorldTransform(parentId) : null
        if (!parentWorld) {
            object.position = world.position.slice()
            object.rotation = world.rotation.slice()
            object.scale = world.scale.slice()
        } else {
            object.position = M.inverseTransformPoint(
                parentWorld.position, parentWorld.rotation, parentWorld.scale,
                world.position)
            var localQ = M.quatMul(M.quatConjugate(parentWorld.quaternion),
                                   world.quaternion)
            object.rotation = M.eulerFromQuat(localQ)
            object.scale = [
                Math.abs(parentWorld.scale[0]) < 1e-8 ? world.scale[0]
                                                      : world.scale[0] / parentWorld.scale[0],
                Math.abs(parentWorld.scale[1]) < 1e-8 ? world.scale[1]
                                                      : world.scale[1] / parentWorld.scale[1],
                Math.abs(parentWorld.scale[2]) < 1e-8 ? world.scale[2]
                                                      : world.scale[2] / parentWorld.scale[2]
            ]
        }
        return true
    }

    function setObjectParent(id, parentId, keepWorld) {
        var object = objectById[id]
        if (!object || id === parentId)
            return false
        parentId = parentId || ""
        if (parentId !== "" && (!objectById[parentId] || isObjectAncestor(id, parentId)))
            return false
        if ((object.parentId || "") === parentId)
            return true
        performEdit(qsTr("设置对象父级"), function() {
            _reparentObjectPreservingWorld(object, parentId, keepWorld)
            _touchSubtree(object, "transform")
            _rebuildObjectModel()
        })
        return true
    }

    function _touchSubtree(object, aspect) {
        if (!object)
            return
        _updateObjectRow(object)
        objectChanged(object.id, aspect)
        var children = objectChildren(object.id)
        for (var i = 0; i < children.length; ++i)
            _touchSubtree(children[i], aspect)
        dataRevision++
        if (object.id === activeObjectId)
            activeObjectData = object
        _refreshInteraction()
    }

    function _rebuildBoneModel() {
        boneModel.clear()
        var depthById = Object.create(null)
        for (var i = 0; i < bones.length; ++i) {
            var depth = 0
            var parentId = bones[i].parentId
            var guard = 0
            while (parentId && boneById[parentId] && guard++ < 64) {
                ++depth
                parentId = boneById[parentId].parentId
            }
            depthById[bones[i].id] = depth
            boneModel.append({
                boneId: bones[i].id,
                name: bones[i].name,
                parentId: bones[i].parentId || "",
                depth: depth
            })
        }
    }

    function _rebuildObjectMap() {
        var map = Object.create(null)
        for (var i = 0; i < objects.length; ++i)
            map[objects[i].id] = objects[i]
        idCursors = Object.create(null)
        objectById = map
    }

    function _rebuildBoneMap() {
        var map = Object.create(null)
        for (var i = 0; i < bones.length; ++i)
            map[bones[i].id] = bones[i]
        idCursors.bone = 1
        boneById = map
    }

    function _setActiveObject(id) {
        var previous = activeObjectId
        activeObjectId = id || ""
        activeObjectData = activeObjectId ? (objectById[activeObjectId] || null) : null
        if (activeObjectData && activeObjectData.materialId
                && materialById[activeObjectData.materialId])
            activeMaterialId = activeObjectData.materialId
        if (previous !== activeObjectId) {
            draftPoints = []
            var keepTool = activeTopologyTool
            faceCreateActive = false
            loopCutActive = false
            extrudeDragActive = false
            activeTopologyTool = keepTool
            loopCutPreviewSegments = []
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            if (keepTool === "face" && activeEditableObject())
                beginFaceCreation(true)
        }
    }

    function _setActiveBone(id) {
        activeBoneId = id || ""
        activeBoneData = activeBoneId ? (boneById[activeBoneId] || null) : null
        if (bonePreviewActive && !ikDragging)
            _refreshIKTarget()
    }

    function _newObjectId(kind) {
        var prefix = kind === "group" ? "group" : kind === "imported" ? "import"
                   : Mesh.primitiveDef(kind) ? kind : "mesh"
        return Identity.availableId(objectById, prefix, idCursors)
    }

    function _newBoneId() {
        return Identity.availableId(boneById, "bone", idCursors)
    }

    // -----------------------------------------------------------------
    // Selection

    function _setSelectedObjectIds(ids) {
        var clean = []
        for (var i = 0; i < ids.length; ++i) {
            if (objectById[ids[i]] && clean.indexOf(ids[i]) === -1)
                clean.push(ids[i])
        }
        selectedObjectIds = clean
        selectionRevision++
        if (clean.length === 0)
            _setActiveObject("")
        else
            _setActiveObject(clean[clean.length - 1])
        _refreshInteraction()
        selectionChanged()
    }

    function selectObject(id, additive, toggle) {
        if (!id) {
            if (!additive) {
                _setSelectedObjectIds([])
                selectionMode = "object"
                _refreshInteraction()
            }
            return
        }
        if (!objectById[id])
            return

        var ids = selectedObjectIds.slice()
        var index = ids.indexOf(id)
        if (toggle) {
            if (index >= 0)
                ids.splice(index, 1)
            else
                ids.push(id)
        } else if (additive) {
            if (index < 0)
                ids.push(id)
        } else {
            ids = [id]
        }

        if (selectionMode !== "object") {
            faceCreateActive = false
            loopCutActive = false
            extrudeDragActive = false
            activeTopologyTool = ""
            loopCutPreviewSegments = []
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
        }
        _setSelectedObjectIds(ids)
    }

    function selectObjects(ids) {
        var clean = []
        for (var i = 0; i < ids.length; ++i) {
            if (objectById[ids[i]])
                clean.push(ids[i])
        }
        faceCreateActive = false
        loopCutActive = false
        activeTopologyTool = ""
        loopCutPreviewSegments = []
        selectionMode = "object"
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        _setSelectedObjectIds(clean)
    }

    function selectAllObjects() {
        var ids = []
        for (var i = 0; i < objects.length; ++i)
            ids.push(objects[i].id)
        selectObjects(ids)
    }

    function clearSelection() {
        placingJoint = false
        placingAnnotation = false
        faceCreateActive = false
        loopCutActive = false
        activeTopologyTool = ""
        loopCutPreviewSegments = []
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        selectionMode = "object"
        _setSelectedObjectIds([])
    }

    function selectBone(id) {
        if (id && activeTopologyTool) deactivateTopologyTool()
        if (id && !boneById[id])
            return
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        _setActiveBone(id || "")
        if (id) {
            selectionMode = "bone"
            showSkeleton = true
            _refreshInteraction()
            selectionChanged()
        }
    }

    function clearVertexSelection() {
        if (selectedVertices.length === 0)
            return
        selectedVertices = []
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectAllVertices() {
        if (selectionMode !== "vertex" || !activeObjectData)
            return
        var ids = []
        for (var i = 0; i < activeObjectData.mesh.uniqueToVertices.length; ++i)
            ids.push(i)
        selectedVertices = ids
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectVertex(index, additive, toggle) {
        if (!activeObjectData || selectionMode !== "vertex")
            return
        var count = activeObjectData.mesh.uniqueToVertices.length
        if (index < 0 || index >= count)
            return
        var list = selectedVertices.slice()
        var at = list.indexOf(index)
        if (faceCreateActive) {
            if (at >= 0) {
                list.splice(at, 1)
            } else if (list.length >= 4) {
                notify(qsTr("一个面最多使用 4 个顶点"), "info")
                return
            } else {
                list.push(index)
            }
            selectedVertices = list
            selectionRevision++
            _refreshInteraction()
            selectionChanged()
            if (list.length === 4)
                finishFaceCreation()
            return
        }
        if (toggle) {
            if (at >= 0)
                list.splice(at, 1)
            else
                list.push(index)
        } else if (additive) {
            if (at < 0)
                list.push(index)
        } else {
            list = [index]
        }
        selectedVertices = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function clearEdgeSelection() {
        if (selectedEdges.length === 0)
            return
        selectedEdges = []
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function clearFaceSelection() {
        if (selectedFaces.length === 0)
            return
        selectedFaces = []
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectEdge(index, additive, toggle) {
        if (!activeObjectData || selectionMode !== "edge")
            return
        var count = Math.floor(activeObjectData.mesh.edges.length / 2)
        if (index < 0 || index >= count)
            return
        var list = selectedEdges.slice()
        var at = list.indexOf(index)
        if (toggle) {
            if (at >= 0)
                list.splice(at, 1)
            else
                list.push(index)
        } else if (additive) {
            if (at < 0)
                list.push(index)
        } else {
            list = [index]
        }
        selectedEdges = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectFaces(indices, additive, toggle) {
        if (!activeObjectData || selectionMode !== "face")
            return
        var count = activeObjectData.mesh.faces.length
        var clean = []
        for (var i = 0; i < indices.length; ++i) {
            if (indices[i] >= 0 && indices[i] < count
                    && clean.indexOf(indices[i]) === -1)
                clean.push(indices[i])
        }
        if (clean.length === 0) {
            if (!additive && !toggle) {
                selectedFaces = []
                selectionRevision++
                _refreshInteraction()
                selectionChanged()
            }
            return
        }
        var list = selectedFaces.slice()
        if (toggle) {
            var allPresent = true
            for (var t = 0; t < clean.length; ++t) {
                if (list.indexOf(clean[t]) < 0) {
                    allPresent = false
                    break
                }
            }
            if (allPresent) {
                for (var r = 0; r < clean.length; ++r) {
                    var at = list.indexOf(clean[r])
                    if (at >= 0)
                        list.splice(at, 1)
                }
            } else {
                for (var a = 0; a < clean.length; ++a) {
                    if (list.indexOf(clean[a]) < 0)
                        list.push(clean[a])
                }
            }
        } else if (additive) {
            for (var b = 0; b < clean.length; ++b) {
                if (list.indexOf(clean[b]) < 0)
                    list.push(clean[b])
            }
        } else {
            list = clean
        }
        selectedFaces = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectAllEdges() {
        if (selectionMode !== "edge" || !activeObjectData)
            return
        var list = []
        for (var i = 0; i < activeObjectData.mesh.edges.length / 2; ++i)
            list.push(i)
        selectedEdges = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectAllFaces() {
        if (selectionMode !== "face" || !activeObjectData)
            return
        var list = []
        for (var i = 0; i < activeObjectData.mesh.faces.length; ++i)
            list.push(i)
        selectedFaces = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectObjectsBulk(ids, additive, toggle) {
        var list = selectedObjectIds.slice()
        for (var i = 0; i < ids.length; ++i) {
            if (!objectById[ids[i]])
                continue
            var at = list.indexOf(ids[i])
            if (toggle) {
                if (at >= 0)
                    list.splice(at, 1)
                else
                    list.push(ids[i])
            } else if (additive) {
                if (at < 0)
                    list.push(ids[i])
            }
        }
        if (!additive && !toggle)
            list = ids.filter(function(id) { return !!objectById[id] })
        faceCreateActive = false
        loopCutActive = false
        activeTopologyTool = ""
        loopCutPreviewSegments = []
        selectionMode = "object"
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        _setSelectedObjectIds(list)
    }

    function selectVerticesBulk(indices, additive, toggle) {
        if (!activeObjectData || selectionMode !== "vertex")
            return
        var count = activeObjectData.mesh.uniqueToVertices.length
        var list = selectedVertices.slice()
        var valid = []
        for (var i = 0; i < indices.length; ++i) {
            if (indices[i] >= 0 && indices[i] < count && valid.indexOf(indices[i]) < 0)
                valid.push(indices[i])
        }
        if (!additive && !toggle) {
            list = valid
        } else {
            for (var v = 0; v < valid.length; ++v) {
                var at = list.indexOf(valid[v])
                if (toggle) {
                    if (at >= 0)
                        list.splice(at, 1)
                    else
                        list.push(valid[v])
                } else if (at < 0) {
                    list.push(valid[v])
                }
            }
        }
        selectedVertices = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function selectEdgesBulk(indices, additive, toggle) {
        if (!activeObjectData || selectionMode !== "edge")
            return
        var count = Math.floor(activeObjectData.mesh.edges.length / 2)
        var list = selectedEdges.slice()
        var valid = []
        for (var i = 0; i < indices.length; ++i) {
            if (indices[i] >= 0 && indices[i] < count && valid.indexOf(indices[i]) < 0)
                valid.push(indices[i])
        }
        if (!additive && !toggle) {
            list = valid
        } else {
            for (var e = 0; e < valid.length; ++e) {
                var at = list.indexOf(valid[e])
                if (toggle) {
                    if (at >= 0)
                        list.splice(at, 1)
                    else
                        list.push(valid[e])
                } else if (at < 0) {
                    list.push(valid[e])
                }
            }
        }
        selectedEdges = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function canPickComponents(obj) {
        return !!obj && !!obj.mesh && isEditable(obj) && isObjectEffectiveVisible(obj)
    }

    // Component indices always belong to one mesh. Only a committed pick
    // may switch its owner, even with additive selection.
    function targetMesh(id) {
        if (!canPickComponents(objectById[id])) return false
        if (activeObjectId !== id || selectedObjectIds.length !== 1)
            _setSelectedObjectIds([id])
        return true
    }

    function convertSelection(mode) {
        if (!componentMode || !activeEditableObject() || mode === selectionMode) return
        var mesh = activeObjectData.mesh
        var vertices = selectedComponentVertices()
        var used = new Set(vertices)
        var boundary = new Set()
        for (var f of selectedFaces) {
            var face = mesh.faces[f]
            for (var j = 0; j < face.length; ++j)
                boundary.add(Mesh.edgeKey(face[j], face[(j+1)%face.length]))
        }
        var edges = []
        if (mode === "edge") {
            for (var i = 0; i < mesh.edges.length; i += 2) {
                var a = mesh.edges[i], b = mesh.edges[i+1]
                if (selectionMode === "face" ? boundary.has(Mesh.edgeKey(a,b)) : used.has(a) && used.has(b))
                    edges.push(i/2)
            }
        }
        setSelectionMode(mode)
        if (mode === "vertex") selectVerticesBulk(vertices, false, false)
        if (mode === "edge") selectEdgesBulk(edges, false, false)
    }

    function armPlacement(kind) {
        var enable = currentTool !== kind
        setTransformTool("select")
        if (!enable) return
        if (kind === "joint") {
            setSelectionMode("bone")
            placingJoint = true
        } else placingAnnotation = true
    }

    function setSelectionMode(mode, keepTool) {
        placingJoint = false
        placingAnnotation = false
        if (mode !== "object" && mode !== "vertex" && mode !== "edge"
                && mode !== "face" && mode !== "bone")
            return
        if (mode === selectionMode) {
            if (!keepTool && activeTopologyTool !== "")
                deactivateTopologyTool()
            return
        }
        if (!keepTool && activeTopologyTool !== "")
            deactivateTopologyTool()
        if (mode === "vertex" || mode === "edge" || mode === "face") {
            if (!canPickComponents(activeObjectData)) _setSelectedObjectIds([])
        }
        if (mode === "bone" && transformTool === "scale") transformTool = "select"
        if (mode === "bone" && !activeBoneId && bones.length > 0)
            _setActiveBone(bones[0].id)
        if (faceCreateActive && mode !== "vertex") {
            faceCreateActive = false
            selectedVertices = []
        }
        if (loopCutActive && mode !== "edge") {
            loopCutActive = false
            loopCutPreviewSegments = []
        }
        if (mode === "vertex" || mode === "edge" || mode === "face")
            lastComponentMode = mode
        selectionMode = mode
        if (mode !== "vertex")
            selectedVertices = []
        if (mode !== "edge")
            selectedEdges = []
        if (mode !== "face")
            selectedFaces = []
        if (mode === "bone")
            showSkeleton = true
        _refreshInteraction()
        selectionChanged()
    }

    function toggleObjectComponentMode() {
        if (selectionMode === "object" || selectionMode === "bone")
            setSelectionMode(lastComponentMode || "vertex")
        else
            setSelectionMode("object")
    }

    function setTransformTool(tool) {
        placingJoint = false
        placingAnnotation = false
        if (activeAnnotationId && (tool === "rotate" || tool === "scale")) return
        if (tool !== "select" && tool !== "move" && tool !== "rotate" && tool !== "scale")
            return
        if (activeTopologyTool !== "")
            deactivateTopologyTool()
        if (selectionMode === "bone" && tool === "scale") {
            notify(qsTr("骨骼不支持缩放，请使用移动或旋转"), "warning")
            return
        }
        transformTool = tool
        _refreshInteraction()
        toolChanged()
    }

    // -----------------------------------------------------------------
    // History

    function makeSnapshot() {
        var objectCopies = []
        for (var i = 0; i < objects.length; ++i)
            objectCopies.push(cloneObject(objects[i]))
        var materialCopies = []
        for (var mi = 0; mi < materials.length; ++mi)
            materialCopies.push(cloneMaterialEntry(materials[mi]))
        var boneCopies = []
        for (var b = 0; b < bones.length; ++b) {
            var boneCopy = cloneBone(bones[b])
            if (bonePreviewActive && previewBoneState[bones[b].id]) {
                boneCopy.head = previewBoneState[bones[b].id].head.slice()
                boneCopy.quat = previewBoneState[bones[b].id].quat.slice()
            }
            boneCopies.push(boneCopy)
        }
        return {
            annotations: annotations.slice(),
            selectedAnnotation: activeAnnotationId,
            objects: objectCopies,
            materials: materialCopies,
            activeMaterialId: activeMaterialId,
            bones: boneCopies,
            selectedObjectIds: selectedObjectIds.slice(),
            activeObjectId: activeObjectId,
            activeBoneId: activeBoneId,
            selectionMode: selectionMode,
            lastComponentMode: lastComponentMode,
            faceCreateActive: faceCreateActive,
            selectedVertices: selectedVertices.slice(),
            selectedEdges: selectedEdges.slice(),
            selectedFaces: selectedFaces.slice(),
            sceneName: sceneName
        }
    }

    property var pendingEdit: null
    function pushUndo(label, state) {
        var copy = undoStack.slice()
        copy.push({ label: label, state: state })
        while (copy.length > 60)
            copy.shift()
        undoStack = copy
        redoStack = []
        historyChanged()
    }

    function beginUserEdit(label) {
        if (transactionActive)
            return false
        pendingEdit = { state: makeSnapshot(), dirty: dirty }
        transactionActive = true
        transactionLabel = label
        return true
    }

    function endUserEdit(changed) {
        if (!transactionActive)
            return
        var edit = pendingEdit
        var label = transactionLabel
        pendingEdit = null
        transactionActive = false
        transactionLabel = ""
        if (changed === false) {
            restoreSnapshot(edit.state, edit.dirty)
            return
        }
        pushUndo(label, edit.state)
        markDirty()
    }

    function performEdit(label, operation) {
        var started = false
        if (!transactionActive) {
            beginUserEdit(label)
            started = true
        }
        var result
        try {
            result = operation()
        } finally {
            if (started)
                endUserEdit()
        }
        return result
    }

    function restoreSnapshot(state, previousDirty) {
        transactionActive = false
        var restoredMaterials = []
        for (var mi = 0; mi < (state.materials || []).length; ++mi)
            restoredMaterials.push(cloneMaterialEntry(state.materials[mi]))
        materials = restoredMaterials
        materialById = ({})
        _rebuildMaterialMap()
        var restoredObjects = []
        for (var i = 0; i < state.objects.length; ++i) {
            var restoredObject = cloneObject(state.objects[i])
            if (restoredObject.materialId && materialById[restoredObject.materialId])
                restoredObject.material = materialById[restoredObject.materialId]
            restoredObjects.push(restoredObject)
        }
        var restoredBones = []
        for (var b = 0; b < state.bones.length; ++b)
            restoredBones.push(cloneBone(state.bones[b]))

        placingJoint = false
        placingAnnotation = false
        annotations = state.annotations.slice()
        selectedAnnotation = state.selectedAnnotation
        objects = restoredObjects
        bones = restoredBones
        _rebuildObjectMap()
        _rebuildBoneMap()
        _ensureMaterialLibrary()
        _rebuildObjectModel()
        _rebuildBoneModel()

        selectionMode = state.selectionMode || "object"
        if (activeAnnotationId && transformTool !== "select") transformTool = "move"
        lastComponentMode = state.lastComponentMode || "vertex"
        faceCreateActive = state.faceCreateActive === true
        loopCutActive = false
        _clearExtrudeDragState()
        activeTopologyTool = ""
        loopCutPreviewSegments = []
        var savedObjects = state.selectedObjectIds || []
        var clean = []
        for (var s = 0; s < savedObjects.length; ++s) {
            if (objectById[savedObjects[s]])
                clean.push(savedObjects[s])
        }
        selectedObjectIds = clean
        _setActiveObject(state.activeObjectId && objectById[state.activeObjectId]
                         ? state.activeObjectId : (clean.length ? clean[clean.length - 1] : ""))
        _setActiveBone(state.activeBoneId && boneById[state.activeBoneId]
                       ? state.activeBoneId : "")
        activeMaterialId = state.activeMaterialId && materialById[state.activeMaterialId]
                           ? state.activeMaterialId
                           : (activeObjectData && activeObjectData.materialId
                              ? activeObjectData.materialId
                              : (materials.length > 0 ? materials[0].id : ""))
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        if ((selectionMode === "vertex" || selectionMode === "edge"
                || selectionMode === "face") && (!activeObjectData || isSkinned(activeObjectData)))
            selectionMode = "object"
        var savedVerts = state.selectedVertices || []
        if (selectionMode === "vertex" && activeObjectData) {
            for (var v = 0; v < savedVerts.length; ++v) {
                if (savedVerts[v] >= 0
                        && savedVerts[v] < activeObjectData.mesh.uniqueToVertices.length)
                    selectedVertices.push(savedVerts[v])
            }
        }
        var savedEdges = state.selectedEdges || []
        if (selectionMode === "edge" && activeObjectData) {
            var edgeCount = Math.floor(activeObjectData.mesh.edges.length / 2)
            for (var se = 0; se < savedEdges.length; ++se) {
                if (savedEdges[se] >= 0 && savedEdges[se] < edgeCount)
                    selectedEdges.push(savedEdges[se])
            }
        }
        var savedFaces = state.selectedFaces || []
        if (selectionMode === "face" && activeObjectData) {
            var faceCount = activeObjectData.mesh.faces.length
            for (var sf = 0; sf < savedFaces.length; ++sf) {
                if (savedFaces[sf] >= 0 && savedFaces[sf] < faceCount)
                    selectedFaces.push(savedFaces[sf])
            }
        }

        sceneName = state.sceneName || sceneName
        dirty = previousDirty !== false
        dataRevision++
        skeletonRevision++
        _rebuildBoneVisuals()
        _refreshInteraction()
        sceneReloaded()
        skeletonChanged()
        selectionChanged()
        historyChanged()
        documentChanged()
    }

    function undo() {
        if (transactionActive) return
        if (bonePreviewActive) {
            notify(qsTr("请先退出骨骼预览，再撤销文档操作"), "info")
            return
        }
        if (undoStack.length === 0) {
            notify(qsTr("没有可撤销的操作"), "info")
            return
        }
        var entry = undoStack[undoStack.length - 1]
        var nextUndo = undoStack.slice(0, -1)
        var nextRedo = redoStack.slice()
        nextRedo.push({ label: entry.label, state: makeSnapshot() })
        undoStack = nextUndo
        redoStack = nextRedo
        restoreSnapshot(entry.state)
        notify(qsTr("已撤销：%1").arg(entry.label), "info")
    }

    function redo() {
        if (transactionActive) return
        if (bonePreviewActive) {
            notify(qsTr("请先退出骨骼预览，再重做文档操作"), "info")
            return
        }
        if (redoStack.length === 0) {
            notify(qsTr("没有可重做的操作"), "info")
            return
        }
        var entry = redoStack[redoStack.length - 1]
        var nextRedo = redoStack.slice(0, -1)
        var nextUndo = undoStack.slice()
        nextUndo.push({ label: entry.label, state: makeSnapshot() })
        redoStack = nextRedo
        undoStack = nextUndo
        restoreSnapshot(entry.state)
        notify(qsTr("已重做：%1").arg(entry.label), "info")
    }

    function canUndo() {
        return undoStack.length > 0
    }

    function canRedo() {
        return redoStack.length > 0
    }

    function markDirty() {
        if (!dirty) {
            dirty = true
            documentChanged()
        }
    }

    function notify(text, level) {
        toastRequested(text, level || "info")
    }

    // -----------------------------------------------------------------
    // Object lifecycle

    function _placeObjectDefault(kind, mesh, options) {
        if (options && options.position)
            return options.position.slice()
        var baseY = -mesh.bounds.min[1]
        if (objects.length === 0)
            return [0, baseY, 0]

        // Place new primitives in the first free slot of a loose ring grid so
        // repeated "Add" actions do not stack on top of each other.
        var newRadius = Math.max(0.35,
            Math.max(mesh.bounds.max[0] - mesh.bounds.min[0],
                     mesh.bounds.max[2] - mesh.bounds.min[2]) * 0.5)
        var clearance = newRadius + 0.55
        var step = 2.0
        for (var ring = 0; ring <= 12; ++ring) {
            for (var ix = -ring; ix <= ring; ++ix) {
                for (var iz = -ring; iz <= ring; ++iz) {
                    if (Math.max(Math.abs(ix), Math.abs(iz)) !== ring)
                        continue
                    var x = ix * step
                    var z = iz * step
                    var free = true
                    for (var i = 0; i < objects.length; ++i) {
                        var dx = objects[i].position[0] - x
                        var dz = objects[i].position[2] - z
                        if (Math.sqrt(dx * dx + dz * dz) < clearance) {
                            free = false
                            break
                        }
                    }
                    if (free)
                        return [x, baseY, z]
                }
            }
        }
        return [objects.length * step, baseY, 0]
    }

    function _createObject(kind, options) {
        options = options || {}
        var group = options.group === true || options.mesh === null
        var mesh = group ? null
                       : (options.mesh ? Mesh.clone(options.mesh)
                                       : Mesh.create(kind, options.meshOptions || {}))
        if (!group && !mesh)
            throw new Error("无法创建网格")
        var material = options.material || null
        var materialId = options.materialId || (material ? material.id : "")
        if (!material && materialId)
            material = materialById[materialId] || null
        var object = {
            id: _newObjectId(group ? "group" : kind),
            uuid: Identity.uuid(),
            name: options.name || uniqueObjectName(Mesh.defaultName(kind)),
            kind: group ? "group" : kind,
            parentId: options.parentId ? String(options.parentId) : "",
            visible: options.visible !== false,
            locked: options.locked === true,
            position: group ? (options.position ? options.position.slice() : [0, 0, 0])
                            : _placeObjectDefault(kind, mesh, options),
            rotation: (options.rotation || [0, 0, 0]).slice(),
            scale: (options.scale || [1, 1, 1]).slice(),
            materialId: material ? (material.id || materialId) : materialId,
            material: material,
            mesh: mesh,
            skin: (!group && options.skin) ? Skin.clone(options.skin) : null
        }
        return object
    }

    function _appendObject(object) {
        var next = objects.slice()
        next.push(object)
        objects = next
        objectById[object.id] = object
        _rebuildObjectModel()
        objectAdded(object.id)
        return object
    }

    function _importedSkinFor(object, source, boneMap) {
        if (!object || !source || !source.boneNodeIds || !boneMap)
            return null
        var boneIds = []
        var sourceSlotToBone = []
        for (var i = 0; i < source.boneNodeIds.length; ++i) {
            var bone = boneMap[source.boneNodeIds[i]]
            if (bone) {
                sourceSlotToBone.push(boneIds.length)
                boneIds.push(bone.id)
            } else {
                sourceSlotToBone.push(-1)
            }
        }
        if (boneIds.length === 0)
            return null

        var maxInfluences = source.maxInfluences || 4
        var sourceIndices = source.indices || []
        var sourceWeights = source.weights || []
        // FBX cluster indexes address control points. Mimic skin arrays are
        // indexed by render vertex, so expand through vertexToUnique to keep
        // UV/normal seam duplicates weighted identically.
        var controlCount = Math.floor(sourceIndices.length / maxInfluences)
        var renderCount = object.mesh ? object.mesh.vertexCount : 0
        var indices = new Uint16Array(renderCount * maxInfluences)
        var weights = new Float32Array(renderCount * maxInfluences)
        for (var rv = 0; rv < renderCount; ++rv) {
            var control = object.mesh.vertexToUnique[rv]
            for (var k = 0; k < maxInfluences; ++k) {
                var target = rv * maxInfluences + k
                if (control < 0 || control >= controlCount) {
                    indices[target] = 0
                    weights[target] = 0
                    continue
                }
                var sourceAt = control * maxInfluences + k
                var originalSlot = Math.round(Number(sourceIndices[sourceAt]))
                var mapped = originalSlot >= 0 && originalSlot < sourceSlotToBone.length
                             ? sourceSlotToBone[originalSlot] : -1
                if (mapped >= 0) {
                    indices[target] = mapped
                    weights[target] = Number(sourceWeights[sourceAt]) || 0
                } else {
                    indices[target] = 0
                    weights[target] = 0
                }
            }
        }

        var world = objectWorldTransform(object)
        var bindPose = Object.create(null)
        for (var b = 0; b < boneIds.length; ++b) {
            var bone = boneById[boneIds[b]]
            bindPose[bone.id] = {
                head: M.inverseTransformPoint(world.position, world.rotation, world.scale,
                                              bone.head),
                quat: M.quatNormalize(M.quatMul(M.quatConjugate(world.quaternion), bone.quat))
            }
        }
        return {
            enabled: true,
            maxInfluences: maxInfluences,
            boneIds: boneIds,
            indices: indices,
            weights: weights,
            bindPose: bindPose,
            coordinateSpace: "object",
            revision: 1
        }
    }

    function importMeshParts(parts, formatName, options) {
        options = options || {}
        var importNodes = options.nodes || (parts && parts.nodes) || []
        var importBones = options.bones || (parts && parts.bones) || []
        if ((!parts || parts.length === 0) && importBones.length === 0) {
            notify(qsTr("没有可导入的网格或骨骼"), "warning")
            return 0
        }
        if (activeTopologyTool !== "")
            deactivateTopologyTool()
        var created = []
        var createdBones = []
        var pendingSkins = []
        performEdit(qsTr("导入 %1").arg(formatName || "Mesh"), function() {
            var nodeObjects = Object.create(null)
            var nodeById = Object.create(null)
            for (var n = 0; n < importNodes.length; ++n)
                nodeById[importNodes[n].id] = importNodes[n]
            var boneNodeIds = Object.create(null)
            for (var ib = 0; ib < importBones.length; ++ib) {
                if (importBones[ib] && importBones[ib].nodeId)
                    boneNodeIds[importBones[ib].nodeId] = true
            }
            var creatingNodes = Object.create(null)

            function nearestObjectNode(node) {
                var current = node
                var guard = 0
                while (current && guard++ < 128) {
                    if (!boneNodeIds[current.id])
                        return current
                    current = current.parentId ? nodeById[current.parentId] : null
                }
                return null
            }

            function nodeWorldTransform(node, depth) {
                if (!node)
                    return null
                var localPosition = node.position || [0, 0, 0]
                var localRotation = node.rotation || [0, 0, 0]
                var localScale = node.scale || [1, 1, 1]
                var localQ = M.quatFromEuler(localRotation)
                var parent = node.parentId ? nodeById[node.parentId] : null
                if (!parent || depth > 128)
                    return { position: localPosition.slice(), rotation: localRotation.slice(),
                             quaternion: localQ, scale: localScale.slice() }
                var pw = nodeWorldTransform(parent, (depth || 0) + 1)
                var q = M.quatMul(pw.quaternion, localQ)
                return {
                    position: M.add(pw.position, M.quatRotate(pw.quaternion,
                                                              M.hadamard(pw.scale, localPosition))),
                    rotation: M.eulerFromQuat(q),
                    quaternion: q,
                    scale: M.hadamard(pw.scale, localScale)
                }
            }

            function ensureNodeObject(node) {
                if (!node || boneNodeIds[node.id])
                    return null
                if (nodeObjects[node.id])
                    return nodeObjects[node.id]
                if (creatingNodes[node.id])
                    return null
                creatingNodes[node.id] = true
                var parentNode = node.parentId ? nearestObjectNode(nodeById[node.parentId]) : null
                var parentObject = parentNode ? ensureNodeObject(parentNode) : null
                var world = nodeWorldTransform(node, 0)
                var local = { position: world.position.slice(),
                              rotation: world.rotation.slice(),
                              scale: world.scale.slice() }
                if (parentObject) {
                    var parentWorld = objectWorldTransform(parentObject)
                    local.position = M.inverseTransformPoint(parentWorld.position,
                                                              parentWorld.rotation,
                                                              parentWorld.scale,
                                                              world.position)
                    var localQ = M.quatMul(M.quatConjugate(parentWorld.quaternion),
                                           world.quaternion)
                    local.rotation = M.eulerFromQuat(localQ)
                    local.scale = [
                        Math.abs(parentWorld.scale[0]) < 1e-8 ? world.scale[0]
                                                              : world.scale[0] / parentWorld.scale[0],
                        Math.abs(parentWorld.scale[1]) < 1e-8 ? world.scale[1]
                                                              : world.scale[1] / parentWorld.scale[1],
                        Math.abs(parentWorld.scale[2]) < 1e-8 ? world.scale[2]
                                                              : world.scale[2] / parentWorld.scale[2]
                    ]
                }
                var group = _createObject("group", {
                    group: true,
                    name: uniqueObjectName(node.name || qsTr("组")),
                    parentId: parentObject ? parentObject.id : "",
                    position: local.position,
                    rotation: local.rotation,
                    scale: local.scale
                })
                _appendObject(group)
                nodeObjects[node.id] = group
                delete creatingNodes[node.id]
                return group
            }

            for (var ni = 0; ni < importNodes.length; ++ni)
                ensureNodeObject(importNodes[ni])

            var importMaterials = Object.create(null)
            for (var i = 0; i < (parts || []).length; ++i) {
                var part = parts[i]
                if (!part || !part.mesh)
                    continue
                var materialName = part.materialName || (part.material ? part.material.name : "")
                var signature = part.material ? _materialSignature(part.material) : ""
                var material = signature !== "" ? importMaterials[signature] : null
                if (!material && part.material) {
                    material = _addMaterialEntry(part.material,
                        materialName || _materialNameForPayload(part.material))
                    importMaterials[signature] = material
                }
                if (!material)
                    material = _defaultMaterial()
                var nodeObject = part.nodeId ? nodeObjects[part.nodeId] : null
                var importName = part.name || "Imported"
                if (nodeObject && importName === nodeObject.name)
                    importName += " " + qsTr("网格")
                var object = _createObject("imported", {
                    name: uniqueObjectName(importName),
                    mesh: part.mesh,
                    parentId: nodeObject ? nodeObject.id : "",
                    position: [0, 0, 0],
                    materialId: material.id,
                    material: material
                })
                _appendObject(object)
                created.push(object.id)
                if (part.skin)
                    pendingSkins.push({ object: object, skin: part.skin })
            }

            var boneMap = Object.create(null)
            for (var b = 0; b < importBones.length; ++b) {
                var sourceBone = importBones[b]
                if (!sourceBone)
                    continue
                var bone = {
                    id: _newBoneId(),
                    uuid: Identity.uuid(),
                    name: uniqueBoneName(sourceBone.name || qsTr("骨骼")),
                    parentId: "",
                    head: sourceBone.head ? sourceBone.head.slice() : [0, 0, 0],
                    quat: sourceBone.quat ? sourceBone.quat.slice() : M.quatIdentity(),
                    length: sourceBone.length === undefined ? 0.25 : Number(sourceBone.length),
                    limit: sourceBone.limit === undefined ? 75 : Number(sourceBone.limit)
                }
                boneMap[sourceBone.id] = bone
                if (sourceBone.nodeId)
                    boneMap[sourceBone.nodeId] = bone
            }
            for (var bb = 0; bb < importBones.length; ++bb) {
                var src = importBones[bb]
                var dst = src ? boneMap[src.id] : null
                if (dst && src.parentId && boneMap[src.parentId])
                    dst.parentId = boneMap[src.parentId].id
            }
            for (var bi = 0; bi < importBones.length; ++bi) {
                var imported = importBones[bi] ? boneMap[importBones[bi].id] : null
                if (!imported)
                    continue
                var nextBones = bones.slice()
                nextBones.push(imported)
                bones = nextBones
                boneById[imported.id] = imported
                createdBones.push(imported.id)
            }
            if (createdBones.length > 0) {
                _rebuildBoneModel()
                _rebuildBoneVisuals()
                skeletonChanged()
            }
            for (var ps = 0; ps < pendingSkins.length; ++ps) {
                var importedSkin = _importedSkinFor(pendingSkins[ps].object,
                                                    pendingSkins[ps].skin, boneMap)
                if (!importedSkin)
                    continue
                pendingSkins[ps].object.skin = importedSkin
                _touchObject(pendingSkins[ps].object, "skin")
            }
            if (created.length > 0) {
                selectionMode = "object"
                selectedVertices = []
                selectedEdges = []
                selectedFaces = []
                _setSelectedObjectIds(created)
            }
        })
        if (created.length === 0 && createdBones.length === 0) {
            notify(qsTr("导入失败：没有有效的网格或骨骼"), "warning")
            return 0
        }
        notify(qsTr("已导入 %1 个网格对象、%2 根骨骼")
               .arg(created.length).arg(createdBones.length), "success")
        return created.length
    }

    function exportBinaryParts() {
        var source = selectedObjectIds.length > 0 ? selectedObjects() : objects
        var parts = []
        for (var o = 0; o < source.length; ++o) {
            var object = source[o]
            if (!object || !object.mesh || object.visible === false)
                continue
            var mesh = object.mesh
            var positions = []
            var normals = []
            var uvs = []
            var world = objectWorldTransform(object)
            var q = world.quaternion
            for (var i = 0; i < mesh.vertexCount; ++i) {
                var p = objectWorldPoint(object, [mesh.vertices[i * 3],
                                                  mesh.vertices[i * 3 + 1],
                                                  mesh.vertices[i * 3 + 2]])
                positions.push(p[0], p[1], p[2])
                var n = M.quatRotate(q, [mesh.normals[i * 3], mesh.normals[i * 3 + 1],
                                         mesh.normals[i * 3 + 2]])
                var nl = Math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2])
                if (nl > 1e-8)
                    n = [n[0] / nl, n[1] / nl, n[2] / nl]
                else
                    n = [0, 1, 0]
                normals.push(n[0], n[1], n[2])
            }
            if (mesh.uvs && mesh.uvs.length === mesh.vertexCount * 2)
                uvs = Array.prototype.slice.call(mesh.uvs)
            var material = cloneMaterial(object.material)
            material.name = object.material ? object.material.name : qsTr("材质")
            parts.push({
                name: object.name,
                materialId: object.materialId || "",
                materialName: material.name,
                material: material,
                positions: positions,
                normals: normals,
                indices: Array.prototype.slice.call(mesh.indices),
                uvs: uvs
            })
        }
        return parts
    }

    function exportMeshText(format) {
        var source = selectedObjectIds.length > 0 ? selectedObjects() : objects
        if (source.length === 0)
            return ""
        if (format === "fbx")
            return FileFormats.stringifyFBX(source, sceneName)
        return FileFormats.stringifyOBJ(source)
    }

    function _newObjectMaterial(options) {
        options = options || {}
        if (options.materialId && materialById[options.materialId])
            return materialById[options.materialId]
        if (options.material)
            return _addMaterialEntry(options.material,
                                     _materialNameForPayload(options.material))
        return _defaultMaterial()
    }

    function _topLevelObjectSelection(ids) {
        var source = ids || []
        var requested = Object.create(null)
        for (var i = 0; i < source.length; ++i) {
            if (objectById[source[i]])
                requested[source[i]] = true
        }
        var result = []
        var seen = Object.create(null)
        for (var s = 0; s < source.length; ++s) {
            var object = objectById[source[s]]
            if (!object || seen[object.id])
                continue
            seen[object.id] = true
            var ancestorSelected = false
            var current = object.parentId ? objectById[object.parentId] : null
            var guard = 0
            while (current && guard++ < 128) {
                if (requested[current.id]) {
                    ancestorSelected = true
                    break
                }
                current = current.parentId ? objectById[current.parentId] : null
            }
            if (!ancestorSelected)
                result.push(object)
        }
        return result
    }

    function _selectedGroupIds(ids) {
        var source = ids || []
        var result = []
        var seen = Object.create(null)
        for (var i = 0; i < source.length; ++i) {
            var object = objectById[source[i]]
            if (!object || object.kind !== "group" || seen[object.id])
                continue
            seen[object.id] = true
            result.push(object.id)
        }
        return result
    }

    function _objectDepth(id) {
        var depth = 0
        var object = objectById[id]
        var guard = 0
        while (object && object.parentId && guard++ < 128) {
            ++depth
            object = objectById[object.parentId]
        }
        return depth
    }

    function _selectionCenterWorld(selection) {
        var points = []
        for (var i = 0; i < selection.length; ++i) {
            var meshes = meshObjectsUnder(selection[i])
            for (var m = 0; m < meshes.length; ++m) {
                var corners = Mesh.boundsCorners(meshes[m].mesh.bounds)
                for (var c = 0; c < corners.length; ++c)
                    points.push(objectWorldPoint(meshes[m], corners[c]))
            }
        }
        if (points.length === 0) {
            for (var o = 0; o < selection.length; ++o)
                points.push(objectWorldTransform(selection[o]).position)
        }
        if (points.length === 0)
            return [0, 0, 0]
        var min = [1e9, 1e9, 1e9]
        var max = [-1e9, -1e9, -1e9]
        for (var p = 0; p < points.length; ++p) {
            for (var a = 0; a < 3; ++a) {
                min[a] = Math.min(min[a], points[p][a])
                max[a] = Math.max(max[a], points[p][a])
            }
        }
        return [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5,
                (min[2] + max[2]) * 0.5]
    }

    function groupSelectedObjects(ids, name) {
        lastError = ""
        var source = ids && ids.length > 0 ? ids : selectedObjectIds
        var selection = _topLevelObjectSelection(source)
        if (selection.length < 2) {
            lastError = qsTr("至少选择两个对象才能分组")
            notify(lastError, "warning")
            return null
        }
        var parentId = selection[0].parentId || ""
        for (var i = 1; i < selection.length; ++i) {
            if ((selection[i].parentId || "") !== parentId) {
                parentId = ""
                break
            }
        }
        var localPosition = _selectionCenterWorld(selection)
        if (parentId !== "") {
            var parentWorld = objectWorldTransform(parentId)
            if (parentWorld) {
                localPosition = M.inverseTransformPoint(
                    parentWorld.position, parentWorld.rotation, parentWorld.scale,
                    localPosition)
            }
        }
        if (selectionMode !== "object")
            setSelectionMode("object")
        var result = null
        performEdit(qsTr("分组对象"), function() {
            var group = _createObject("group", {
                group: true,
                name: uniqueObjectName(String(name || qsTr("组")).trim() || qsTr("组")),
                parentId: parentId,
                position: localPosition
            })
            _appendObject(group)
            for (var s = 0; s < selection.length; ++s) {
                _reparentObjectPreservingWorld(selection[s], group.id, true)
                _touchSubtree(selection[s], "transform")
            }
            _rebuildObjectModel()
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            _setSelectedObjectIds([group.id])
            result = group
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已分组 %1 个对象").arg(selection.length), "success")
        return result
    }

    function ungroupSelectedObjects(ids) {
        lastError = ""
        var source = ids && ids.length > 0 ? ids : selectedObjectIds
        var groups = _selectedGroupIds(source)
        if (groups.length === 0) {
            lastError = qsTr("没有选中组")
            notify(lastError, "warning")
            return []
        }
        groups.sort(function(a, b) {
            return _objectDepth(b) - _objectDepth(a)
        })
        if (selectionMode !== "object")
            setSelectionMode("object")
        var released = []
        var releasedSeen = Object.create(null)
        var removed = []
        performEdit(qsTr("取消分组"), function() {
            for (var g = 0; g < groups.length; ++g) {
                var group = objectById[groups[g]]
                if (!group)
                    continue
                var parentId = group.parentId || ""
                var children = objectChildren(group.id)
                for (var c = 0; c < children.length; ++c) {
                    _reparentObjectPreservingWorld(children[c], parentId, true)
                    _touchSubtree(children[c], "transform")
                    if (!releasedSeen[children[c].id]) {
                        releasedSeen[children[c].id] = true
                        released.push(children[c].id)
                    }
                }
                var kept = []
                for (var o = 0; o < objects.length; ++o) {
                    if (objects[o].id !== group.id)
                        kept.push(objects[o])
                }
                var detached = Object.create(null)
                detached[group.id] = true
                detachAnnotations(detached)
                objects = kept
                delete objectById[group.id]
                delete objectCollapsedIds[group.id]
                objectRemoved(group.id)
                removed.push(group.id)
            }
            _rebuildObjectMap()
            _rebuildObjectModel()
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            _setSelectedObjectIds(released)
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已取消 %1 个组").arg(removed.length), "success")
        return { released: released.slice(), groups: removed.slice() }
    }

    function addGroup(name) {
        var result = null
        performEdit(qsTr("添加空组"), function() {
            var group = _createObject("group", {
                group: true,
                name: uniqueObjectName(name || qsTr("组"))
            })
            _appendObject(group)
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            _setSelectedObjectIds([group.id])
            result = group
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已添加 %1").arg(result ? result.name : qsTr("组")), "success")
        return result
    }

    function addCustomMesh(vertices, faces, options) {
        options = options || {}
        lastError = ""
        if (!vertices || vertices.length < 3) {
            lastError = qsTr("自定义网格至少需要 3 个顶点")
            notify(lastError, "error")
            return null
        }
        if (!faces || faces.length === 0) {
            lastError = qsTr("自定义网格至少需要 1 个面")
            notify(lastError, "error")
            return null
        }
        var positions = []
        for (var v = 0; v < vertices.length; ++v) {
            var vertex = vertices[v]
            if (!vertex || vertex.length !== 3) {
                lastError = qsTr("第 %1 个顶点不是 [x, y, z]").arg(v + 1)
                notify(lastError, "error")
                return null
            }
            for (var a = 0; a < 3; ++a) {
                var coordinate = Number(vertex[a])
                if (!isFinite(coordinate)) {
                    lastError = qsTr("第 %1 个顶点包含非有限数值").arg(v + 1)
                    notify(lastError, "error")
                    return null
                }
                positions.push(coordinate)
            }
        }
        var cleanFaces = []
        var seenFaces = Object.create(null)
        for (var f = 0; f < faces.length; ++f) {
            var face = faces[f]
            if (!face || face.length < 3) {
                lastError = qsTr("第 %1 个面少于 3 个顶点").arg(f + 1)
                notify(lastError, "error")
                return null
            }
            var clean = []
            var seen = Object.create(null)
            for (var c = 0; c < face.length; ++c) {
                var index = Number(face[c])
                if (!isFinite(index) || Math.round(index) !== index
                        || index < 0 || index >= vertices.length) {
                    lastError = qsTr("第 %1 个面包含无效顶点索引").arg(f + 1)
                    notify(lastError, "error")
                    return null
                }
                if (seen[index]) {
                    lastError = qsTr("第 %1 个面重复使用了顶点 %2").arg(f + 1).arg(index)
                    notify(lastError, "error")
                    return null
                }
                seen[index] = true
                clean.push(index)
            }
            var faceKey = clean.slice().sort(function(x, y) { return x - y }).join(",")
            if (seenFaces[faceKey]) {
                lastError = qsTr("第 %1 个面与前面的面重复").arg(f + 1)
                notify(lastError, "error")
                return null
            }
            seenFaces[faceKey] = true
            cleanFaces.push(clean)
        }
        var mesh = Mesh.fromFaces(positions, cleanFaces)
        if (!mesh || mesh.faces.length !== cleanFaces.length) {
            lastError = qsTr("自定义网格包含退化或无效的面")
            notify(lastError, "error")
            return null
        }
        var result = null
        performEdit(qsTr("添加自定义网格"), function() {
            var material = _newObjectMaterial(options)
            result = _createObject("custom", {
                name: options.name || uniqueObjectName(qsTr("自定义网格")),
                parentId: options.parentId,
                position: options.position,
                rotation: options.rotation,
                scale: options.scale,
                mesh: mesh,
                materialId: material.id,
                material: material
            })
            _appendObject(result)
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            _setSelectedObjectIds([result.id])
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已添加 %1").arg(result.name), "success")
        return result
    }

    function addPrimitive(kind, options) {
        options = options || {}
        if (!Mesh.primitiveDef(kind) && kind !== "barrelLid" && kind !== "eyePair") {
            notify(qsTr("未知的网格类型：%1").arg(kind), "error")
            return null
        }
        var result = null
        performEdit(qsTr("添加 %1").arg(Mesh.defaultName(kind)), function() {
            var material = _newObjectMaterial(options)
            var createOptions = {}
            for (var key in options)
                createOptions[key] = options[key]
            createOptions.materialId = material.id
            createOptions.material = material
            result = _createObject(kind, createOptions)
            _appendObject(result)
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            _setSelectedObjectIds([result.id])
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已添加 %1").arg(result.name), "success")
        return result
    }

    function deleteObjects(ids) {
        var requested = ids || selectedObjectIds
        var toDelete = Object.create(null)
        for (var i = 0; i < requested.length; ++i)
            toDelete[requested[i]] = true
        for (var d = 0; d < requested.length; ++d) {
            var descendants = objectDescendantIds(requested[d])
            for (var di = 0; di < descendants.length; ++di)
                toDelete[descendants[di]] = true
        }
        var any = false
        for (var key in toDelete) {
            if (objectById[key])
                any = true
        }
        if (!any)
            return
        performEdit(qsTr("删除对象"), function() {
            var removed = []
            var kept = []
            for (var o = 0; o < objects.length; ++o) {
                if (toDelete[objects[o].id])
                    removed.push(objects[o].id)
                else
                    kept.push(objects[o])
            }
            detachAnnotations(toDelete)
            objects = kept
            _rebuildObjectMap()
            _rebuildObjectModel()
            for (var r = 0; r < removed.length; ++r) {
                delete objectCollapsedIds[removed[r]]
                objectRemoved(removed[r])
            }
            var remaining = []
            for (var s = 0; s < selectedObjectIds.length; ++s) {
                if (!toDelete[selectedObjectIds[s]] && objectById[selectedObjectIds[s]])
                    remaining.push(selectedObjectIds[s])
            }
            _setSelectedObjectIds(remaining)
            if ((selectionMode === "vertex" || selectionMode === "edge"
                    || selectionMode === "face") && !activeObjectData) {
                selectionMode = "object"
                selectedVertices = []
                selectedEdges = []
                selectedFaces = []
            }
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已删除对象"), "info")
    }

    function deleteSelectedObjects() {
        deleteObjects(selectedObjectIds)
    }

    function duplicateSelectedObjects() {
        if (selectedObjectIds.length === 0) {
            notify(qsTr("没有选中对象"), "info")
            return
        }
        var newIds = []
        performEdit(qsTr("复制对象"), function() {
            var sourceIds = []
            var copies = Object.create(null)
            for (var i = 0; i < selectedObjectIds.length; ++i) {
                var source = objectById[selectedObjectIds[i]]
                if (!source)
                    continue
                var copy = cloneObject(source)
                copy.id = _newObjectId(source.kind)
                copy.uuid = Identity.uuid()
                copy.name = uniqueObjectName(source.name + " " + qsTr("副本"))
                copy.parentId = source.parentId || ""
                copy.position[0] += 0.35
                copy.position[2] += 0.25
                copies[source.id] = copy
                sourceIds.push(source.id)
                _appendObject(copy)
                newIds.push(copy.id)
            }
            for (var c = 0; c < sourceIds.length; ++c) {
                var original = objectById[sourceIds[c]]
                if (original && original.parentId && copies[original.parentId])
                    copies[sourceIds[c]].parentId = copies[original.parentId].id
            }
            _rebuildObjectModel()
            selectionMode = "object"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            _setSelectedObjectIds(newIds)
            _refreshInteraction()
            selectionChanged()
        })
        notify(qsTr("已复制 %1 个对象").arg(newIds.length), "success")
    }

    function renameObject(id, name) {
        var object = objectById[id]
        if (!object)
            return
        var next = (name || "").trim()
        if (!next || next === object.name)
            return
        performEdit(qsTr("重命名对象"), function() {
            object.name = next
            _updateObjectRow(object)
            _touchObject(object, "name")
        })
    }

    function setObjectVisible(id, visible) {
        var object = objectById[id]
        if (!object)
            return
        performEdit(qsTr("切换可见性"), function() {
            object.visible = visible
            _updateObjectRow(object)
            _touchObject(object, "visibility")
        })
    }

    function setObjectLocked(id, locked) {
        var object = objectById[id]
        if (!object)
            return
        performEdit(qsTr("切换锁定"), function() {
            object.locked = locked
            if (locked && selectionMode === "vertex")
                selectionMode = "object"
            _updateObjectRow(object)
            _touchObject(object, "lock")
        })
    }

    function _touchObject(object, aspect) {
        _updateObjectRow(object)
        dataRevision++
        if (object.id === activeObjectId)
            activeObjectData = object
        objectChanged(object.id, aspect)
        _refreshInteraction()
    }

    // -----------------------------------------------------------------
    // Object transforms

    function _ensureTransformable(object) {
        if (!object)
            return false
        if (object.locked) {
            notify(qsTr("“%1”已锁定").arg(object.name), "warning")
            return false
        }
        if (isSkinned(object)) {
            notify(qsTr("“%1”已蒙皮，请先解除绑定再移动对象，或直接编辑骨骼").arg(object.name),
                   "warning")
            return false
        }
        return true
    }

    function canTransformSelection() {
        if (activeAnnotationId) return transformTool === "move"
        if (selectionMode === "bone")
            return !!activeBoneData
        if (selectionMode === "vertex")
            return !!activeEditableObject() && selectedVertices.length > 0
        if (selectionMode === "edge")
            return !!activeEditableObject() && selectedEdges.length > 0
        if (selectionMode === "face")
            return !!activeEditableObject() && selectedFaces.length > 0
        if (selectedObjectIds.length === 0)
            return false
        for (var i = 0; i < selectedObjectIds.length; ++i) {
            var object = objectById[selectedObjectIds[i]]
            if (!object || object.locked || isSkinned(object))
                return false
        }
        return true
    }

    function whySelectionCannotTransform() {
        if (selectionMode === "bone")
            return activeBoneData ? "" : qsTr("没有选中的关节")
        if (selectionMode === "vertex")
            return activeEditableObject() && selectedVertices.length > 0
                   ? "" : qsTr("没有可编辑的顶点")
        if (selectionMode === "edge")
            return activeEditableObject() && selectedEdges.length > 0
                   ? "" : qsTr("没有选中的边")
        if (selectionMode === "face")
            return activeEditableObject() && selectedFaces.length > 0
                   ? "" : qsTr("没有选中的面")
        for (var i = 0; i < selectedObjectIds.length; ++i) {
            var object = objectById[selectedObjectIds[i]]
            if (object && object.locked)
                return qsTr("“%1”已锁定").arg(object.name)
            if (object && isSkinned(object))
                return qsTr("“%1”已蒙皮，请先解除绑定或直接编辑骨骼").arg(object.name)
        }
        return qsTr("没有选中的对象")
    }

    // Relocate an object's local origin without moving its contents. The
    // origin lives in parent space, while vertices, notes and direct child
    // translations must all receive the same correction in object space.
    function setObjectOrigin(id, worldPoint) {
        var object = objectById[id]
        if (bonePreviewActive || !Notes.triple(worldPoint) || !_ensureTransformable(object))
            return false
        var world = objectWorldTransform(object)
        if (world.scale.some(function(s) { return !isFinite(s) || Math.abs(s) < 1e-9 })) {
            notify(qsTr("缩放为零，无法移动轴心"), "warning")
            return false
        }
        if (M.distance(worldPoint, world.position) < 1e-9)
            return true
        var delta = objectWorldToLocalPoint(object, worldPoint)
        var position = object.parentId ? objectWorldToLocalPoint(object.parentId, worldPoint)
                                       : worldPoint.slice()
        if (!Notes.triple(delta) || !Notes.triple(position))
            return false
        performEdit(qsTr("移动轴心"), function() {
            object.position = position
            // Pure translation leaves normals, UV seams and topology intact.
            if (object.mesh) {
                for (var buffer of [object.mesh.uniquePositions, object.mesh.vertices]) {
                    for (var i = 0; i < buffer.length; ++i)
                        buffer[i] -= delta[i % 3]
                }
                Mesh.computeBounds(object.mesh)
            }
            for (var child of objectChildren(id))
                child.position = M.sub(child.position, delta)
            annotations = annotations.map(function(note) {
                if (note.objectId !== id) return note
                return Object.assign({}, note, { position: M.sub(note.position, delta) })
            })
            if (object.mesh)
                objectChanged(id, "mesh")
            _touchObject(object, "transform")
        })
        return true
    }

    function centerObjectOrigin(id) {
        var object = objectById[id]
        if (!object) return false
        var bounds = object.mesh && object.mesh.bounds
        var center = bounds ? objectWorldPoint(object, M.mul(M.add(bounds.min, bounds.max), 0.5))
                            : _selectionCenterWorld([object])
        return setObjectOrigin(id, center)
    }

    function originToComponents() {
        if (!componentMode || !activeEditableObject() || faceCreateActive) return false
        var ids = selectedComponentVertices()
        if (!ids.length) return false
        var center = [0, 0, 0]
        for (var i of ids)
            center = M.add(center, Mesh.uniqueVertexPosition(activeObjectData.mesh, i))
        return setObjectOrigin(activeObjectId, objectWorldPoint(activeObjectData, M.mul(center, 1/ids.length)))
    }

    function setObjectTransform(id, patch) {
        var object = objectById[id]
        if (!_ensureTransformable(object))
            return false
        performEdit(qsTr("变换对象"), function() {
            if (patch.position)
                object.position = patch.position.slice()
            if (patch.rotation)
                object.rotation = patch.rotation.slice()
            if (patch.scale)
                object.scale = patch.scale.slice()
            _touchSubtree(object, "transform")
        })
        return true
    }

    function translateSelection(delta) {
        if (activeAnnotationId) {
            var a = annotation(activeAnnotationId)
            a.position = M.add(a.position, delta)
            saveAnnotation(a, false)
            return
        }
        if (selectionMode === "bone") {
            if (bonePreviewActive) {
                notify(qsTr("预览模式只支持旋转和 IK 控制点；退出预览后可移动关节"), "info")
                return
            }
            if (activeBoneData) {
                _moveBoneSubtree(activeBoneData, delta)
                _afterBoneTransform()
            }
            return
        }
        if (selectionMode === "vertex") {
            _moveSelectedVertices(delta)
            return
        }
        if (selectionMode === "edge" || selectionMode === "face") {
            _moveSelectedComponents(delta)
            return
        }
        var moved = false
        var roots = _topLevelObjectSelection(selectedObjectIds)
        for (var object of roots) {
            if (!object || object.locked || isSkinned(object))
                continue
            var world = objectWorldTransform(object)
            var target = M.add(world.position, delta)
            var parentWorld = objectParentWorldTransform(object)
            object.position = parentWorld
                    ? M.inverseTransformPoint(parentWorld.position, parentWorld.rotation,
                                              parentWorld.scale, target)
                    : target
            _touchSubtree(object, "transform")
            moved = true
        }
        if (moved)
            _refreshInteraction()
    }

    function rotateSelection(axis, degrees) {
        if (Math.abs(degrees) < 1e-7)
            return
        var qDelta = M.quatFromAxisAngle(axis, degrees)
        if (selectionMode === "bone") {
            if (activeBoneData) {
                _rotateBoneSubtree(activeBoneData, qDelta)
                if (bonePreviewActive)
                    _clampPreviewBone(activeBoneData)
                _afterBoneTransform()
            }
            return
        }
        if (selectionMode === "vertex") {
            _rotateSelectedVertices(axis, degrees)
            return
        }
        if (selectionMode === "edge" || selectionMode === "face") {
            _rotateSelectedComponents(axis, degrees)
            return
        }
        var pivot = [gizmoPivot.x, gizmoPivot.y, gizmoPivot.z]
        var roots = _topLevelObjectSelection(selectedObjectIds)
        for (var object of roots) {
            if (!object || object.locked || isSkinned(object))
                continue
            var world = objectWorldTransform(object)
            var rotatedPosition = M.add(pivot, M.quatRotate(qDelta,
                                                            M.sub(world.position, pivot)))
            var parentWorld = objectParentWorldTransform(object)
            var localQ = parentWorld ? M.quatMul(M.quatConjugate(parentWorld.quaternion),
                                                 M.quatMul(qDelta, world.quaternion))
                                     : M.quatMul(qDelta, world.quaternion)
            object.rotation = M.eulerFromQuat(localQ)
            object.position = parentWorld
                    ? M.inverseTransformPoint(parentWorld.position, parentWorld.rotation,
                                              parentWorld.scale, rotatedPosition)
                    : rotatedPosition
            _touchSubtree(object, "transform")
        }
        _refreshInteraction()
    }

    function scaleSelection(factors) {
        if (selectionMode === "bone")
            return
        if (selectionMode === "vertex") {
            _scaleSelectedVertices(factors)
            return
        }
        if (selectionMode === "edge" || selectionMode === "face") {
            _scaleSelectedComponents(factors)
            return
        }
        var pivot = [gizmoPivot.x, gizmoPivot.y, gizmoPivot.z]
        var roots = _topLevelObjectSelection(selectedObjectIds)
        for (var object of roots) {
            if (!object || object.locked || isSkinned(object))
                continue
            var world = objectWorldTransform(object)
            var offset = M.sub(world.position, pivot)
            var scaledPosition = M.add(pivot, scaleOffset(offset, factors))
            var parentWorld = objectParentWorldTransform(object)
            var desiredScale = [world.scale[0] * factors[0],
                                world.scale[1] * factors[1],
                                world.scale[2] * factors[2]]
            object.scale = parentWorld
                    ? [Math.max(0.0001, desiredScale[0] / parentWorld.scale[0]),
                       Math.max(0.0001, desiredScale[1] / parentWorld.scale[1]),
                       Math.max(0.0001, desiredScale[2] / parentWorld.scale[2])]
                    : desiredScale
            object.position = parentWorld
                    ? M.inverseTransformPoint(parentWorld.position, parentWorld.rotation,
                                              parentWorld.scale, scaledPosition)
                    : scaledPosition
            _touchSubtree(object, "transform")
        }
        _refreshInteraction()
    }

    // -----------------------------------------------------------------
    // Vertex editing

    function _selectedVertexWorldPoints() {
        if (!activeObjectData || selectedVertices.length === 0)
            return []
        var result = []
        var object = activeObjectData
        for (var i = 0; i < selectedVertices.length; ++i) {
            var local = Mesh.uniqueVertexPosition(object.mesh, selectedVertices[i])
            result.push(objectWorldPoint(object, local))
        }
        return result
    }

    function selectedComponentVertices() {
        var object = activeObjectData
        if (!object)
            return []
        if (selectionMode === "vertex")
            return selectedVertices.slice()
        var mesh = object.mesh
        var seen = Object.create(null)
        var result = []
        function add(id) {
            if (id >= 0 && !seen[id]) {
                seen[id] = true
                result.push(id)
            }
        }
        if (selectionMode === "edge") {
            for (var i = 0; i < selectedEdges.length; ++i) {
                var e = selectedEdges[i] * 2
                if (e + 1 < mesh.edges.length) {
                    add(mesh.edges[e])
                    add(mesh.edges[e + 1])
                }
            }
        } else if (selectionMode === "face") {
            for (var f = 0; f < selectedFaces.length; ++f) {
                var face = mesh.faces[selectedFaces[f]]
                if (!face)
                    continue
                for (var v = 0; v < face.length; ++v)
                    add(face[v])
            }
        }
        return result
    }

    function _selectedComponentWorldPoints() {
        var object = activeObjectData
        if (!object)
            return []
        var ids = selectedComponentVertices()
        var result = []
        for (var i = 0; i < ids.length; ++i) {
            var local = Mesh.uniqueVertexPosition(object.mesh, ids[i])
            result.push(objectWorldPoint(object, local))
        }
        return result
    }

    function _moveSelectedComponents(worldDelta) {
        var object = activeEditableObject()
        if (!object || (selectionMode !== "edge" && selectionMode !== "face"))
            return
        var ids = selectedComponentVertices()
        if (ids.length === 0)
            return
        var world = objectWorldTransform(object)
        var qInv = M.quatConjugate(M.quatFromEuler(world.rotation))
        var local = M.quatRotate(qInv, worldDelta)
        local = [local[0] / world.scale[0], local[1] / world.scale[1],
                 local[2] / world.scale[2]]
        Mesh.moveUniqueVertices(object.mesh, ids, local)
        _touchObject(object, "mesh")
    }

    function _rotateUniqueVertices(object, ids, axis, degrees) {
        var pivot = [gizmoPivot.x, gizmoPivot.y, gizmoPivot.z]
        var qDelta = M.quatFromAxisAngle(axis, degrees)
        var updates = []
        for (var i = 0; i < ids.length; ++i) {
            var local = Mesh.uniqueVertexPosition(object.mesh, ids[i])
            var world = objectWorldPoint(object, local)
            var offset = M.sub(world, pivot)
            var rotated = M.add(pivot, M.quatRotate(qDelta, offset))
            updates.push({ index: ids[i],
                           position: objectWorldToLocalPoint(object, rotated) })
        }
        _writeUniquePositions(object, updates)
    }

    function _scaleUniqueVertices(object, ids, factors) {
        var pivot = [gizmoPivot.x, gizmoPivot.y, gizmoPivot.z]
        var updates = []
        for (var i = 0; i < ids.length; ++i) {
            var local = Mesh.uniqueVertexPosition(object.mesh, ids[i])
            var world = objectWorldPoint(object, local)
            var offset = M.sub(world, pivot)
            var scaled = M.add(pivot, scaleOffset(offset, factors))
            updates.push({ index: ids[i],
                           position: objectWorldToLocalPoint(object, scaled) })
        }
        _writeUniquePositions(object, updates)
    }

    function _rotateSelectedComponents(axis, degrees) {
        var object = activeEditableObject()
        if (!object || (selectionMode !== "edge" && selectionMode !== "face"))
            return
        var ids = selectedComponentVertices()
        if (ids.length > 0)
            _rotateUniqueVertices(object, ids, axis, degrees)
    }

    function _scaleSelectedComponents(factors) {
        var object = activeEditableObject()
        if (!object || (selectionMode !== "edge" && selectionMode !== "face"))
            return
        var ids = selectedComponentVertices()
        if (ids.length > 0)
            _scaleUniqueVertices(object, ids, factors)
    }

    function _writeUniquePositions(object, updates) {
        var mesh = object.mesh
        for (var i = 0; i < updates.length; ++i) {
            var id = updates[i].index
            var group = mesh.uniqueToVertices[id]
            if (!group)
                continue
            var u = id * 3
            mesh.uniquePositions[u] = updates[i].position[0]
            mesh.uniquePositions[u + 1] = updates[i].position[1]
            mesh.uniquePositions[u + 2] = updates[i].position[2]
            for (var g = 0; g < group.length; ++g) {
                var vi = group[g] * 3
                mesh.vertices[vi] = updates[i].position[0]
                mesh.vertices[vi + 1] = updates[i].position[1]
                mesh.vertices[vi + 2] = updates[i].position[2]
            }
        }
        Mesh.refreshAfterVertexEdit(mesh)
        _touchObject(object, "mesh")
    }

    function _moveSelectedVertices(worldDelta) {
        var object = activeEditableObject()
        if (!object || selectionMode !== "vertex" || selectedVertices.length === 0)
            return
        var world = objectWorldTransform(object)
        var qInv = M.quatConjugate(M.quatFromEuler(world.rotation))
        var local = M.quatRotate(qInv, worldDelta)
        local = [local[0] / world.scale[0], local[1] / world.scale[1],
                 local[2] / world.scale[2]]
        Mesh.moveUniqueVertices(object.mesh, selectedVertices, local)
        _touchObject(object, "mesh")
    }

    function _rotateSelectedVertices(axis, degrees) {
        var object = activeEditableObject()
        if (!object || selectionMode !== "vertex" || selectedVertices.length === 0)
            return
        _rotateUniqueVertices(object, selectedVertices, axis, degrees)
    }

    function _scaleSelectedVertices(factors) {
        var object = activeEditableObject()
        if (!object || selectionMode !== "vertex" || selectedVertices.length === 0)
            return
        _scaleUniqueVertices(object, selectedVertices, factors)
    }

    function moveObjectVertices(objectId, indices, worldDelta) {
        var object = objectById[objectId]
        if (!object || isSkinned(object) || object.locked) {
            lastError = qsTr("对象不存在、已锁定或已蒙皮")
            return false
        }
        performEdit(qsTr("移动顶点"), function() {
            var world = objectWorldTransform(object)
            var qInv = M.quatConjugate(M.quatFromEuler(world.rotation))
            var local = M.quatRotate(qInv, worldDelta)
            local = [local[0] / world.scale[0], local[1] / world.scale[1],
                     local[2] / world.scale[2]]
            Mesh.moveUniqueVertices(object.mesh, indices || [], local)
            _touchObject(object, "mesh")
        })
        return true
    }

    // Move many welded vertices in one edit transaction. Each move is
    // [vertexIndex, worldDx, worldDy, worldDz]. All indices are validated by
    // the caller before this runs, so a bad move cannot leave a partial edit.
    function moveObjectVerticesBatch(objectId, moves) {
        var object = objectById[objectId]
        if (!object || !object.mesh || isSkinned(object) || object.locked) {
            lastError = qsTr("对象不存在、已锁定或已蒙皮")
            return false
        }
        if (!moves || moves.length === 0) {
            lastError = qsTr("顶点移动列表为空")
            return false
        }
        performEdit(qsTr("移动顶点"), function() {
            var world = objectWorldTransform(object)
            var qInv = M.quatConjugate(M.quatFromEuler(world.rotation))
            var localMoves = []
            for (var i = 0; i < moves.length; ++i) {
                var move = moves[i]
                var local = M.quatRotate(qInv, [move[1], move[2], move[3]])
                localMoves.push([move[0], local[0] / world.scale[0],
                                 local[1] / world.scale[1], local[2] / world.scale[2]])
            }
            Mesh.moveUniqueVerticesBatch(object.mesh, localMoves)
            _touchObject(object, "mesh")
        })
        return true
    }

    // -----------------------------------------------------------------
    // Topology operations

    function _selectedEdgePairs() {
        var object = activeObjectData
        var result = []
        if (!object)
            return result
        var mesh = object.mesh
        for (var i = 0; i < selectedEdges.length; ++i) {
            var at = selectedEdges[i] * 2
            if (at + 1 < mesh.edges.length)
                result.push([mesh.edges[at], mesh.edges[at + 1]])
        }
        return result
    }

    function _extrudeDistance(object) {
        if (!object)
            return 0.2
        var b = object.mesh.bounds
        var dx = b.max[0] - b.min[0]
        var dy = b.max[1] - b.min[1]
        var dz = b.max[2] - b.min[2]
        return M.clamp(Math.sqrt(dx * dx + dy * dy + dz * dz) * 0.06, 0.02, 0.6)
    }

    function _componentOperationReady(mode, count, label) {
        if (!activeObjectData) {
            notify(qsTr("请先选择一个网格对象"), "info")
            return false
        }
        if (!activeEditableObject()) {
            notify(qsTr("该对象已锁定或已蒙皮，无法进行拓扑编辑"), "warning")
            return false
        }
        if (selectionMode !== mode) {
            notify(qsTr("请先切换到%1模式").arg(label), "info")
            return false
        }
        if (count === 0) {
            notify(qsTr("请先选择%1").arg(label), "info")
            return false
        }
        return true
    }

    function splitSelectedEdges() {
        if (loopCutActive)
            endLoopCut()
        if (!_componentOperationReady("edge", selectedEdges.length, qsTr("边")))
            return false
        var object = activeEditableObject()
        var mesh = object.mesh
        var pairs = _selectedEdgePairs()
        var result = null
        performEdit(qsTr("拆分边并添加顶点"), function() {
            result = Mesh.splitEdges(mesh, pairs)
            if (!result)
                return
            selectedVertices = result.newVertices.slice()
            selectedEdges = []
            selectedFaces = []
            selectionMode = "vertex"
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("无法拆分选中的边"), "warning")
            return false
        }
        notify(qsTr("已添加 %1 个顶点").arg(result.newVertices.length), "success")
        return true
    }

    function mergeSelectedVertices() {
        if (faceCreateActive) {
            notify(qsTr("请先完成或取消生成面"), "info")
            return false
        }
        if (!_componentOperationReady("vertex", selectedVertices.length, qsTr("顶点")))
            return false
        if (selectedVertices.length < 2) {
            notify(qsTr("合并至少需要选择两个顶点"), "info")
            return false
        }
        var object = activeEditableObject()
        var mesh = object.mesh
        var result = null
        performEdit(qsTr("合并顶点"), function() {
            result = Mesh.mergeVertices(mesh, selectedVertices)
            if (!result)
                return
            selectedVertices = result.target >= 0 ? [result.target] : []
            selectedEdges = []
            selectedFaces = []
            selectionMode = "vertex"
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("合并失败：顶点所属的面会全部退化"), "warning")
            return false
        }
        notify(qsTr("已合并 %1 个顶点").arg(result.mergedVertices), "success")
        return true
    }

    function deleteSelectedVertices() {
        if (faceCreateActive) {
            notify(qsTr("请先完成或取消生成面"), "info")
            return false
        }
        if (!_componentOperationReady("vertex", selectedVertices.length, qsTr("顶点")))
            return false
        var object = activeEditableObject()
        var mesh = object.mesh
        var count = selectedVertices.length
        var result = null
        performEdit(qsTr("删除顶点"), function() {
            result = Mesh.deleteVertices(mesh, selectedVertices)
            if (!result)
                return
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("无法删除选中的顶点"), "warning")
            return false
        }
        notify(qsTr("已删除 %1 个顶点和 %2 个面").arg(count).arg(result.removedFaces),
               "success")
        return true
    }

    function deleteSelectedFaces() {
        if (!_componentOperationReady("face", selectedFaces.length, qsTr("面")))
            return false
        var object = activeEditableObject()
        var mesh = object.mesh
        var result = null
        performEdit(qsTr("删除面"), function() {
            result = Mesh.deleteFaces(mesh, selectedFaces)
            if (!result)
                return
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("无法删除选中的面"), "warning")
            return false
        }
        notify(qsTr("已删除 %1 个面").arg(result.removedFaces), "success")
        return true
    }

    function deleteSelectedEdges() {
        if (!_componentOperationReady("edge", selectedEdges.length, qsTr("边")))
            return false
        var object = activeEditableObject()
        var mesh = object.mesh
        var pairs = _selectedEdgePairs()
        var result = null
        performEdit(qsTr("删除边及相邻面"), function() {
            result = Mesh.deleteEdges(mesh, pairs)
            if (!result)
                return
            selectedVertices = []
            selectedEdges = []
            selectedFaces = []
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("无法删除选中的边"), "warning")
            return false
        }
        notify(qsTr("已删除 %1 个面").arg(result.removedFaces), "success")
        return true
    }

    function extrudeSelectedEdges(customDistance) {
        if (loopCutActive)
            endLoopCut()
        if (!_componentOperationReady("edge", selectedEdges.length, qsTr("边")))
            return false
        var object = activeEditableObject()
        var mesh = object.mesh
        var pairs = _selectedEdgePairs()
        var distance = customDistance && customDistance > 0
                       ? customDistance : _extrudeDistance(object)
        var result = null
        performEdit(qsTr("挤出边"), function() {
            result = Mesh.extrudeEdges(mesh, pairs, distance)
            if (!result)
                return
            selectedEdges = result.newEdges.slice()
            selectedVertices = []
            selectedFaces = []
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("无法挤出选中的边"), "warning")
            return false
        }
        notify(qsTr("已挤出 %1 条边，可继续 Ctrl+E").arg(result.newEdges.length), "success")
        return true
    }

    function extrudeSelectedFaces(customDistance) {
        if (loopCutActive)
            endLoopCut()
        if (!_componentOperationReady("face", selectedFaces.length, qsTr("面")))
            return false
        var object = activeEditableObject()
        var mesh = object.mesh
        var distance = customDistance && customDistance > 0
                       ? customDistance : _extrudeDistance(object)
        var result = null
        performEdit(qsTr("挤出面"), function() {
            result = Mesh.extrudeFaces(mesh, selectedFaces, distance)
            if (!result)
                return
            selectedFaces = result.newFaces.slice()
            selectedVertices = []
            selectedEdges = []
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (!result) {
            notify(qsTr("无法挤出选中的面"), "warning")
            return false
        }
        notify(qsTr("已挤出 %1 个面，可继续 Ctrl+E").arg(result.newFaces.length), "success")
        return true
    }

    function extrudeSelectedComponents() {
        if (selectionMode === "edge")
            return extrudeSelectedEdges()
        if (selectionMode === "face")
            return extrudeSelectedFaces()
        notify(qsTr("请切换到边或面模式后再挤出"), "info")
        return false
    }

    function _commitLoopCut(object, a, b, t) {
        // Run topology once on a copy. Keep the live mesh identity for views.
        var next = Mesh.clone(object.mesh)
        var result = Mesh.loopCutEdgeLoop(next, a, b, t)
        if (!result) return null
        performEdit(qsTr("环切"), function() {
            Object.assign(object.mesh, next)
            selectionMode = "edge"
            selectedEdges = result.selectedEdges.slice()
            selectedVertices = []
            selectedFaces = []
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        return result
    }

    function loopCutSelectedEdge(offset) {
        if (loopCutActive)
            endLoopCut()
        if (!_componentOperationReady("edge", selectedEdges.length, qsTr("边")))
            return false
        var object = activeEditableObject()
        var pairs = _selectedEdgePairs()
        if (pairs.length === 0)
            return false
        var t = (typeof offset === "number" && isFinite(offset))
                ? Math.max(0.001, Math.min(0.999, offset)) : 0.5
        var result = _commitLoopCut(object, pairs[0][0], pairs[0][1], t)
        if (!result) {
            notify(qsTr("这条边无法形成有效的四边面环，请换一条内部边"), "warning")
            return false
        }
        notify(qsTr("已添加环切边 %1 条").arg(result.selectedEdges.length), "success")
        return true
    }

    function previewLoopCutAt(edgeIndex, offset, plan) {
        var object = activeEditableObject()
        if (!object || edgeIndex < 0
                || edgeIndex * 2 + 1 >= object.mesh.edges.length) {
            clearLoopCutPreview()
            return false
        }
        var mesh = object.mesh
        loopCutSeedA = mesh.edges[edgeIndex * 2]
        loopCutSeedB = mesh.edges[edgeIndex * 2 + 1]
        var a = Mesh.uniqueVertexPosition(mesh, loopCutSeedA)
        var b = Mesh.uniqueVertexPosition(mesh, loopCutSeedB)
        var dir = [b[0] - a[0], b[1] - a[1], b[2] - a[2]]
        var dl = Math.sqrt(dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2])
        if (dl < 1e-8) {
            clearLoopCutPreview()
            return false
        }
        loopCutStart = a
        loopCutEnd = b
        loopCutOffset = Math.max(0.02, Math.min(0.98, offset))
        var preview = null
        try {
            preview = plan || Mesh.previewEdgeLoopCut(mesh, loopCutSeedA, loopCutSeedB,
                                              loopCutOffset)
        } catch (error) {
            preview = null
        }
        if (!preview || preview.segments.length === 0) {
            loopCutActive = false
            loopCutPreviewSegments = []
            return false
        }
        loopCutPreviewSegments = preview.segments
        loopCutActive = true
        return true
    }

    function clearLoopCutPreview() {
        if (!loopCutActive && loopCutPreviewSegments.length === 0)
            return
        loopCutActive = false
        loopCutPreviewSegments = []
    }

    function applyLoopCut() {
        if (!loopCutActive || loopCutPreviewSegments.length === 0)
            return false
        var object = activeEditableObject()
        if (!object)
            return false
        var result = _commitLoopCut(object, loopCutSeedA, loopCutSeedB, loopCutOffset)
        if (!result) {
            clearLoopCutPreview()
            return false
        }
        loopCutApplied++
        clearLoopCutPreview()
        _refreshInteraction()
        selectionChanged()
        notify(qsTr("已添加环切边 %1 条，可继续移动并点击；Esc 结束")
               .arg(result.selectedEdges.length), "success")
        return true
    }

    function endLoopCut() {
        if (!loopCutActive)
            return false
        loopCutActive = false
        loopCutPreviewSegments = []
        loopCutApplied = 0
        if (activeTopologyTool === "loopcut") {
            activeTopologyTool = ""
        }
        _refreshInteraction()
        selectionChanged()
        return true
    }

    function toggleLoopCutTool() {
        if (activeTopologyTool === "loopcut") {
            deactivateTopologyTool()
            return true
        }
        setTopologyTool("loopcut")
        return activeTopologyTool === "loopcut"
    }

    function deleteSelectedComponents() {
        if (loopCutActive)
            endLoopCut()
        if (selectionMode === "vertex")
            return deleteSelectedVertices()
        if (selectionMode === "edge")
            return deleteSelectedEdges()
        if (selectionMode === "face")
            return deleteSelectedFaces()
        return false
    }

    // -----------------------------------------------------------------
    // Face creation

    // A new polygon stays outside the document until it is valid.
    function appendDraftPoint(point) {
        if (activeTopologyTool !== "face" || activeEditableObject() || draftPoints.length >= 4) return
        draftPoints = draftPoints.concat([point])
        if (draftPoints.length === 4) commitDraftFace()
    }

    function commitDraftFace() {
        var pts = draftPoints
        if (pts.length < 3) return false
        var face = pts.length === 4 ? [0,1,2,3] : [0,1,2]
        var n = M.cross(M.sub(pts[1],pts[0]), M.sub(pts[2],pts[0]))
        if (M.lengthSquared(n) < 1e-16) {
            notify(qsTr("顶点共线，请用退格键撤回"), "warning")
            return false
        }
        var eye = M.cameraPosition([cameraTarget.x,cameraTarget.y,cameraTarget.z],
                                   cameraYaw,cameraPitch,cameraDistance)
        if (M.dot(n,M.sub(eye,pts[0])) < 0) face.reverse()
        activeTopologyTool = ""
        if (!addCustomMesh(pts, [face], {})) {
            activeTopologyTool = "face"
            draftPoints = pts
            return false
        }
        setSelectionMode("face")
        selectFaces([0], false, false)
        return true
    }

    function beginFaceCreation(keepTool) {
        if (loopCutActive)
            endLoopCut()
        var object = activeEditableObject()
        if (!object) {
            notify(qsTr("请先选择一个未锁定、未蒙皮的网格对象"), "warning")
            return false
        }
        if (selectionMode !== "vertex") {
            setSelectionMode("vertex", keepTool === true)
            if (selectionMode !== "vertex")
                return false
        }
        faceCreateActive = true
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
        notify(qsTr("点击 3–4 个顶点，选满 4 个自动生成；空白处点击可创建新顶点，Esc 取消"), "info")
        return true
    }

    function addFaceVertex(localPosition) {
        if (!faceCreateActive)
            return -1
        var object = activeEditableObject()
        if (!object || selectedVertices.length >= 4)
            return -1
        var index = -1
        performEdit(qsTr("添加顶点"), function() {
            index = Mesh.addVertex(object.mesh, localPosition)
            if (index < 0)
                return
            if (selectedVertices.indexOf(index) < 0)
                selectedVertices = selectedVertices.concat([index])
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        if (index >= 0 && selectedVertices.length === 4)
            finishFaceCreation()
        return index
    }

    function cancelFaceCreation() {
        if (!faceCreateActive)
            return
        faceCreateActive = false
        selectedVertices = []
        if (activeTopologyTool === "face")
            activeTopologyTool = ""
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function removeLastFaceVertex() {
        if (!faceCreateActive || selectedVertices.length === 0)
            return
        var list = selectedVertices.slice()
        list.pop()
        selectedVertices = list
        selectionRevision++
        _refreshInteraction()
        selectionChanged()
    }

    function addFaceToObject(objectId, vertexIndices, orientWorld) {
        lastError = ""
        var object = objectById[objectId]
        if (!object) {
            lastError = qsTr("对象不存在")
            return null
        }
        if (object.locked) {
            lastError = qsTr("对象已锁定")
            return null
        }
        if (isSkinned(object)) {
            lastError = qsTr("对象已蒙皮，请先解除绑定")
            return null
        }
        var localPoint = null
        if (orientWorld)
            localPoint = objectWorldToLocalPoint(object, orientWorld)
        if (activeObjectId !== objectId)
            _setSelectedObjectIds([objectId])
        // Preflight on a clone so a duplicate/degenerate face does not push an
        // empty undo entry.
        var probe = Mesh.clone(object.mesh)
        if (!Mesh.addFace(probe, vertexIndices, localPoint)) {
            lastError = qsTr("这些顶点无法生成有效的新面（可能已存在、共线或位于已有面内部）")
            return null
        }
        var result = null
        performEdit(qsTr("生成面"), function() {
            result = Mesh.addFace(object.mesh, vertexIndices, localPoint)
            if (!result)
                return
            faceCreateActive = false
            selectionMode = "face"
            selectedVertices = []
            selectedEdges = []
            selectedFaces = [result.faceIndex]
            selectionRevision++
            _touchObject(object, "mesh")
            selectionChanged()
        })
        return result
    }

    function finishFaceCreation() {
        if (!faceCreateActive)
            return false
        if (selectedVertices.length < 3 || selectedVertices.length > 4) {
            notify(qsTr("生成面需要 3 个或 4 个顶点"), "warning")
            return false
        }
        var object = activeEditableObject()
        if (!object)
            return false
        var target = [cameraTarget.x, cameraTarget.y, cameraTarget.z]
        var camWorld = M.cameraPosition(target, cameraYaw, cameraPitch, cameraDistance)
        var result = addFaceToObject(object.id, selectedVertices.slice(), camWorld)
        if (!result) {
            if (lastError !== "")
                notify(lastError, "warning")
            else
                notify(qsTr("这些顶点无法生成有效的新面（可能已存在或共线）"), "warning")
            return false
        }
        if (activeTopologyTool === "face") {
            activeTopologyTool = ""
            _refreshInteraction()
        }
        notify(result.vertices.length === 4 ? qsTr("已生成一个四边面")
                                            : qsTr("已生成一个三角面"), "success")
        return true
    }

    function _refreshVertexOverlay() {
        var points = []
        var needsVertices = selectionMode === "vertex"
                            || activeTopologyTool === "face"
        if (needsVertices && canPickComponents(activeObjectData)) {
            var object = activeObjectData
            var count = object.mesh.uniqueToVertices.length
            var t = objectWorldTransform(object)
            var selection = new Set(selectedVertices)
            for (var i = 0; i < count; ++i) {
                var local = Mesh.uniqueVertexPosition(object.mesh, i)
                var world = M.add(t.position, M.quatRotate(t.quaternion, M.hadamard(t.scale, local)))
                points.push({
                    index: i,
                    x: world[0],
                    y: world[1],
                    z: world[2],
                    selected: selection.has(i)
                })
            }
        }
        vertexPointData = points
    }

    // -----------------------------------------------------------------
    // Materials

    function setObjectMaterial(id, patch) {
        var object = objectById[id]
        if (!object)
            return false
        if (!object.materialId || !materialById[object.materialId]) {
            _ensureMaterialLibrary()
            if (!object.materialId)
                return false
        }
        return setMaterial(object.materialId, patch)
    }

    function setMaterial(materialId, patch) {
        var entry = materialById[materialId]
        if (!entry)
            return false
        performEdit(qsTr("调整材质"), function() {
            var next = cloneMaterial(entry)
            for (var key in patch)
                next[key] = patch[key]
            next.uuid = entry.uuid
            next.id = entry.id
            next.name = entry.name
            materialById[entry.id] = next
            var updated = []
            for (var i = 0; i < materials.length; ++i)
                updated.push(materials[i].id === entry.id ? next : materials[i])
            materials = updated
            for (var o = 0; o < objects.length; ++o) {
                var object = objects[o]
                if (object.materialId === entry.id) {
                    object.material = next
                    _touchObject(object, "material")
                }
            }
            if (activeMaterialId === entry.id)
                dataRevision++
        })
        return true
    }

    function createMaterial(presetId, assignToSelected) {
        var payload = (typeof presetId === "string" && presetId !== "")
                      ? Materials.fromPreset(presetId)
                      : Materials.defaultMaterial()
        var entry = null
        performEdit(qsTr("创建材质"), function() {
            entry = _addMaterialEntry(payload, _materialNameForPayload(payload))
            activeMaterialId = entry.id
            if (assignToSelected === true && selectedObjectIds.length > 0) {
                for (var i = 0; i < selectedObjectIds.length; ++i) {
                    var object = objectById[selectedObjectIds[i]]
                    if (!object)
                        continue
                    object.materialId = entry.id
                    object.material = entry
                    _touchObject(object, "material")
                }
            }
            dataRevision++
        })
        if (entry)
            notify(qsTr("已创建材质「%1」").arg(entry.name), "success")
        return entry
    }

    function previewMaterialDrop(id) {
        var obj = objectById[id]
        materialDropTarget = materialById[dragMaterialId] && obj && obj.mesh && !obj.locked ? id : ""
        return !!materialDropTarget
    }

    function endMaterialDrag() {
        materialDropTarget = ""
        dragMaterialId = ""
    }

    function dropMaterial(id) {
        var entry = materialById[dragMaterialId]
        var valid = previewMaterialDrop(id)
        endMaterialDrag()
        if (!valid)
            return false
        var obj = objectById[id]
        if (obj.materialId === entry.id)
            return true
        performEdit(qsTr("指定材质"), function() {
            obj.materialId = entry.id
            obj.material = entry
            activeMaterialId = entry.id
            _touchObject(obj, "material")
        })
        notify(qsTr("已将「%1」指定给「%2」").arg(entry.name).arg(obj.name), "success")
        return true
    }

    function assignMaterialToSelected(materialId) {
        var entry = materialById[materialId]
        if (!entry) {
            notify(qsTr("材质不存在"), "warning")
            return false
        }
        if (selectedObjectIds.length === 0) {
            notify(qsTr("请先选择对象"), "info")
            return false
        }
        performEdit(qsTr("指定材质"), function() {
            for (var i = 0; i < selectedObjectIds.length; ++i) {
                var object = objectById[selectedObjectIds[i]]
                if (!object)
                    continue
                object.materialId = entry.id
                object.material = entry
                _touchObject(object, "material")
            }
            activeMaterialId = entry.id
            dataRevision++
        })
        notify(qsTr("已将「%1」指定给 %2 个对象")
               .arg(entry.name).arg(selectedObjectIds.length), "success")
        return true
    }

    function renameMaterial(materialId, name) {
        var entry = materialById[materialId]
        if (!entry)
            return
        var nextName = String(name || "").trim()
        if (nextName === "" || nextName === entry.name)
            return
        performEdit(qsTr("重命名材质"), function() {
            var next = cloneMaterialEntry(entry)
            next.name = uniqueMaterialName(nextName)
            materialById[entry.id] = next
            var updated = []
            for (var i = 0; i < materials.length; ++i)
                updated.push(materials[i].id === entry.id ? next : materials[i])
            materials = updated
            for (var o = 0; o < objects.length; ++o) {
                if (objects[o].materialId === entry.id)
                    objects[o].material = next
            }
            dataRevision++
        })
    }

    function objectHasUVs(objectId) {
        var object = objectById[objectId]
        return !!(object && object.mesh && object.mesh.faceUVs
                  && object.mesh.faceUVs.length === object.mesh.faces.length)
    }

    function ensureObjectFaceUVs(objectId) {
        var object = objectById[objectId]
        if (!object || !object.mesh)
            return false
        if (object.locked || isSkinned(object)) {
            notify(qsTr("锁定或已蒙皮的对象不能编辑 UV"), "warning")
            return false
        }
        if (objectHasUVs(objectId))
            return true
        var faceUVs = Mesh.boxFaceUVs(object.mesh)
        if (!faceUVs || faceUVs.length === 0)
            return false
        performEdit(qsTr("生成盒式 UV"), function() {
            Mesh.setFaceUVs(object.mesh, faceUVs)
            _touchObject(object, "mesh")
        })
        return objectHasUVs(objectId)
    }

    function setObjectFaceUVs(objectId, faceUVs, live) {
        var object = objectById[objectId]
        if (!object || !object.mesh)
            return false
        if (object.locked || isSkinned(object))
            return false
        var apply = function() {
            if (!Mesh.setFaceUVs(object.mesh, faceUVs))
                return false
            _touchObject(object, "mesh")
            return true
        }
        if (live)
            return apply()
        return performEdit(qsTr("编辑 UV"), apply)
    }

    function resetObjectBoxUVs(objectId) {
        var object = objectById[objectId]
        if (!object || !object.mesh || object.locked || isSkinned(object)) {
            notify(qsTr("锁定或已蒙皮的对象不能编辑 UV"), "warning")
            return false
        }
        var faceUVs = Mesh.boxFaceUVs(object.mesh)
        if (!faceUVs || faceUVs.length === 0)
            return false
        var changed = false
        performEdit(qsTr("重置盒式 UV"), function() {
            changed = Mesh.setFaceUVs(object.mesh, faceUVs)
            if (changed)
                _touchObject(object, "mesh")
        })
        return changed
    }

    function flipObjectUVs(objectId, axis) {
        var object = objectById[objectId]
        if (!object || !object.mesh || object.locked || isSkinned(object))
            return false
        if (!ensureObjectFaceUVs(objectId))
            return false
        var changed = false
        performEdit(qsTr("翻转 UV"), function() {
            changed = Mesh.flipFaceUVs(object.mesh, axis === "v" ? "v" : "u")
            if (changed)
                _touchObject(object, "mesh")
        })
        return changed
    }

    function materialUsageCount(materialId) {
        var count = 0
        for (var i = 0; i < objects.length; ++i) {
            if (objects[i].materialId === materialId)
                ++count
        }
        return count
    }

    // -----------------------------------------------------------------
    // Skeleton

    function _boneChildren(id) {
        var children = []
        for (var i = 0; i < bones.length; ++i) {
            if (bones[i].parentId === id)
                children.push(bones[i])
        }
        return children
    }

    function _allDescendants(id) {
        var result = []
        var stack = _boneChildren(id)
        while (stack.length > 0) {
            var bone = stack.pop()
            result.push(bone)
            var children = _boneChildren(bone.id)
            for (var i = 0; i < children.length; ++i)
                stack.push(children[i])
        }
        return result
    }

    function _moveBoneSubtree(bone, delta) {
        bone.head = M.add(bone.head, delta)
        var descendants = _allDescendants(bone.id)
        for (var i = 0; i < descendants.length; ++i)
            descendants[i].head = M.add(descendants[i].head, delta)
    }

    function _rotateBoneSubtree(bone, qDelta) {
        bone.quat = M.quatNormalize(M.quatMul(qDelta, bone.quat))
        var descendants = _allDescendants(bone.id)
        for (var i = 0; i < descendants.length; ++i) {
            var descendant = descendants[i]
            descendant.head = M.add(bone.head,
                                    M.quatRotate(qDelta, M.sub(descendant.head, bone.head)))
            descendant.quat = M.quatNormalize(M.quatMul(qDelta, descendant.quat))
        }
    }

    function boneTailWorld(id) {
        var bone = boneById[id || activeBoneId]
        if (!bone)
            return [0, 0, 0]
        var children = _boneChildren(bone.id)
        if (children.length > 0)
            return children[0].head.slice()
        return _boneEndWorld(bone)
    }

    function moveBoneHeadFromControl(id, point) {
        var bone = boneById[id]
        if (!bone || !point)
            return false
        var delta = M.sub([Number(point[0]), Number(point[1]), Number(point[2])], bone.head)
        if (!isFinite(delta[0]) || !isFinite(delta[1]) || !isFinite(delta[2]))
            return false
        _moveBoneSubtree(bone, delta)
        _afterBoneTransform()
        return true
    }

    function rotateBoneTailFromControl(id, point) {
        var bone = boneById[id]
        if (!bone || !point)
            return false
        var target = [Number(point[0]), Number(point[1]), Number(point[2])]
        if (!isFinite(target[0]) || !isFinite(target[1]) || !isFinite(target[2]))
            return false
        var tail = boneTailWorld(bone.id)
        var oldDir = M.normalize(M.sub(tail, bone.head))
        var newDir = M.normalize(M.sub(target, bone.head))
        if (M.lengthSquared(oldDir) < 1e-10 || M.lengthSquared(newDir) < 1e-10)
            return false
        var dot = M.clamp(M.dot(oldDir, newDir), -1, 1)
        var axis = M.cross(oldDir, newDir)
        if (M.lengthSquared(axis) < 1e-10) {
            if (dot > 0)
                return false
            axis = [0, 1, 0]
        }
        var qDelta = M.quatFromAxisAngle(axis, Math.acos(dot) * M.RAD)
        _rotateBoneSubtree(bone, qDelta)
        if (_boneChildren(bone.id).length === 0)
            bone.length = Math.max(0.02, M.distance(bone.head, target))
        if (bonePreviewActive)
            _clampPreviewBone(bone)
        _afterBoneTransform()
        return true
    }

    function rotateBoneFromControl(id, axis, degrees) {
        var bone = boneById[id]
        if (!bone || !axis || Math.abs(degrees) < 1e-7)
            return false
        _rotateBoneSubtree(bone, M.quatFromAxisAngle(axis, degrees))
        if (bonePreviewActive)
            _clampPreviewBone(bone)
        _afterBoneTransform()
        return true
    }

    function _afterBoneTransform() {
        // Fast path for live gizmo drags: no bone-model rebuild, but the
        // overlay line and joint spheres must be refreshed immediately.
        _rebuildBoneVisuals()
        if (bonePreviewActive && !ikDragging)
            _refreshIKTarget()
        skeletonRevision++
        dataRevision++
        skeletonChanged()
        _refreshInteraction()
    }

    function _afterBoneMutation() {
        _rebuildBoneMap()
        _rebuildBoneModel()
        _rebuildBoneVisuals()
        if (activeBoneId)
            activeBoneData = boneById[activeBoneId] || null
        skeletonRevision++
        dataRevision++
        skeletonChanged()
        _refreshInteraction()
    }

    function _boneEndWorld(bone) {
        if (!bone)
            return [0, 0, 0]
        var children = _boneChildren(bone.id)
        if (children.length > 0)
            return children[0].head.slice()
        return M.add(bone.head, M.quatRotate(bone.quat, [0, bone.length || 0.5, 0]))
    }

    function _boneLocalRest(bone) {
        var parent = bone.parentId ? boneById[bone.parentId] : null
        var parentQuat = parent ? parent.quat : M.quatIdentity()
        return M.quatMul(M.quatConjugate(parentQuat), bone.quat)
    }

    function _refreshIKTarget() {
        if (!bonePreviewActive || !activeBoneData) {
            ikTargetActive = false
            return
        }
        var end = _boneEndWorld(activeBoneData)
        ikTargetWorld = Qt.vector3d(end[0], end[1], end[2])
        ikTargetActive = true
    }

    function enterBonePreview() {
        if (bonePreviewActive)
            return true
        if (bones.length === 0) {
            notify(qsTr("请先创建骨架"), "warning")
            return false
        }
        previewPreviousSelectionMode = selectionMode
        previewPreviousTransformTool = transformTool
        var state = Object.create(null)
        var rest = Object.create(null)
        for (var i = 0; i < bones.length; ++i) {
            var bone = bones[i]
            state[bone.id] = { head: bone.head.slice(), quat: bone.quat.slice() }
            rest[bone.id] = _boneLocalRest(bone)
        }
        previewBoneState = state
        previewRestLocal = rest
        ikRootId = ""
        ikBendAxis = ""
        bonePreviewActive = true
        ikDragging = false
        activeTopologyTool = ""
        faceCreateActive = false
        loopCutActive = false
        if (!activeBoneData)
            _setActiveBone(bones[0].id)
        selectionMode = "bone"
        transformTool = "rotate"
        showSkeleton = true
        _refreshIKTarget()
        _rebuildBoneVisuals()
        skeletonRevision++
        dataRevision++
        skeletonChanged()
        selectionChanged()
        _refreshInteraction()
        notify(qsTr("已进入骨骼预览；退出时会恢复进入前的姿态"), "info")
        return true
    }

    function exitBonePreview() {
        if (!bonePreviewActive)
            return false
        var restored = false
        for (var i = 0; i < bones.length; ++i) {
            var bone = bones[i]
            var saved = previewBoneState[bone.id]
            if (!saved)
                continue
            bone.head = saved.head.slice()
            bone.quat = saved.quat.slice()
            restored = true
        }
        bonePreviewActive = false
        ikDragging = false
        ikTargetActive = false
        previewBoneState = ({})
        previewRestLocal = ({})
        selectionMode = previewPreviousSelectionMode || "bone"
        transformTool = previewPreviousTransformTool || "rotate"
        _rebuildBoneMap()
        _rebuildBoneModel()
        _rebuildBoneVisuals()
        if (activeBoneId)
            activeBoneData = boneById[activeBoneId] || null
        skeletonRevision++
        dataRevision++
        skeletonChanged()
        selectionChanged()
        _refreshInteraction()
        if (restored)
            notify(qsTr("已退出预览，骨骼姿态已恢复"), "success")
        return restored
    }

    function toggleBonePreview() {
        return bonePreviewActive ? exitBonePreview() : enterBonePreview()
    }

    function setBoneLimit(id, value) {
        var bone = boneById[id]
        if (!bone)
            return
        var limit = Math.max(0, Math.min(180, Number(value)))
        performEdit(qsTr("设置骨骼约束"), function() {
            bone.limit = limit
            dataRevision++
            skeletonChanged()
        })
    }

    function _clampPreviewBone(bone) {
        if (!bonePreviewActive || !bone)
            return
        var rest = previewRestLocal[bone.id]
        if (!rest)
            return
        var parent = bone.parentId ? boneById[bone.parentId] : null
        var parentQuat = parent ? parent.quat : M.quatIdentity()
        var local = M.quatMul(M.quatConjugate(parentQuat), bone.quat)
        var delta = M.quatMul(local, M.quatConjugate(rest))
        if (delta[0] < 0)
            delta = [-delta[0], -delta[1], -delta[2], -delta[3]]
        var w = Math.max(-1, Math.min(1, delta[0]))
        var angle = 2 * Math.acos(w) * 180 / Math.PI
        var limit = bone.limit === undefined ? 75 : Number(bone.limit)
        if (angle <= limit + 1e-5)
            return
        var axis = [delta[1], delta[2], delta[3]]
        if (M.lengthSquared(axis) < 1e-10)
            return
        var clampedLocal = M.quatMul(M.quatFromAxisAngle(axis, limit), rest)
        var desired = M.quatMul(parentQuat, clampedLocal)
        var correction = M.quatMul(desired, M.quatConjugate(bone.quat))
        _rotateBoneSubtree(bone, correction)
    }

    function beginIKDrag() {
        if (!bonePreviewActive || !activeBoneData)
            return false
        ikDragging = true
        return true
    }

    function endIKDrag() {
        ikDragging = false
    }

    function ikChain(rootId) {
        var chain = []
        var cursor = activeBoneData
        while (cursor && chain.length < bones.length) {
            chain.unshift(cursor)
            if (cursor.id === rootId) return chain
            cursor = cursor.parentId ? boneById[cursor.parentId] : null
        }
        return rootId || cursor ? [] : chain
    }

    // Return a unit vector in the plane perpendicular to direction. A
    // straight chain has no existing bend plane, so choose a stable basis.
    function _ikPerpendicular(direction, preferred) {
        var side = M.sub(preferred, M.mul(direction, M.dot(direction, preferred)))
        if (M.lengthSquared(side) < 1e-12) {
            var basis = Math.abs(direction[0]) < 0.9 ? [1, 0, 0] : [0, 0, 1]
            side = M.sub(basis, M.mul(direction, M.dot(direction, basis)))
        }
        return M.normalize(side)
    }

    function _ikAim(joint, from, to, maxAngle) {
        if (M.lengthSquared(from) < 1e-12 || M.lengthSquared(to) < 1e-12) return
        var a = M.normalize(from), b = M.normalize(to)
        var angle = Math.acos(M.clamp(M.dot(a, b), -1, 1)) * 180 / Math.PI
        if (angle < 1e-5) return
        var axis = M.cross(a, b)
        if (M.lengthSquared(axis) < 1e-12)
            axis = M.cross(a, _ikPerpendicular(a, [1, 0, 0]))
        _rotateBoneSubtree(joint, M.quatFromAxisAngle(axis, Math.min(angle, maxAngle)))
        _clampPreviewBone(joint)
    }

    // Two-link law of cosines. Also seed a fully extended longer chain
    // as two rigid spans when the target is collinear: CCD has zero torque
    // there. Subsequent CCD iterations can use all the allowed joints.
    function _seedIK(chain, target) {
        if (chain.length < 2) return
        var root = chain[0], elbow = chain[Math.floor(chain.length / 2)]
        var end = _boneEndWorld(activeBoneData)
        var toTarget = M.sub(target, root.head)
        var toEnd = M.sub(end, root.head)
        var distance = M.length(toTarget)
        var direction = M.normalize(distance < 1e-6 ? toEnd : toTarget)
        if (M.lengthSquared(direction) < 0.5) return
        if (chain.length > 2) {
            for (var bone of chain) {
                if (M.lengthSquared(M.cross(direction, M.sub(bone.head, root.head))) > 1e-10)
                    return
            }
            if (M.lengthSquared(M.cross(direction, toEnd)) > 1e-10) return
        }
        var upper = M.sub(elbow.head, root.head)
        var a = M.length(upper), b = M.distance(end, elbow.head)
        if (a < 1e-6 || b < 1e-6) return
        var preferred = upper
        if (ikBendAxis) {
            preferred = [0, 0, 0]
            preferred["XYZ".indexOf(ikBendAxis[1])] = ikBendAxis[0] === "-" ? -1 : 1
        }
        var side = _ikPerpendicular(direction, preferred)
        var d = M.clamp(distance, Math.abs(a - b), a + b)
        var along = d < 1e-6 ? 0 : (a*a - b*b + d*d) / (2*d)
        var height = Math.sqrt(Math.max(0, a*a - along*along))
        var desired = M.add(M.mul(direction, along), M.mul(side, height))
        _ikAim(root, upper, desired, 180)
        _ikAim(elbow, M.sub(_boneEndWorld(activeBoneData), elbow.head),
               M.sub(target, elbow.head), 180)
        // Unequal spans folded flat can still be too long to reach a close
        // target. Bend the longer span at an internal joint so CCD can fold
        // it further rather than staying on the same line.
        if (chain.length > 2 && distance < d - 1e-6) {
            var inner = a > b ? chain[1] : chain[chain.length - 1]
            if (inner !== elbow) {
                _rotateBoneSubtree(inner, M.quatFromAxisAngle(M.cross(direction, side), 30))
                _clampPreviewBone(inner)
            }
        }
    }

    function moveIKTarget(worldPoint) {
        if (!bonePreviewActive || !activeBoneData || !worldPoint)
            return
        var target = [Number(worldPoint[0]), Number(worldPoint[1]), Number(worldPoint[2])]
        if (!isFinite(target[0]) || !isFinite(target[1]) || !isFinite(target[2]))
            return
        var chain = ikChain(ikRootId)
        if (chain.length === 0)
            return
        ikDragging = true
        _seedIK(chain, target)
        for (var iteration = 0; iteration < 24; ++iteration) {
            var end = _boneEndWorld(activeBoneData)
            if (M.length(M.sub(target, end)) < 0.004)
                break
            for (var i = chain.length - 1; i >= 0; --i) {
                var joint = chain[i]
                end = _boneEndWorld(activeBoneData)
                _ikAim(joint, M.sub(end, joint.head), M.sub(target, joint.head), 18)
            }
        }
        ikTargetWorld = Qt.vector3d(target[0], target[1], target[2])
        ikTargetActive = true
        _afterBoneTransform()
    }

    function addBone(options) {
        if (bonePreviewActive) {
            notify(qsTr("预览模式不能修改骨架结构"), "info")
            return null
        }
        options = options || {}
        var parentId
        if (options.hasOwnProperty("parentId"))
            parentId = options.parentId || ""
        else
            parentId = activeBoneId || ""
        var parent = parentId ? boneById[parentId] : null
        if (parentId && !parent)
            parentId = ""

        var head
        if (options.head)
            head = options.head.slice()
        else if (parent)
            head = M.add(parent.head, M.quatRotate(parent.quat, [0, 0.7, 0]))
        else if (activeObjectData)
            head = [activeObjectData.position[0],
                    activeObjectData.position[1] + 0.8,
                    activeObjectData.position[2]]
        else
            head = [0, 1, 0]

        var result = null
        performEdit(qsTr("添加骨骼"), function() {
            var bone = {
                id: _newBoneId(),
                uuid: Identity.uuid(),
                name: options.name || uniqueBoneName(qsTr("骨骼")),
                parentId: parentId,
                head: head,
                quat: parent ? parent.quat.slice() : M.quatIdentity(),
                length: options.length === undefined ? 0.7 : options.length,
                limit: options.limit === undefined ? 75 : options.limit
            }
            var next = bones.slice()
            next.push(bone)
            bones = next
            boneById[bone.id] = bone
            result = bone
            _afterBoneMutation()
            _setActiveBone(bone.id)
            selectionMode = "bone"
            showSkeleton = true
            selectionChanged()
        })
        notify(qsTr("已添加骨骼；拖动 Gizmo 可调整关节"), "success")
        return result
    }

    function deleteBone(id) {
        if (bonePreviewActive) {
            notify(qsTr("预览模式不能修改骨架结构"), "info")
            return
        }
        var bone = boneById[id || activeBoneId]
        if (!bone)
            return
        var removeMap = Object.create(null)
        removeMap[bone.id] = true
        var descendants = _allDescendants(bone.id)
        for (var i = 0; i < descendants.length; ++i)
            removeMap[descendants[i].id] = true
        var removedCount = 0
        performEdit(qsTr("删除骨骼"), function() {
            var kept = []
            for (var b = 0; b < bones.length; ++b) {
                if (removeMap[bones[b].id])
                    ++removedCount
                else
                    kept.push(bones[b])
            }
            bones = kept
            for (var o = 0; o < objects.length; ++o) {
                var object = objects[o]
                if (!isSkinned(object))
                    continue
                var invalid = false
                for (var bi = 0; bi < object.skin.boneIds.length; ++bi) {
                    if (removeMap[object.skin.boneIds[bi]])
                        invalid = true
                }
                if (invalid) {
                    object.skin.enabled = false
                    _touchObject(object, "skin")
                }
            }
            if (removeMap[activeBoneId])
                _setActiveBone("")
            _afterBoneMutation()
            if (!activeBoneData && bones.length > 0)
                _setActiveBone(bones[0].id)
            selectionChanged()
        })
        notify(qsTr("已删除 %1 个关节").arg(removedCount), "info")
    }

    function renameBone(id, name) {
        var bone = boneById[id]
        if (!bone)
            return
        var next = (name || "").trim()
        if (!next || next === bone.name)
            return
        performEdit(qsTr("重命名骨骼"), function() {
            bone.name = next
            _rebuildBoneModel()
            dataRevision++
            skeletonChanged()
        })
    }

    function setBoneHead(id, head) {
        var bone = boneById[id]
        if (!bone)
            return
        if (bonePreviewActive) {
            notify(qsTr("预览模式不能移动关节；请拖动 IK 控制点"), "info")
            return
        }
        performEdit(qsTr("移动关节"), function() {
            var delta = M.sub(head, bone.head)
            _moveBoneSubtree(bone, delta)
            _afterBoneMutation()
        })
    }

    function setBoneRotationEuler(id, euler) {
        var bone = boneById[id]
        if (!bone)
            return
        if (bonePreviewActive) {
            var desired = M.quatFromEuler(euler)
            var delta = M.quatMul(desired, M.quatConjugate(bone.quat))
            _rotateBoneSubtree(bone, delta)
            _clampPreviewBone(bone)
            _afterBoneTransform()
            return
        }
        performEdit(qsTr("旋转关节"), function() {
            var desired = M.quatFromEuler(euler)
            var delta = M.quatMul(desired, M.quatConjugate(bone.quat))
            _rotateBoneSubtree(bone, delta)
            _afterBoneMutation()
        })
    }

    function boneEuler(id) {
        var bone = boneById[id || activeBoneId]
        return bone ? M.eulerFromQuat(bone.quat) : [0, 0, 0]
    }

    function boneLocalEuler(id) {
        var bone = boneById[id || activeBoneId]
        if (!bone)
            return [0, 0, 0]
        var parent = bone.parentId ? boneById[bone.parentId] : null
        var parentQuat = parent ? parent.quat : M.quatIdentity()
        return M.eulerFromQuat(M.quatMul(M.quatConjugate(parentQuat), bone.quat))
    }

    function setBoneLocalRotationEuler(id, euler) {
        var bone = boneById[id]
        if (!bone)
            return
        var parent = bone.parentId ? boneById[bone.parentId] : null
        var parentQuat = parent ? parent.quat : M.quatIdentity()
        var desired = M.quatMul(parentQuat, M.quatFromEuler(euler))
        var delta = M.quatMul(desired, M.quatConjugate(bone.quat))
        if (bonePreviewActive) {
            _rotateBoneSubtree(bone, delta)
            _clampPreviewBone(bone)
            _afterBoneTransform()
            return
        }
        performEdit(qsTr("旋转关节"), function() {
            _rotateBoneSubtree(bone, delta)
            _afterBoneMutation()
        })
    }

    function _rebuildBoneVisuals() {
        var visuals = []
        for (var i = 0; i < bones.length; ++i) {
            var bone = bones[i]
            var start = bone.head
            var end = boneTailWorld(bone.id)
            visuals.push({
                id: bone.id,
                name: bone.name,
                x: bone.head[0],
                y: bone.head[1],
                z: bone.head[2],
                hasParent: !!parent,
                startX: start[0],
                startY: start[1],
                startZ: start[2],
                endX: end[0],
                endY: end[1],
                endZ: end[2]
            })
        }
        boneVisuals = visuals
    }

    function bindSkin() {
        if (bones.length === 0) {
            notify(qsTr("请先在“骨骼”标签中添加关节"), "warning")
            return false
        }
        var selected = selectedObjects()
        var targets = selected.filter(function(object) { return object && object.mesh })
        if (targets.length === 0 && activeObjectData && activeObjectData.mesh)
            targets = [activeObjectData]
        if (targets.length === 0) {
            notify(qsTr("请先选择要绑定的网格对象"), "warning")
            return false
        }
        var jobs = []
        var reasons = []
        var bakedScale = false
        for (var i = 0; i < targets.length; ++i) {
            var object = targets[i]
            if (object.locked) {
                reasons.push(qsTr("“%1”已锁定").arg(object.name))
                continue
            }
            var sx = Number(object.scale[0])
            var sy = Number(object.scale[1])
            var sz = Number(object.scale[2])
            var uniform = Math.abs(sx - sy) < 1e-5 && Math.abs(sy - sz) < 1e-5
            var probeMesh = object.mesh
            var probeWorld = objectWorldTransform(object)
            var bake = !uniform
            if (bake) {
                probeMesh = Mesh.clone(object.mesh)
                if (!Mesh.applyScale(probeMesh, sx, sy, sz)) {
                    reasons.push(qsTr("“%1”无法烘焙缩放").arg(object.name))
                    continue
                }
                var parentWorld = objectParentWorldTransform(object)
                // Scaling the mesh to unit object scale preserves world
                // geometry but leaves only the parent's scale in world space.
                probeWorld.scale = parentWorld ? parentWorld.scale.slice() : [1, 1, 1]
            }
            var skin = null
            try {
                skin = Skin.bind(probeMesh, bones, object, probeWorld)
            } catch (error) {
                reasons.push(qsTr("“%1”绑定失败：%2").arg(object.name)
                             .arg(String(error.message || error)))
                continue
            }
            if (!skin) {
                reasons.push(qsTr("“%1”无法生成蒙皮数据").arg(object.name))
                continue
            }
            jobs.push({ object: object, skin: skin, bakeScale: bake,
                        scale: [sx, sy, sz] })
        }
        if (jobs.length === 0) {
            notify(reasons.length > 0 ? reasons.join("；")
                                      : qsTr("没有对象被绑定"), "error")
            return false
        }
        performEdit(qsTr("绑定蒙皮"), function() {
            for (var j = 0; j < jobs.length; ++j) {
                var job = jobs[j]
                if (job.bakeScale) {
                    Mesh.applyScale(job.object.mesh, job.scale[0], job.scale[1], job.scale[2])
                    job.object.scale = [1, 1, 1]
                    bakedScale = true
                    _touchObject(job.object, "transform")
                }
                job.object.skin = job.skin
                _touchObject(job.object, "skin")
            }
            showSkeleton = true
        })
        var suffix = bakedScale ? qsTr("；已烘焙非均匀缩放") : ""
        if (reasons.length > 0)
            notify(qsTr("已绑定 %1 个对象；%2%3")
                   .arg(jobs.length).arg(reasons.join("；")).arg(suffix), "warning")
        else
            notify(qsTr("已绑定 %1 个对象到骨架%2").arg(jobs.length).arg(suffix), "success")
        return true
    }

    function unbindSkin() {
        var targets = selectedObjects()
        if (targets.length === 0 && activeObjectData)
            targets = [activeObjectData]
        targets = targets.filter(function(object) { return object && object.mesh })
        var changed = false
        performEdit(qsTr("解除蒙皮"), function() {
            for (var i = 0; i < targets.length; ++i) {
                if (targets[i].skin && targets[i].skin.enabled) {
                    targets[i].skin = null
                    _touchObject(targets[i], "skin")
                    changed = true
                }
            }
        })
        if (changed)
            notify(qsTr("已解除蒙皮绑定"), "success")
    }

    // -----------------------------------------------------------------
    // Interaction-derived state

    function _refreshInteraction() {
        _refreshVertexOverlay()
        var pivot = [0, 0, 0]
        var visible = false
        var note = activeAnnotationId && annotation(activeAnnotationId)
        if (note) {
            pivot = note.position
            visible = transformTool === "move" && !hiddenAnnotations[note.id]
        } else if (selectionMode === "bone") {
            if (activeBoneData) {
                pivot = activeBoneData.head.slice()
                visible = true
            }
        } else if (selectionMode === "vertex") {
            if (activeObjectData && selectedVertices.length > 0) {
                var points = _selectedVertexWorldPoints()
                for (var i = 0; i < points.length; ++i)
                    pivot = M.add(pivot, points[i])
                pivot = M.mul(pivot, 1 / points.length)
                visible = points.length > 0
            }
        } else if (selectionMode === "edge" || selectionMode === "face") {
            if (activeObjectData) {
                var componentPoints = _selectedComponentWorldPoints()
                for (var c = 0; c < componentPoints.length; ++c)
                    pivot = M.add(pivot, componentPoints[c])
                if (componentPoints.length > 0)
                    pivot = M.mul(pivot, 1 / componentPoints.length)
                visible = componentPoints.length > 0
            }
        } else if (activeObjectData) {
            pivot = centerPivot && selectedObjectIds.length > 1
                    ? _selectionCenterWorld(_topLevelObjectSelection(selectedObjectIds))
                    : objectWorldTransform(activeObjectData).position.slice()
            visible = true
        }
        if (gizmoPivot.x !== pivot[0] || gizmoPivot.y !== pivot[1]
                || gizmoPivot.z !== pivot[2])
            gizmoPivot = Qt.vector3d(pivot[0], pivot[1], pivot[2])
        if (selectionMode === "object" && selectedObjectIds.length > 0
                && !canTransformSelection())
            visible = false
        if (faceCreateActive || loopCutActive || activeTopologyTool !== "")
            visible = false
        gizmoVisible = visible && transformTool !== "select"
        overlayRevision++
    }

    // -----------------------------------------------------------------
    // Camera

    function orbitCamera(dx, dy) {
        cameraYaw = ((cameraYaw - dx * 0.35) % 360 + 360) % 360
        cameraPitch = M.clamp(cameraPitch + dy * 0.35, -89, 89)
    }

    function panCamera(dx, dy, viewHeight) {
        var target = [cameraTarget.x, cameraTarget.y, cameraTarget.z]
        var basis = M.cameraBasis(cameraYaw, cameraPitch)
        var wpp = M.worldPerPixel(cameraFov, viewHeight,
                                  M.distance(target, M.cameraPosition(target, cameraYaw,
                                                                      cameraPitch, cameraDistance)))
        target = M.sub(target, M.mul(basis.right, dx * wpp))
        target = M.add(target, M.mul(basis.up, dy * wpp))
        cameraTarget = Qt.vector3d(target[0], target[1], target[2])
    }

    function dollyCamera(pixelDelta) {
        cameraDistance = M.clamp(cameraDistance * Math.exp(pixelDelta * 0.01), 0.35, 500)
    }

    function zoomCamera(steps) {
        cameraDistance = M.clamp(cameraDistance * Math.exp(-steps * 0.12), 0.35, 500)
    }

    function setCameraPreset(preset) {
        if (preset === "front") {
            cameraYaw = 0
            cameraPitch = 0
        } else if (preset === "back") {
            cameraYaw = 180
            cameraPitch = 0
        } else if (preset === "right") {
            cameraYaw = 90
            cameraPitch = 0
        } else if (preset === "left") {
            cameraYaw = -90
            cameraPitch = 0
        } else if (preset === "top") {
            cameraYaw = 0
            cameraPitch = 89
        } else if (preset === "bottom") {
            cameraYaw = 0
            cameraPitch = -89
        } else if (preset === "persp") {
            cameraYaw = 33
            cameraPitch = 17
        }
    }

    function setCamera(options) {
        if (!options)
            return
        if (options.target) {
            var t = options.target
            cameraTarget = Qt.vector3d(t[0], t[1], t[2])
        }
        if (options.yaw !== undefined)
            cameraYaw = options.yaw
        if (options.pitch !== undefined)
            cameraPitch = M.clamp(options.pitch, -89, 89)
        if (options.distance !== undefined)
            cameraDistance = M.clamp(options.distance, 0.35, 500)
        if (options.fov !== undefined)
            cameraFov = M.clamp(options.fov, 10, 110)
    }

    function _selectionWorldPoints(allObjects) {
        var points = []
        if (!allObjects && selectionMode === "bone") {
            for (var b = 0; b < bones.length; ++b) {
                if (!activeBoneId || bones[b].id === activeBoneId
                        || _isDescendant(bones[b].id, activeBoneId))
                    points.push(bones[b].head.slice())
            }
            return points
        }
        if (!allObjects && selectionMode === "vertex")
            return _selectedVertexWorldPoints()
        if (!allObjects && (selectionMode === "edge" || selectionMode === "face")) {
            var selectedComponentPoints = _selectedComponentWorldPoints()
            if (selectedComponentPoints.length > 0)
                return selectedComponentPoints
            var activeMeshes = activeObjectData ? meshObjectsUnder(activeObjectData) : []
            for (var a = 0; a < activeMeshes.length; ++a) {
                var corners2 = Mesh.boundsCorners(activeMeshes[a].mesh.bounds)
                for (var cc = 0; cc < corners2.length; ++cc)
                    points.push(objectWorldPoint(activeMeshes[a], corners2[cc]))
            }
            return points
        }
        var source = !allObjects && selectedObjectIds.length ? selectedObjects() : objects
        for (var i = 0; i < source.length; ++i) {
            var meshes = source === objects ? (source[i].mesh ? [source[i]] : []) : meshObjectsUnder(source[i])
            for (var m = 0; m < meshes.length; ++m) {
                var corners = Mesh.boundsCorners(meshes[m].mesh.bounds)
                for (var c = 0; c < corners.length; ++c)
                    points.push(objectWorldPoint(meshes[m], corners[c]))
            }
        }
        return points
    }

    function _isDescendant(id, ancestorId) {
        var current = boneById[id]
        var guard = 0
        while (current && current.parentId && guard++ < 64) {
            if (current.parentId === ancestorId)
                return true
            current = boneById[current.parentId]
        }
        return false
    }

    function frameSelection() {
        if (activeAnnotationId) {
            var note = annotation(activeAnnotationId)
            var p = note.position
            cameraTarget = Qt.vector3d(p[0], p[1], p[2])
            var r = note.radius || (note.vector ? M.length(note.vector) : 0.25)
            cameraDistance = Math.max(0.35, 1.2 * r / (Math.sin(cameraFov * Math.PI / 360)
                                      * Math.min(1, viewportAspect)))
            return
        }
        var points = _selectionWorldPoints()
        if (points.length === 0) {
            cameraTarget = Qt.vector3d(0, 1, 0)
            cameraDistance = 6
            return
        }
        var min = [1e9, 1e9, 1e9]
        var max = [-1e9, -1e9, -1e9]
        for (var i = 0; i < points.length; ++i) {
            for (var a = 0; a < 3; ++a) {
                min[a] = Math.min(min[a], points[i][a])
                max[a] = Math.max(max[a], points[i][a])
            }
        }
        var center = [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5,
                      (min[2] + max[2]) * 0.5]
        cameraTarget = Qt.vector3d(center[0], center[1], center[2])
        cameraDistance = M.fitDistanceForBounds(points, cameraFov, viewportAspect, 1.18)
    }

    function frameAll() {
        var points = _selectionWorldPoints(true)
        if (points.length === 0) {
            cameraTarget = Qt.vector3d(0, 1, 0)
            cameraDistance = 6
            return
        }
        var center = [0, 0, 0]
        var min = [1e9, 1e9, 1e9]
        var max = [-1e9, -1e9, -1e9]
        for (var i = 0; i < points.length; ++i) {
            for (var a = 0; a < 3; ++a) {
                min[a] = Math.min(min[a], points[i][a])
                max[a] = Math.max(max[a], points[i][a])
            }
        }
        center = [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5,
                  (min[2] + max[2]) * 0.5]
        cameraTarget = Qt.vector3d(center[0], center[1], center[2])
        cameraDistance = M.fitDistanceForBounds(points, cameraFov, viewportAspect, 1.25)
    }

    // -----------------------------------------------------------------
    // Project IO

    function sceneNameForPath(path) {
        var base = String(path || "").replace(/\\/g, "/").split("/").pop()
        if (!base)
            return sceneName
        var dot = base.lastIndexOf(".")
        return dot > 0 ? base.substring(0, dot) : base
    }

    function serializeScene(nameOverride) {
        var objectData = []
        for (var i = 0; i < objects.length; ++i) {
            var object = objects[i]
            objectData.push({
                id: object.id,
                uuid: object.uuid,
                name: object.name,
                kind: object.kind,
                parentId: object.parentId || "",
                visible: object.visible !== false,
                locked: object.locked === true,
                position: object.position,
                rotation: object.rotation,
                scale: object.scale,
                materialId: object.materialId || "",
                mesh: object.mesh ? Mesh.toSerialized(object.mesh) : null,
                skin: Skin.toSerialized(object.skin)
            })
        }
        var boneData = []
        for (var b = 0; b < bones.length; ++b) {
            var previewSaved = bonePreviewActive
                               && previewBoneState[bones[b].id]
                               ? previewBoneState[bones[b].id] : null
            boneData.push({
                id: bones[b].id,
                uuid: bones[b].uuid,
                name: bones[b].name,
                parentId: bones[b].parentId,
                head: previewSaved ? previewSaved.head : bones[b].head,
                quat: previewSaved ? previewSaved.quat : bones[b].quat,
                length: bones[b].length,
                limit: bones[b].limit === undefined ? 75 : bones[b].limit
            })
        }
        var materialData = []
        for (var mi = 0; mi < materials.length; ++mi) {
            var material = materials[mi]
            materialData.push(cloneMaterialEntry(material))
        }
        var project = {
            format: "mimic-scene",
            version: 6,
            sceneUuid: sceneUuid,
            nextAnnotationSerial: nextAnnotationSerial,
            annotations: annotations,
            name: nameOverride || sceneName,
            objects: objectData,
            materials: materialData,
            bones: boneData,
            selection: {
                objects: selectedObjectIds,
                active: activeObjectId,
                bone: activeBoneId,
                mode: selectionMode
            },
            camera: {
                target: [cameraTarget.x, cameraTarget.y, cameraTarget.z],
                yaw: cameraYaw,
                pitch: cameraPitch,
                distance: cameraDistance,
                fov: cameraFov
            },
            render: {
                backgroundColor: String(backgroundColor),
                exposure: exposure,
                keyLightIntensity: keyLightIntensity,
                shadows: shadows,
                ambientOcclusion: ambientOcclusion,
                shadingMode: shadingMode,
                showGrid: showGrid,
                showSkeleton: showSkeleton,
                wireframeOverlay: wireframeOverlay
            }
        }
        return JSON.stringify(project, null, 2)
    }

    function markSaved(path) {
        filePath = path || ""
        dirty = false
        sceneName = sceneNameForPath(filePath)
        documentChanged()
        notify(qsTr("已保存 %1").arg(sceneName), "success")
    }

    function loadScene(text, path) {
        lastError = ""
        var data
        try {
            data = JSON.parse(text)
        } catch (error) {
            lastError = qsTr("文件不是有效的 JSON：%1").arg(error)
            return false
        }
        if (!data || data.format !== "mimic-scene"
                || (data.version !== 1 && data.version !== 2 && data.version !== 3
                    && data.version !== 4 && data.version !== 5 && data.version !== 6)) {
            lastError = qsTr("这不是有效的 Mimic 场景文件")
            return false
        }
        var newObjects = []
        var newBones = []
        var mapBones = Object.create(null)
        try {
            Identity.prepareScene(data)
            var boneList = data.bones || []
            for (var b = 0; b < boneList.length; ++b) {
                var bd = boneList[b]
                if (!bd.id || !bd.head || bd.head.length !== 3)
                    throw new Error(qsTr("骨骼数据不完整"))
                var quat = bd.quat
                if (!quat || quat.length !== 4)
                    quat = [1, 0, 0, 0]
                var bone = {
                    id: String(bd.id),
                    uuid: bd.uuid,
                    name: String(bd.name || qsTr("骨骼")),
                    parentId: bd.parentId ? String(bd.parentId) : "",
                    head: [Number(bd.head[0]), Number(bd.head[1]), Number(bd.head[2])],
                    quat: [Number(quat[0]), Number(quat[1]), Number(quat[2]), Number(quat[3])],
                    length: bd.length === undefined ? 0.5 : Number(bd.length),
                    limit: bd.limit === undefined ? 75 : Number(bd.limit)
                }
                newBones.push(bone)
                mapBones[bone.id] = bone
            }
            var loadedMaterials = []
            var materialMap = Object.create(null)
            var savedMaterials = data.materials || []
            for (var lm = 0; lm < savedMaterials.length; ++lm) {
                var md = savedMaterials[lm]
                if (!md || !md.id)
                    continue
                var material = cloneMaterial(md)
                material.id = String(md.id)
                material.uuid = md.uuid
                material.name = String(md.name || qsTr("材质"))
                loadedMaterials.push(material)
                materialMap[material.id] = material
            }
            var objectList = data.objects || []
            for (var i = 0; i < objectList.length; ++i) {
                var od = objectList[i]
                if (!od.id)
                    throw new Error(qsTr("对象数据不完整"))
                var isGroup = od.kind === "group" || od.mesh === null
                var mesh = isGroup ? null : Mesh.fromSerialized(od.mesh)
                if (!isGroup && !mesh)
                    throw new Error(qsTr("对象“%1”的网格无效").arg(od.name || od.id))
                var object = {
                    id: String(od.id),
                    uuid: od.uuid,
                    name: String(od.name || qsTr("网格")),
                    kind: String(isGroup ? "group" : (od.kind || "custom")),
                    parentId: od.parentId ? String(od.parentId) : "",
                    visible: od.visible !== false,
                    locked: od.locked === true,
                    position: od.position && od.position.length === 3
                              ? [Number(od.position[0]), Number(od.position[1]), Number(od.position[2])] : [0, 0, 0],
                    rotation: od.rotation && od.rotation.length === 3
                              ? [Number(od.rotation[0]), Number(od.rotation[1]), Number(od.rotation[2])] : [0, 0, 0],
                    scale: od.scale && od.scale.length === 3
                           ? [Number(od.scale[0]), Number(od.scale[1]), Number(od.scale[2])] : [1, 1, 1],
                    materialId: od.materialId && materialMap[od.materialId]
                                ? String(od.materialId) : "",
                    material: od.materialId && materialMap[od.materialId]
                              ? materialMap[od.materialId]
                              : (od.material ? cloneMaterial(od.material) : null),
                    mesh: mesh,
                    skin: isGroup ? null : Skin.fromSerialized(od.skin)
                }
                newObjects.push(object)
            }
            var loadedIds = Object.create(null)
            for (var no = 0; no < newObjects.length; ++no)
                loadedIds[newObjects[no].id] = newObjects[no]
            var loadedNotes = data.version >= 5 ? data.annotations : []
            Notes.validateList(loadedNotes, loadedIds)
            for (var np = 0; np < newObjects.length; ++np) {
                var parentId = newObjects[np].parentId
                if (parentId !== "" && (!loadedIds[parentId] || parentId === newObjects[np].id))
                    newObjects[np].parentId = ""
                var guard = 0
                var cursor = newObjects[np]
                while (cursor && cursor.parentId && guard++ < 128) {
                    if (cursor.parentId === newObjects[np].id) {
                        newObjects[np].parentId = ""
                        break
                    }
                    cursor = loadedIds[cursor.parentId]
                }
            }
        } catch (error) {
            lastError = qsTr("无法加载场景：%1").arg(error)
            return false
        }

        bonePreviewActive = false
        previewBoneState = ({})
        previewRestLocal = ({})
        ikTargetActive = false
        ikDragging = false
        placingJoint = false
        placingAnnotation = false
        hiddenAnnotations = ({})
        sceneUuid = data.sceneUuid
        nextAnnotationSerial = data.version >= 6 && data.nextAnnotationSerial || 1
        for (var loaded of loadedNotes)
            nextAnnotationSerial = Math.max(nextAnnotationSerial, Number(loaded.id.slice(4)) + 1)
        annotations = loadedNotes
        objects = newObjects
        objectCollapsedIds = ({})
        bones = newBones
        materials = loadedMaterials
        materialById = materialMap
        activeMaterialId = ""
        _rebuildObjectMap()
        _ensureMaterialLibrary()
        _rebuildBoneMap()
        _rebuildObjectModel()
        _rebuildBoneModel()
        undoStack = []
        redoStack = []
        transactionActive = false
        pendingEdit = null
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        selectionMode = "object"
        lastComponentMode = "vertex"
        faceCreateActive = false
        loopCutActive = false
        activeTopologyTool = ""
        _clearExtrudeDragState()
        loopCutPreviewSegments = []
        _setActiveBone("")
        var savedSelection = data.selection && data.selection.objects
        var clean = []
        if (savedSelection) {
            for (var s = 0; s < savedSelection.length; ++s) {
                if (objectById[savedSelection[s]])
                    clean.push(savedSelection[s])
            }
        }
        selectedObjectIds = clean
        _setActiveObject(data.selection && objectById[data.selection.active]
                         ? data.selection.active
                         : (clean.length ? clean[clean.length - 1] : ""))
        if (data.selection && data.selection.bone)
            _setActiveBone(data.selection.bone)
        if (data.camera) {
            var t = data.camera.target || [0, 1, 0]
            cameraTarget = Qt.vector3d(Number(t[0]), Number(t[1]), Number(t[2]))
            cameraYaw = Number(data.camera.yaw === undefined ? 33 : data.camera.yaw)
            cameraPitch = Number(data.camera.pitch === undefined ? 17 : data.camera.pitch)
            cameraDistance = Number(data.camera.distance === undefined ? 6.4 : data.camera.distance)
            cameraFov = Number(data.camera.fov === undefined ? 38 : data.camera.fov)
        }
        if (data.render) {
            backgroundColor = data.render.backgroundColor || "#15191F"
            exposure = data.render.exposure === undefined ? 1.0 : data.render.exposure
            keyLightIntensity = data.render.keyLightIntensity === undefined
                                ? 1.25 : data.render.keyLightIntensity
            shadows = data.render.shadows !== false
            ambientOcclusion = data.render.ambientOcclusion !== false
            shadingMode = data.render.shadingMode || "material"
            showGrid = data.render.showGrid !== false
            showSkeleton = data.render.showSkeleton !== false
            wireframeOverlay = data.render.wireframeOverlay === undefined ? true : data.render.wireframeOverlay === true
        }
        sceneName = data.name || qsTr("未命名场景")
        filePath = path || ""
        dirty = false
        dataRevision++
        skeletonRevision++
        _rebuildBoneVisuals()
        _refreshInteraction()
        selectionChanged()
        sceneReloaded()
        skeletonChanged()
        historyChanged()
        documentChanged()
        return true
    }

    function _resetDocument(name) {
        sceneUuid = Identity.uuid()
        idCursors = Object.create(null)
        annotations = []
        nextAnnotationSerial = 1
        hiddenAnnotations = ({})
        placingJoint = false
        placingAnnotation = false
        objects = []
        bones = []
        objectById = ({})
        objectCollapsedIds = ({})
        boneById = ({})
        selectedObjectIds = []
        selectedVertices = []
        selectedEdges = []
        selectedFaces = []
        materials = []
        materialById = ({})
        activeMaterialId = ""
        bonePreviewActive = false
        previewBoneState = ({})
        previewRestLocal = ({})
        ikTargetActive = false
        ikDragging = false
        selectionMode = "object"
        lastComponentMode = "vertex"
        faceCreateActive = false
        loopCutActive = false
        activeTopologyTool = ""
        _clearExtrudeDragState()
        loopCutPreviewSegments = []
        _setActiveObject("")
        _setActiveBone("")
        objectModel.clear()
        boneModel.clear()
        undoStack = []
        redoStack = []
        transactionActive = false
        pendingEdit = null
        sceneName = name || qsTr("未命名场景")
        filePath = ""
        dirty = false
        dataRevision++
        skeletonRevision++
        _rebuildBoneVisuals()
        _refreshInteraction()
        selectionChanged()
        sceneReloaded()
        skeletonChanged()
        historyChanged()
        documentChanged()
    }

    function newScene() {
        _resetDocument(qsTr("未命名场景"))
        cameraTarget = Qt.vector3d(0, 1, 0)
        cameraYaw = 33
        cameraPitch = 17
        cameraDistance = 6
        cameraFov = 38
        showGrid = true
        backgroundColor = "#15191F"
        exposure = 1.0
        keyLightIntensity = 1.25
        selectionMode = "object"
        wireframeOverlay = true
    }

    function loadDemo() {
        buildDiorama(false)
    }

    // Whack uses the same geometry, with rigid pivots instead of skin bindings.
    function buildDiorama(rigid) {
        var scene = Diorama.build()
        var tailRoot = scene.tailPath[0].slice(0,3)
        if (rigid) {
            scene.lid.pitch = -13
            scene.tail.position = tailRoot
        }
        _resetDocument(qsTr("Mimi & Mimic · 发现宝箱了！"))
        var list = [], collapsed = {}, library = {}
        // Populate the document in one pass. MeshLayer builds its nodes
        // once on sceneReloaded, after groups and skinning are complete.
        for (var g of scene.groups) {
            var group = _createObject("group", {
                group:true, name:g.name, position:g.position, rotation:[g.pitch || 0,g.yaw,0],
                // Protect the world-space bind pose from parent transforms.
                locked:!rigid && (g === scene.mimi || g === scene.chest || g === scene.tail || g === scene.lid),
                parentId:g.parent ? g.parent.id : ""
            })
            g.id = group.id
            collapsed[g.id] = true
            list.push(group)
            objectById[group.id] = group
            for (var p of g.parts) {
                var geom = Diorama.geometry(p)
                if (!geom.mesh) throw new Error(qsTr("示例网格创建失败：%1").arg(p.name))
                var key = p.material.name
                if (!library[key]) library[key] = _addMaterialEntry(p.material,key)
                var obj = _createObject("custom", {
                    name:p.name, mesh:geom.mesh,
                    position:rigid && g === scene.tail ? M.sub(geom.position,tailRoot) : geom.position,
                    parentId:g.id, material:library[key]
                })
                list.push(obj)
                objectById[obj.id] = obj
            }
        }
        objects = list
        objectCollapsedIds = collapsed
        _ensureMaterialLibrary()

        if (!rigid) bindDiorama(scene)
        else _rebuildBoneMap()
        _rebuildBoneModel()
        _rebuildObjectModel()
        _rebuildBoneVisuals()

        function line(id, author, groupId, position, content) {
            return {id:id, author:author, origin:"user", type:"point", objectId:groupId,
                    position:position, content:content, reply:"", read:null, resolution:null}
        }
        annotations = [
            line("ann-1","Mimi",scene.mimi.id,[0,2.91,.22],
                 qsTr("发现了一个没有上锁的宝箱！看起来很安全，可以帮我打开它吗？✨")),
            line("ann-2","Mimic",scene.chest.id,[.47,.92,-.77],qsTr("嘘。别告诉她。"))
        ]
        nextAnnotationSerial = 3
        hiddenAnnotations = ({"ann-1":true,"ann-2":true})
        setTransformTool("select")
        cameraTarget = Qt.vector3d(-.06, 1.29, 0)
        cameraYaw = 12
        cameraPitch = 15
        cameraDistance = Math.max(8.5, 10.38 / Math.max(.1, viewportAspect))
        cameraFov = 38
        backgroundColor = "#182238"
        exposure = 1.37
        keyLightIntensity = 1.44
        shadows = true
        ambientOcclusion = true
        shadingMode = "material"
        showGrid = false
        showSkeleton = false
        wireframeOverlay = false
        dirty = false
        dataRevision++
        skeletonRevision++
        _refreshInteraction()
        sceneReloaded()
        skeletonChanged()
        selectionChanged()
        historyChanged()
        documentChanged()
        return {lid:objectById[scene.lid.id], tail:objectById[scene.tail.id],
                mimi:objectById[scene.mimi.id], face:objectById[scene.face.id],
                chest:objectById[scene.chest.id]}
    }

    function bindDiorama(scene) {
        var hinge = {id:_newBoneId(), uuid:Identity.uuid(), name:qsTr("箱盖铰链"), parentId:"",
                     head:objectWorldPoint(scene.lid.id,[0,0,0]),
                     quat:objectWorldTransform(scene.lid.id).quaternion,
                     length:.65, limit:75}
        var chain = [], path = scene.tailPath
        for (var i=0;i<path.length-1;i+=2) {
            var head = objectWorldPoint(scene.tail.id,path[i].slice(0,3))
            var end = objectWorldPoint(scene.tail.id,path[Math.min(i+2,path.length-1)].slice(0,3))
            var dir = M.normalize(M.sub(end,head))
            chain.push({id:_newBoneId(), uuid:Identity.uuid(), name:qsTr("尾巴 %1").arg(chain.length+1),
                        parentId:chain.length ? chain[chain.length-1].id : "",
                        head:head, length:M.distance(head,end), limit:60,
                        quat:M.quatNormalize([1+dir[1],dir[2],0,-dir[0]])})
        }
        bones = [hinge].concat(chain)
        _rebuildBoneMap()
        for (var o of objects) {
            if (o.parentId === scene.lid.id || o.parentId === scene.tail.id)
                o.skin = Skin.bind(o.mesh,o.parentId === scene.lid.id ? [hinge] : chain,
                                   o,objectWorldTransform(o))
        }
        hinge.quat = M.quatMul(hinge.quat,M.quatFromAxisAngle([1,0,0],-13))
    }

    // -----------------------------------------------------------------
    // Introspection helpers used by the inspector and MCP

    function objectSummary(id, includeGeometry) {
        var object = objectById[id]
        if (!object)
            return null
        var result = {
            id: object.id,
            uuid: object.uuid,
            name: object.name,
            kind: object.kind,
            parentId: object.parentId || "",
            visible: object.visible !== false,
            locked: object.locked === true,
            transform: {
                position: object.position.slice(),
                rotation: object.rotation.slice(),
                scale: object.scale.slice()
            },
            materialId: object.materialId || "",
            material: cloneMaterial(object.material),
            stats: object.mesh ? {
                vertices: object.mesh.vertexCount,
                uniqueVertices: object.mesh.uniqueToVertices.length,
                faces: object.mesh.faces.length,
                quads: object.mesh.faces.filter(function(face) {
                    return face.length === 4
                }).length,
                triangles: object.mesh.triangleCount,
                bones: object.skin && object.skin.enabled ? object.skin.boneIds.length : 0
            } : {
                vertices: 0, uniqueVertices: 0, faces: 0, quads: 0, triangles: 0, bones: 0
            },
            skin: object.skin && object.skin.enabled
                  ? { bound: true, bones: object.skin.boneIds.slice() }
                  : { bound: false, bones: [] }
        }
        if (includeGeometry && object.mesh) {
            result.geometry = {
                weldedVertices: Array.prototype.slice.call(object.mesh.uniquePositions),
                triangles: Array.prototype.slice.call(object.mesh.indices)
            }
        }
        return result
    }

    function sceneSummary() {
        var objectSummaries = []
        for (var i = 0; i < objects.length; ++i)
            objectSummaries.push(objectSummary(objects[i].id, false))
        var boneSummaries = []
        for (var b = 0; b < bones.length; ++b) {
            boneSummaries.push({
                id: bones[b].id,
                uuid: bones[b].uuid,
                name: bones[b].name,
                parentId: bones[b].parentId,
                head: bones[b].head.slice(),
                rotation: M.eulerFromQuat(bones[b].quat),
                limit: bones[b].limit === undefined ? 75 : bones[b].limit
            })
        }
        var materialSummaries = []
        for (var m = 0; m < materials.length; ++m) {
            materialSummaries.push({
                id: materials[m].id,
                uuid: materials[m].uuid,
                name: materials[m].name,
                shader: materials[m].shader,
                color: materials[m].color,
                roughness: materials[m].roughness,
                metalness: materials[m].metalness,
                opacity: materials[m].opacity,
                texture: materials[m].texture || "",
                usage: materialUsageCount(materials[m].id)
            })
        }
        return {
            scene: sceneName,
            sceneUuid: sceneUuid,
            path: filePath,
            dirty: dirty,
            annotations: Notes.counts(annotations),
            objects: objectSummaries,
            materials: materialSummaries,
            bones: boneSummaries,
            selection: {
                objects: selectedObjectIds.slice(),
                activeObjectId: activeObjectId,
                activeBoneId: activeBoneId,
                activeAnnotationId: activeAnnotationId,
                mode: selectionMode,
                vertices: selectedVertices.slice(),
                edges: selectedEdges.slice(),
                faces: selectedFaces.slice()
            },
            camera: {
                target: [cameraTarget.x, cameraTarget.y, cameraTarget.z],
                yaw: cameraYaw,
                pitch: cameraPitch,
                distance: cameraDistance,
                fov: cameraFov
            }
        }
    }

    // -----------------------------------------------------------------
    // Signals

    signal objectAdded(string id)
    signal objectRemoved(string id)
    signal objectChanged(string id, string aspect)
    signal sceneReloaded()
    signal skeletonChanged()
    signal selectionChanged()
    signal historyChanged()
    signal documentChanged()
    signal toolChanged()
    signal toastRequested(string text, string level)
}
