import QtQuick
import QtTest 6.0
import "../qml"
import "../qml/panels/inspector"
import "../qml/panels"
import "../qml/ui"
import "../qml/viewport"
import "../qml/js/materials.js" as Materials
import "../qml/js/mcptools.js" as Mcp

Item {
    width: 360
    height: 640

    Editor {
        id: editor
    }

    MaterialPage {
        id: page
        editor: editor
    }

    Component {
        id: inspectorComponent
        InspectorPanel { width: 320; height: 720; tab: 2 }
    }

    UVEditorPane {
        id: uvPane
        width: 480
        height: 480
        visible: true
        editor: editor
    }

    TestCase {
        name: "MaterialCore"
        when: windowShown

        function init() {
            editor.newScene()
            editor.addPrimitive("box")
            editor.addPrimitive("sphere")
            editor.selectObject("box-1", false, false)
        }

        function test_presetMaterialRefreshesFields() {
            var entry = editor.createMaterial("clay")
            verify(entry !== null)
            compare(page.mat.id, entry.id)
            compare(page.mat.name, qsTr("陶土"))
            fuzzyCompare(page.roughness, 0.7, 0.0001)
            fuzzyCompare(page.metalness, 0.0, 0.0001)
            compare(String(page.color).toUpperCase(), "#C48D68")
        }

        function test_toonPresetsAndHistory() {
            for (var id of ["animeSkin", "animeHair", "celBlue", "pastelMint"]) {
                var mat = editor.createMaterial(id, true)
                verify(page.toon)
                compare(editor.objectById["box-1"].material.shader, "toon")
                compare(page.mat.shadowTint, Materials.byId(id).shadowTint)
            }
            page.setField("rim", 0)
            page.setField("shader", "pbr")
            verify(!page.toon)
            editor.undo()
            verify(page.toon)
            compare(page.mat.rim, 0)
            var saved = editor.serializeScene()
            editor.newScene()
            verify(editor.loadScene(saved, ""), editor.lastError)
            var restored = editor.objectById["box-1"].material
            compare(restored.shader, "toon")
            compare(restored.rim, 0)
            compare(restored.softness, 0.25)
            compare(restored.shadowTint, "#84B7CF")
        }

        function test_toonValidation() {
            compare(Materials.clone({color:"#ffffff"}).shader, "pbr")
            compare(Materials.clone({shader:"other", threshold:2}).threshold, 1)
            var args = {objectId:"box-1", shader:"toon", shadowTint:"#785689",
                        threshold:0.6, softness:0, rim:0.4}
            verify(!Mcp.call(editor, "set_material", args).isError)
            verify(page.toon)
            compare(page.mat.threshold, 0.6)
            compare(page.mat.softness, 0)
            for (var patch of [{shader:"unknown"}, {shadowTint:"#00000000"}, {rim:-1}])
                verify(Mcp.call(editor, "set_material", Object.assign({},args,patch)).isError)
            compare(page.mat.rim, 0.4)
        }

        function test_boundedLibraryFollowsActiveMaterial() {
            var list = findChild(page, "materialList")
            verify(list)
            for (var i = 0; i < 32; ++i)
                editor.createMaterial("gold", false)
            tryCompare(list, "count", editor.materials.length)
            compare(list.rows, 5)
            tryVerify(function() { return list.atYEnd })
            verify(!list.itemAtIndex(0))
            editor.activeMaterialId = editor.materials[0].id
            tryVerify(function() { return list.atYBeginning })
            compare(page.mat.id, editor.materials[0].id)
        }

        function test_libraryUsesSparePanelHeight() {
            var panel = createTemporaryObject(inspectorComponent, page.parent, {editor: editor})
            verify(panel)
            var list = findChild(panel, "materialList")
            verify(list)
            compare(list.rows, 5)
            for (var i = 0; i < 32; ++i)
                editor.createMaterial("gold", false)
            var pitch = list.rowHeight + list.spacing
            tryVerify(function() { return list.parent.implicitHeight > list.parent.availableHeight })
            panel.height = 1500
            tryVerify(function() {
                var spare = list.parent.availableHeight - list.parent.implicitHeight
                return spare >= 0 && spare < pitch
            })
            tryVerify(function() { return list.rows > 5 && list.rows < list.count })
            var rows = list.rows
            panel.height += 2 * pitch
            tryCompare(list, "rows", rows + 2)
            page.setField("shader", "toon")
            tryVerify(function() { return list.rows < rows + 2 && list.rows >= 5 })
            panel.height = 3000
            tryCompare(list, "rows", list.count)
            panel.height = 720
            tryCompare(list, "rows", 5)
        }

        function test_dropTargetsOnlyOneMesh() {
            editor.selectObjects(["box-1", "sphere-1"])
            var previous = editor.objectById["sphere-1"].materialId
            var mat = editor.createMaterial("animeHair", false)
            var before = editor.undoStack.length
            editor.dragMaterialId = mat.id
            verify(editor.previewMaterialDrop("sphere-1"))
            compare(editor.materialDropTarget, "sphere-1")
            compare(editor.objectById["sphere-1"].materialId, previous)
            verify(editor.dropMaterial("sphere-1"))
            compare(editor.dragMaterialId, "")
            compare(editor.materialDropTarget, "")
            compare(editor.selectedObjectIds.length, 2)
            compare(editor.objectById["sphere-1"].materialId, mat.id)
            compare(editor.objectById["box-1"].materialId, previous)
            compare(editor.undoStack.length, before + 1)
            editor.dragMaterialId = mat.id
            verify(editor.dropMaterial("sphere-1"))
            compare(editor.undoStack.length, before + 1)
            editor.undo()
            compare(editor.objectById["sphere-1"].materialId, previous)
            editor.redo()
            compare(editor.objectById["sphere-1"].materialId, mat.id)
        }

        function test_cancelAndInvalidDrops() {
            var mat = editor.createMaterial("brass", false)
            var group = editor.addGroup("Group")
            editor.setObjectLocked("box-1", true)
            var before = editor.undoStack.length
            for (var target of ["", "missing", "box-1", group.id]) {
                editor.dragMaterialId = mat.id
                verify(editor.previewMaterialDrop("sphere-1"))
                verify(!editor.previewMaterialDrop(target))
                compare(editor.materialDropTarget, "")
                verify(!editor.dropMaterial(target))
            }
            editor.dragMaterialId = mat.id
            verify(editor.previewMaterialDrop("sphere-1"))
            editor.endMaterialDrag()
            compare(editor.materialDropTarget, "")
            compare(editor.dragMaterialId, "")
            compare(editor.undoStack.length, before)
        }

        function test_textureFieldUpdates() {
            var path = String(Qt.resolvedUrl("../assets/demo/wood.png"))
            editor.setObjectMaterial("box-1", { texture: path })
            compare(page.textureUrl, path)
            compare(page.textureName, "wood.png")
            editor.setObjectMaterial("box-1", { texture: "" })
            compare(page.textureName, qsTr("无贴图"))
        }

        function test_nestedMaterialChangesRefresh() {
            editor.setObjectMaterial("box-1", {
                roughness: 0.187, metalness: 0.42, opacity: 0.75, emissive: 0.3
            })
            fuzzyCompare(page.roughness, 0.187, 0.0001)
            fuzzyCompare(page.metalness, 0.42, 0.0001)
            fuzzyCompare(page.materialOpacity, 0.75, 0.0001)
            fuzzyCompare(page.emissive, 0.3, 0.0001)
        }

        function test_sharedMaterialAssignment() {
            editor.selectObject("box-1", false, false)
            editor.selectObject("sphere-1", true, false)
            var entry = editor.createMaterial("brass", true)
            verify(entry !== null)
            compare(editor.objectById["box-1"].materialId, entry.id)
            compare(editor.objectById["sphere-1"].materialId, entry.id)
            compare(editor.materialUsageCount(entry.id), 2)
            editor.setMaterial(entry.id, { roughness: 0.123 })
            fuzzyCompare(editor.objectById["box-1"].material.roughness, 0.123, 0.0001)
            fuzzyCompare(editor.objectById["sphere-1"].material.roughness, 0.123, 0.0001)
        }

        function test_uvPaneOpensWithLayout() {
            uvPane.objectId = "box-1"
            uvPane.prepare()
            verify(uvPane.visible)
            verify(uvPane.editable)
            verify(editor.objectById["box-1"].mesh.faceUVs.length
                   === editor.objectById["box-1"].mesh.faces.length)
            compare(uvPane.allPoints().length > 0, true)
        }

    }
}
