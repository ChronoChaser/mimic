import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/math3d.js" as M
import "../js/mesh.js" as Mesh
import "../js/theme.js" as Ui

// Selected edges and faces are drawn in the transparent overlay View3D so
// they stay legible over the shaded mesh, independently of depth testing.
Node {
    id: root
    property var editor: null
    property var edgePointData: []

    function componentMode() {
        return editor && (editor.selectionMode === "edge"
                          || editor.selectionMode === "face"
                          || editor.faceCreateActive
                          || editor.loopCutActive
                          || editor.activeTopologyTool !== "")
    }

    function worldPoint(object, local) {
        return editor ? editor.objectWorldPoint(object, local) : local
    }

    function rebuild() {
        edgeModel.visible = false
        faceModel.visible = false
        hoverEdgeModel.visible = false
        hoverFaceModel.visible = false
        edgePointData = []
        if (!editor || !componentMode() || !editor.activeObjectData)
            return
        var object = editor.activeObjectData
        var mesh = object.mesh
        if (!mesh)
            return

        var edgePositions = []
        var edgeIndices = []
        if (editor.loopCutActive) {
            for (var se = 0; se < editor.selectedEdges.length; ++se) {
                var edgeAt = editor.selectedEdges[se] * 2
                if (edgeAt + 1 >= mesh.edges.length)
                    continue
                var seA = worldPoint(object,
                    Mesh.uniqueVertexPosition(mesh, mesh.edges[edgeAt]))
                var seB = worldPoint(object,
                    Mesh.uniqueVertexPosition(mesh, mesh.edges[edgeAt + 1]))
                var seBase = edgePositions.length / 3
                edgePositions.push(seA[0], seA[1], seA[2],
                                   seB[0], seB[1], seB[2])
                edgeIndices.push(seBase, seBase + 1)
            }
            var seedA = worldPoint(object, editor.loopCutStart)
            var seedB = worldPoint(object, editor.loopCutEnd)
            var seedBase = edgePositions.length / 3
            edgePositions.push(seedA[0], seedA[1], seedA[2],
                               seedB[0], seedB[1], seedB[2])
            edgeIndices.push(seedBase, seedBase + 1)
            var cutPoint = [editor.loopCutStart[0]
                            + (editor.loopCutEnd[0] - editor.loopCutStart[0])
                              * editor.loopCutOffset,
                            editor.loopCutStart[1]
                            + (editor.loopCutEnd[1] - editor.loopCutStart[1])
                              * editor.loopCutOffset,
                            editor.loopCutStart[2]
                            + (editor.loopCutEnd[2] - editor.loopCutStart[2])
                              * editor.loopCutOffset]
            var cutWorld = worldPoint(object, cutPoint)
            edgePointData = [{ x: cutWorld[0], y: cutWorld[1], z: cutWorld[2] }]
            for (var lc = 0; lc < editor.loopCutPreviewSegments.length; ++lc) {
                var segment = editor.loopCutPreviewSegments[lc]
                var lwa = worldPoint(object, segment.a)
                var lwb = worldPoint(object, segment.b)
                var lbase = edgePositions.length / 3
                edgePositions.push(lwa[0], lwa[1], lwa[2],
                                   lwb[0], lwb[1], lwb[2])
                edgeIndices.push(lbase, lbase + 1)
            }
        } else if (editor.faceCreateActive) {
            if (editor.selectedVertices.length > 1) {
                for (var pv = 0; pv < editor.selectedVertices.length; ++pv) {
                    var pa = Mesh.uniqueVertexPosition(mesh, editor.selectedVertices[pv])
                    var pb = Mesh.uniqueVertexPosition(mesh,
                        editor.selectedVertices[(pv + 1) % editor.selectedVertices.length])
                    var pwa = worldPoint(object, pa)
                    var pwb = worldPoint(object, pb)
                    var pbase = edgePositions.length / 3
                    edgePositions.push(pwa[0], pwa[1], pwa[2], pwb[0], pwb[1], pwb[2])
                    edgeIndices.push(pbase, pbase + 1)
                }
                if (editor.selectedVertices.length >= 3) {
                    var previewPoints = []
                    for (var pp = 0; pp < editor.selectedVertices.length; ++pp) {
                        var wp = worldPoint(object,
                            Mesh.uniqueVertexPosition(mesh, editor.selectedVertices[pp]))
                        previewPoints.push(wp)
                    }
                    var fillPositions = []
                    var fillIndices = []
                    var fn = [0, 0, 0]
                    for (var fv = 0; fv < previewPoints.length; ++fv) {
                        var a2 = previewPoints[fv]
                        var b2 = previewPoints[(fv + 1) % previewPoints.length]
                        fn[0] += (a2[1] - b2[1]) * (a2[2] + b2[2])
                        fn[1] += (a2[2] - b2[2]) * (a2[0] + b2[0])
                        fn[2] += (a2[0] - b2[0]) * (a2[1] + b2[1])
                    }
                    var fl = Math.sqrt(fn[0] * fn[0] + fn[1] * fn[1] + fn[2] * fn[2])
                    if (fl > 1e-12) {
                        fn = [fn[0] / fl, fn[1] / fl, fn[2] / fl]
                    }
                    for (var fp = 0; fp < previewPoints.length; ++fp) {
                        var fpw = previewPoints[fp]
                        fillPositions.push(fpw[0], fpw[1], fpw[2],
                                           fn[0], fn[1], fn[2])
                    }
                    for (var ft = 1; ft + 1 < previewPoints.length; ++ft)
                        fillIndices.push(0, ft, ft + 1)
                    if (fillIndices.length > 0) {
                        var fillBounds = Mesh.positionsBounds(fillPositions)
                        faceGeometry.setTriangleData(new Float32Array(fillPositions).buffer,
                                                     new Uint32Array(fillIndices).buffer,
                                                     Qt.vector3d(fillBounds.min[0], fillBounds.min[1],
                                                                 fillBounds.min[2]),
                                                     Qt.vector3d(fillBounds.max[0], fillBounds.max[1],
                                                                 fillBounds.max[2]))
                        faceModel.visible = true
                    }
                }
            }
        } else if (editor.selectionMode === "edge") {
            var pointIds = Object.create(null)
            var points = []
            for (var i = 0; i < editor.selectedEdges.length; ++i) {
                var at = editor.selectedEdges[i] * 2
                if (at + 1 >= mesh.edges.length)
                    continue
                var ia = mesh.edges[at]
                var ib = mesh.edges[at + 1]
                var a = Mesh.uniqueVertexPosition(mesh, ia)
                var b = Mesh.uniqueVertexPosition(mesh, ib)
                var wa = worldPoint(object, a)
                var wb = worldPoint(object, b)
                var base = edgePositions.length / 3
                edgePositions.push(wa[0], wa[1], wa[2], wb[0], wb[1], wb[2])
                edgeIndices.push(base, base + 1)
                if (!pointIds[ia]) {
                    pointIds[ia] = true
                    points.push({ x: wa[0], y: wa[1], z: wa[2] })
                }
                if (!pointIds[ib]) {
                    pointIds[ib] = true
                    points.push({ x: wb[0], y: wb[1], z: wb[2] })
                }
            }
            edgePointData = points
        } else if (editor.selectionMode === "face" && editor.selectedFaces.length > 0) {
            var selectedSet = Object.create(null)
            for (var sf = 0; sf < editor.selectedFaces.length; ++sf)
                selectedSet[editor.selectedFaces[sf]] = true
            var edgeCount = Object.create(null)
            var edgeLookup = Object.create(null)
            for (var f = 0; f < editor.selectedFaces.length; ++f) {
                var face = mesh.faces[editor.selectedFaces[f]]
                if (!face)
                    continue
                for (var e = 0; e < face.length; ++e) {
                    var ea = face[e]
                    var eb = face[(e + 1) % face.length]
                    var key = Mesh.edgeKey(ea, eb)
                    edgeCount[key] = (edgeCount[key] || 0) + 1
                    edgeLookup[key] = [ea, eb]
                }
            }
            for (var ek in edgeCount) {
                if (edgeCount[ek] !== 1)
                    continue
                var pair = edgeLookup[ek]
                var pa = worldPoint(object, Mesh.uniqueVertexPosition(mesh, pair[0]))
                var pb = worldPoint(object, Mesh.uniqueVertexPosition(mesh, pair[1]))
                var eb0 = edgePositions.length / 3
                edgePositions.push(pa[0], pa[1], pa[2], pb[0], pb[1], pb[2])
                edgeIndices.push(eb0, eb0 + 1)
            }
        }

        if (edgePositions.length > 0) {
            var edgeData = Mesh.lineData(edgePositions, null, null)
            var edgeBounds = Mesh.positionsBounds(edgePositions)
            edgeGeometry.setLineData(edgeData.buffer,
                                     new Uint32Array(edgeIndices).buffer,
                                     Qt.vector3d(edgeBounds.min[0], edgeBounds.min[1],
                                                 edgeBounds.min[2]),
                                     Qt.vector3d(edgeBounds.max[0], edgeBounds.max[1],
                                                 edgeBounds.max[2]))
            edgeModel.visible = true
        }

        if (editor.selectionMode === "face" && editor.selectedFaces.length > 0) {
            var positions = []
            var indices = []
            var count = 0
            var rotation = editor.objectWorldTransform(object).quaternion
            for (var f = 0; f < editor.selectedFaces.length; ++f) {
                var faceIndex = editor.selectedFaces[f]
                var face = mesh.faces[faceIndex]
                if (!face || face.length < 3)
                    continue
                var normal = Mesh.faceNormal(mesh, faceIndex)
                var worldNormal = M.quatRotate(rotation, normal)
                for (var v = 0; v < face.length; ++v) {
                    var local = Mesh.uniqueVertexPosition(mesh, face[v])
                    var world = worldPoint(object, local)
                    positions.push(world[0], world[1], world[2],
                                   worldNormal[0], worldNormal[1], worldNormal[2])
                }
                for (var t = 1; t + 1 < face.length; ++t) {
                    indices.push(count, count + t, count + t + 1)
                }
                count += face.length
            }
            if (indices.length > 0) {
                var triangleData = new Float32Array(positions)
                var bounds = Mesh.positionsBounds(positions)
                faceGeometry.setTriangleData(triangleData.buffer,
                                             new Uint32Array(indices).buffer,
                                             Qt.vector3d(bounds.min[0], bounds.min[1],
                                                         bounds.min[2]),
                                             Qt.vector3d(bounds.max[0], bounds.max[1],
                                                         bounds.max[2]))
                faceModel.visible = true
            }
        }

        // Tool hover preview: a cool-blue highlight that is independent from
        // the current selection and from the active selection mode.
        if (editor.activeTopologyTool !== "" && !editor.loopCutActive
                && editor.hoverTopologyType !== "" && editor.hoverTopologyIndex >= 0) {
            if (editor.hoverTopologyType === "edge") {
                var he = editor.hoverTopologyIndex * 2
                if (he + 1 < mesh.edges.length) {
                    var ha = worldPoint(object, Mesh.uniqueVertexPosition(mesh, mesh.edges[he]))
                    var hb = worldPoint(object, Mesh.uniqueVertexPosition(mesh,
                                                                         mesh.edges[he + 1]))
                    var hoverPositions = [ha[0], ha[1], ha[2], hb[0], hb[1], hb[2]]
                    var hoverBounds = Mesh.positionsBounds(hoverPositions)
                    hoverEdgeGeometry.setLineData(Mesh.lineData(hoverPositions, null,
                                                                null).buffer,
                                                  new Uint32Array([0, 1]).buffer,
                                                  Qt.vector3d(hoverBounds.min[0],
                                                              hoverBounds.min[1],
                                                              hoverBounds.min[2]),
                                                  Qt.vector3d(hoverBounds.max[0],
                                                              hoverBounds.max[1],
                                                              hoverBounds.max[2]))
                    hoverEdgeModel.visible = true
                }
            } else if (editor.hoverTopologyType === "face") {
                var hf = editor.hoverTopologyIndex
                var hface = mesh.faces[hf]
                if (hface && hface.length >= 3) {
                    var hp = []
                    var hi = []
                    var hn = Mesh.faceNormal(mesh, hf)
                    var hrot = editor.objectWorldTransform(object).quaternion
                    var hwn = M.quatRotate(hrot, hn)
                    for (var hv = 0; hv < hface.length; ++hv) {
                        var hw = worldPoint(object,
                            Mesh.uniqueVertexPosition(mesh, hface[hv]))
                        hp.push(hw[0], hw[1], hw[2], hwn[0], hwn[1], hwn[2])
                    }
                    for (var ht = 1; ht + 1 < hface.length; ++ht)
                        hi.push(0, ht, ht + 1)
                    var hbnds = Mesh.positionsBounds(hp)
                    hoverFaceGeometry.setTriangleData(new Float32Array(hp).buffer,
                                                      new Uint32Array(hi).buffer,
                                                      Qt.vector3d(hbnds.min[0], hbnds.min[1],
                                                                  hbnds.min[2]),
                                                      Qt.vector3d(hbnds.max[0], hbnds.max[1],
                                                                  hbnds.max[2]))
                    hoverFaceModel.visible = true
                    // Boundary line, so hovering remains readable on top of
                    // the translucent fill.
                    var hbp = []
                    var hbi = []
                    for (var hbe = 0; hbe < hface.length; ++hbe) {
                        var hba = worldPoint(object,
                            Mesh.uniqueVertexPosition(mesh, hface[hbe]))
                        var hbb = worldPoint(object,
                            Mesh.uniqueVertexPosition(mesh, hface[(hbe + 1) % hface.length]))
                        var hbase = hbp.length / 3
                        hbp.push(hba[0], hba[1], hba[2], hbb[0], hbb[1], hbb[2])
                        hbi.push(hbase, hbase + 1)
                    }
                    var hbbnds = Mesh.positionsBounds(hbp)
                    hoverEdgeGeometry.setLineData(Mesh.lineData(hbp, null, null).buffer,
                                                  new Uint32Array(hbi).buffer,
                                                  Qt.vector3d(hbbnds.min[0], hbbnds.min[1],
                                                              hbbnds.min[2]),
                                                  Qt.vector3d(hbbnds.max[0], hbbnds.max[1],
                                                              hbbnds.max[2]))
                    hoverEdgeModel.visible = true
                }
            }
        }
    }

    Component.onCompleted: rebuild()
    onEditorChanged: rebuild()

    Connections {
        target: root.editor
        enabled: root.editor !== null
        function onSelectionChanged() { root.rebuild() }
        function onSelectionModeChanged() { root.rebuild() }
        function onFaceCreateActiveChanged() { root.rebuild() }
        function onLoopCutActiveChanged() { root.rebuild() }
        function onLoopCutOffsetChanged() { root.rebuild() }
        function onLoopCutPreviewSegmentsChanged() { root.rebuild() }
        function onActiveTopologyToolChanged() { root.rebuild() }
        function onHoverTopologyTypeChanged() { root.rebuild() }
        function onHoverTopologyIndexChanged() { root.rebuild() }
        function onActiveObjectIdChanged() { root.rebuild() }
        function onDataRevisionChanged() { root.rebuild() }
        function onSceneReloaded() { root.rebuild() }
        function onObjectChanged(id, aspect) {
            if (id === root.editor.activeObjectId
                    && (aspect === "transform" || aspect === "mesh"))
                root.rebuild()
        }
    }

    Model {
        id: faceModel
        visible: false
        geometry: MeshGeometry { id: faceGeometry }
        materials: PrincipledMaterial {
            baseColor: Ui.accent
            lighting: PrincipledMaterial.NoLighting
            opacity: 0.30
            alphaMode: PrincipledMaterial.Blend
            cullMode: PrincipledMaterial.NoCulling
        }
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -2.0
    }

    Node {
        visible: root.edgePointData.length > 0
        Repeater3D {
            model: root.edgePointData
            delegate: Model {
                source: "#Sphere"
                position: Qt.vector3d(modelData.x, modelData.y, modelData.z)
                scale: Qt.vector3d(0.0003, 0.0003, 0.0003)
                materials: PrincipledMaterial {
                    baseColor: Ui.accentBright
                    lighting: PrincipledMaterial.NoLighting
                    opacity: 1.0
                    alphaMode: PrincipledMaterial.Blend
                }
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -3.0
            }
        }
    }

    Model {
        id: edgeModel
        visible: false
        geometry: MeshGeometry { id: edgeGeometry }
        materials: PrincipledMaterial {
            baseColor: Ui.accentBright
            lighting: PrincipledMaterial.NoLighting
            opacity: 1.0
            alphaMode: PrincipledMaterial.Blend
            cullMode: PrincipledMaterial.NoCulling
            lineWidth: 3
        }
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -3.0
    }

    Model {
        id: hoverFaceModel
        visible: false
        geometry: MeshGeometry { id: hoverFaceGeometry }
        materials: PrincipledMaterial {
            baseColor: Ui.info
            lighting: PrincipledMaterial.NoLighting
            opacity: 0.24
            alphaMode: PrincipledMaterial.Blend
            cullMode: PrincipledMaterial.NoCulling
        }
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -4.0
    }

    Model {
        id: hoverEdgeModel
        visible: false
        geometry: MeshGeometry { id: hoverEdgeGeometry }
        materials: PrincipledMaterial {
            baseColor: Ui.info
            lighting: PrincipledMaterial.NoLighting
            opacity: 1.0
            alphaMode: PrincipledMaterial.Blend
            cullMode: PrincipledMaterial.NoCulling
            lineWidth: 4
        }
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -5.0
    }
}
