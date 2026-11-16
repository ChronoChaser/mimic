import QtQuick
import QtTest 6.0
import "../qml/js/math3d.js" as M
import "../qml/js/mesh.js" as Mesh

Item {
    width: 320
    height: 240

    TestCase {
        name: "TopologyCore"
        when: windowShown

        function makeBox() {
            return Mesh.create("box", { width: 1, height: 1, depth: 1 })
        }

        function checkMeshValid(mesh, label) {
            verify(mesh.faces.length > 0, label + " loses every face")
            verify(mesh.vertexCount > 0, label + " loses every render vertex")
            verify(mesh.indices.length === mesh.triangleCount * 3)
            verify(mesh.vertices.length === mesh.vertexCount * 3)
            verify(mesh.normals.length === mesh.vertexCount * 3)
            for (var u = 0; u < mesh.uniqueToVertices.length; ++u)
                verify(mesh.uniqueToVertices[u].length > 0,
                       label + " left an unused welded vertex")
            for (var i = 0; i < mesh.normals.length; i += 3) {
                var l = Math.sqrt(mesh.normals[i] * mesh.normals[i]
                                  + mesh.normals[i + 1] * mesh.normals[i + 1]
                                  + mesh.normals[i + 2] * mesh.normals[i + 2])
                verify(Math.abs(l - 1) < 0.0001, label + " has a non-unit normal")
            }
        }

        function test_initialTopology() {
            var mesh = makeBox()
            compare(mesh.faces.length, 6)
            for (var f = 0; f < mesh.faces.length; ++f)
                compare(mesh.faces[f].length, 4)
            compare(mesh.edges.length / 2, 12)
            compare(mesh.uniquePositions.length / 3, 8)
            var group = Mesh.coplanarFaceGroup(mesh, 0)
            compare(group.length, 1)
        }

        function test_splitEdge() {
            var mesh = makeBox()
            var beforeVerts = mesh.uniquePositions.length / 3
            var beforeFaces = mesh.faces.length
            var result = Mesh.splitEdges(mesh, [[mesh.edges[0], mesh.edges[1]]])
            verify(result !== null)
            compare(result.newVertices.length, 1)
            compare(mesh.uniquePositions.length / 3, beforeVerts + 1)
            compare(mesh.faces.length, beforeFaces + 2)
            checkMeshValid(mesh, "split")
        }

        function test_splitMultipleSharedEdges() {
            var mesh = makeBox()
            var face = mesh.faces[0]
            var e0 = [face[0], face[1]]
            var e1 = [face[1], face[2]]
            var beforeVerts = mesh.uniquePositions.length / 3
            var beforeFaces = mesh.faces.length
            var result = Mesh.splitEdges(mesh, [e0, e1])
            verify(result !== null)
            compare(result.newVertices.length, 2)
            compare(mesh.uniquePositions.length / 3, beforeVerts + 2)
            verify(mesh.faces.length >= beforeFaces + 2)
            checkMeshValid(mesh, "split multiple")
        }

        function test_mergeVertices() {
            var mesh = makeBox()
            var before = mesh.uniquePositions.length / 3
            var result = Mesh.mergeVertices(mesh, [0, 1])
            verify(result !== null)
            verify(result.target >= 0)
            verify(mesh.uniquePositions.length / 3 < before)
            checkMeshValid(mesh, "merge")
        }

        function test_extrudeFace() {
            var mesh = makeBox()
            var topGroup = []
            for (var i = 0; i < mesh.faces.length; ++i) {
                var n = Mesh.faceNormal(mesh, i)
                if (n[1] > 0.99) {
                    topGroup = Mesh.coplanarFaceGroup(mesh, i)
                    break
                }
            }
            verify(topGroup.length > 0)
            var beforeFaces = mesh.faces.length
            var beforeY = mesh.bounds.max[1]
            var result = Mesh.extrudeFaces(mesh, topGroup, 0.25)
            verify(result !== null)
            verify(mesh.faces.length > beforeFaces)
            verify(mesh.bounds.max[1] > beforeY + 0.2)
            verify(result.newFaces.length === topGroup.length)
            for (var j = 0; j < result.newFaces.length; ++j) {
                verify(result.newFaces[j] >= 0 && result.newFaces[j] < mesh.faces.length)
            }
            checkMeshValid(mesh, "face extrude")
        }

        function test_extrudeEdge() {
            var mesh = makeBox()
            var beforeFaces = mesh.faces.length
            var beforeVerts = mesh.uniquePositions.length / 3
            var result = Mesh.extrudeEdges(mesh, [[mesh.edges[0], mesh.edges[1]]], 0.2)
            verify(result !== null)
            compare(mesh.faces.length, beforeFaces + 1)
            compare(mesh.uniquePositions.length / 3, beforeVerts + 2)
            verify(result.newEdges.length > 0)
            checkMeshValid(mesh, "edge extrude")
        }

        function test_loopCut() {
            var mesh = makeBox()
            var vertical = null
            for (var i = 0; i < mesh.edges.length; i += 2) {
                var a = mesh.edges[i], b = mesh.edges[i + 1]
                var p = mesh.uniquePositions
                if (Math.abs(p[a * 3] - p[b * 3]) < 0.0001
                        && Math.abs(p[a * 3 + 2] - p[b * 3 + 2]) < 0.0001
                        && Math.abs(p[a * 3 + 1] - p[b * 3 + 1]) > 0.5) {
                    vertical = [a, b]
                    break
                }
            }
            verify(vertical !== null)
            var beforeFaces = mesh.faces.length
            var beforeVerts = mesh.uniquePositions.length / 3
            var result = Mesh.loopCut(mesh, vertical, 0.5)
            verify(result !== null)
            verify(mesh.faces.length > beforeFaces)
            verify(mesh.uniquePositions.length / 3 > beforeVerts)
            verify(result.selectedEdges.length >= 4)
            // Cutting a quad strip must not cut the hidden triangulation
            // diagonals: all resulting faces stay four-sided.
            for (var lf = 0; lf < mesh.faces.length; ++lf)
                compare(mesh.faces[lf].length, 4, "loop cut produced a non-quad face")
            checkMeshValid(mesh, "loop cut")
        }

        function test_addFace() {
            var mesh = makeBox()
            var removed = mesh.faces[0].slice()
            var before = mesh.faces.length
            verify(Mesh.deleteFaces(mesh, [0]) !== null)
            compare(mesh.faces.length, before - 1)
            var added = Mesh.addFace(mesh, removed, null)
            verify(added !== null)
            compare(mesh.faces.length, before)
            compare(added.vertices.length, 4)
            verify(Mesh.addFace(mesh, removed, null) === null)
            checkMeshValid(mesh, "add face")
        }

        function test_faceAtPoint() {
            var mesh = makeBox()
            var hit = Mesh.faceAtPoint(mesh, [0, 0.5, 0])
            verify(hit >= 0)
            var n = Mesh.faceNormal(mesh, hit)
            verify(n[1] > 0.99)
        }
    }
}
