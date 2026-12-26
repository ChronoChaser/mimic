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

        function test_incrementalRestore() {
            var source = Mesh.buildTorus(1, 0.25, 100, 50)
            var steps = Mesh.restoreSteps(Mesh.toSerialized(source))
            var checkpoints = 0
            var step = steps.next()
            while (!step.done) {
                ++checkpoints
                // The loader can return to the event loop and run GC between batches.
                wait(0)
                gc()
                step = steps.next()
            }
            verify(checkpoints >= 3)
            verify(step.value !== null)
            compare(step.value.faces.length, source.faces.length)
            compare(step.value.vertexToUnique.join(), source.vertexToUnique.join())
            compare(step.value.edges.join(), source.edges.join())
            compare(step.value.featureEdges.join(), source.featureEdges.join())
        }

        function test_restoreLegacyTriangles() {
            var data = Mesh.toSerialized(makeBox())
            delete data.faces
            delete data.logicalPositions
            delete data.normals
            var mesh = Mesh.fromSerialized(data)
            checkMeshValid(mesh, "legacy box")
            compare(mesh.faces.length, mesh.triangleCount)
            verify(mesh.edges.length > 0)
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

        function test_mergePreservesAdjacentFaces() {
            var mesh = makeBox()
            var edgeA = mesh.edges[0]
            var edgeB = mesh.edges[1]
            var beforeFaces = mesh.faces.length
            var result = Mesh.mergeVertices(mesh, [edgeA, edgeB])
            verify(result !== null)
            compare(mesh.faces.length, beforeFaces)
            compare(result.removedFaces, 0)
            for (var f = 0; f < mesh.faces.length; ++f) {
                var face = mesh.faces[f]
                verify(face.length >= 3)
                var seen = Object.create(null)
                for (var i = 0; i < face.length; ++i) {
                    verify(!seen[face[i]], "merge left a repeated face corner")
                    seen[face[i]] = true
                }
            }
            checkMeshValid(mesh, "merge preserves adjacent faces")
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
            var result = Mesh.loopCutEdgeLoop(mesh, vertical[0], vertical[1], 0.5)
            verify(result !== null)
            compare(result.cutFaces, 4)
            compare(mesh.faces.length, beforeFaces + 4)
            verify(mesh.uniquePositions.length / 3 > beforeVerts)
            compare(result.selectedEdges.length, 4)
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

        function test_loopCutRejectsNonQuads() {
            var mesh = Mesh.create("cone")
            var a = mesh.edges[0]
            var b = mesh.edges[1]
            verify(Mesh.previewEdgeLoopCut(mesh, a, b, 0.35) === null)
            verify(Mesh.loopCutEdgeLoop(mesh, a, b, 0.35) === null)
        }

        function test_loopCutPosition() {
            var mesh = makeBox()
            var cutIndex = -1
            var a = -1
            var b = -1
            for (var i = 0; i < mesh.edges.length; i += 2) {
                var ia = mesh.edges[i]
                var ib = mesh.edges[i + 1]
                var p = mesh.uniquePositions
                if (Math.abs(p[ia * 3] - p[ib * 3]) < 0.0001
                        && Math.abs(p[ia * 3 + 2] - p[ib * 3 + 2]) < 0.0001
                        && Math.abs(p[ia * 3 + 1] - p[ib * 3 + 1]) > 0.05) {
                    cutIndex = i / 2
                    a = ia
                    b = ib
                    break
                }
            }
            verify(cutIndex >= 0)
            var ya = mesh.uniquePositions[a * 3 + 1]
            var yb = mesh.uniquePositions[b * 3 + 1]
            var expectedY = ya + (yb - ya) * 0.25
            var preview = Mesh.previewEdgeLoopCut(mesh, a, b, 0.25)
            verify(preview !== null)
            verify(preview.segments.length > 0)
            fuzzyCompare(preview.segments[0].a[1], expectedY, 0.01)
            var result = Mesh.loopCutEdgeLoop(mesh, a, b, 0.25)
            verify(result !== null)
            verify(result.selectedEdges.length > 0)
            for (var e = 0; e < result.selectedEdges.length; ++e) {
                var at = result.selectedEdges[e] * 2
                var ea = mesh.edges[at]
                var eb = mesh.edges[at + 1]
                fuzzyCompare(mesh.uniquePositions[ea * 3 + 1], expectedY, 0.01)
                fuzzyCompare(mesh.uniquePositions[eb * 3 + 1], expectedY, 0.01)
            }
            for (var f = 0; f < mesh.faces.length; ++f)
                compare(mesh.faces[f].length, 4)
            checkMeshValid(mesh, "loop cut at 25 percent")
        }

        function test_freeformCut() {
            var mesh = Mesh.create("plane", { size: 4, divisions: 4 })
            var beforeFaces = mesh.faces.length
            function project(p) {
                return { x: p[0] * 50, y: p[2] * 50 }
            }
            var result = Mesh.freeformCut(mesh,
                                          [{ x: 10, y: -100 }, { x: 10, y: 100 }],
                                          project)
            verify(result !== null)
            compare(result.cutFaces, 4)
            compare(result.selectedEdges.length, 4)
            compare(mesh.faces.length, beforeFaces + 4)
            checkMeshValid(mesh, "freeform cut")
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
