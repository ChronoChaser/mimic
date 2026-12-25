import QtQuick
import QtTest 6.0
import "../qml"
import "../qml/panels/inspector"
import "../qml/ui"
import "../qml/viewport"
import "../qml/js/materials.js" as Materials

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
