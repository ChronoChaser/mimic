import QtQuick
import QtTest 6.0
import "../qml"
import "../qml/panels/inspector"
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

    TestCase {
        name: "MaterialCore"
        when: windowShown

        function init() {
            editor.loadDemo()
            editor.selectObject("obj-1", false, false)
        }

        function test_presetRefreshesFields() {
            editor.setObjectMaterial("obj-1", Materials.fromPreset("gold"))
            compare(page.presetName, qsTr("黄金"))
            fuzzyCompare(page.roughness, 0.22, 0.0001)
            fuzzyCompare(page.metalness, 0.52, 0.0001)
            compare(String(page.color).toUpperCase(), "#E4B54F")
        }

        function test_textureFieldUpdates() {
            editor.setObjectMaterial("obj-1", { texture: "file:///tmp/mimic-texture.png" })
            compare(page.textureUrl, "file:///tmp/mimic-texture.png")
            compare(page.textureName, "mimic-texture.png")
            editor.setObjectMaterial("obj-1", { texture: "" })
            compare(page.textureName, qsTr("无贴图"))
        }

        function test_nestedMaterialChangesRefresh() {
            editor.setObjectMaterial("obj-1", {
                roughness: 0.187, metalness: 0.42, opacity: 0.75, emissive: 0.3
            })
            fuzzyCompare(page.roughness, 0.187, 0.0001)
            fuzzyCompare(page.metalness, 0.42, 0.0001)
            fuzzyCompare(page.materialOpacity, 0.75, 0.0001)
            fuzzyCompare(page.emissive, 0.3, 0.0001)
        }
    }
}
