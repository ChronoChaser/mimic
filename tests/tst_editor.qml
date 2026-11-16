import QtQuick
import QtTest 6.0
import "../qml"
import "../qml/js/math3d.js" as M
import "../qml/js/mesh.js" as Mesh
import "../qml/js/skin.js" as Skin

Item {
    width: 720
    height: 480

    Editor {
        id: editor
    }

    TestCase {
        name: "EditorCore"
        when: windowShown

        function init() {
            editor.loadDemo()
            editor.clearSelection()
        }

        function test_demoScene() {
            compare(editor.objectCount, 9)
            compare(editor.boneCount, 1)
            compare(editor.boneList.count, 1)
            compare(editor.objectList.count, 9)
            verify(editor.objectById["obj-2"].skin.enabled)
            verify(editor.objectById["obj-2"].mesh.uniqueToVertices.length > 0)
            compare(editor.objectById["obj-1"].name, qsTr("箱体"))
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
            editor.setObjectVisible("obj-2", false)
            verify(editor.objectById["obj-2"].visible === false)
            var text = editor.serializeScene()
            verify(editor.loadScene(text, "/tmp/mimic-test.mimic"))
            verify(editor.objectById["obj-2"].visible === false)
            verify(editor.objectCount === 9)
        }

        function test_transformAndLockedSkin() {
            var ok = editor.setObjectTransform("obj-1", { position: [1.5, 0.56, 0] })
            verify(ok)
            fuzzyCompare(editor.objectById["obj-1"].position[0], 1.5, 0.0001)
            editor.undo()
            fuzzyCompare(editor.objectById["obj-1"].position[0], 0, 0.0001)
            verify(!editor.setObjectTransform("obj-2", { position: [9, 9, 9] }))
        }

        function test_material() {
            editor.setObjectMaterial("obj-1", {
                color: "#112233", roughness: 0.21, metalness: 0.42, opacity: 0.8
            })
            compare(editor.objectById["obj-1"].material.color, "#112233")
            fuzzyCompare(editor.objectById["obj-1"].material.roughness, 0.21, 0.0001)
            fuzzyCompare(editor.objectById["obj-1"].material.metalness, 0.42, 0.0001)
        }

        function test_moveVerticesAndUndo() {
            var object = editor.objectById["obj-1"]
            var before = Mesh.uniqueVertexPosition(object.mesh, 0)
            verify(editor.moveObjectVertices("obj-1", [0], [0.1, 0, 0]))
            var after = Mesh.uniqueVertexPosition(editor.objectById["obj-1"].mesh, 0)
            fuzzyCompare(after[0] - before[0], 0.1, 0.0001)
            editor.undo()
            var restored = Mesh.uniqueVertexPosition(editor.objectById["obj-1"].mesh, 0)
            fuzzyCompare(restored[0], before[0], 0.0001)
        }

        function test_skinDeformation() {
            var lid = editor.objectById["obj-2"]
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
            editor.selectObjects(["obj-1", "obj-4"])
            editor.setCamera({ target: [1, 2, 3], yaw: 12, pitch: 20, distance: 9 })
            var text = editor.serializeScene()
            verify(editor.loadScene(text, "/tmp/mimic-roundtrip.mimic"))
            compare(editor.selectedObjectIds.length, 2)
            compare(editor.objectCount, 9)
            compare(editor.boneCount, 1)
            fuzzyCompare(editor.cameraYaw, 12, 0.001)
            fuzzyCompare(editor.cameraDistance, 9, 0.001)
        }

        function test_sceneNameFromSavePath() {
            compare(editor.sceneNameForPath("/tmp/foo.mimic"), "foo")
            var payload = JSON.parse(editor.serializeScene("SavedAs"))
            compare(payload.name, "SavedAs")
        }

        function test_vertexModeSelection() {
            editor.selectObject("obj-1", false, false)
            editor.setSelectionMode("vertex")
            compare(editor.selectionMode, "vertex")
            editor.selectVertex(3, false, false)
            compare(editor.selectedVertices.length, 1)
            verify(editor.gizmoVisible)
            editor.clearVertexSelection()
            compare(editor.selectedVertices.length, 0)
        }
    }
}
