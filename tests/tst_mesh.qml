import QtQuick
import QtTest 6.0
import "../qml/js/math3d.js" as M
import "../qml/js/mesh.js" as Mesh
import "../qml/js/skin.js" as Skin

Item {
    width: 320
    height: 240

    TestCase {
        name: "MeshCore"
        when: windowShown

        function test_primitiveBounds() {
            var kinds = ["box", "sphere", "cylinder", "cone", "torus", "plane", "roundedBox"]
            for (var k = 0; k < kinds.length; ++k) {
                var mesh = Mesh.create(kinds[k])
                verify(mesh.vertexCount > 0, kinds[k] + " has vertices")
                verify(mesh.triangleCount > 0, kinds[k] + " has triangles")
                verify(mesh.bounds.max[0] >= mesh.bounds.min[0])
                verify(mesh.indices.length === mesh.triangleCount * 3)
                verify(mesh.vertices.length === mesh.vertexCount * 3)
                for (var i = 0; i < mesh.normals.length; i += 3) {
                    var n = Math.sqrt(mesh.normals[i] * mesh.normals[i]
                                      + mesh.normals[i + 1] * mesh.normals[i + 1]
                                      + mesh.normals[i + 2] * mesh.normals[i + 2])
                    verify(Math.abs(n - 1.0) < 0.0001, kinds[k] + " normal is unit length")
                }
            }
        }

        function test_boxWeldingAndFeatureEdges() {
            var mesh = Mesh.create("box")
            compare(mesh.vertexCount, 24)
            compare(mesh.uniqueToVertices.length, 8)
            compare(mesh.faces.length, 6)
            for (var f = 0; f < mesh.faces.length; ++f)
                compare(mesh.faces[f].length, 4)
            // Quad topology hides the two render triangles' diagonal.
            compare(mesh.edges.length / 2, 12)
            compare(mesh.featureEdges.length / 2, 12)
            fuzzyCompare(mesh.bounds.min[0], -0.5, 0.0001)
            fuzzyCompare(mesh.bounds.max[2], 0.5, 0.0001)
            var faceN = Mesh.faceNormal(mesh, 0)
            var faceC = Mesh.faceCenter(mesh, 0)
            verify(faceN[0] * faceC[0] + faceN[1] * faceC[1] + faceN[2] * faceC[2] > 0,
                   "box face normal should point outwards")
        }

        function test_isolatedVertex() {
            var mesh = Mesh.create("box")
            var before = mesh.uniquePositions.length / 3
            var index = Mesh.addVertex(mesh, [1.25, 1.3, -0.7])
            compare(index, before)
            compare(mesh.uniquePositions.length / 3, before + 1)
            compare(mesh.uniqueToVertices[index].length, 0)
            var p = Mesh.uniqueVertexPosition(mesh, index)
            fuzzyCompare(p[0], 1.25, 0.0001)
            verify(mesh.bounds.max[0] >= 1.2499)
            Mesh.moveUniqueVertices(mesh, [index], [0.5, 0, 0])
            p = Mesh.uniqueVertexPosition(mesh, index)
            fuzzyCompare(p[0], 1.75, 0.0001)
            Mesh.setUniqueVertexPosition(mesh, index, [-2, 0.25, 1])
            p = Mesh.uniqueVertexPosition(mesh, index)
            fuzzyCompare(p[0], -2, 0.0001)
            fuzzyCompare(p[1], 0.25, 0.0001)
            var removed = Mesh.deleteVertices(mesh, [index])
            verify(removed !== null)
            compare(mesh.uniquePositions.length / 3, before)
        }

        function test_batchVertexMove() {
            var mesh = Mesh.create("box")
            var p1 = Mesh.uniqueVertexPosition(mesh, 1)
            var p2 = Mesh.uniqueVertexPosition(mesh, 2)
            var renderPositions = []
            for (var rv = 0; rv < mesh.vertexCount; ++rv) {
                if (mesh.vertexToUnique[rv] === 1) {
                    renderPositions.push([mesh.vertices[rv * 3], mesh.vertices[rv * 3 + 1],
                                          mesh.vertices[rv * 3 + 2]])
                }
            }
            verify(Mesh.moveUniqueVerticesBatch(mesh, [
                [1, 0.25, 0.0, 0.0],
                [2, 0.0, 0.5, 0.0],
                [1, 0.25, 0.0, 0.0]
            ]))
            var q1 = Mesh.uniqueVertexPosition(mesh, 1)
            var q2 = Mesh.uniqueVertexPosition(mesh, 2)
            fuzzyCompare(q1[0], p1[0] + 0.5, 0.0001)
            fuzzyCompare(q1[1], p1[1], 0.0001)
            fuzzyCompare(q2[1], p2[1] + 0.5, 0.0001)
            for (var i = 0; i < renderPositions.length; ++i) {
                var rv2 = mesh.uniqueToVertices[1][i]
                fuzzyCompare(mesh.vertices[rv2 * 3],
                             renderPositions[i][0] + 0.5, 0.0001)
            }
        }

        function test_effectiveRenderUVs() {
            var box = Mesh.create("box")
            var autoUVs = Mesh.effectiveRenderUVs(box)
            compare(autoUVs.length, box.vertexCount * 2)
            var textured = Mesh.texturedTriangleVertexData(box, box.vertices, box.normals)
            for (var i = 0; i < box.vertexCount; ++i) {
                fuzzyCompare(autoUVs[i * 2], textured[i * 8 + 6], 0.0001)
                fuzzyCompare(autoUVs[i * 2 + 1], textured[i * 8 + 7], 0.0001)
            }
            // Stored face UVs win over automatic projection.
            var imported = Mesh.fromFaces(
                [0,0,0, 1,0,0, 1,0,1, 0,0,1],
                [[0,1,2,3]],
                [[[0.1,0.2],[0.9,0.2],[0.9,0.8],[0.1,0.8]]])
            verify(imported !== null)
            var stored = Mesh.effectiveRenderUVs(imported)
            compare(stored.length, imported.vertexCount * 2)
            for (var j = 0; j < stored.length; ++j)
                fuzzyCompare(stored[j], imported.uvs[j], 0.0001)
        }

        function test_isolatedRoundTrip() {
            var mesh = Mesh.create("box")
            var index = Mesh.addVertex(mesh, [0.75, 0.8, -0.4])
            verify(index >= 0)
            var beforeUnique = mesh.uniquePositions.length / 3
            var loaded = Mesh.fromSerialized(Mesh.toSerialized(mesh))
            verify(loaded !== null)
            compare(loaded.uniquePositions.length / 3, beforeUnique)
            compare(loaded.uniqueToVertices.length, beforeUnique)
            var p = Mesh.uniqueVertexPosition(loaded, index)
            fuzzyCompare(p[0], 0.75, 0.0001)
            fuzzyCompare(p[1], 0.8, 0.0001)
            fuzzyCompare(p[2], -0.4, 0.0001)
        }

        function test_eulerRoundTrip() {
            var samples = [[0, 0, 0], [20, -35, 12], [-40, 15, 70], [5, 80, -10]]
            for (var i = 0; i < samples.length; ++i) {
                var result = M.eulerFromQuat(M.quatFromEuler(samples[i]))
                for (var a = 0; a < 3; ++a)
                    fuzzyCompare(result[a], samples[i][a], 0.0001)
            }
        }

        function test_quaternionRotation() {
            var q = M.quatFromAxisAngle([0, 1, 0], 90)
            var result = M.quatRotate(q, [1, 0, 0])
            fuzzyCompare(result[0], 0, 0.0001)
            fuzzyCompare(result[1], 0, 0.0001)
            fuzzyCompare(result[2], -1, 0.0001)
        }

        function test_skinBinding() {
            var mesh = Mesh.create("box")
            var bones = [
                { id: "a", parentId: "", head: [-0.5, 0, 0],
                  quat: M.quatIdentity(), length: 1 },
                { id: "b", parentId: "", head: [0.5, 0, 0],
                  quat: M.quatIdentity(), length: 1 }
            ]
            var skin = Skin.bind(mesh, bones, {
                position: [0, 0, 0], rotation: [0, 0, 0], scale: [1, 1, 1]
            })
            verify(skin !== null)
            for (var v = 0; v < mesh.vertexCount; ++v) {
                var sum = skin.weights[v * skin.maxInfluences]
                          + skin.weights[v * skin.maxInfluences + 1]
                fuzzyCompare(sum, 1.0, 0.0001)
            }
            var deformed = Skin.deform(mesh, skin, bones, {
                position: [0, 0, 0], rotation: [0, 0, 0], scale: [1, 1, 1]
            })
            verify(deformed !== null)
            for (var i = 0; i < mesh.vertices.length; i += 3) {
                fuzzyCompare(deformed.positions[i], mesh.vertices[i], 0.0001)
                fuzzyCompare(deformed.positions[i + 1], mesh.vertices[i + 1], 0.0001)
                fuzzyCompare(deformed.positions[i + 2], mesh.vertices[i + 2], 0.0001)
            }
        }

        function test_toothStrip() {
            var mesh = Mesh.buildToothStrip(1.6, 8, 0.16, 0.1)
            compare(mesh.vertexCount, 40)
            compare(mesh.triangleCount, 32)
            verify(mesh.bounds.max[1] > 0.1)
        }

        function test_importedUvPersistence() {
            var mesh = Mesh.fromFaces(
                [0,0,0, 1,0,0, 1,0,1, 0,0,1],
                [[0,1,2,3]],
                [[[0,0],[1,0],[1,1],[0,1]]])
            verify(mesh !== null)
            compare(mesh.uvs.length, 8)
            compare(mesh.faceUVs.length, 1)
            var data = Mesh.toSerialized(mesh)
            var restored = Mesh.fromSerialized(data)
            verify(restored !== null)
            compare(restored.uvs.length, 8)
            compare(restored.faceUVs.length, 1)
            var textured = Mesh.texturedTriangleVertexData(restored, restored.vertices,
                                                           restored.normals)
            compare(textured.length, restored.vertexCount * 8)
            fuzzyCompare(textured[6], 0, 0.0001)
        }


        function test_boxAndEditableUVs() {
            var mesh = Mesh.create("box", { width: 1, height: 1, depth: 1 })
            var faceUVs = Mesh.boxFaceUVs(mesh)
            compare(faceUVs.length, mesh.faces.length)
            verify(mesh.faceUVs.length === 0)
            verify(Mesh.setFaceUVs(mesh, faceUVs))
            compare(mesh.faceUVs.length, mesh.faces.length)
            compare(mesh.uvs.length, mesh.vertexCount * 2)
            var original = mesh.faceUVs[0][0][0]
            verify(Mesh.flipFaceUVs(mesh, "u"))
            fuzzyCompare(mesh.faceUVs[0][0][0], 1 - original, 0.0001)
        }


        function test_polylineSelfIntersects() {
            verify(!Mesh.polylineSelfIntersects([{x: 0, y: 0}, {x: 10, y: 0},
                                                 {x: 10, y: 10}]))
            verify(Mesh.polylineSelfIntersects([{x: 0, y: 0}, {x: 10, y: 10},
                                                {x: 0, y: 10}, {x: 10, y: 0}]))
            verify(!Mesh.polylineSelfIntersects([{x: 0, y: 0}, {x: 5, y: 0},
                                                 {x: 5, y: 5}, {x: 0, y: 5}]))
        }


        function test_skinChainSegments() {
            var positions = []
            var faces = []
            for (var level = 0; level <= 6; ++level) {
                var y = level * 0.5
                positions.push(0, y, 0, 0.4, y, 0)
                if (level > 0) {
                    var a0 = (level - 1) * 2
                    faces.push([a0, a0 + 1, a0 + 3, a0 + 2])
                }
            }
            var mesh = Mesh.fromFaces(positions, faces)
            verify(mesh !== null)
            var bones = [
                { id: "a", parentId: "", head: [0,0,0], quat: M.quatIdentity(), length: 1 },
                { id: "b", parentId: "a", head: [0,1,0], quat: M.quatIdentity(), length: 1 },
                { id: "c", parentId: "b", head: [0,2,0], quat: M.quatIdentity(), length: 1 }
            ]
            var skin = Skin.bind(mesh, bones, {
                position: [0,0,0], rotation: [0,0,0], scale: [1,1,1]
            })
            verify(skin !== null)
            function dominantAt(y) {
                var best = -1
                var bestDistance = 1e9
                for (var u = 0; u < mesh.uniquePositions.length / 3; ++u) {
                    var d = Math.abs(mesh.uniquePositions[u * 3 + 1] - y)
                    if (d < bestDistance) {
                        bestDistance = d
                        best = u
                    }
                }
                var rv = mesh.uniqueToVertices[best][0]
                var maxWeight = -1
                var slot = -1
                for (var k = 0; k < skin.maxInfluences; ++k) {
                    var w = skin.weights[rv * skin.maxInfluences + k]
                    if (w > maxWeight) {
                        maxWeight = w
                        slot = skin.indices[rv * skin.maxInfluences + k]
                    }
                }
                return skin.boneIds[slot]
            }
            compare(dominantAt(0.5), "a")
            compare(dominantAt(1.5), "b")
            compare(dominantAt(2.5), "c")
        }

    }
}
