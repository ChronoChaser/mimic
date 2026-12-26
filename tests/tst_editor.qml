import QtQuick
import QtTest 6.0
import "../qml"
import "../qml/ui"
import "../qml/js/annotations.js" as Notes
import "../qml/js/math3d.js" as M
import "../qml/js/mesh.js" as Mesh
import "../qml/js/identity.js" as Identity
import "../qml/js/mcptools.js" as Mcp
import "../qml/js/fileformats.js" as FileFormats
import "../qml/js/skin.js" as Skin

Item {
    width: 720
    height: 480

    // Exercise Qt sequence wrappers, not only native JavaScript arrays.
    property list<real> coords: [0, 1, 0]

    Editor {
        id: editor
    }

    AnnotationDialog { id: noteDialog; editor: editor }

    Connections {
        target: editor
        function onAnnotationRequested(draft) { noteDialog.showNote(draft) }
    }

    TestCase {
        name: "EditorCore"
        when: windowShown

        // Keep unrelated editing tests independent of the example artwork.
        function setupMeshes() {
            editor.newScene()
            editor.addPrimitive("roundedBox", {position:[0,.56,0]})
            var lid = editor.addPrimitive("box", {position:[0,1.5,0]})
            editor.addPrimitive("plane")
            editor.addPrimitive("cylinder")
            editor.addBone({head:[0,1,-.77]})
            lid.skin = Skin.bind(lid.mesh, editor.bones, lid)
            editor.clearSelection()
            editor.setSelectionMode("object")
            editor.undoStack = []
            editor.dirty = false
        }

        function init() {
            setupMeshes()
        }

        function test_shortIdsAndMcpGuard() {
            editor.newScene()
            var a = editor.addPrimitive("box"), b = editor.addPrimitive("box")
            var c = editor.addPrimitive("box")
            compare([a.id,b.id,c.id], ["box-1","box-2","box-3"])
            compare(editor.addPrimitive("sphere").id, "sphere-1")
            editor.deleteObjects([a.id,b.id])
            var replacement = editor.addPrimitive("box")
            compare(replacement.id, a.id)
            verify(Identity.isUuid(replacement.uuid) && replacement.uuid !== a.uuid)
            editor.undo()
            editor.undo()
            compare(editor.objectById[a.id].uuid, a.uuid)
            editor.redo()
            editor.redo()
            compare(editor.objectById[a.id].uuid, replacement.uuid)
            compare(editor.addPrimitive("box").id, b.id)
            compare(editor.addPrimitive("box").id, "box-4")
            var before = editor.undoStack.length
            verify(Mcp.call(editor, "set_transform", {objectId:a.id, expectedUuid:a.uuid,
                                                      position:[1,2,3]}).isError)
            verify(Mcp.call(editor, "delete_objects", {
                ids:[c.id,a.id], expectedUuids:[c.uuid,a.uuid]
            }).isError)
            compare(editor.undoStack.length, before)
            verify(!!editor.objectById[c.id])
            var result = Mcp.call(editor, "set_transform", {
                objectId:a.id, expectedUuid:replacement.uuid, position:[1,2,3]
            })
            compare(result.structuredContent.uuid, replacement.uuid)
            compare(editor.objectById[a.id].position, [1,2,3])
            var summary = Mcp.call(editor, "get_scene", {}).structuredContent
            compare(summary.sceneUuid, editor.sceneUuid)
            verify(Mcp.definitions().find(function(t) {
                return t.name === "delete_objects"
            }).inputSchema.properties.expectedUuids !== undefined)
        }

        function test_persistentUuids() {
            editor.newScene()
            var scene = editor.sceneUuid
            var a = editor.addPrimitive("box")
            var mat = a.material
            editor.setMaterial(mat.id,{color:"#aabbcc"})
            editor.renameMaterial(mat.id,"Paint")
            editor.renameObject(a.id,"Gear")
            editor.duplicateSelectedObjects()
            var copy = editor.activeObjectData
            compare(copy.id, "box-2")
            verify(copy.uuid !== a.uuid)
            var group = editor.groupSelectedObjects([a.id,copy.id],"Rig")
            compare(group.id, "group-1")
            var bone = editor.addBone({head:[0,0,0]})
            var note = editor.annotationDraft([0,0,0])
            note.content = "One"
            editor.deleteAnnotations([editor.saveAnnotation(note,false).id])
            var saved = editor.serializeScene()
            editor.newScene()
            verify(scene !== editor.sceneUuid)
            verify(editor.loadScene(saved,""),editor.lastError)
            compare(editor.sceneUuid,scene)
            for (var obj of [a,copy,group]) {
                verify(Identity.isUuid(obj.uuid))
                compare(editor.objectById[obj.id].uuid,obj.uuid)
            }
            verify(Identity.isUuid(mat.uuid) && Identity.isUuid(bone.uuid))
            compare(editor.materialById[mat.id].uuid,mat.uuid)
            compare(editor.boneById[bone.id].uuid,bone.uuid)
            compare(editor.saveAnnotation(note,false).id,"ann-2")
            editor.deleteBone(bone.id)
            var newBone = editor.addBone({head:[1,0,0]})
            compare(newBone.id,bone.id)
            verify(newBone.uuid !== bone.uuid)
            verify(Mcp.call(editor,"delete_bone",{boneId:bone.id,expectedUuid:bone.uuid}).isError)
        }

        function test_legacyIdentityMigration() {
            editor.newScene()
            editor.addPrimitive("box")
            var data = JSON.parse(editor.serializeScene())
            data.version = 5
            delete data.sceneUuid
            delete data.objects[0].uuid
            delete data.materials[0].uuid
            data.objects[0].id = "obj-1"
            verify(editor.loadScene(JSON.stringify(data),""),editor.lastError)
            verify(Identity.isUuid(editor.objectById["obj-1"].uuid))
            compare(editor.addPrimitive("box").id,"box-1")
            var saved = editor.serializeScene()
            data = JSON.parse(saved)
            compare(data.version,6)
            compare(data.objects[0].id,"obj-1")
            data.objects[1].uuid = data.objects[0].uuid
            verify(!editor.loadScene(JSON.stringify(data),""))
            data.objects[1].uuid = Identity.uuid()
            data.objects[1].id = "obj-1"
            verify(!editor.loadScene(JSON.stringify(data),""))
            compare(editor.serializeScene(),saved)
        }

        function test_componentModesBeforeSelection() {
            editor.newScene()
            for (var mode of ["vertex","edge","face"]) {
                editor.setSelectionMode(mode)
                compare(editor.selectionMode,mode)
                compare(editor.activeObjectId,"")
            }
            var a = editor.addPrimitive("box")
            var b = editor.addPrimitive("plane")
            editor.clearSelection()
            editor.setSelectionMode("face")
            var depth = editor.undoStack.length
            verify(editor.targetMesh(a.id))
            editor.selectFaces([0],false,false)
            editor.convertSelection("edge")
            compare(editor.selectedEdges.length,4)
            editor.convertSelection("vertex")
            compare(editor.selectedVertices.length,4)
            verify(editor.targetMesh(b.id))
            compare(editor.selectedVertices.length,0)
            compare(editor.selectionMode,"vertex")
            compare(editor.selectedObjectIds,[b.id])
            compare(editor.undoStack.length,depth)
            editor.setObjectVisible(a.id,false)
            verify(!editor.targetMesh(a.id))
            compare(editor.activeObjectId,b.id)
        }

        function test_blankFaceDraft() {
            editor.newScene()
            editor.setTopologyTool("face")
            editor.appendDraftPoint([0,0,0])
            editor.deactivateTopologyTool()
            compare(editor.draftPoints.length,0)
            compare(editor.undoStack.length,0)
            verify(!editor.dirty)
            editor.setTopologyTool("face")
            editor.appendDraftPoint([0,0,0])
            editor.appendDraftPoint([1,0,0])
            editor.appendDraftPoint([1,1,0])
            compare(editor.objectCount,0)
            editor.appendDraftPoint([0,1,0])
            compare(editor.objectCount,1)
            compare(editor.objects[0].mesh.faces[0].length,4)
            compare(editor.selectedFaces,[0])
            compare(editor.undoStack.length,1)
            editor.undo()
            compare(editor.objectCount,0)
            editor.redo()
            compare(editor.objectCount,1)
        }

        function test_cancelPreservesHistory() {
            editor.newScene()
            var a = editor.addPrimitive("box")
            editor.addPrimitive("plane")
            editor.undo()
            editor.dirty = false
            editor.beginUserEdit("drag")
            editor.translateSelection([1,0,0])
            editor.endUserEdit(false)
            verify(!editor.dirty)
            compare(editor.undoStack.length,1)
            compare(editor.redoStack.length,1)
            editor.redo()
            compare(editor.objectCount,2)
        }

        function test_toolAndPivot() {
            editor.newScene()
            editor.setTransformTool("select")
            editor.armPlacement("annotation")
            compare(editor.currentTool,"annotation")
            editor.setTopologyTool("extrude")
            compare(editor.currentTool,"extrude")
            editor.armPlacement("joint")
            compare(editor.currentTool,"joint")
            editor.setTransformTool("move")
            compare(editor.currentTool,"move")
            var a = editor.addPrimitive("box",{position:[0,0,0]})
            var b = editor.addPrimitive("box",{position:[4,0,0],rotation:[0,0,90]})
            editor.selectObjects([a.id,b.id])
            editor.centerPivot = true
            fuzzyCompare(editor.gizmoPivot.x,2,0.001)
            editor.localAxes = true
            verify(M.distance(editor.scaleOffset([0,1,0],[2,1,1]),[0,2,0]) < 0.0001)
            editor.localAxes = false
            editor.centerPivot = false
        }

        function test_annotationArea() {
            editor.newScene()
            var box = editor.addPrimitive("box", {position: [0,0,0]})
            var face = box.mesh.faces[0]
            var p = [0,0,0]
            for (var i of face)
                p = M.add(p, Mesh.uniqueVertexPosition(box.mesh, i))
            p = editor.objectWorldPoint(box, M.mul(p, 1 / face.length))
            var hit = Notes.inspect(editor, editor.annotationDraft(p), 0.01).nearbyObjects
            compare(hit.length, 1)
            compare(hit[0].faces, [0])
            compare(hit[0].vertices, [])
            compare(hit[0].edges, [])
        }

        function test_annotationCreation() {
            editor.newScene()
            editor.annotateSelection()
            tryCompare(noteDialog, "opened", true)
            keyClick(Qt.Key_A)
            noteDialog.submit()
            compare(noteDialog.errorText, "")
            compare(editor.annotations.length, 1)
            var obj = editor.addPrimitive("box")
            editor.annotationRequested(editor.annotationDraft(coords, obj.id, coords))
            tryCompare(noteDialog, "opened", true)
            keyClick(Qt.Key_B)
            noteDialog.submit()
            compare(noteDialog.errorText, "")
            compare(editor.annotations.length, 2)
            compare(editor.annotations[1].objectId, obj.id)
            compare(editor.annotation(editor.activeAnnotationId).normal, [0, 1, 0])

            editor.annotationRequested(editor.annotationDraft(coords, obj.id, coords))
            tryCompare(noteDialog, "opened", true)
            keyClick(Qt.Key_C)
            var attachment = findChild(noteDialog.contentItem, "annotationAttachment")
            verify(attachment.active)
            attachment.clicked()
            verify(!attachment.active)
            noteDialog.submit()
            compare(noteDialog.errorText, "")
            compare(editor.annotations.length, 3)
            compare(editor.annotations[2].objectId, "")
            compare(editor.annotations[2].position, [0, 1, 0])
            compare(editor.annotations[2].normal, [0, 1, 0])

            var invalid = editor.annotationDraft([0, NaN, 0])
            invalid.content = "坐标无效"
            editor.annotationRequested(invalid)
            noteDialog.submit()
            compare(noteDialog.errorText, "注记坐标无效，请重新放置")
            compare(editor.annotations.length, 3)
            noteDialog.close()
        }

        function test_annotationDialog() {
            editor.newScene()
            var draft = editor.annotationDraft([0, 1, 0])
            draft.content = "位置正确吗？"
            draft.origin = "agent"
            draft.author = "Tester"
            var a = editor.saveAnnotation(draft, true)
            noteDialog.showNote(a)
            tryCompare(noteDialog, "opened", true)
            keyClick(Qt.Key_Y)
            keyClick(Qt.Key_Return, Qt.ControlModifier)
            tryCompare(noteDialog, "visible", false)
            compare(editor.annotation(a.id).reply, "y")
            compare(editor.annotation(a.id).content, draft.content)
            var item = editor.annotation(a.id)
            item.read = { by: "Agent", at: "2026-12-21T12:03:44.123Z" }
            item.resolution = { type: "completed", by: "Agent", at: item.read.at, response: "Done" }
            noteDialog.showNote(editor.saveAnnotation(item, false))
            noteDialog.submit()
            compare(noteDialog.errorText, "")
            compare(editor.annotation(a.id).read.at, item.read.at)
            compare(editor.annotation(a.id).resolution.response, "Done")
            noteDialog.showNote(editor.annotation(a.id))
            noteDialog.reopen()
            noteDialog.submit()
            compare(editor.annotation(a.id).status, "unread")
        }

        function test_annotationLifecycle() {
            editor.newScene()
            var obj = editor.addPrimitive("box", {position: [1,0,0]})
            var draft = editor.annotationDraft([1,1,0], obj.id, [0,1,0])
            draft.type = "vector"
            draft.vector = [0,1,0]
            draft.content = "矢量"
            draft.reply = "保留回复"
            var note = editor.saveAnnotation(draft, true)
            compare(editor.activeAnnotationId, note.id)
            compare(editor.selectedObjectIds.length, 0)
            editor.setTransformTool("move")
            editor.setTransformTool("scale")
            compare(editor.transformTool, "move")
            editor.setObjectTransform(obj.id, {position: [2,0,0], scale: [1,2,1], rotation: [0,0,90]})
            note = editor.annotation(note.id)
            verify(M.distance(note.position, [0,0,0]) < 1e-5)
            verify(M.distance(note.vector, [-2,0,0]) < 1e-5)
            verify(M.distance(note.normal, [-1,0,0]) < 1e-5)
            var depth = editor.undoStack.length
            editor.beginUserEdit("drag")
            editor.translateSelection([1,0,0])
            editor.translateSelection([0,1,0])
            editor.endUserEdit()
            compare(editor.undoStack.length, depth+1)
            verify(M.distance(editor.annotation(note.id).position, [1,1,0]) < 1e-5)
            editor.undo()
            verify(M.distance(editor.annotation(note.id).position, [0,0,0]) < 1e-5)
            editor.redo()
            editor.deleteObjects([obj.id])
            compare(editor.annotation(note.id).objectId, "")
            verify(M.distance(editor.annotation(note.id).position, [1,1,0]) < 1e-5)
            editor.undo()
            compare(editor.annotation(note.id).objectId, obj.id)
            editor.frameSelection()
            fuzzyCompare(editor.cameraTarget.x, 1, 0.001)
            editor.setAnnotationsVisible([note.id], false)
            verify(!editor.gizmoVisible)
            var saved = editor.serializeScene()
            verify(editor.loadScene(saved, ""), editor.lastError)
            compare(editor.annotation(note.id).reply, "保留回复")
            verify(!editor.hiddenAnnotations[note.id])
            var data = JSON.parse(saved)
            compare(data.version, 6)
            data.annotations[0].position = [1,2]
            verify(!editor.loadScene(JSON.stringify(data), ""))
            compare(editor.annotations.length, 1)
            editor.deleteAnnotations([note.id])
            compare(editor.annotations.length, 0)
            editor.undo()
            compare(editor.annotations.length, 1)
            data.version = 4
            delete data.annotations
            verify(editor.loadScene(JSON.stringify(data), ""))
            compare(editor.annotations.length, 0)
        }

        function test_annotationReceipts() {
            editor.newScene()
            var draft = editor.annotationDraft([1,2,3])
            draft.content = "回答？"
            draft.origin = "agent"
            draft.author = "Tester"
            draft.read = {by: "Tester", at: new Date().toISOString()}
            draft.resolution = {by: "Tester", at: draft.read.at, type: "answered", response: "OK"}
            var a = editor.saveAnnotation(draft, false)
            compare(editor.sceneSummary().annotations.resolved, 1)
            a.reply = "补充说明"
            editor.saveAnnotation(a, false)
            compare(editor.annotation(a.id).content, draft.content)
            a.content = "新问题"
            editor.saveAnnotation(a, false)
            compare(editor.annotation(a.id).status, "unread")
            editor.undo()
            compare(editor.annotation(a.id).resolution.response, "OK")
            compare(editor.annotation(a.id).reply, "补充说明")
        }

        function test_demoScene() {
            editor.loadDemo()
            compare(editor.objectList.count, 4)
            compare(editor.objectList.get(0).name, "Mimi")
            compare(editor.objectList.get(1).name, "Mimic")
            compare(editor.boneCount, 8)
            verify(!editor.dirty && !editor.undoStack.length)
            verify(!editor.wireframeOverlay && !editor.showGrid)
            compare(editor.annotations.length, 2)
            Notes.validateList(editor.annotations, editor.objectById)
            verify(editor.hiddenAnnotations["ann-1"])
            var count = editor.objects.length, tris = 0, skins = 0
            for (var obj of editor.objects) {
                if (!obj.mesh) continue
                checkMeshValid(obj.mesh,obj.name)
                verify(!!editor.materialById[obj.materialId])
                tris += obj.mesh.triangleCount
                if (obj.skin) {
                    verify(Skin.validForBones(obj.skin, editor.bones))
                    ++skins
                }
            }
            verify(tris > 20000 && tris < 80000)
            compare(skins,5)
            verify(editor.loadScene(editor.serializeScene(), ""))
            compare(editor.objects.length,count)
            compare(editor.annotations[1].author,"Mimic")
            compare(editor.boneCount,8)
            // Exercise both rigs in their original parent spaces after reload.
            var textured = 0, restoredTris = 0
            for (var part of editor.objects) {
                if (!part.mesh) continue
                restoredTris += part.mesh.triangleCount
                verify(part.mesh.uniqueToVertices.every(function(vertices) {
                    return vertices.length > 0
                }),part.name + " lost a welded vertex")
                if (part.material.texture) {
                    compare(part.mesh.faceUVs.length,part.mesh.faces.length)
                    ++textured
                }
                if (!part.skin) continue
                var joint = editor.boneById[part.skin.boneIds[0]]
                var world = editor.objectWorldTransform(part)
                var rest = Skin.deform(part.mesh,part.skin,editor.bones,part,world)
                var saved = joint.quat
                joint.quat = M.quatMul(saved,M.quatFromAxisAngle([1,0,0],-12))
                var posed = Skin.deform(part.mesh,part.skin,editor.bones,part,world)
                joint.quat = saved
                var delta = 0
                for (var i=0;i<posed.positions.length;++i)
                    delta = Math.max(delta,Math.abs(rest.positions[i]-posed.positions[i]))
                verify(delta > .01,part.name)
            }
            compare(restoredTris,tris)
            compare(textured,4)
            editor.newScene()
            verify(editor.showGrid && editor.wireframeOverlay)
            compare(editor.annotations.length,0)
        }

        function checkMeshValid(mesh, label) {
            verify(mesh.faces.length > 0, label + " has no faces")
            verify(mesh.vertexCount > 0, label + " has no vertices")
            verify(mesh.indices.length === mesh.triangleCount * 3)
        }

        function test_addUndoRedo() {
            var before = editor.objectCount
            var autoPlaced = editor.addPrimitive("sphere")
            verify(autoPlaced !== null)
            verify(Math.abs(autoPlaced.position[0]) + Math.abs(autoPlaced.position[2]) > 0.5)
            editor.undo()
            compare(editor.objectCount, before)
            var object = editor.addPrimitive("box", { position: [2, 0.5, 0] })
            verify(object !== null)
            compare(editor.objectCount, before + 1)
            compare(editor.activeObjectId, object.id)
            editor.undo()
            compare(editor.objectCount, before)
            editor.redo()
            compare(editor.objectCount, before + 1)
        }

        function test_visibilityRoundTrip() {
            editor.setObjectVisible("box-1", false)
            verify(editor.objectById["box-1"].visible === false)
            var text = editor.serializeScene()
            verify(editor.loadScene(text, "/tmp/mimic-test.mimic"))
            verify(editor.objectById["box-1"].visible === false)
            verify(editor.objectCount === 4)
        }

        function test_transformAndLockedSkin() {
            var ok = editor.setObjectTransform("roundedBox-1", { position: [1.5, 0.56, 0] })
            verify(ok)
            fuzzyCompare(editor.objectById["roundedBox-1"].position[0], 1.5, 0.0001)
            editor.undo()
            fuzzyCompare(editor.objectById["roundedBox-1"].position[0], 0, 0.0001)
            verify(!editor.setObjectTransform("box-1", { position: [9, 9, 9] }))
        }

        function test_material() {
            editor.setObjectMaterial("roundedBox-1", {
                color: "#112233", roughness: 0.21, metalness: 0.42, opacity: 0.8
            })
            compare(editor.objectById["roundedBox-1"].material.color, "#112233")
            fuzzyCompare(editor.objectById["roundedBox-1"].material.roughness, 0.21, 0.0001)
            fuzzyCompare(editor.objectById["roundedBox-1"].material.metalness, 0.42, 0.0001)
        }

        function test_moveVerticesAndUndo() {
            var object = editor.objectById["roundedBox-1"]
            var before = Mesh.uniqueVertexPosition(object.mesh, 0)
            verify(editor.moveObjectVertices("roundedBox-1", [0], [0.1, 0, 0]))
            var after = Mesh.uniqueVertexPosition(editor.objectById["roundedBox-1"].mesh, 0)
            fuzzyCompare(after[0] - before[0], 0.1, 0.0001)
            editor.undo()
            var restored = Mesh.uniqueVertexPosition(editor.objectById["roundedBox-1"].mesh, 0)
            fuzzyCompare(restored[0], before[0], 0.0001)
        }

        function test_skinDeformation() {
            var lid = editor.objectById["box-1"]
            var before = Skin.deform(lid.mesh, lid.skin, editor.bones, lid)
            verify(before !== null)
            var hinge = editor.bones[0]
            editor.beginUserEdit("test")
            editor._rotateBoneSubtree(hinge, M.quatFromAxisAngle([1, 0, 0], 18))
            editor._afterBoneMutation()
            editor.endUserEdit()
            var after = Skin.deform(lid.mesh, lid.skin, editor.bones, lid)
            verify(after !== null)
            var maxChanged = 0
            for (var i = 0; i < after.positions.length; i += 3) {
                maxChanged = Math.max(maxChanged, M.distance(
                    [before.positions[i], before.positions[i + 1], before.positions[i + 2]],
                    [after.positions[i], after.positions[i + 1], after.positions[i + 2]]))
            }
            verify(maxChanged > 0.01)
        }

        function test_boneHierarchyAndPose() {
            var root = editor.bones[0]
            var child = editor.addBone({ parentId: root.id, head: [0, 1.8, -0.4] })
            verify(child !== null)
            compare(editor.boneCount, 2)
            var childBefore = child.head.slice()
            editor.setBoneRotationEuler(root.id, [-10, 0, 0])
            var childAfter = editor.boneById[child.id].head
            verify(M.distance(childBefore, childAfter) > 0.001)
            editor.undo()
            compare(editor.boneCount, 2)
        }

        function test_saveSelectionAndBones() {
            editor.selectObjects(["roundedBox-1", "cylinder-1"])
            editor.setCamera({ target: [1, 2, 3], yaw: 12, pitch: 20, distance: 9 })
            var text = editor.serializeScene()
            verify(editor.loadScene(text, "/tmp/mimic-roundtrip.mimic"))
            compare(editor.selectedObjectIds.length, 2)
            compare(editor.objectCount, 4)
            compare(editor.boneCount, 1)
            fuzzyCompare(editor.cameraYaw, 12, 0.001)
            fuzzyCompare(editor.cameraDistance, 9, 0.001)
        }

        function test_sceneNameFromSavePath() {
            compare(editor.sceneNameForPath("/tmp/foo.mimic"), "foo")
            var payload = JSON.parse(editor.serializeScene("SavedAs"))
            compare(payload.name, "SavedAs")
        }

        function test_topologyFaceExtrudeUndo() {
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("face")
            compare(editor.selectionMode, "face")
            var mesh = editor.objectById["roundedBox-1"].mesh
            var group = []
            for (var gi = 0; gi < mesh.faces.length; ++gi) {
                var candidate = Mesh.coplanarFaceGroup(mesh, gi)
                if (candidate.length > group.length)
                    group = candidate
            }
            verify(group.length > 1)
            editor.selectFaces(group, false, false)
            compare(editor.selectedFaces.length, group.length)
            var beforeFaces = mesh.faces.length
            verify(editor.extrudeSelectedFaces())
            verify(editor.objectById["roundedBox-1"].mesh.faces.length > beforeFaces)
            verify(editor.selectedFaces.length > 0)
            var extrudedFaces = editor.objectById["roundedBox-1"].mesh.faces.length
            editor.undo()
            compare(editor.objectById["roundedBox-1"].mesh.faces.length, beforeFaces)
            compare(editor.selectionMode, "face")
            editor.redo()
            compare(editor.objectById["roundedBox-1"].mesh.faces.length, extrudedFaces)
        }

        function test_topologySerializationRoundTrip() {
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("face")
            var mesh = editor.objectById["roundedBox-1"].mesh
            var group = []
            for (var gi = 0; gi < mesh.faces.length; ++gi) {
                var candidate = Mesh.coplanarFaceGroup(mesh, gi)
                if (candidate.length > group.length)
                    group = candidate
            }
            verify(group.length > 0)
            editor.selectFaces(group, false, false)
            verify(editor.extrudeSelectedFaces())
            var expectedFaces = editor.objectById["roundedBox-1"].mesh.faces.length
            var expectedVerts = editor.objectById["roundedBox-1"].mesh.uniquePositions.length / 3
            var text = editor.serializeScene()
            verify(editor.loadScene(text, "/tmp/mimic-topology.mimic"))
            compare(editor.objectById["roundedBox-1"].mesh.faces.length, expectedFaces)
            compare(editor.objectById["roundedBox-1"].mesh.uniquePositions.length / 3, expectedVerts)
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("face")
            editor.selectFaces([0], false, false)
            verify(editor.extrudeSelectedFaces())
        }

        function test_topologySplitEdgeAndMerge() {
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("edge")
            var mesh = editor.objectById["roundedBox-1"].mesh
            var beforeVerts = mesh.uniquePositions.length / 3
            editor.selectEdge(0, false, false)
            verify(editor.splitSelectedEdges())
            compare(editor.selectionMode, "vertex")
            compare(editor.selectedVertices.length, 1)
            verify(editor.objectById["roundedBox-1"].mesh.uniquePositions.length / 3
                   > beforeVerts)
            // Merge two vertices that survive the split.
            editor.setSelectionMode("vertex")
            editor.selectedVertices = [0, 1]
            verify(editor.mergeSelectedVertices())
            compare(editor.selectedVertices.length, 1)
        }

        function test_componentGizmoTransform() {
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("face")
            var mesh = editor.objectById["roundedBox-1"].mesh
            var group = []
            for (var gi = 0; gi < mesh.faces.length; ++gi) {
                var candidate = Mesh.coplanarFaceGroup(mesh, gi)
                if (candidate.length > group.length)
                    group = candidate
            }
            editor.selectFaces(group, false, false)
            verify(editor.canTransformSelection())
            var beforeY = editor.gizmoPivot.y
            editor.translateSelection([0, 0.25, 0])
            verify(editor.gizmoPivot.y > beforeY + 0.2)
            editor.undo()
            editor.setSelectionMode("edge")
            var beforeVerts = editor.objectById["roundedBox-1"].mesh.uniquePositions.length / 3
            editor.selectEdge(2, false, false)
            verify(editor.canTransformSelection())
            editor.translateSelection([0.1, 0, 0])
            compare(editor.objectById["roundedBox-1"].mesh.uniquePositions.length / 3, beforeVerts)
            editor.undo()
        }

        function test_bulkSelection() {
            editor.selectObject("roundedBox-1", false, false)
            editor.selectObjectsBulk(["roundedBox-1", "box-1"], false, false)
            compare(editor.selectedObjectIds.length, 2)
            editor.selectObjectsBulk(["roundedBox-1"], false, true)
            compare(editor.selectedObjectIds.length, 1)
            editor.selectObjectsBulk(["plane-1"], true, false)
            compare(editor.selectedObjectIds.length, 2)
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("vertex")
            editor.selectVerticesBulk([0, 1, 2], false, false)
            compare(editor.selectedVertices.length, 3)
            editor.selectVerticesBulk([1], false, true)
            compare(editor.selectedVertices.length, 2)
            editor.setSelectionMode("edge")
            editor.selectEdgesBulk([0, 1], false, false)
            compare(editor.selectedEdges.length, 2)
            editor.setSelectionMode("face")
            editor.selectFaces([0, 1], false, false)
            compare(editor.selectedFaces.length, 2)
        }

        function test_faceCreationState() {
            editor.selectObject("roundedBox-1", false, false)
            var mesh = editor.objectById["roundedBox-1"].mesh
            var beforeFaces = mesh.faces.length
            var removedFace = mesh.faces[0].slice()
            editor.setSelectionMode("face")
            editor.selectFaces([0], false, false)
            verify(editor.deleteSelectedFaces())
            compare(editor.objectById["roundedBox-1"].mesh.faces.length, beforeFaces - 1)
            editor.setSelectionMode("vertex")
            verify(editor.beginFaceCreation())
            verify(editor.faceCreateActive)
            compare(editor.selectionMode, "vertex")
            editor.selectVertex(removedFace[0], false, false)
            editor.selectVertex(removedFace[1], false, false)
            editor.selectVertex(removedFace[2], false, false)
            compare(editor.selectedVertices.length, 3)
            editor.removeLastFaceVertex()
            compare(editor.selectedVertices.length, 2)
            editor.selectVertex(removedFace[2], false, false)
            compare(editor.selectedVertices.length, 3)
            // The fourth vertex auto-confirms the face.
            editor.selectVertex(removedFace[3], false, false)
            verify(!editor.faceCreateActive)
            compare(editor.selectionMode, "face")
            compare(editor.selectedFaces.length, 1)
            compare(editor.objectById["roundedBox-1"].mesh.faces.length, beforeFaces)
        }

        function test_autoQuadFromBlankVertices() {
            var cube = editor.addPrimitive("box")
            verify(cube !== null)
            editor.selectObject(cube.id, false, false)
            editor.setSelectionMode("vertex")
            verify(editor.beginFaceCreation())
            var mesh = editor.objectById[cube.id].mesh
            var beforeFaces = mesh.faces.length
            var beforeVerts = mesh.uniquePositions.length / 3
            editor.addFaceVertex([1.2, 1.2, 0.6])
            editor.addFaceVertex([1.2, 1.2, -0.6])
            editor.addFaceVertex([1.2, -1.2, -0.6])
            verify(editor.faceCreateActive)
            // The fourth blank vertex auto-confirms the quad.
            editor.addFaceVertex([1.2, -1.2, 0.6])
            verify(!editor.faceCreateActive)
            compare(editor.selectionMode, "face")
            compare(editor.selectedFaces.length, 1)
            compare(editor.objectById[cube.id].mesh.faces.length, beforeFaces + 1)
            compare(editor.objectById[cube.id].mesh.uniquePositions.length / 3,
                    beforeVerts + 4)
        }

        function test_topologyToolSplitAndExtrude() {
            var cube = editor.addPrimitive("box")
            editor.selectObject(cube.id, false, false)
            var mesh = editor.objectById[cube.id].mesh
            editor.setTopologyTool("split")
            compare(editor.activeTopologyTool, "split")
            var beforeVerts = mesh.uniquePositions.length / 3
            verify(editor.splitEdgeAt(0))
            verify(mesh.uniquePositions.length / 3 > beforeVerts)
            compare(editor.activeTopologyTool, "split")
            editor.deactivateTopologyTool()
            compare(editor.activeTopologyTool, "")

            editor.setTopologyTool("extrude")
            compare(editor.activeTopologyTool, "extrude")
            var beforeFaces = mesh.faces.length
            verify(editor.beginExtrudeDrag("face", 0))
            verify(editor.extrudeDragActive)
            var topFace = editor.selectedFaces[0]
            var centerBefore = Mesh.faceCenter(mesh, topFace)
            verify(editor.updateExtrudeDrag(0.25))
            var centerAfter = Mesh.faceCenter(mesh, topFace)
            verify(Math.abs(centerAfter[0] - centerBefore[0])
                   + Math.abs(centerAfter[1] - centerBefore[1])
                   + Math.abs(centerAfter[2] - centerBefore[2]) > 0.05)
            verify(editor.endExtrudeDrag(true))
            verify(!editor.extrudeDragActive)
            verify(mesh.faces.length > beforeFaces)
            compare(editor.activeTopologyTool, "extrude")
            editor.undo()
            compare(editor.objectById[cube.id].mesh.faces.length, beforeFaces)
            editor.deactivateTopologyTool()
        }

        function test_mergeAndDeleteOperations() {
            var cube = editor.addPrimitive("box")
            editor.selectObject(cube.id, false, false)
            var mesh = editor.objectById[cube.id].mesh
            editor.setSelectionMode("vertex")
            editor.selectVerticesBulk([0, 1], false, false)
            var beforeVerts = mesh.uniquePositions.length / 3
            var beforeFaces = mesh.faces.length
            verify(editor.mergeSelectedVertices())
            verify(mesh.uniquePositions.length / 3 < beforeVerts)
            compare(mesh.faces.length, beforeFaces)
            compare(editor.activeTopologyTool, "")

            editor.setSelectionMode("face")
            editor.selectFaces([0], false, false)
            var beforeDelete = mesh.faces.length
            verify(editor.deleteSelectedComponents())
            verify(mesh.faces.length < beforeDelete)
        }

        function test_topologyToolLoopAndFace() {
            var cube = editor.addPrimitive("box")
            editor.selectObject(cube.id, false, false)
            editor.setTopologyTool("loopcut")
            compare(editor.activeTopologyTool, "loopcut")
            verify(editor.previewLoopCutAt(0, 0.5))
            verify(editor.loopCutActive)
            verify(editor.loopCutPreviewSegments.length > 0)
            verify(editor.applyLoopCut())
            verify(!editor.loopCutActive)
            compare(editor.loopCutApplied, 1)
            editor.deactivateTopologyTool()
            compare(editor.activeTopologyTool, "")
            verify(!editor.previewLoopCutAt(-1, 0.5))
            verify(!editor.loopCutActive)
            verify(!editor.applyLoopCut())

            editor.setTopologyTool("face")
            verify(editor.faceCreateActive)
            compare(editor.activeTopologyTool, "face")
            editor.deactivateTopologyTool()
            verify(!editor.faceCreateActive)
            compare(editor.activeTopologyTool, "")
        }

        function test_deleteSelectedComponentsStillWorks() {
            var cube = editor.addPrimitive("box")
            editor.selectObject(cube.id, false, false)
            var mesh = editor.objectById[cube.id].mesh
            editor.setSelectionMode("vertex")
            editor.selectVertex(0, false, false)
            var before = mesh.uniquePositions.length / 3
            verify(editor.deleteSelectedComponents())
            verify(mesh.uniquePositions.length / 3 < before)
        }

        function test_loopCutToolContinuous() {
            var cube = editor.addPrimitive("box")
            verify(cube !== null)
            editor.selectObject(cube.id, false, false)
            editor.setTopologyTool("loopcut")
            var mesh = editor.objectById[cube.id].mesh
            verify(editor.previewLoopCutAt(0, 0.25))
            verify(editor.loopCutActive)
            var startFaces = mesh.faces.length
            verify(editor.applyLoopCut())
            verify(!editor.loopCutActive)
            compare(editor.loopCutApplied, 1)
            verify(mesh.faces.length > startFaces)
            var afterFirst = mesh.faces.length
            var found = false
            for (var e = 0; e < mesh.edges.length / 2; ++e) {
                if (editor.previewLoopCutAt(e, 0.75)) {
                    found = true
                    break
                }
            }
            verify(found)
            verify(editor.applyLoopCut())
            compare(editor.loopCutApplied, 2)
            verify(mesh.faces.length > afterFirst)
            editor.deactivateTopologyTool()
            verify(!editor.loopCutActive)
            for (var f = 0; f < mesh.faces.length; ++f)
                compare(mesh.faces[f].length, 4)
        }

        function test_repeatExtrude() {
            var cube = editor.addPrimitive("box")
            verify(cube !== null)
            editor.selectObject(cube.id, false, false)
            editor.setSelectionMode("face")
            editor.selectFaces([0], false, false)
            var mesh = editor.objectById[cube.id].mesh
            var before = mesh.faces.length
            verify(editor.extrudeSelectedFaces())
            var first = mesh.faces.length
            verify(first > before)
            verify(editor.selectedFaces.length > 0)
            verify(editor.extrudeSelectedFaces())
            verify(mesh.faces.length > first)
            verify(editor.selectedFaces.length > 0)
        }

        function test_blankFaceVertex() {
            editor.selectObject("roundedBox-1", false, false)
            verify(editor.beginFaceCreation())
            var mesh = editor.objectById["roundedBox-1"].mesh
            var before = mesh.uniquePositions.length / 3
            var index = editor.addFaceVertex([1.25, 1.3, 0.2])
            verify(index >= 0)
            compare(mesh.uniquePositions.length / 3, before + 1)
            compare(editor.selectedVertices.length, 1)
            compare(editor.selectedVertices[0], index)
            var p = Mesh.uniqueVertexPosition(mesh, index)
            fuzzyCompare(p[0], 1.25, 0.0001)
            editor.undo()
            compare(editor.objectById["roundedBox-1"].mesh.uniquePositions.length / 3, before)
            verify(editor.faceCreateActive)
            editor.cancelFaceCreation()
        }

        function test_topologyLoopCut() {
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("edge")
            var mesh = editor.objectById["roundedBox-1"].mesh
            var cutEdge = -1
            for (var i = 0; i < mesh.edges.length; i += 2) {
                var a = mesh.edges[i], b = mesh.edges[i + 1]
                var p = mesh.uniquePositions
                if (Math.abs(p[a * 3] - p[b * 3]) < 0.0001
                        && Math.abs(p[a * 3 + 2] - p[b * 3 + 2]) < 0.0001
                        && Math.abs(p[a * 3 + 1] - p[b * 3 + 1]) > 0.05) {
                    cutEdge = i / 2
                    break
                }
            }
            verify(cutEdge >= 0)
            var beforeFaces = mesh.faces.length
            editor.selectEdge(cutEdge, false, false)
            verify(editor.loopCutSelectedEdge())
            verify(editor.objectById["roundedBox-1"].mesh.faces.length > beforeFaces)
            verify(editor.selectedEdges.length > 0)
        }

        function test_importExportMeshParts() {
            var before = editor.objects.length
            var objText = editor.exportMeshText("obj")
            verify(objText.indexOf("o ") >= 0)
            var objParts = FileFormats.parseOBJ(objText, "demo")
            verify(objParts.length > 0)
            compare(editor.importMeshParts(objParts, "OBJ"), objParts.length)
            compare(editor.objects.length, before + objParts.length)
            var fbxText = editor.exportMeshText("fbx")
            var fbxParts = FileFormats.parseFBX(fbxText, "demo")
            verify(fbxParts.length > 0)
            var afterObj = editor.objects.length
            compare(editor.importMeshParts(fbxParts, "FBX"), fbxParts.length)
            compare(editor.objects.length, afterObj + fbxParts.length
                                           + (fbxParts.nodes ? fbxParts.nodes.length : 0))
            checkMeshValid(editor.objects[editor.objects.length - 1].mesh, "imported mesh")
        }

        function test_toolBeforeObjectAndTransformExclusive() {
            editor.newScene()
            editor.setTopologyTool("split")
            compare(editor.activeTopologyTool, "split")
            var cube = editor.addPrimitive("box")
            verify(cube !== null)
            compare(editor.activeTopologyTool, "split")
            editor.setTransformTool("move")
            compare(editor.activeTopologyTool, "")
            compare(editor.transformTool, "move")

            editor.newScene()
            editor.setTopologyTool("face")
            compare(editor.activeTopologyTool, "face")
            var faceCube = editor.addPrimitive("box")
            verify(faceCube !== null)
            verify(editor.faceCreateActive)
            compare(editor.activeTopologyTool, "face")
            editor.deactivateTopologyTool()
        }

        function test_vertexModeSelection() {
            editor.selectObject("roundedBox-1", false, false)
            editor.setSelectionMode("vertex")
            editor.setTransformTool("move")
            compare(editor.selectionMode, "vertex")
            editor.selectVertex(3, false, false)
            compare(editor.selectedVertices.length, 1)
            verify(editor.gizmoVisible)
            editor.clearVertexSelection()
            compare(editor.selectedVertices.length, 0)
        }

        function test_materialLibraryPersistence() {
            editor.selectObject("roundedBox-1", false, false)
            editor.selectObject("box-1", true, false)
            var entry = editor.createMaterial("jade", true)
            verify(entry !== null)
            editor.setMaterial(entry.id, { roughness: 0.31,
                                            texture: "file:///tmp/wood.png" })
            var serialized = editor.serializeScene()
            verify(serialized.indexOf("\"materials\"") > 0)
            verify(editor.loadScene(serialized, ""))
            compare(editor.objectById["roundedBox-1"].materialId,
                    editor.objectById["box-1"].materialId)
            compare(editor.objectById["roundedBox-1"].material.roughness, 0.31)
            compare(editor.objectById["roundedBox-1"].material.texture,
                    "file:///tmp/wood.png")
            verify(editor.materials.length > 0)
        }

        function test_materialCreationUndoRedo() {
            editor.newScene()
            var before = editor.materials.length
            var entry = editor.createMaterial("gold")
            verify(entry !== null)
            compare(editor.materials.length, before + 1)
            editor.undo()
            compare(editor.materials.length, before)
            editor.redo()
            compare(editor.materials.length, before + 1)
        }


        function test_importedMaterialAndUv() {
            editor.newScene()
            var mesh = Mesh.fromFaces(
                [0,0,0, 1,0,0, 1,0,1, 0,0,1],
                [[0,1,2,3]],
                [[[0,0],[1,0],[1,1],[0,1]]])
            var parts = [{
                name: "Textured Quad",
                mesh: mesh,
                materialName: "Imported Wood",
                material: { color: "#336699", roughness: 0.4,
                            texture: "file:///tmp/wood.png" }
            }]
            compare(editor.importMeshParts(parts, "OBJ"), 1)
            var object = editor.objects[0]
            compare(object.material.name, "Imported Wood")
            compare(object.material.texture, "file:///tmp/wood.png")
            compare(object.mesh.uvs.length, 8)
            compare(editor.materialUsageCount(object.materialId), 1)
        }


        function test_v2InlineMaterialMigration() {
            var data = JSON.parse(editor.serializeScene())
            data.version = 2
            delete data.materials
            for (var i = 0; i < data.objects.length; ++i) {
                delete data.objects[i].materialId
                data.objects[i].material = {
                    color: "#123456", roughness: 0.42, metalness: 0.1,
                    opacity: 1, emissive: 0, emissiveColor: "#000000"
                }
            }
            verify(editor.loadScene(JSON.stringify(data), ""))
            verify(editor.materials.length > 0)
            for (var o = 0; o < editor.objects.length; ++o) {
                verify(editor.objects[o].materialId !== "")
                compare(editor.objects[o].material.color, "#123456")
            }
        }


        function test_uvEditingUndoAndSkinGuard() {
            editor.newScene()
            editor.addPrimitive("box", {}, [0, 0, 0])
            var id = editor.objects[0].id
            verify(editor.ensureObjectFaceUVs(id))
            var faceUVs = editor.objects[0].mesh.faceUVs.map(function(face) {
                return face.map(function(uv) { return [uv[0], uv[1]] })
            })
            faceUVs[0][0] = [0.1, 0.2]
            verify(editor.setObjectFaceUVs(id, faceUVs, false))
            fuzzyCompare(editor.objects[0].mesh.faceUVs[0][0][0], 0.1, 0.0001)
            verify(editor.objects[0].mesh.uvs.length > 0)
            editor.undo()
            verify(Math.abs(editor.objects[0].mesh.faceUVs[0][0][0] - 0.1) > 0.001)

            setupMeshes()
            verify(!editor.ensureObjectFaceUVs("box-1"))
        }


        function quatDeltaAngle(a, b) {
            var dotv = Math.abs(a[0] * b[0] + a[1] * b[1]
                               + a[2] * b[2] + a[3] * b[3])
            return 2 * Math.acos(Math.max(-1, Math.min(1, dotv))) * 180 / Math.PI
        }

        function test_bonePreviewConstraintAndRestore() {
            editor.newScene()
            editor.addBone({ head: [0, 0, 0], length: 1, limit: 45 })
            var id = editor.activeBoneId
            var rest = editor.boneById[id].quat.slice()
            var dirtyBefore = editor.dirty
            verify(editor.enterBonePreview())
            verify(editor.bonePreviewActive)
            editor.rotateSelection([1, 0, 0], 120)
            verify(quatDeltaAngle(editor.boneById[id].quat, rest) <= 45.1)
            verify(editor.exitBonePreview())
            verify(!editor.bonePreviewActive)
            compare(editor.boneById[id].quat, rest)
            compare(editor.dirty, dirtyBefore)
        }

        function test_bonePreviewIKAndRestore() {
            editor.newScene()
            editor.addBone({ head: [0, 0, 0], length: 1, limit: 120 })
            var rootId = editor.activeBoneId
            editor.addBone({ parentId: rootId, head: [0, 1, 0], length: 1, limit: 120 })
            var childId = editor.activeBoneId
            var restRoot = editor.boneById[rootId].quat.slice()
            var restChild = editor.boneById[childId].quat.slice()
            verify(editor.enterBonePreview())
            editor.moveIKTarget([0.7, 1.4, 0])
            var bone = editor.boneById[childId]
            var end = M.add(bone.head, M.quatRotate(bone.quat, [0, bone.length, 0]))
            verify(M.length(M.sub(end, [0.7, 1.4, 0])) < 0.18)
            verify(editor.exitBonePreview())
            compare(editor.boneById[rootId].quat, restRoot)
            compare(editor.boneById[childId].quat, restChild)
        }


        function test_bonePreviewDoesNotEnterHistoryOrSavePose() {
            editor.selectBone("bone-1")
            var rest = editor.boneById["bone-1"].quat.slice()
            var undoCount = editor.undoStack.length
            verify(editor.enterBonePreview())
            editor.rotateSelection([0, 0, 1], 20)
            compare(editor.undoStack.length, undoCount)
            var data = JSON.parse(editor.serializeScene())
            compare(data.bones[0].quat, rest)
            verify(editor.exitBonePreview())
            compare(editor.boneById["bone-1"].quat, rest)
        }


        function test_glbExportParts() {
            editor.selectObject("roundedBox-1", false, false)
            var parts = editor.exportBinaryParts()
            compare(parts.length, 1)
            verify(parts[0].positions.length > 0)
            verify(parts[0].indices.length % 3 === 0)
            verify(parts[0].normals.length === parts[0].positions.length)
            verify(parts[0].materialId !== "")
            verify(parts[0].material !== null)
        }


        function test_objectHierarchyTransformsAndSerialization() {
            editor.newScene()
            var parent = editor.addPrimitive("box")
            var child = editor.addPrimitive("box")
            var before = editor.objectWorldTransform(child).position.slice()
            verify(editor.setObjectParent(child.id, parent.id, true))
            compare(child.parentId, parent.id)
            var after = editor.objectWorldTransform(child).position
            compare(Math.round(after[0] * 1000), Math.round(before[0] * 1000))
            compare(Math.round(after[1] * 1000), Math.round(before[1] * 1000))
            compare(Math.round(after[2] * 1000), Math.round(before[2] * 1000))
            var parentRow = editor.objectRow(parent.id)
            var childRow = editor.objectRow(child.id)
            verify(childRow > parentRow)
            compare(editor.objectList.get(childRow).depth, 1)

            editor.selectObject(parent.id, false, false)
            editor.translateSelection([1, 0, 0])
            var moved = editor.objectWorldTransform(child).position
            compare(Math.round(moved[0] * 1000), Math.round((before[0] + 1) * 1000))

            var text = editor.serializeScene("Hierarchy")
            verify(text.indexOf('"parentId"') >= 0)
            verify(editor.loadScene(text, "hierarchy.mimic"))
            compare(editor.objectById[child.id].parentId, parent.id)
            compare(editor.objectWorldTransform(editor.objectById[child.id]).position[0].toFixed(3),
                    moved[0].toFixed(3))

            editor.deleteObjects([parent.id])
            verify(!editor.objectById[child.id])
            verify(!editor.objectById[parent.id])
        }


        function test_customMeshCreation() {
            editor.newScene()
            var created = editor.addCustomMesh(
                [[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]],
                [[0, 2, 1], [0, 1, 3], [0, 3, 2], [1, 2, 3]],
                { name: "Tetra" })
            verify(created !== null)
            compare(created.kind, "custom")
            compare(created.name, "Tetra")
            compare(created.mesh.uniqueToVertices.length, 4)
            compare(created.mesh.faces.length, 4)
            compare(created.mesh.triangleCount, 4)
            compare(editor.selectedObjectIds.length, 1)
            compare(editor.selectedObjectIds[0], created.id)

            var before = editor.objectCount
            verify(editor.addCustomMesh(
                [[0, 0, 0], [1, 0, 0], [2, 0, 0]],
                [[0, 1, 2]], { name: "Degenerate" }) === null)
            compare(editor.objectCount, before)
            verify(editor.lastError !== "")

            editor.undo()
            compare(editor.objectCount, 0)
        }


        function test_groupAndUngroupObjects() {
            editor.newScene()
            var first = editor.addPrimitive("box", { position: [0, 0.5, 0] })
            var second = editor.addPrimitive("sphere", { position: [2, 0.5, 0] })
            var firstWorld = editor.objectWorldTransform(first.id).position.slice()
            var secondWorld = editor.objectWorldTransform(second.id).position.slice()
            var undoBefore = editor.undoStack.length
            editor.selectObjects([first.id, second.id])
            verify(editor.canGroupSelection)

            var group = editor.groupSelectedObjects([first.id, second.id], "Pair")
            verify(group !== null)
            verify(group.kind === "group")
            compare(group.name, "Pair")
            compare(editor.objectCount, 3)
            compare(first.parentId, group.id)
            compare(second.parentId, group.id)
            compare(editor.undoStack.length, undoBefore + 1)
            verify(editor.canUngroupSelection)
            compare(editor.selectedObjectIds.length, 1)
            compare(editor.selectedObjectIds[0], group.id)

            var firstGrouped = editor.objectWorldTransform(first.id).position
            var secondGrouped = editor.objectWorldTransform(second.id).position
            for (var i = 0; i < 3; ++i) {
                compare(firstGrouped[i].toFixed(4), firstWorld[i].toFixed(4))
                compare(secondGrouped[i].toFixed(4), secondWorld[i].toFixed(4))
            }

            editor.undo()
            compare(editor.objectCount, 2)
            verify(!editor.objectById[group.id])
            compare(editor.objectById[first.id].parentId, "")
            compare(editor.objectById[second.id].parentId, "")
            verify(editor.canGroupSelection)

            editor.redo()
            compare(editor.objectCount, 3)
            verify(editor.objectById[group.id] !== null)
            compare(editor.objectById[first.id].parentId, group.id)
            compare(editor.objectById[second.id].parentId, group.id)
            verify(editor.canUngroupSelection)

            var result = editor.ungroupSelectedObjects([group.id])
            verify(result !== null)
            compare(result.groups.length, 1)
            compare(result.released.length, 2)
            compare(editor.objectById[first.id].parentId, "")
            compare(editor.objectById[second.id].parentId, "")
            verify(!editor.objectById[group.id])
            compare(editor.objectWorldTransform(editor.objectById[first.id]).position[0].toFixed(4),
                    firstWorld[0].toFixed(4))
            compare(editor.objectWorldTransform(editor.objectById[second.id]).position[0].toFixed(4),
                    secondWorld[0].toFixed(4))

            editor.undo()
            verify(editor.objectById[group.id] !== null)
            compare(editor.objectById[first.id].parentId, group.id)
            compare(editor.objectById[second.id].parentId, group.id)
        }


        function test_fbxHierarchyAndBonesImport() {
            editor.newScene()
            var text = "Objects: {\n" +
                "  Model: 100, \"Model::Root\", \"Null\" {\n" +
                "    Properties70: { P: \"Lcl Translation\", \"Lcl Translation\", \"\", \"A\", 0, 0, 0 }\n" +
                "  }\n" +
                "  Model: 101, \"Model::BoneA\", \"LimbNode\" {\n" +
                "    Properties70: { P: \"Lcl Translation\", \"Lcl Translation\", \"\", \"A\", 0, 0, 0 }\n" +
                "  }\n" +
                "  Model: 102, \"Model::BoneB\", \"LimbNode\" {\n" +
                "    Properties70: { P: \"Lcl Translation\", \"Lcl Translation\", \"\", \"A\", 0, 1, 0 }\n" +
                "  }\n" +
                "  Geometry: 200, \"Geometry::Quad\", \"Mesh\" {\n" +
                "    Vertices: *12 { a: 0,0,0,1,0,0,1,0,1,0,0,1 }\n" +
                "    PolygonVertexIndex: *4 { a: 0,1,2,-4 }\n" +
                "  }\n" +
                "}\n" +
                "Connections: {\n" +
                "  C: \"OO\", 101, 100\n" +
                "  C: \"OO\", 102, 101\n" +
                "  C: \"OO\", 200, 100\n" +
                "}\n"
            var parts = FileFormats.parseFBX(text, "Rig")
            compare(parts.bones.length, 2)
            compare(editor.importMeshParts(parts, "FBX",
                                           { nodes: parts.nodes, bones: parts.bones }), 1)
            compare(editor.objects.length, 2)
            compare(editor.boneCount, 2)
            var group = editor.objects[0]
            var mesh = editor.objects[1]
            compare(group.kind, "group")
            compare(mesh.parentId, group.id)
            compare(mesh.id,"import-1")
            compare(editor.bones[1].parentId,editor.bones[0].id)
            verify(editor.bones[1].id !== editor.bones[0].id)
            verify(editor.bones[1].uuid !== editor.bones[0].uuid)
            verify(editor.loadScene(editor.serializeScene(),""), editor.lastError)
            verify(editor.objectWorldTransform(mesh) !== null)
        }


        function test_fbxSkinWeightsImport() {
            editor.newScene()
            var text = "Objects: {\n" +
                "  Model: 100, \"Model::Root\", \"Null\" {}\n" +
                "  Model: 101, \"Model::BoneA\", \"LimbNode\" {}\n" +
                "  Model: 102, \"Model::BoneB\", \"LimbNode\" {}\n" +
                "  Geometry: 200, \"Geometry::Quad\", \"Mesh\" {\n" +
                "    Vertices: *12 { a: 0,0,0,1,0,0,1,1,0,0,1,0 }\n" +
                "    PolygonVertexIndex: *4 { a: 0,1,2,-4 }\n" +
                "  }\n" +
                "  Deformer: 300, \"Deformer::Skin\", \"Skin\" {}\n" +
                "  Deformer: 301, \"SubDeformer::ClusterA\", \"Cluster\" {\n" +
                "    Indexes: *4 { a: 0,1,2,3 }\n" +
                "    Weights: *4 { a: 1,1,0.5,0.5 }\n" +
                "  }\n" +
                "  Deformer: 302, \"SubDeformer::ClusterB\", \"Cluster\" {\n" +
                "    Indexes: *4 { a: 0,1,2,3 }\n" +
                "    Weights: *4 { a: 0,0,0.5,0.5 }\n" +
                "  }\n" +
                "}\n" +
                "Connections: {\n" +
                "  C: \"OO\", 101, 100\n" +
                "  C: \"OO\", 102, 100\n" +
                "  C: \"OO\", 200, 100\n" +
                "  C: \"OO\", 300, 200\n" +
                "  C: \"OO\", 301, 300\n" +
                "  C: \"OO\", 302, 300\n" +
                "  C: \"OO\", 101, 301\n" +
                "  C: \"OO\", 102, 302\n" +
                "}\n"
            var parts = FileFormats.parseFBX(text, "Skin")
            compare(parts.length, 1)
            verify(parts[0].skin !== null)
            compare(parts[0].skin.boneNodeIds.length, 2)
            compare(parts[0].skin.indices.length, 16)
            compare(editor.importMeshParts(parts, "FBX",
                                           { nodes: parts.nodes, bones: parts.bones }), 1)
            compare(editor.boneCount, 2)
            var meshObject = null
            for (var i = 0; i < editor.objects.length; ++i) {
                if (editor.objects[i].mesh)
                    meshObject = editor.objects[i]
            }
            verify(meshObject !== null)
            verify(meshObject.skin !== null)
            compare(meshObject.skin.enabled, true)
            compare(meshObject.skin.boneIds.length, 2)
            compare(meshObject.skin.indices.length, 16)
            compare(Math.round(meshObject.skin.weights[0] * 100), 100)
            compare(Math.round((meshObject.skin.weights[8] + meshObject.skin.weights[9]) * 100), 100)
            var meshId = meshObject.id
            var saved = editor.serializeScene("Skin")
            verify(editor.loadScene(saved, "skin.mimic"))
            verify(editor.objectById[meshId].skin !== null)
            compare(editor.objectById[meshId].skin.boneIds.length, 2)
            compare(editor.objectById[meshId].skin.indices.length, 16)
        }


        function test_meshAndBoneCoexistForBinding() {
            editor.newScene()
            var mesh = editor.addPrimitive("box")
            var bone = editor.addBone({})
            verify(mesh !== null)
            verify(bone !== null)
            compare(editor.selectedObjectIds.length, 1)
            compare(editor.selectedObjectIds[0], mesh.id)
            verify(editor.activeBoneId !== "")
            compare(editor.activeObjectId, mesh.id)
            verify(editor.bindSkin())
            verify(mesh.skin !== null)
            compare(mesh.skin.enabled, true)
        }


        function test_topologyCandidateFilter() {
            editor.newScene()
            var first = editor.addPrimitive("box")
            var second = editor.addPrimitive("box")
            editor.clearSelection()
            compare(editor.topologyCandidateObjects().length, 2)
            editor.selectObject(first.id, false, false)
            var filtered = editor.topologyCandidateObjects()
            compare(filtered.length, 1)
            compare(filtered[0].id, first.id)
            editor.clearSelection()
            compare(editor.topologyCandidateObjects().length, 2)
        }

        function test_boneLocalRotationEuler() {
            editor.newScene()
            var root = editor.addBone({})
            var child = editor.addBone({ parentId: root.id })
            editor.setBoneRotationEuler(root.id, [0, 0, 45])
            editor.setBoneLocalRotationEuler(child.id, [0, 30, 0])
            var local = editor.boneLocalEuler(child.id)
            compare(Math.round(local[1]), 30)
            var world = editor.boneEuler(child.id)
            var expected = M.eulerFromQuat(M.quatMul(M.quatFromEuler([0, 0, 45]),
                                                      M.quatFromEuler([0, 30, 0])))
            compare(world[0].toFixed(3), expected[0].toFixed(3))
            compare(world[1].toFixed(3), expected[1].toFixed(3))
            compare(world[2].toFixed(3), expected[2].toFixed(3))
        }


        function test_multicutSelectedObjectFilter() {
            editor.newScene()
            var first = editor.addPrimitive("plane")
            var second = editor.addPrimitive("plane")
            var secondBefore = second.mesh.faces.length
            var projector = function(object, local) {
                return { x: local[0], y: local[2] }
            }
            editor.selectObject(first.id, false, false)
            verify(editor.applyFreeformCut([{x: -2, y: 0.5}, {x: 2, y: 0.5}], projector))
            verify(first.mesh.faces.length > 1)
            compare(second.mesh.faces.length, secondBefore)

            editor.clearSelection()
            verify(editor.applyFreeformCut([{x: -2, y: -0.5}, {x: 2, y: -0.5}], projector))
            verify(second.mesh.faces.length > secondBefore)
        }


        function test_bindSkinNonUniformAndLocked() {
            editor.newScene()
            var mesh = editor.addPrimitive("box")
            editor.addBone({})
            verify(editor.setObjectTransform(mesh.id, { scale: [2, 1, 1] }))
            verify(editor.bindSkin())
            verify(mesh.skin !== null)
            compare(mesh.skin.enabled, true)
            compare(mesh.scale[0], 1)
            compare(mesh.scale[1], 1)
            compare(mesh.scale[2], 1)
            verify(mesh.mesh.bounds.max[0] > 0.9)
            verify(mesh.mesh.bounds.max[1] < 0.6)

            editor.newScene()
            var locked = editor.addPrimitive("box")
            editor.addBone({})
            editor.setObjectLocked(locked.id, true)
            compare(editor.bindSkin(), false)
            verify(locked.skin === null)
        }


        function test_boneControlPoints() {
            editor.newScene()
            var bone = editor.addBone({ head: [0, 0, 0], length: 1 })
            verify(editor.moveBoneHeadFromControl(bone.id, [0, 0.5, 0]))
            compare(bone.head[1], 0.5)
            var tail = editor.boneTailWorld(bone.id)
            compare(tail[1].toFixed(3), "1.500")
            verify(editor.rotateBoneTailFromControl(bone.id, [1, 0.5, 0]))
            var direction = M.quatRotate(bone.quat, [0, 1, 0])
            verify(direction[0] > 0.9)
            compare(bone.length.toFixed(3), "1.000")
            var before = bone.quat.slice()
            verify(editor.rotateBoneFromControl(bone.id, [0, 1, 0], 30))
            verify(M.quatMul(bone.quat, M.quatConjugate(before))[0] < 0.999)
        }

    }
}
