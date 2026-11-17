import QtQuick
import QtTest 6.0
import "../qml/js/mesh.js" as Mesh
import "../qml/js/fileformats.js" as Formats

Item {
    width: 320
    height: 240

    TestCase {
        name: "FileFormatsCore"
        when: windowShown

        function makeObject(name) {
            return {
                name: name,
                mesh: Mesh.create("box", { width: 2, height: 1, depth: 3 }),
                position: [1, 2, 3],
                rotation: [0, 45, 0],
                scale: [1, 1, 1],
                visible: true,
                material: { preset: "clay", color: "#C48D68" }
            }
        }

        function test_objRoundTrip() {
            var object = makeObject("Imported Box")
            var text = Formats.stringifyOBJ([object])
            verify(text.indexOf("o Imported Box") >= 0)
            var parts = Formats.parseOBJ(text, "Roundtrip")
            compare(parts.length, 1)
            compare(parts[0].mesh.faces.length, 6)
            compare(parts[0].mesh.uniquePositions.length / 3, 8)
        }

        function test_objGroupsAndNegativeIndices() {
            var text = "o A\nv 0 0 0\nv 1 0 0\nv 1 0 1\nv 0 0 1\n" +
                       "f -4 -3 -2 -1\n" +
                       "o B\nv 2 0 0\nv 3 0 0\nv 3 0 1\nv 2 0 1\n" +
                       "f 5 6 7 8\n"
            var parts = Formats.parseOBJ(text, "Groups")
            compare(parts.length, 2)
            compare(parts[0].mesh.faces.length, 1)
            compare(parts[1].mesh.faces.length, 1)
        }

        function test_fbxRoundTrip() {
            var object = makeObject("FBX Box")
            var text = Formats.stringifyFBX([object], "Test")
            verify(text.indexOf("FBXVersion: 7400") >= 0)
            var parts = Formats.parseFBX(text, "Roundtrip")
            compare(parts.length, 1)
            compare(parts[0].mesh.faces.length, 6)
            compare(parts[0].mesh.uniquePositions.length / 3, 8)
        }

        function test_binaryPartsConversion() {
            var result = {
                valid: true,
                parts: [{
                    name: "Binary Quad",
                    positions: [0, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1],
                    indices: [0, 1, 2, -4]
                }]
            }
            var parts = Formats.partsFromBinaryFbx(result)
            compare(parts.length, 1)
            compare(parts[0].name, "Binary Quad")
            compare(parts[0].mesh.faces.length, 1)
            compare(parts[0].mesh.uniquePositions.length / 3, 4)
        }

        function test_binaryFbxRejected() {
            var threw = false
            try {
                Formats.parseFBX("Kaydara FBX Binary  \u0000\u001a\u0000", "Binary")
            } catch (error) {
                threw = true
            }
            verify(threw)
        }
    }
}
