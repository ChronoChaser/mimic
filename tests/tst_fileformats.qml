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

        function test_objUvAndMaterial() {
            var obj = "mtllib wood.mtl\n" +
                      "v 0 0 0\nv 1 0 0\nv 1 0 1\nv 0 0 1\n" +
                      "vt 0 0\nvt 1 0\nvt 1 1\nvt 0 1\n" +
                      "usemtl Wood\n" +
                      "f 1/1 2/2 3/3 4/4\n"
            var mtl = "newmtl Wood\nKd 0.2 0.4 0.6\nNs 250\n" +
                      "map_Kd textures/wood.png\n"
            var parts = Formats.parseOBJ(obj, "UV", mtl)
            compare(parts.length, 1)
            compare(parts[0].materialName, "Wood")
            compare(parts[0].material.texturePath, "textures/wood.png")
            compare(parts[0].material.color, "#336699")
            compare(parts[0].mesh.uvs.length, 8)
            compare(parts[0].mesh.faceUVs.length, 1)
        }

        function test_asciiFbxUvAndMaterial() {
            var text = "Objects: {\n" +
                "  Geometry: 100, \"Geometry::Quad\", \"Mesh\" {\n" +
                "    Vertices: *12 { a: 0,0,0,1,0,0,1,0,1,0,0,1 }\n" +
                "    PolygonVertexIndex: *4 { a: 0,1,2,-4 }\n" +
                "    LayerElementUV: 0 {\n" +
                "      MappingInformationType: \"ByPolygonVertex\"\n" +
                "      ReferenceInformationType: \"IndexToDirect\"\n" +
                "      UV: *8 { a: 0,0,1,0,1,1,0,1 }\n" +
                "      UVIndex: *4 { a: 0,1,2,3 }\n" +
                "    }\n" +
                "    LayerElementMaterial: 0 {\n" +
                "      MappingInformationType: \"AllSame\"\n" +
                "      Materials: *1 { a: 0 }\n" +
                "    }\n" +
                "  }\n" +
                "  Material: 200, \"Material::Paint\", \"\" {\n" +
                "    Properties70: {\n" +
                "      P: \"DiffuseColor\", \"Color\", \"\", \"A\",0.2,0.4,0.6\n" +
                "    }\n" +
                "  }\n" +
                "  Texture: 400, \"Texture::wood\", \"\" {\n" +
                "    FileName: \"textures/wood.png\"\n" +
                "  }\n" +
                "  Video: 500, \"Video::wood\", \"Clip\" {\n" +
                "    Filename: \"textures/wood.png\"\n" +
                "  }\n" +
                "}\n" +
                "Connections: {\n" +
                "  C: \"OO\",100,300\n" +
                "  C: \"OO\",200,300\n" +
                "  C: \"OP\",400,200, \"DiffuseColor\"\n" +
                "  C: \"OO\",500,400\n" +
                "}\n"
            var parts = Formats.parseFBX(text, "Ascii")
            compare(parts.length, 1)
            compare(parts[0].name, "Quad")
            compare(parts[0].materialName, "Paint")
            compare(parts[0].material.color, "#336699")
            compare(parts[0].material.texturePath, "textures/wood.png")
            compare(parts[0].mesh.uvs.length, 8)
            compare(parts[0].mesh.faces.length, 1)
        }

        function test_asciiFbxFixture() {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", Qt.resolvedUrl("data/maya_cube_7500_ascii.fbx"), false)
            xhr.send()
            compare(xhr.status, 200)
            var parts = Formats.parseFBX(xhr.responseText, "MayaCube")
            compare(parts.length, 1)
            compare(parts[0].materialName, "lambert1")
            compare(parts[0].mesh.faces.length, 6)
            compare(parts[0].mesh.uvs.length, 48)
            verify(parts.nodes.length >= 1)
            verify(parts[0].nodeId !== "")
        }

        function test_asciiFbxHierarchyAndBones() {
            var text = "Objects: {\n" +
                "  Model: 100, \"Model::Root\", \"Null\" {\n" +
                "    Properties70: {\n" +
                "      P: \"Lcl Translation\", \"Lcl Translation\", \"\", \"A\", 0, 0, 0\n" +
                "    }\n" +
                "  }\n" +
                "  Model: 101, \"Model::BoneA\", \"LimbNode\" {\n" +
                "    Properties70: {\n" +
                "      P: \"Lcl Translation\", \"Lcl Translation\", \"\", \"A\", 0, 0, 0\n" +
                "    }\n" +
                "  }\n" +
                "  Model: 102, \"Model::BoneB\", \"LimbNode\" {\n" +
                "    Properties70: {\n" +
                "      P: \"Lcl Translation\", \"Lcl Translation\", \"\", \"A\", 0, 1, 0\n" +
                "    }\n" +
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
            var parts = Formats.parseFBX(text, "Rig")
            compare(parts.length, 1)
            compare(parts.nodes.length, 3)
            compare(parts.bones.length, 2)
            compare(parts[0].nodeId, "fbx-node-100")
            compare(parts.bones[1].parentId, parts.bones[0].id)
            compare(parts.bones[1].head[1].toFixed(3), "1.000")
            verify(parts.bones[0].length > 0.9)
        }

        function test_binaryPartsConversion() {
            var result = {
                valid: true,
                parts: [{
                    name: "Binary Quad",
                    positions: [0, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1],
                    indices: [0, 1, 2, -4],
                    faceUVs: [[[0, 0], [1, 0], [1, 1], [0, 1]]],
                    materialName: "Binary Wood",
                    material: { color: "#336699", roughness: 0.4, metalness: 0 }
                }]
            }
            var parts = Formats.partsFromBinaryFbx(result)
            compare(parts.length, 1)
            compare(parts[0].name, "Binary Quad")
            compare(parts[0].materialName, "Binary Wood")
            compare(parts[0].material.color, "#336699")
            compare(parts[0].mesh.faces.length, 1)
            compare(parts[0].mesh.uniquePositions.length / 3, 4)
            compare(parts[0].mesh.uvs.length, 8)
        }

        function test_binaryGlbPartsConversion() {
            var result = {
                valid: true,
                parts: [{
                    name: "GLB Quad",
                    positions: [0, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1],
                    indices: [0, 1, -3, 0, 2, -4],
                    faceUVs: [
                        [[0, 0], [1, 0], [1, 1]],
                        [[0, 0], [1, 1], [0, 1]]
                    ],
                    materialName: "GLB Paint",
                    material: { color: "#336699", roughness: 0.4, metalness: 0 }
                }]
            }
            var parts = Formats.partsFromBinaryGlb(result)
            compare(parts.length, 1)
            compare(parts[0].name, "GLB Quad")
            compare(parts[0].materialName, "GLB Paint")
            compare(parts[0].mesh.faces.length, 2)
            compare(parts[0].mesh.uvs.length, 8)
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
