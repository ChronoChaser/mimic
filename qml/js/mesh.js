.pragma library

.import "math3d.js" as M

// Editable mesh representation.
//
// A mesh stores render vertices (duplicated along hard edges/seams), normals,
// triangles, and a welded topology used by vertex selection and wire display.
// Topology editing operators can later replace the buffers; every consumer
// goes through this module so the invariants live in one place.
//
// Invariants:
//   vertices/normals.length == vertexCount * 3
//   indices.length == triangleCount * 3
//   vertexToUnique.length == vertexCount
//   uniquePositions.length == uniqueCount * 3
//   edges.length == edgeCount * 2
//   bounds are tight around `vertices`.

var WELD_SCALE = 100000

var PRIMITIVES = [
    { kind: "box", name: qsTr("立方体"), icon: "cube", keywords: "cube box 盒子" },
    { kind: "sphere", name: qsTr("球体"), icon: "sphere", keywords: "sphere ball 球" },
    { kind: "cylinder", name: qsTr("圆柱体"), icon: "cylinder", keywords: "cylinder 柱" },
    { kind: "cone", name: qsTr("圆锥体"), icon: "cone", keywords: "cone 锥" },
    { kind: "torus", name: qsTr("圆环"), icon: "torus", keywords: "torus ring 环" },
    { kind: "plane", name: qsTr("平面"), icon: "plane", keywords: "plane 面" },
    { kind: "roundedBox", name: qsTr("圆角方块"), icon: "roundedCube", keywords: "rounded box bevel 圆角" }
]

function primitiveDef(kind) {
    for (var i = 0; i < PRIMITIVES.length; ++i) {
        if (PRIMITIVES[i].kind === kind)
            return PRIMITIVES[i]
    }
    return null
}

function defaultName(kind) {
    var def = primitiveDef(kind)
    return def ? def.name : qsTr("网格对象")
}

// ---------------------------------------------------------------------------
// Construction

function makeMesh(positions, indices, quadCount) {
    var mesh = {
        vertices: new Float32Array(positions),
        normals: new Float32Array(positions.length),
        indices: new Uint32Array(indices),
        vertexCount: positions.length / 3,
        triangleCount: Math.floor(indices.length / 3),
        uniquePositions: new Float32Array(0),
        vertexToUnique: new Uint32Array(0),
        uniqueToVertices: [],
        edges: new Uint32Array(0),
        featureEdges: new Uint32Array(0),
        faces: [],
        faceCount: 0,
        uvs: new Float32Array(0),
        faceUVs: [],
        bounds: { min: [0, 0, 0], max: [0, 0, 0] }
    }
    computeWelds(mesh)
    buildFacesWithQuads(mesh, quadCount || 0)
    computeEdges(mesh)
    recomputeNormals(mesh)
    computeBounds(mesh)
    return mesh
}

// Build a mesh from logical polygon topology (used by OBJ/FBX import). The
// positions are welded through the normal render-mesh rebuild path.
function fromFaces(positions, faces, faceUVs) {
    if (!positions || !faces || positions.length < 3 || faces.length === 0)
        return null
    try {
        var mesh = makeMesh([], [], 0)
        _applyTopology(mesh, positions, faces, faceUVs)
        return mesh
    } catch (error) {
        console.warn("Invalid polygon mesh:", error)
        return null
    }
}

// Bake a local non-uniform scale into the logical positions. Used before
// skin binding so world-space bone rotations are not applied through a
// non-uniform object transform (which would shear/twist the mesh).
function applyScale(mesh, sx, sy, sz) {
    if (!mesh || !mesh.uniquePositions || mesh.uniquePositions.length < 3)
        return false
    var positions = new Float32Array(mesh.uniquePositions)
    for (var i = 0; i + 2 < positions.length; i += 3) {
        positions[i] *= sx
        positions[i + 1] *= sy
        positions[i + 2] *= sz
    }
    mesh.uniquePositions = positions
    rebuildRenderFromFaces(mesh)
    return true
}

function clone(mesh) {
    var copy = {
        vertices: new Float32Array(mesh.vertices),
        normals: new Float32Array(mesh.normals),
        indices: new Uint32Array(mesh.indices),
        vertexCount: mesh.vertexCount,
        triangleCount: mesh.triangleCount,
        uniquePositions: new Float32Array(mesh.uniquePositions),
        vertexToUnique: new Uint32Array(mesh.vertexToUnique),
        uniqueToVertices: [],
        edges: new Uint32Array(mesh.edges),
        featureEdges: new Uint32Array(mesh.featureEdges || mesh.edges),
        bounds: { min: mesh.bounds.min.slice(), max: mesh.bounds.max.slice() },
        faces: [],
        faceCount: 0,
        uvs: new Float32Array(mesh.uvs || []),
        faceUVs: []
    }
    for (var i = 0; i < mesh.uniqueToVertices.length; ++i)
        copy.uniqueToVertices.push(mesh.uniqueToVertices[i].slice())
    var sourceFaces = mesh.faces || []
    for (var f = 0; f < sourceFaces.length; ++f)
        copy.faces.push(sourceFaces[f].slice())
    copy.faceCount = copy.faces.length
    var sourceUVs = mesh.faceUVs || []
    for (var uf = 0; uf < sourceUVs.length; ++uf)
        copy.faceUVs.push(sourceUVs[uf].map(function(uv) { return [uv[0], uv[1]] }))
    return copy
}

function fromSerialized(data) {
    if (!data || !data.vertices || !data.indices)
        return null
    try {
        var mesh = makeMesh(data.vertices, data.indices, 0)
        if (data.normals && data.normals.length === mesh.vertices.length) {
            mesh.normals = new Float32Array(data.normals)
            normalizeAll(mesh.normals)
        }

        // Files that store the logical polygon topology explicitly. Rebuild
        // the mapping from render vertices to logical vertices by position so
        // the render buffers and skin weights keep their original order.
        if (data.logicalPositions && data.faces
                && data.logicalPositions.length >= 3 && data.faces.length > 0) {
            var savedPositions = new Float32Array(data.logicalPositions)
            var savedCount = savedPositions.length / 3
            var lookup = Object.create(null)
            for (var lv = 0; lv < savedCount; ++lv) {
                var lx = Math.round(savedPositions[lv * 3] * WELD_SCALE)
                var ly = Math.round(savedPositions[lv * 3 + 1] * WELD_SCALE)
                var lz = Math.round(savedPositions[lv * 3 + 2] * WELD_SCALE)
                lookup[lx + "," + ly + "," + lz] = lv
            }
            var map = new Uint32Array(mesh.vertexCount)
            var groups = []
            for (var g0 = 0; g0 < savedCount; ++g0)
                groups.push([])
            var mappingOk = true
            for (var rv = 0; rv < mesh.vertexCount; ++rv) {
                var rx = Math.round(mesh.vertices[rv * 3] * WELD_SCALE)
                var ry = Math.round(mesh.vertices[rv * 3 + 1] * WELD_SCALE)
                var rz = Math.round(mesh.vertices[rv * 3 + 2] * WELD_SCALE)
                var logical = lookup[rx + "," + ry + "," + rz]
                if (logical === undefined) {
                    mappingOk = false
                    break
                }
                map[rv] = logical
                groups[logical].push(rv)
            }
            if (mappingOk) {
                var savedFaces = _filterFaces(Array.prototype.slice.call(savedPositions),
                                              data.faces)
                if (savedFaces.length > 0) {
                    mesh.uniquePositions = savedPositions
                    mesh.vertexToUnique = map
                    mesh.uniqueToVertices = groups
                    mesh.faces = savedFaces
                    mesh.faceCount = savedFaces.length
                    mesh.uvs = new Float32Array(data.uvs || [])
                    mesh.faceUVs = data.faceUVs ? data.faceUVs.map(function(face) {
                        return face.map(function(uv) { return [Number(uv[0]), Number(uv[1])] })
                    }) : []
                    if (mesh.uvs.length !== mesh.vertexCount * 2)
                        mesh.uvs = new Float32Array(0)
                    if (mesh.faceUVs.length !== mesh.faces.length)
                        mesh.faceUVs = []
                    computeEdges(mesh)
                    computeBounds(mesh)
                    return mesh
                }
            }
        }

        // Legacy files (and any saved mesh without explicit topology) are
        // loaded as triangle faces derived from the render mesh.
        return mesh
    } catch (error) {
        console.warn("Invalid mesh data:", error)
        return null
    }
}

function toSerialized(mesh) {
    return {
        vertices: Array.prototype.slice.call(mesh.vertices),
        normals: Array.prototype.slice.call(mesh.normals),
        indices: Array.prototype.slice.call(mesh.indices),
        logicalPositions: Array.prototype.slice.call(mesh.uniquePositions),
        faces: mesh.faces.map(function(face) { return face.slice() }),
        uvs: mesh.uvs && mesh.uvs.length === mesh.vertexCount * 2
             ? Array.prototype.slice.call(mesh.uvs) : [],
        faceUVs: mesh.faceUVs && mesh.faceUVs.length === mesh.faces.length
                 ? mesh.faceUVs.map(function(face) {
                       return face.map(function(uv) { return [uv[0], uv[1]] })
                   }) : []
    }
}

// ---------------------------------------------------------------------------
// Derived data

function _logicalFace(renderFace, map, positions) {
    if (!renderFace || renderFace.length < 3)
        return null
    var result = []
    for (var i = 0; i < renderFace.length; ++i) {
        var v = map[renderFace[i]]
        if (result.length === 0 || result[result.length - 1] !== v)
            result.push(v)
    }
    if (result.length > 1 && result[0] === result[result.length - 1])
        result.pop()
    if (result.length < 3)
        return null
    for (var a = 0; a < result.length; ++a) {
        for (var b = a + 1; b < result.length; ++b) {
            if (result[a] === result[b])
                return null
        }
    }
    if (faceAreaForPositions(positions, result) < 1e-12)
        return null
    return result
}

function _mergeTrianglePair(t1, t2) {
    if (!t1 || !t2)
        return null
    var shared = []
    for (var i = 0; i < 3; ++i) {
        if (t2.indexOf(t1[i]) >= 0)
            shared.push(t1[i])
    }
    if (shared.length !== 2)
        return null
    var unique2 = -1
    for (var j = 0; j < 3; ++j) {
        if (shared.indexOf(t2[j]) < 0) {
            unique2 = t2[j]
            break
        }
    }
    if (unique2 < 0)
        return null
    for (var k = 0; k < 3; ++k) {
        var a = t1[k]
        var b = t1[(k + 1) % 3]
        var c = t1[(k + 2) % 3]
        if (shared.indexOf(a) >= 0 && shared.indexOf(b) < 0
                && shared.indexOf(c) >= 0)
            return [a, b, c, unique2]
    }
    return null
}

function buildFacesWithQuads(mesh, quadCount) {
    var positions = mesh.uniquePositions
    var idx = mesh.indices
    var map = mesh.vertexToUnique
    var triangleCount = Math.floor(idx.length / 3)
    var pairs = Math.min(Math.max(0, quadCount || 0), Math.floor(triangleCount / 2))
    var faces = []
    for (var p = 0; p < pairs; ++p) {
        var o = p * 6
        var t1 = [idx[o], idx[o + 1], idx[o + 2]]
        var t2 = [idx[o + 3], idx[o + 4], idx[o + 5]]
        var quad = _mergeTrianglePair(t1, t2)
        var face = quad ? _logicalFace(quad, map, positions) : null
        if (face) {
            faces.push(face)
        } else {
            var f1 = _logicalFace(t1, map, positions)
            var f2 = _logicalFace(t2, map, positions)
            if (f1) faces.push(f1)
            if (f2) faces.push(f2)
        }
    }
    for (var i = pairs * 2; i < triangleCount; ++i) {
        var o2 = i * 3
        var tri = _logicalFace([idx[o2], idx[o2 + 1], idx[o2 + 2]], map, positions)
        if (tri)
            faces.push(tri)
    }
    mesh.faces = faces
    mesh.faceCount = faces.length
}

function computeWelds(mesh) {
    var vertices = mesh.vertices
    var count = mesh.vertexCount
    var lookup = Object.create(null)
    var uniquePositions = []
    var uniqueToVertices = []
    var vertexToUnique = new Uint32Array(count)

    for (var i = 0; i < count; ++i) {
        var x = Math.round(vertices[i * 3] * WELD_SCALE)
        var y = Math.round(vertices[i * 3 + 1] * WELD_SCALE)
        var z = Math.round(vertices[i * 3 + 2] * WELD_SCALE)
        var key = x + "," + y + "," + z
        var id = lookup[key]
        if (id === undefined) {
            id = uniqueToVertices.length
            lookup[key] = id
            uniquePositions.push(vertices[i * 3], vertices[i * 3 + 1], vertices[i * 3 + 2])
            uniqueToVertices.push([])
        }
        vertexToUnique[i] = id
        uniqueToVertices[id].push(i)
    }

    mesh.vertexToUnique = vertexToUnique
    mesh.uniquePositions = new Float32Array(uniquePositions)
    mesh.uniqueToVertices = uniqueToVertices
}

function computeEdges(mesh) {
    var faces = mesh.faces || []
    var p = mesh.uniquePositions
    if (faces.length === 0) {
        mesh.edges = new Uint32Array(0)
        mesh.featureEdges = new Uint32Array(0)
        return
    }
    var normals = []
    for (var f = 0; f < faces.length; ++f)
        normals.push(faceNormal(mesh, f))

    var edgeMap = Object.create(null)
    var edgeOrder = []
    for (var fi = 0; fi < faces.length; ++fi) {
        var face = faces[fi]
        for (var e = 0; e < face.length; ++e) {
            var a = face[e]
            var b = face[(e + 1) % face.length]
            if (a === b)
                continue
            var lo = Math.min(a, b)
            var hi = Math.max(a, b)
            var key = lo + "," + hi
            var entry = edgeMap[key]
            if (!entry) {
                entry = { a: lo, b: hi, normals: [] }
                edgeMap[key] = entry
                edgeOrder.push(entry)
            }
            entry.normals.push(normals[fi])
        }
    }

    var edges = []
    var feature = []
    for (var n = 0; n < edgeOrder.length; ++n) {
        var item = edgeOrder[n]
        edges.push(item.a, item.b)
        var keep = item.normals.length !== 2
        if (!keep) {
            var dotv = item.normals[0][0] * item.normals[1][0]
                       + item.normals[0][1] * item.normals[1][1]
                       + item.normals[0][2] * item.normals[1][2]
            keep = Math.abs(dotv) < 0.985
        }
        if (keep)
            feature.push(item.a, item.b)
    }
    mesh.edges = new Uint32Array(edges)
    mesh.featureEdges = new Uint32Array(feature)
}

function addVertex(mesh, position) {
    if (!mesh || !position || position.length < 3)
        return -1
    var positions = mesh.uniquePositions
    var count = positions.length / 3
    for (var i = 0; i < count; ++i) {
        var dx = positions[i * 3] - position[0]
        var dy = positions[i * 3 + 1] - position[1]
        var dz = positions[i * 3 + 2] - position[2]
        if (dx * dx + dy * dy + dz * dz < 1e-12)
            return i
    }
    var next = new Float32Array(positions.length + 3)
    next.set(positions)
    next[positions.length] = position[0]
    next[positions.length + 1] = position[1]
    next[positions.length + 2] = position[2]
    mesh.uniquePositions = next
    mesh.uniqueToVertices.push([])
    var b = mesh.bounds
    if (b) {
        b.min[0] = Math.min(b.min[0], position[0])
        b.min[1] = Math.min(b.min[1], position[1])
        b.min[2] = Math.min(b.min[2], position[2])
        b.max[0] = Math.max(b.max[0], position[0])
        b.max[1] = Math.max(b.max[1], position[1])
        b.max[2] = Math.max(b.max[2], position[2])
    }
    return count
}

function computeBounds(mesh) {
    var vertices = mesh.vertices
    var count = mesh.vertexCount
    var unique = mesh.uniquePositions
    var uniqueCount = unique ? unique.length / 3 : 0
    if (count === 0 && uniqueCount === 0) {
        mesh.bounds = { min: [0, 0, 0], max: [0, 0, 0] }
        return
    }
    var min, max
    if (count > 0) {
        min = [vertices[0], vertices[1], vertices[2]]
        max = [vertices[0], vertices[1], vertices[2]]
    } else {
        min = [unique[0], unique[1], unique[2]]
        max = [unique[0], unique[1], unique[2]]
    }
    for (var i = 1; i < count; ++i) {
        var x = vertices[i * 3]
        var y = vertices[i * 3 + 1]
        var z = vertices[i * 3 + 2]
        if (x < min[0]) min[0] = x
        if (y < min[1]) min[1] = y
        if (z < min[2]) min[2] = z
        if (x > max[0]) max[0] = x
        if (y > max[1]) max[1] = y
        if (z > max[2]) max[2] = z
    }
    // Include isolated vertices created while building a face.
    for (var u = 0; u < uniqueCount; ++u) {
        var ux = unique[u * 3]
        var uy = unique[u * 3 + 1]
        var uz = unique[u * 3 + 2]
        if (ux < min[0]) min[0] = ux
        if (uy < min[1]) min[1] = uy
        if (uz < min[2]) min[2] = uz
        if (ux > max[0]) max[0] = ux
        if (uy > max[1]) max[1] = uy
        if (uz > max[2]) max[2] = uz
    }
    mesh.bounds = { min: min, max: max }
}

function normalizeAll(array) {
    for (var i = 0; i < array.length; i += 3) {
        var x = array[i], y = array[i + 1], z = array[i + 2]
        var l = Math.sqrt(x * x + y * y + z * z)
        if (l < 1e-12) {
            array[i] = 0
            array[i + 1] = 1
            array[i + 2] = 0
        } else {
            array[i] = x / l
            array[i + 1] = y / l
            array[i + 2] = z / l
        }
    }
}

// Recompute vertex normals by area-weighted face accumulation. Duplicated
// render vertices preserve hard edges automatically; welded positions only
// affect editing/selection, not shading.
function recomputeNormals(mesh) {
    var normals = new Float32Array(mesh.vertices.length)
    var v = mesh.vertices
    var idx = mesh.indices
    for (var i = 0; i < idx.length; i += 3) {
        var ia = idx[i] * 3
        var ib = idx[i + 1] * 3
        var ic = idx[i + 2] * 3
        var ax = v[ib] - v[ia], ay = v[ib + 1] - v[ia + 1], az = v[ib + 2] - v[ia + 2]
        var bx = v[ic] - v[ia], by = v[ic + 1] - v[ia + 1], bz = v[ic + 2] - v[ia + 2]
        var nx = ay * bz - az * by
        var ny = az * bx - ax * bz
        var nz = ax * by - ay * bx
        normals[ia] += nx
        normals[ia + 1] += ny
        normals[ia + 2] += nz
        normals[ib] += nx
        normals[ib + 1] += ny
        normals[ib + 2] += nz
        normals[ic] += nx
        normals[ic + 1] += ny
        normals[ic + 2] += nz
    }
    normalizeAll(normals)
    mesh.normals = normals
}

function refreshAfterVertexEdit(mesh) {
    recomputeNormals(mesh)
    // Refresh welded positions from the first render vertex of each group.
    var groups = mesh.uniqueToVertices
    var unique = mesh.uniquePositions
    for (var i = 0; i < groups.length; ++i) {
        if (groups[i].length === 0)
            continue
        var vi = groups[i][0] * 3
        unique[i * 3] = mesh.vertices[vi]
        unique[i * 3 + 1] = mesh.vertices[vi + 1]
        unique[i * 3 + 2] = mesh.vertices[vi + 2]
    }
    computeEdges(mesh)
    computeBounds(mesh)
}

// ---------------------------------------------------------------------------
// Editing

function moveUniqueVertices(mesh, uniqueIndices, delta) {
    var groups = mesh.uniqueToVertices
    for (var n = 0; n < uniqueIndices.length; ++n) {
        var id = uniqueIndices[n]
        var group = groups[id]
        if (!group)
            continue
        var u = id * 3
        mesh.uniquePositions[u] += delta[0]
        mesh.uniquePositions[u + 1] += delta[1]
        mesh.uniquePositions[u + 2] += delta[2]
        for (var i = 0; i < group.length; ++i) {
            var vi = group[i] * 3
            mesh.vertices[vi] += delta[0]
            mesh.vertices[vi + 1] += delta[1]
            mesh.vertices[vi + 2] += delta[2]
        }
    }
    refreshAfterVertexEdit(mesh)
}

function setUniqueVertexPosition(mesh, uniqueIndex, position) {
    var group = mesh.uniqueToVertices[uniqueIndex]
    if (!group)
        return
    var u = uniqueIndex * 3
    mesh.uniquePositions[u] = position[0]
    mesh.uniquePositions[u + 1] = position[1]
    mesh.uniquePositions[u + 2] = position[2]
    for (var i = 0; i < group.length; ++i) {
        var vi = group[i] * 3
        mesh.vertices[vi] = position[0]
        mesh.vertices[vi + 1] = position[1]
        mesh.vertices[vi + 2] = position[2]
    }
    refreshAfterVertexEdit(mesh)
}

function uniqueVertexPosition(mesh, uniqueIndex) {
    var o = uniqueIndex * 3
    return [mesh.uniquePositions[o], mesh.uniquePositions[o + 1], mesh.uniquePositions[o + 2]]
}

function averageUniqueVertices(mesh, uniqueIndices) {
    if (!uniqueIndices || uniqueIndices.length === 0)
        return [0, 0, 0]
    var sum = [0, 0, 0]
    for (var i = 0; i < uniqueIndices.length; ++i) {
        var p = uniqueVertexPosition(mesh, uniqueIndices[i])
        sum[0] += p[0]
        sum[1] += p[1]
        sum[2] += p[2]
    }
    var n = uniqueIndices.length
    return [sum[0] / n, sum[1] / n, sum[2] / n]
}

// ---------------------------------------------------------------------------
// Topology editing
//
// `mesh.faces` is the authoritative editable topology: polygons of logical
// (welded) vertex indices, usually quads. Render vertices are regenerated from
// it after a topological change using auto-smooth groups, so duplicated seam
// vertices do not make edge/face editing ambiguous.

var SMOOTH_ANGLE = 40
var TOPO_EPSILON = 1e-8

function _findRoot(parent, i) {
    while (parent[i] !== i) {
        parent[i] = parent[parent[i]]
        i = parent[i]
    }
    return i
}

function _unionRoot(parent, a, b) {
    var ra = _findRoot(parent, a)
    var rb = _findRoot(parent, b)
    if (ra !== rb)
        parent[rb] = ra
}

function faceNormal(mesh, faceIndex) {
    var face = mesh.faces[faceIndex]
    if (!face || face.length < 3)
        return [0, 1, 0]
    var p = mesh.uniquePositions
    var nx = 0, ny = 0, nz = 0
    for (var i = 0; i < face.length; ++i) {
        var a = face[i] * 3
        var b = face[(i + 1) % face.length] * 3
        nx += (p[a + 1] - p[b + 1]) * (p[a + 2] + p[b + 2])
        ny += (p[a + 2] - p[b + 2]) * (p[a] + p[b])
        nz += (p[a] - p[b]) * (p[a + 1] + p[b + 1])
    }
    var l = Math.sqrt(nx * nx + ny * ny + nz * nz)
    if (l < 1e-12)
        return [0, 1, 0]
    return [nx / l, ny / l, nz / l]
}

function faceArea(mesh, faceIndex) {
    var face = mesh.faces[faceIndex]
    if (!face || face.length < 3)
        return 0
    var p = mesh.uniquePositions
    var area = 0
    for (var i = 1; i + 1 < face.length; ++i) {
        var a = face[0] * 3, b = face[i] * 3, c = face[i + 1] * 3
        var ax = p[b] - p[a], ay = p[b + 1] - p[a + 1], az = p[b + 2] - p[a + 2]
        var bx = p[c] - p[a], by = p[c + 1] - p[a + 1], bz = p[c + 2] - p[a + 2]
        var nx = ay * bz - az * by
        var ny = az * bx - ax * bz
        var nz = ax * by - ay * bx
        area += Math.sqrt(nx * nx + ny * ny + nz * nz) * 0.5
    }
    return area
}

function faceCenter(mesh, faceIndex) {
    var face = mesh.faces[faceIndex]
    if (!face || face.length === 0)
        return [0, 0, 0]
    var p = mesh.uniquePositions
    var result = [0, 0, 0]
    for (var i = 0; i < face.length; ++i) {
        var o = face[i] * 3
        result[0] += p[o]
        result[1] += p[o + 1]
        result[2] += p[o + 2]
    }
    return [result[0] / face.length, result[1] / face.length, result[2] / face.length]
}

function edgeKey(a, b) {
    return Math.min(a, b) + "," + Math.max(a, b)
}

function buildEdgeFaces(mesh) {
    var map = Object.create(null)
    var faces = mesh.faces || []
    for (var f = 0; f < faces.length; ++f) {
        var face = faces[f]
        for (var i = 0; i < face.length; ++i) {
            var key = edgeKey(face[i], face[(i + 1) % face.length])
            if (!map[key])
                map[key] = []
            map[key].push(f)
        }
    }
    return map
}

function coplanarFaceGroup(mesh, faceIndex, amount) {
    var faces = mesh.faces || []
    if (faceIndex < 0 || faceIndex >= faces.length)
        return []
    var cosLimit = Math.cos((amount === undefined ? 2.5 : amount) * Math.PI / 180)
    var edgeFaces = buildEdgeFaces(mesh)
    var normals = []
    for (var i = 0; i < faces.length; ++i)
        normals.push(faceNormal(mesh, i))
    var seen = Object.create(null)
    var stack = [faceIndex]
    var result = []
    seen[faceIndex] = true
    while (stack.length > 0) {
        var current = stack.pop()
        result.push(current)
        var face = faces[current]
        for (var e = 0; e < face.length; ++e) {
            var list = edgeFaces[edgeKey(face[e], face[(e + 1) % face.length])] || []
            for (var n = 0; n < list.length; ++n) {
                var next = list[n]
                if (seen[next])
                    continue
                var dotv = normals[current][0] * normals[next][0]
                           + normals[current][1] * normals[next][1]
                           + normals[current][2] * normals[next][2]
                if (dotv >= cosLimit) {
                    seen[next] = true
                    stack.push(next)
                }
            }
        }
    }
    return result
}

function _filterFaces(positions, faces) {
    var count = positions.length / 3
    var result = []
    for (var f = 0; f < faces.length; ++f) {
        var face = faces[f]
        if (!face || face.length < 3)
            continue
        var valid = true
        for (var i = 0; i < face.length; ++i) {
            if (face[i] < 0 || face[i] >= count) {
                valid = false
                break
            }
            for (var j = 0; j < i; ++j) {
                if (face[j] === face[i]) {
                    valid = false
                    break
                }
            }
            if (!valid)
                break
        }
        if (!valid)
            continue
        if (faceAreaForPositions(positions, face) < 1e-12)
            continue
        result.push(face.slice())
    }
    return result
}

function _compactTopology(positions, faces) {
    var used = Object.create(null)
    for (var f = 0; f < faces.length; ++f) {
        for (var i = 0; i < faces[f].length; ++i)
            used[faces[f][i]] = true
    }
    var remap = Object.create(null)
    var compact = []
    var cursor = 0
    for (var v = 0; v < positions.length / 3; ++v) {
        if (!used[v])
            continue
        remap[v] = cursor++
        compact.push(positions[v * 3], positions[v * 3 + 1], positions[v * 3 + 2])
    }
    var newFaces = []
    for (var n = 0; n < faces.length; ++n) {
        var face = []
        for (var k = 0; k < faces[n].length; ++k)
            face.push(remap[faces[n][k]])
        newFaces.push(face)
    }
    return { positions: compact, faces: newFaces, remap: remap }
}

// Box-project every face corner for a new editable UV layout. Imported meshes
// normally already carry faceUVs; this is used for primitives and as a reset.
function boxFaceUVs(mesh) {
    if (!mesh || !mesh.faces || mesh.faces.length === 0)
        return []
    var positions = mesh.uniquePositions
    var bounds = mesh.bounds && mesh.bounds.max
                 ? mesh.bounds : positionsBounds(positions)
    var size = [Math.max(1e-6, bounds.max[0] - bounds.min[0]),
                Math.max(1e-6, bounds.max[1] - bounds.min[1]),
                Math.max(1e-6, bounds.max[2] - bounds.min[2])]
    var result = []
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = mesh.faces[f]
        var normal = faceNormal(mesh, f)
        var ax = Math.abs(normal[0]), ay = Math.abs(normal[1]), az = Math.abs(normal[2])
        var uAxis = 0, vAxis = 1
        if (ax >= ay && ax >= az) {
            uAxis = 2; vAxis = 1
        } else if (ay >= ax && ay >= az) {
            uAxis = 0; vAxis = 2
        }
        var uvFace = []
        for (var c = 0; c < face.length; ++c) {
            var vertex = face[c]
            var u = (positions[vertex * 3 + uAxis] - bounds.min[uAxis]) / size[uAxis]
            var v = (positions[vertex * 3 + vAxis] - bounds.min[vAxis]) / size[vAxis]
            uvFace.push([u, v])
        }
        result.push(uvFace)
    }
    return result
}

function setFaceUVs(mesh, faceUVs) {
    if (!mesh || !faceUVs || faceUVs.length !== mesh.faces.length)
        return false
    var copy = []
    for (var f = 0; f < faceUVs.length; ++f) {
        if (!faceUVs[f] || faceUVs[f].length !== mesh.faces[f].length)
            return false
        var face = []
        for (var c = 0; c < faceUVs[f].length; ++c) {
            var uv = faceUVs[f][c]
            face.push([Number(uv[0]), Number(uv[1])])
        }
        copy.push(face)
    }
    mesh.faceUVs = copy
    rebuildRenderFromFaces(mesh)
    return true
}

function flipFaceUVs(mesh, axis) {
    if (!mesh)
        return false
    var source = mesh.faceUVs && mesh.faceUVs.length === mesh.faces.length
                 ? mesh.faceUVs : boxFaceUVs(mesh)
    var flipped = source.map(function(face) {
        return face.map(function(uv) {
            return axis === "v" ? [uv[0], 1 - uv[1]] : [1 - uv[0], uv[1]]
        })
    })
    return setFaceUVs(mesh, flipped)
}

function rebuildRenderFromFaces(mesh) {
    var sourceFaces = mesh.faces || []
    var sourceFaceUVs = mesh.faceUVs && mesh.faceUVs.length === sourceFaces.length
                        ? mesh.faceUVs : []
    var faces = _filterFaces(Array.prototype.slice.call(mesh.uniquePositions), sourceFaces)
    var positions = mesh.uniquePositions
    var uniqueCount = positions.length / 3
    var faceUVs = sourceFaceUVs.length === faces.length ? sourceFaceUVs : []
    var hasUVs = faceUVs.length === faces.length && faces.length > 0
    if (hasUVs) {
        for (var uvFace = 0; uvFace < faces.length && hasUVs; ++uvFace) {
            if (!faceUVs[uvFace] || faceUVs[uvFace].length !== faces[uvFace].length)
                hasUVs = false
        }
    }
    mesh.faces = faces
    mesh.faceCount = faces.length
    mesh.faceUVs = hasUVs ? faceUVs : []

    if (faces.length === 0 || uniqueCount === 0) {
        mesh.vertices = new Float32Array(0)
        mesh.normals = new Float32Array(0)
        mesh.indices = new Uint32Array(0)
        mesh.vertexCount = 0
        mesh.triangleCount = 0
        mesh.vertexToUnique = new Uint32Array(0)
        mesh.uniqueToVertices = []
        for (var u = 0; u < uniqueCount; ++u)
            mesh.uniqueToVertices.push([])
        mesh.edges = new Uint32Array(0)
        mesh.featureEdges = new Uint32Array(0)
        mesh.uvs = new Float32Array(0)
        mesh.faceUVs = []
        computeBounds(mesh)
        return
    }

    var normals = []
    var areas = []
    for (var f = 0; f < faces.length; ++f) {
        normals.push(faceNormal(mesh, f))
        areas.push(faceArea(mesh, f))
    }

    var edgeFaces = buildEdgeFaces(mesh)
    var cornerStart = new Int32Array(faces.length + 1)
    var cornerCount = 0
    for (var fc = 0; fc < faces.length; ++fc) {
        cornerStart[fc] = cornerCount
        cornerCount += faces[fc].length
    }
    var cornerVertex = new Uint32Array(cornerCount)
    for (var fv = 0; fv < faces.length; ++fv) {
        for (var cv = 0; cv < faces[fv].length; ++cv)
            cornerVertex[cornerStart[fv] + cv] = faces[fv][cv]
    }

    var parent = new Int32Array(cornerCount)
    for (var p = 0; p < cornerCount; ++p)
        parent[p] = p
    var smoothCos = Math.cos(SMOOTH_ANGLE * Math.PI / 180)

    function cornerFor(faceIndex, vertex) {
        var face = faces[faceIndex]
        for (var c = 0; c < face.length; ++c) {
            if (face[c] === vertex)
                return cornerStart[faceIndex] + c
        }
        return -1
    }

    for (var key in edgeFaces) {
        var list = edgeFaces[key]
        if (list.length < 2)
            continue
        var pair = key.split(",")
        var a = parseInt(pair[0], 10)
        var b = parseInt(pair[1], 10)
        for (var i = 0; i < list.length; ++i) {
            for (var j = i + 1; j < list.length; ++j) {
                var dotv = normals[list[i]][0] * normals[list[j]][0]
                           + normals[list[i]][1] * normals[list[j]][1]
                           + normals[list[i]][2] * normals[list[j]][2]
                if (dotv < smoothCos)
                    continue
                var a1 = cornerFor(list[i], a)
                var a2 = cornerFor(list[j], a)
                if (a1 >= 0 && a2 >= 0)
                    _unionRoot(parent, a1, a2)
                var b1 = cornerFor(list[i], b)
                var b2 = cornerFor(list[j], b)
                if (b1 >= 0 && b2 >= 0)
                    _unionRoot(parent, b1, b2)
            }
        }
    }

    var accumulated = new Float32Array(cornerCount * 3)
    for (var cf = 0; cf < faces.length; ++cf) {
        var weight = areas[cf]
        var n = normals[cf]
        for (var cc = 0; cc < faces[cf].length; ++cc) {
            var root = _findRoot(parent, cornerStart[cf] + cc)
            accumulated[root * 3] += n[0] * weight
            accumulated[root * 3 + 1] += n[1] * weight
            accumulated[root * 3 + 2] += n[2] * weight
        }
    }

    var cornerUV = []
    if (hasUVs) {
        for (var uvf = 0; uvf < faces.length; ++uvf) {
            for (var uvc = 0; uvc < faces[uvf].length; ++uvc) {
                var uv = faceUVs[uvf][uvc]
                if (!uv || !isFinite(uv[0]) || !isFinite(uv[1])) {
                    hasUVs = false
                    break
                }
                cornerUV.push([uv[0], uv[1]])
            }
            if (!hasUVs)
                break
        }
    }
    if (!hasUVs)
        cornerUV = []

    var rootRender = Object.create(null)
    var rootVertex = Object.create(null)
    var renderPositions = []
    var renderNormals = []
    var renderUVs = []
    var renderToUnique = []
    var uniqueToRender = []
    for (var v0 = 0; v0 < uniqueCount; ++v0)
        uniqueToRender.push([])
    var renderCount = 0
    var cornerRender = new Uint32Array(cornerCount)

    for (var c2 = 0; c2 < cornerCount; ++c2) {
        var root2 = _findRoot(parent, c2)
        var uvKey = ""
        if (hasUVs) {
            var cuv = cornerUV[c2]
            uvKey = "|" + Math.round(cuv[0] * 100000) + ","
                   + Math.round(cuv[1] * 100000)
        }
        var renderKey = String(root2) + uvKey
        if (rootRender[renderKey] === undefined) {
            var vertex = cornerVertex[c2]
            var id = renderCount++
            rootRender[renderKey] = id
            rootVertex[renderKey] = vertex
            renderPositions.push(positions[vertex * 3],
                                 positions[vertex * 3 + 1],
                                 positions[vertex * 3 + 2])
            var nx = accumulated[root2 * 3]
            var ny = accumulated[root2 * 3 + 1]
            var nz = accumulated[root2 * 3 + 2]
            var nl = Math.sqrt(nx * nx + ny * ny + nz * nz)
            if (nl < 1e-12) {
                nx = 0; ny = 1; nz = 0
            } else {
                nx /= nl; ny /= nl; nz /= nl
            }
            renderNormals.push(nx, ny, nz)
            if (hasUVs) {
                var pushUV = cornerUV[c2]
                renderUVs.push(pushUV[0], pushUV[1])
            }
            renderToUnique.push(vertex)
            uniqueToRender[vertex].push(id)
        }
        cornerRender[c2] = rootRender[renderKey]
    }

    var outIndices = []
    for (var fi = 0; fi < faces.length; ++fi) {
        for (var t = 1; t + 1 < faces[fi].length; ++t) {
            outIndices.push(cornerRender[cornerStart[fi]],
                            cornerRender[cornerStart[fi] + t],
                            cornerRender[cornerStart[fi] + t + 1])
        }
    }

    mesh.vertices = new Float32Array(renderPositions)
    mesh.normals = new Float32Array(renderNormals)
    mesh.uvs = hasUVs ? new Float32Array(renderUVs) : new Float32Array(0)
    mesh.indices = new Uint32Array(outIndices)
    mesh.vertexCount = renderCount
    mesh.triangleCount = outIndices.length / 3
    mesh.vertexToUnique = new Uint32Array(renderToUnique)
    mesh.uniqueToVertices = uniqueToRender
    computeEdges(mesh)
    computeBounds(mesh)
}

function _applyTopology(mesh, positions, faces, faceUVs) {
    var filtered = _filterFaces(positions, faces)
    mesh.uniquePositions = new Float32Array(positions)
    mesh.faces = filtered
    if (faceUVs && faceUVs.length === faces.length && filtered.length === faces.length)
        mesh.faceUVs = faceUVs
    else
        mesh.faceUVs = []
    rebuildRenderFromFaces(mesh)
    return mesh
}

function _copyFaces(mesh) {
    var result = []
    for (var i = 0; i < mesh.faces.length; ++i)
        result.push(mesh.faces[i].slice())
    return result
}

function splitEdges(mesh, edgePairs) {
    if (!mesh || !edgePairs || edgePairs.length === 0)
        return null
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var faces = _copyFaces(mesh)
    var seen = Object.create(null)
    var newVertices = []
    var splitCount = 0

    for (var e = 0; e < edgePairs.length; ++e) {
        var a = edgePairs[e][0]
        var b = edgePairs[e][1]
        if (a === b || a < 0 || b < 0 || a * 3 >= positions.length
                || b * 3 >= positions.length)
            continue
        var key = edgeKey(a, b)
        if (seen[key])
            continue
        seen[key] = true

        var used = false
        for (var f = 0; f < faces.length && !used; ++f) {
            var face = faces[f]
            for (var i = 0; i < face.length; ++i) {
                var p0 = face[i]
                var p1 = face[(i + 1) % face.length]
                if ((p0 === a && p1 === b) || (p0 === b && p1 === a)) {
                    used = true
                    break
                }
            }
        }
        if (!used)
            continue

        var mid = positions.length / 3
        positions.push((positions[a * 3] + positions[b * 3]) * 0.5,
                       (positions[a * 3 + 1] + positions[b * 3 + 1]) * 0.5,
                       (positions[a * 3 + 2] + positions[b * 3 + 2]) * 0.5)
        newVertices.push(mid)
        ++splitCount

        var rebuilt = []
        for (var nf = 0; nf < faces.length; ++nf) {
            var current = faces[nf]
            var at = -1
            for (var k = 0; k < current.length; ++k) {
                var q0 = current[k]
                var q1 = current[(k + 1) % current.length]
                if ((q0 === a && q1 === b) || (q0 === b && q1 === a)) {
                    at = k
                    break
                }
            }
            if (at < 0) {
                rebuilt.push(current)
                continue
            }
            var v0 = current[at]
            var v1 = current[(at + 1) % current.length]
            if (current.length === 3) {
                var other = current[(at + 2) % 3]
                rebuilt.push([v0, mid, other])
                rebuilt.push([mid, v1, other])
            } else if (current.length === 4) {
                // Split a quad into a triangle and a quad. The new vertex is
                // inserted on the selected edge; the split diagonal connects
                // it to the opposite corner instead of inventing an arbitrary
                // triangle pair.
                var c = current[(at + 2) % 4]
                var d = current[(at + 3) % 4]
                rebuilt.push([v0, mid, d])
                rebuilt.push([mid, v1, c, d])
            } else {
                // For higher-degree polygons, preserve the polygon and insert
                // the new vertex without introducing a triangulation diagonal.
                var inserted = []
                for (var q = 0; q < current.length; ++q) {
                    inserted.push(current[q])
                    if (q === at)
                        inserted.push(mid)
                }
                rebuilt.push(inserted)
            }
        }
        faces = rebuilt
    }

    if (splitCount === 0)
        return null
    _applyTopology(mesh, positions, faces)
    return { newVertices: newVertices, splitCount: splitCount }
}

function deleteVertices(mesh, vertexIds) {
    if (!mesh || !vertexIds || vertexIds.length === 0)
        return null
    var remove = Object.create(null)
    for (var i = 0; i < vertexIds.length; ++i)
        remove[vertexIds[i]] = true
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var faces = []
    var removedFaces = 0
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = mesh.faces[f]
        var keep = true
        for (var k = 0; k < face.length; ++k) {
            if (remove[face[k]]) {
                keep = false
                break
            }
        }
        if (keep)
            faces.push(face.slice())
        else
            ++removedFaces
    }
    var compacted = _compactTopology(positions, _filterFaces(positions, faces))
    _applyTopology(mesh, compacted.positions, compacted.faces)
    return { removedFaces: removedFaces, removedVertices: Object.keys(remove).length }
}

function deleteFaces(mesh, faceIds) {
    if (!mesh || !faceIds || faceIds.length === 0)
        return null
    var remove = Object.create(null)
    for (var i = 0; i < faceIds.length; ++i)
        remove[faceIds[i]] = true
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var faces = []
    var removed = 0
    for (var f = 0; f < mesh.faces.length; ++f) {
        if (remove[f]) {
            ++removed
            continue
        }
        faces.push(mesh.faces[f].slice())
    }
    if (removed === 0)
        return null
    var compacted = _compactTopology(positions, _filterFaces(positions, faces))
    _applyTopology(mesh, compacted.positions, compacted.faces)
    return { removedFaces: removed }
}

function deleteEdges(mesh, edgePairs) {
    if (!mesh || !edgePairs || edgePairs.length === 0)
        return null
    var removeEdges = Object.create(null)
    for (var i = 0; i < edgePairs.length; ++i)
        removeEdges[edgeKey(edgePairs[i][0], edgePairs[i][1])] = true
    var removeFaces = Object.create(null)
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = mesh.faces[f]
        for (var k = 0; k < face.length; ++k) {
            if (removeEdges[edgeKey(face[k], face[(k + 1) % face.length])]) {
                removeFaces[f] = true
                break
            }
        }
    }
    var ids = Object.keys(removeFaces).map(function(v) { return parseInt(v, 10) })
    if (ids.length === 0)
        return null
    return deleteFaces(mesh, ids)
}

function mergeVertices(mesh, vertexIds) {
    if (!mesh || !vertexIds || vertexIds.length < 2)
        return null
    var selected = []
    var seen = Object.create(null)
    for (var i = 0; i < vertexIds.length; ++i) {
        var id = vertexIds[i]
        if (id >= 0 && id * 3 < mesh.uniquePositions.length && !seen[id]) {
            seen[id] = true
            selected.push(id)
        }
    }
    if (selected.length < 2)
        return null
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var average = [0, 0, 0]
    for (var s = 0; s < selected.length; ++s) {
        var o = selected[s] * 3
        average[0] += positions[o]
        average[1] += positions[o + 1]
        average[2] += positions[o + 2]
    }
    average[0] /= selected.length
    average[1] /= selected.length
    average[2] /= selected.length

    var remove = Object.create(null)
    for (var r = 0; r < selected.length; ++r)
        remove[selected[r]] = true
    var remap = Object.create(null)
    var kept = []
    var cursor = 0
    for (var v = 0; v < positions.length / 3; ++v) {
        if (remove[v])
            continue
        remap[v] = cursor++
        kept.push(positions[v * 3], positions[v * 3 + 1], positions[v * 3 + 2])
    }
    var target = cursor
    kept.push(average[0], average[1], average[2])
    for (var m = 0; m < selected.length; ++m)
        remap[selected[m]] = target

    var faces = []
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = []
        var seenMapped = Object.create(null)
        for (var c = 0; c < mesh.faces[f].length; ++c) {
            var mapped = remap[mesh.faces[f][c]]
            // Collapse repeated corners instead of deleting the whole face.
            // A quad whose edge is collapsed becomes a triangle; the faces
            // adjacent to that edge must survive.
            if (seenMapped[mapped])
                continue
            seenMapped[mapped] = true
            face.push(mapped)
        }
        if (face.length >= 3)
            faces.push(face)
    }
    faces = _filterFaces(kept, faces)
    var removedFaces = mesh.faces.length - faces.length
    if (faces.length === 0)
        return null
    var compacted = _compactTopology(kept, faces)
    var finalTarget = compacted.remap[target]
    if (finalTarget === undefined)
        finalTarget = -1
    _applyTopology(mesh, compacted.positions, compacted.faces)
    return { target: finalTarget, removedFaces: removedFaces,
             mergedVertices: selected.length }
}

function addFace(mesh, vertexIndices, cameraPoint) {
    if (!mesh || !vertexIndices || vertexIndices.length < 3
            || vertexIndices.length > 4)
        return null
    var unique = []
    for (var i = 0; i < vertexIndices.length; ++i) {
        var v = vertexIndices[i]
        if (v < 0 || v * 3 >= mesh.uniquePositions.length || unique.indexOf(v) >= 0)
            return null
        unique.push(v)
    }
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var normal = [0, 0, 0]
    for (var n = 0; n < unique.length; ++n) {
        var a = unique[n] * 3
        var b = unique[(n + 1) % unique.length] * 3
        normal[0] += (positions[a + 1] - positions[b + 1]) * (positions[a + 2] + positions[b + 2])
        normal[1] += (positions[a + 2] - positions[b + 2]) * (positions[a] + positions[b])
        normal[2] += (positions[a] - positions[b]) * (positions[a + 1] + positions[b + 1])
    }
    var nl = Math.sqrt(normal[0] * normal[0] + normal[1] * normal[1]
                       + normal[2] * normal[2])
    if (nl < 1e-12)
        return null
    normal = [normal[0] / nl, normal[1] / nl, normal[2] / nl]
    if (cameraPoint) {
        var center = [0, 0, 0]
        for (var c = 0; c < unique.length; ++c) {
            var co = unique[c] * 3
            center[0] += positions[co]
            center[1] += positions[co + 1]
            center[2] += positions[co + 2]
        }
        center[0] /= unique.length
        center[1] /= unique.length
        center[2] /= unique.length
        if (normal[0] * (cameraPoint[0] - center[0])
                + normal[1] * (cameraPoint[1] - center[1])
                + normal[2] * (cameraPoint[2] - center[2]) < 0) {
            unique.reverse()
            normal = [-normal[0], -normal[1], -normal[2]]
        }
    }
    if (faceAreaForPositions(positions, unique) < 1e-10)
        return null

    var key = unique.slice().sort(function(x, y) { return x - y }).join(",")
    for (var f = 0; f < mesh.faces.length; ++f) {
        var existingFace = mesh.faces[f]
        var existing = existingFace.slice().sort(function(x, y) { return x - y }).join(",")
        if (existing === key)
            return null
        // Do not create a triangle that lies inside an existing quad/n-gon;
        // that would duplicate a face region and produce overlapping topology.
        var inside = true
        for (var u = 0; u < unique.length; ++u) {
            if (existingFace.indexOf(unique[u]) < 0) {
                inside = false
                break
            }
        }
        if (inside)
            return null
    }

    var faces = _copyFaces(mesh)
    faces.push(unique.slice())
    _applyTopology(mesh, positions, faces)
    var addedFace = mesh.faces.length - 1
    return { faceIndex: addedFace, vertices: mesh.faces[addedFace].slice() }
}

function extrudeFaces(mesh, faceIds, distance) {
    if (!mesh || !faceIds || faceIds.length === 0 || !(distance > 0))
        return null
    var selected = Object.create(null)
    for (var i = 0; i < faceIds.length; ++i) {
        if (faceIds[i] >= 0 && faceIds[i] < mesh.faces.length)
            selected[faceIds[i]] = true
    }
    var selectedFaceIndices = Object.keys(selected).map(function(v) { return parseInt(v, 10) })
    if (selectedFaceIndices.length === 0)
        return null

    var direction = [0, 0, 0]
    var firstNormal = null
    for (var n = 0; n < selectedFaceIndices.length; ++n) {
        var fn = faceNormal(mesh, selectedFaceIndices[n])
        if (!firstNormal)
            firstNormal = fn
        direction[0] += fn[0]
        direction[1] += fn[1]
        direction[2] += fn[2]
    }
    var dl = Math.sqrt(direction[0] * direction[0] + direction[1] * direction[1]
                       + direction[2] * direction[2])
    if (dl < 1e-6) {
        direction = firstNormal.slice()
    } else {
        direction = [direction[0] / dl, direction[1] / dl, direction[2] / dl]
    }

    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var selectedVerts = Object.create(null)
    for (var sf = 0; sf < selectedFaceIndices.length; ++sf) {
        var sface = mesh.faces[selectedFaceIndices[sf]]
        for (var sv = 0; sv < sface.length; ++sv)
            selectedVerts[sface[sv]] = true
    }
    var duplicate = Object.create(null)
    for (var vkey in selectedVerts) {
        var v = parseInt(vkey, 10)
        duplicate[v] = positions.length / 3
        positions.push(positions[v * 3] + direction[0] * distance,
                       positions[v * 3 + 1] + direction[1] * distance,
                       positions[v * 3 + 2] + direction[2] * distance)
    }

    var kept = []
    for (var f = 0; f < mesh.faces.length; ++f) {
        if (!selected[f])
            kept.push(mesh.faces[f].slice())
    }
    var topFaces = []
    for (var tf = 0; tf < selectedFaceIndices.length; ++tf) {
        var source = mesh.faces[selectedFaceIndices[tf]]
        var top = []
        for (var tv = 0; tv < source.length; ++tv)
            top.push(duplicate[source[tv]])
        topFaces.push(top)
    }

    var boundary = Object.create(null)
    for (var bf = 0; bf < selectedFaceIndices.length; ++bf) {
        var bfaceIndex = selectedFaceIndices[bf]
        var bface = mesh.faces[bfaceIndex]
        for (var be = 0; be < bface.length; ++be) {
            var ea = bface[be]
            var eb = bface[(be + 1) % bface.length]
            var ek = edgeKey(ea, eb)
            if (!boundary[ek])
                boundary[ek] = []
            boundary[ek].push({ face: bfaceIndex, a: ea, b: eb })
        }
    }

    var sideFaces = []
    for (var key in boundary) {
        if (boundary[key].length !== 1)
            continue
        var entry = boundary[key][0]
        var a = entry.a
        var b = entry.b
        var ap = duplicate[a]
        var bp = duplicate[b]
        var center = faceCenter(mesh, entry.face)
        var edgeMid = [(positions[a * 3] + positions[b * 3]) * 0.5,
                       (positions[a * 3 + 1] + positions[b * 3 + 1]) * 0.5,
                       (positions[a * 3 + 2] + positions[b * 3 + 2]) * 0.5]
        var edgeX = positions[b * 3] - positions[a * 3]
        var edgeY = positions[b * 3 + 1] - positions[a * 3 + 1]
        var edgeZ = positions[b * 3 + 2] - positions[a * 3 + 2]
        var candX = edgeY * direction[2] - edgeZ * direction[1]
        var candY = edgeZ * direction[0] - edgeX * direction[2]
        var candZ = edgeX * direction[1] - edgeY * direction[0]
        var outwardX = edgeMid[0] - center[0]
        var outwardY = edgeMid[1] - center[1]
        var outwardZ = edgeMid[2] - center[2]
        var reverse = (candX * outwardX + candY * outwardY + candZ * outwardZ) < 0
        if (reverse)
            sideFaces.push([b, a, ap, bp])
        else
            sideFaces.push([a, b, bp, ap])
    }

    var newFaces = _filterFaces(positions, kept.concat(topFaces, sideFaces))
    // Face extrusion can orphan interior vertices of the lifted region. Drop
    // them so the saved render mesh and the logical mesh stay in sync.
    var compacted = _compactTopology(positions, newFaces)
    var remappedTopFaces = []
    for (var ti = 0; ti < topFaces.length; ++ti) {
        var remapped = []
        for (var tv2 = 0; tv2 < topFaces[ti].length; ++tv2)
            remapped.push(compacted.remap[topFaces[ti][tv2]])
        remappedTopFaces.push(remapped)
    }
    _applyTopology(mesh, compacted.positions, compacted.faces)
    var newTopIndices = []
    for (var tj = 0; tj < remappedTopFaces.length; ++tj) {
        var wanted = remappedTopFaces[tj].slice().sort(function(x, y) { return x - y }).join(",")
        for (var mi = 0; mi < mesh.faces.length; ++mi) {
            var found = mesh.faces[mi].slice().sort(function(x, y) { return x - y }).join(",")
            if (found === wanted) {
                newTopIndices.push(mi)
                break
            }
        }
    }
    return { newFaces: newTopIndices, direction: direction,
             distance: distance }
}

function extrudeEdges(mesh, edgePairs, distance) {
    if (!mesh || !edgePairs || edgePairs.length === 0 || !(distance > 0))
        return null
    var edges = []
    var seen = Object.create(null)
    for (var i = 0; i < edgePairs.length; ++i) {
        var a = edgePairs[i][0]
        var b = edgePairs[i][1]
        if (a === b || a < 0 || b < 0 || a * 3 >= mesh.uniquePositions.length
                || b * 3 >= mesh.uniquePositions.length)
            continue
        var key = edgeKey(a, b)
        if (!seen[key]) {
            seen[key] = true
            edges.push([a, b])
        }
    }
    if (edges.length === 0)
        return null
    var edgeFaces = buildEdgeFaces(mesh)
    var direction = [0, 0, 0]
    var firstNormal = null
    for (var e = 0; e < edges.length; ++e) {
        var list = edgeFaces[edgeKey(edges[e][0], edges[e][1])] || []
        for (var f = 0; f < list.length; ++f) {
            var fn = faceNormal(mesh, list[f])
            if (!firstNormal)
                firstNormal = fn
            direction[0] += fn[0]
            direction[1] += fn[1]
            direction[2] += fn[2]
        }
    }
    if (!firstNormal)
        firstNormal = [0, 1, 0]
    var dl = Math.sqrt(direction[0] * direction[0] + direction[1] * direction[1]
                       + direction[2] * direction[2])
    if (dl < 1e-6)
        direction = firstNormal.slice()
    else
        direction = [direction[0] / dl, direction[1] / dl, direction[2] / dl]

    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var involved = Object.create(null)
    for (var v = 0; v < edges.length; ++v) {
        involved[edges[v][0]] = true
        involved[edges[v][1]] = true
    }
    var duplicate = Object.create(null)
    for (var vk in involved) {
        var vi = parseInt(vk, 10)
        duplicate[vi] = positions.length / 3
        positions.push(positions[vi * 3] + direction[0] * distance,
                       positions[vi * 3 + 1] + direction[1] * distance,
                       positions[vi * 3 + 2] + direction[2] * distance)
    }
    var faces = _copyFaces(mesh)
    for (var x = 0; x < edges.length; ++x) {
        var ea = edges[x][0]
        var eb = edges[x][1]
        var ap = duplicate[ea]
        var bp = duplicate[eb]
        faces.push([ea, eb, bp, ap])
    }
    _applyTopology(mesh, positions, faces)
    var newPairs = []
    for (var n = 0; n < edges.length; ++n)
        newPairs.push([duplicate[edges[n][0]], duplicate[edges[n][1]]])
    var selected = []
    for (var me = 0; me < mesh.edges.length; me += 2) {
        var ka = edgeKey(mesh.edges[me], mesh.edges[me + 1])
        for (var np = 0; np < newPairs.length; ++np) {
            if (ka === edgeKey(newPairs[np][0], newPairs[np][1])) {
                selected.push(me / 2)
                break
            }
        }
    }
    return { newEdges: selected, direction: direction, distance: distance }
}

// Slice a mesh by an arbitrary plane and return the resulting topology
// without touching the source mesh. `cutPairs` are the edges created where
// the plane crosses the mesh; they are used for both preview and selection.
function _sliceByPlaneData(mesh, origin, normal) {
    if (!mesh || !mesh.faces || !mesh.faces.length || !origin || !normal)
        return null
    var nl = Math.sqrt(normal[0] * normal[0] + normal[1] * normal[1]
                       + normal[2] * normal[2])
    if (nl < 1e-10)
        return null
    var nx = normal[0] / nl
    var ny = normal[1] / nl
    var nz = normal[2] / nl
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var eps = 1e-6
    var distances = new Float32Array(positions.length / 3)
    var planeVertices = Object.create(null)
    for (var i = 0; i < positions.length / 3; ++i) {
        var d = (positions[i * 3] - origin[0]) * nx
                + (positions[i * 3 + 1] - origin[1]) * ny
                + (positions[i * 3 + 2] - origin[2]) * nz
        distances[i] = d
        if (Math.abs(d) <= eps)
            planeVertices[i] = true
    }
    var intersectionCache = Object.create(null)
    var newPoints = Object.create(null)
    function cutPoint(i0, i1) {
        var key = edgeKey(i0, i1)
        if (intersectionCache[key] !== undefined)
            return intersectionCache[key]
        var d0 = distances[i0]
        var d1 = distances[i1]
        var denom = d0 - d1
        if (Math.abs(denom) < 1e-14)
            return -1
        var u = d0 / denom
        var id = positions.length / 3
        positions.push(positions[i0 * 3] + (positions[i1 * 3] - positions[i0 * 3]) * u,
                       positions[i0 * 3 + 1] + (positions[i1 * 3 + 1] - positions[i0 * 3 + 1]) * u,
                       positions[i0 * 3 + 2] + (positions[i1 * 3 + 2] - positions[i0 * 3 + 2]) * u)
        intersectionCache[key] = id
        planeVertices[id] = true
        newPoints[id] = true
        return id
    }
    function clipFace(face, side) {
        var result = []
        var n = face.length
        for (var ci = 0; ci < n; ++ci) {
            var cur = face[ci]
            var next = face[(ci + 1) % n]
            var dc = distances[cur] * side
            var dn = distances[next] * side
            var inCur = dc >= -eps
            var inNext = dn >= -eps
            if (inCur)
                result.push(cur)
            if ((dc > eps && dn < -eps) || (dc < -eps && dn > eps)) {
                var id = cutPoint(cur, next)
                if (id >= 0)
                    result.push(id)
            }
        }
        var dedup = []
        for (var r = 0; r < result.length; ++r) {
            if (dedup.length === 0 || dedup[dedup.length - 1] !== result[r])
                dedup.push(result[r])
        }
        if (dedup.length > 1 && dedup[0] === dedup[dedup.length - 1])
            dedup.pop()
        return dedup
    }

    var newFaces = []
    var splitFaces = 0
    for (var fi = 0; fi < mesh.faces.length; ++fi) {
        var face = mesh.faces[fi]
        var hasPositive = false
        var hasNegative = false
        for (var k = 0; k < face.length; ++k) {
            var fd = distances[face[k]]
            if (fd > eps)
                hasPositive = true
            else if (fd < -eps)
                hasNegative = true
        }
        if (!hasPositive || !hasNegative) {
            newFaces.push(face.slice())
            continue
        }
        ++splitFaces
        var posFace = clipFace(face, 1)
        var negFace = clipFace(face, -1)
        if (posFace.length >= 3 && faceAreaForPositions(positions, posFace) > 1e-10)
            newFaces.push(posFace)
        if (negFace.length >= 3 && faceAreaForPositions(positions, negFace) > 1e-10)
            newFaces.push(negFace)
    }
    if (splitFaces === 0)
        return null
    newFaces = _filterFaces(positions, newFaces)
    if (!newFaces.length)
        return null

    var seenCut = Object.create(null)
    var cutPairs = []
    for (var nf = 0; nf < newFaces.length; ++nf) {
        var outFace = newFaces[nf]
        for (var oe = 0; oe < outFace.length; ++oe) {
            var a = outFace[oe]
            var b = outFace[(oe + 1) % outFace.length]
            if (!planeVertices[a] || !planeVertices[b])
                continue
            if (!newPoints[a] && !newPoints[b])
                continue
            var key = edgeKey(a, b)
            if (seenCut[key])
                continue
            seenCut[key] = true
            cutPairs.push([Math.min(a, b), Math.max(a, b)])
        }
    }
    return {
        positions: positions,
        faces: newFaces,
        splitFaces: splitFaces,
        cutPairs: cutPairs
    }
}

function sliceByPlane(mesh, origin, normal) {
    var data = _sliceByPlaneData(mesh, origin, normal)
    if (!data)
        return null
    _applyTopology(mesh, data.positions, data.faces)
    var lookup = Object.create(null)
    for (var e = 0; e < mesh.edges.length; e += 2)
        lookup[edgeKey(mesh.edges[e], mesh.edges[e + 1])] = e / 2
    var selected = []
    var seen = Object.create(null)
    for (var c = 0; c < data.cutPairs.length; ++c) {
        var index = lookup[edgeKey(data.cutPairs[c][0], data.cutPairs[c][1])]
        if (index !== undefined && !seen[index]) {
            seen[index] = true
            selected.push(index)
        }
    }
    return {
        selectedEdges: selected,
        splitFaces: data.splitFaces,
        cutPairs: data.cutPairs
    }
}

function previewSlice(mesh, origin, normal) {
    var data = _sliceByPlaneData(mesh, origin, normal)
    if (!data)
        return null
    var segments = []
    for (var i = 0; i < data.cutPairs.length; ++i) {
        var a = data.cutPairs[i][0] * 3
        var b = data.cutPairs[i][1] * 3
        segments.push({
            a: [data.positions[a], data.positions[a + 1], data.positions[a + 2]],
            b: [data.positions[b], data.positions[b + 1], data.positions[b + 2]]
        })
    }
    return { segments: segments, splitFaces: data.splitFaces }
}

function loopCut(mesh, edgePair, offset) {
    if (!mesh || !edgePair || edgePair.length < 2)
        return null
    var a = edgePair[0]
    var b = edgePair[1]
    if (a === b || a < 0 || b < 0 || a * 3 >= mesh.uniquePositions.length
            || b * 3 >= mesh.uniquePositions.length)
        return null
    var t = offset === undefined ? 0.5 : Math.max(0.001, Math.min(0.999, offset))
    var pa = [mesh.uniquePositions[a * 3], mesh.uniquePositions[a * 3 + 1],
              mesh.uniquePositions[a * 3 + 2]]
    var pb = [mesh.uniquePositions[b * 3], mesh.uniquePositions[b * 3 + 1],
              mesh.uniquePositions[b * 3 + 2]]
    var dir = [pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]]
    var dl = Math.sqrt(dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2])
    if (dl < 1e-8)
        return null
    dir = [dir[0] / dl, dir[1] / dl, dir[2] / dl]
    var origin = [pa[0] + (pb[0] - pa[0]) * t,
                  pa[1] + (pb[1] - pa[1]) * t,
                  pa[2] + (pb[2] - pa[2]) * t]
    return sliceByPlane(mesh, origin, dir)
}

function previewLoopCut(mesh, edgePair, offset) {
    if (!mesh || !edgePair || edgePair.length < 2)
        return null
    var a = edgePair[0]
    var b = edgePair[1]
    if (a === b || a < 0 || b < 0 || a * 3 >= mesh.uniquePositions.length
            || b * 3 >= mesh.uniquePositions.length)
        return null
    var t = offset === undefined ? 0.5 : Math.max(0.001, Math.min(0.999, offset))
    var pa = [mesh.uniquePositions[a * 3], mesh.uniquePositions[a * 3 + 1],
              mesh.uniquePositions[a * 3 + 2]]
    var pb = [mesh.uniquePositions[b * 3], mesh.uniquePositions[b * 3 + 1],
              mesh.uniquePositions[b * 3 + 2]]
    var dir = [pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]]
    var dl = Math.sqrt(dir[0] * dir[0] + dir[1] * dir[1] + dir[2] * dir[2])
    if (dl < 1e-8)
        return null
    dir = [dir[0] / dl, dir[1] / dl, dir[2] / dl]
    var origin = [pa[0] + (pb[0] - pa[0]) * t,
                  pa[1] + (pb[1] - pa[1]) * t,
                  pa[2] + (pb[2] - pa[2]) * t]
    return previewSlice(mesh, origin, dir)
}

// Insert a quad face loop through the selected edge. The loop starts from the
// two faces adjacent to the seed edge and walks across the opposite edge of
// each quad, producing two quad faces per cut face. Every rung edge is split
// at the same physical ratio as the seed edge.
function _edgeLoopPlan(mesh, seedA, seedB, offset) {
    if (!mesh || !mesh.faces || mesh.faces.length === 0)
        return null
    if (seedA === seedB || seedA < 0 || seedB < 0
            || seedA * 3 >= mesh.uniquePositions.length
            || seedB * 3 >= mesh.uniquePositions.length)
        return null
    var t = Math.max(0.001, Math.min(0.999, offset === undefined ? 0.5 : offset))
    var edgeFaces = Object.create(null)
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = mesh.faces[f]
        for (var e = 0; e < face.length; ++e) {
            var key = edgeKey(face[e], face[(e + 1) % face.length])
            if (!edgeFaces[key])
                edgeFaces[key] = []
            edgeFaces[key].push(f)
        }
    }
    var seedKey = edgeKey(seedA, seedB)
    var seedFaces = edgeFaces[seedKey] || []
    if (seedFaces.length === 0 || seedFaces.length > 2)
        return null
    var positions = mesh.uniquePositions
    var splitMap = Object.create(null)
    var cuts = []
    var segments = []
    var visited = Object.create(null)

    function pointOn(a, b, ratio) {
        return [positions[a * 3] + (positions[b * 3] - positions[a * 3]) * ratio,
                positions[a * 3 + 1] + (positions[b * 3 + 1] - positions[a * 3 + 1]) * ratio,
                positions[a * 3 + 2] + (positions[b * 3 + 2] - positions[a * 3 + 2]) * ratio]
    }
    function addSplit(a, b, ratio) {
        var key = edgeKey(a, b)
        var point = pointOn(a, b, ratio)
        var existing = splitMap[key]
        if (existing) {
            var dx = existing.position[0] - point[0]
            var dy = existing.position[1] - point[1]
            var dz = existing.position[2] - point[2]
            return (dx * dx + dy * dy + dz * dz) < 1e-10
        }
        splitMap[key] = { key: key, a: a, b: b, ratio: ratio, position: point }
        return true
    }

    function walk(startFace, stateA, stateB, stateT) {
        var faceIndex = startFace
        var a = stateA
        var b = stateB
        var ratio = stateT
        var guard = 0
        while (faceIndex >= 0 && guard++ <= mesh.faces.length) {
            if (visited[faceIndex])
                return true
            var face = mesh.faces[faceIndex]
            if (!face || face.length !== 4)
                return false
            var at = -1
            var localT = 0
            for (var i = 0; i < 4; ++i) {
                var v0 = face[i]
                var v1 = face[(i + 1) % 4]
                if (v0 === a && v1 === b) {
                    at = i
                    localT = ratio
                    break
                }
                if (v0 === b && v1 === a) {
                    at = i
                    localT = 1 - ratio
                    break
                }
            }
            if (at < 0 || localT <= 0.0001 || localT >= 0.9999)
                return false
            if (!addSplit(a, b, ratio))
                return false
            var v0f = face[at]
            var v1f = face[(at + 1) % 4]
            var v2f = face[(at + 2) % 4]
            var v3f = face[(at + 3) % 4]
            // The opposite split point is at the same distance from v3 as
            // the entry point is from v0. This keeps every cut segment
            // parallel across the loop.
            if (!addSplit(v3f, v2f, localT))
                return false
            visited[faceIndex] = true
            var p = pointOn(v0f, v1f, localT)
            var q = pointOn(v3f, v2f, localT)
            cuts.push({ faceIndex: faceIndex, at: at, localT: localT,
                        p: p, q: q })
            segments.push({ a: p, b: q })
            var nextFaces = edgeFaces[edgeKey(v2f, v3f)] || []
            var nextFace = -1
            for (var nf = 0; nf < nextFaces.length; ++nf) {
                if (nextFaces[nf] !== faceIndex) {
                    nextFace = nextFaces[nf]
                    break
                }
            }
            if (nextFace < 0)
                return true
            if (nextFaces.length > 2)
                return false
            if (!visited[nextFace] && (!mesh.faces[nextFace] || mesh.faces[nextFace].length !== 4))
                return false
            faceIndex = nextFace
            a = v3f
            b = v2f
            ratio = localT
        }
        return true
    }

    // The two sides of the seed edge walk in opposite directions around the
    // same face ring. Both use the seed's A->B ratio as the canonical start.
    for (var sf = 0; sf < seedFaces.length; ++sf) {
        if (!walk(seedFaces[sf], seedA, seedB, t))
            return null
    }
    if (cuts.length === 0)
        return null
    return { cuts: cuts, splitMap: splitMap, segments: segments,
             seedA: seedA, seedB: seedB, offset: t }
}

function previewEdgeLoopCut(mesh, seedA, seedB, offset) {
    var plan = _edgeLoopPlan(mesh, seedA, seedB, offset)
    if (!plan)
        return null
    return { segments: plan.segments, cutFaces: plan.cuts.length }
}

function loopCutEdgeLoop(mesh, seedA, seedB, offset) {
    var plan = _edgeLoopPlan(mesh, seedA, seedB, offset)
    if (!plan)
        return null
    var positions = Array.prototype.slice.call(mesh.uniquePositions)
    var splitIndices = Object.create(null)
    for (var key in plan.splitMap) {
        var entry = plan.splitMap[key]
        splitIndices[key] = positions.length / 3
        positions.push(entry.position[0], entry.position[1], entry.position[2])
    }
    var cutByFace = Object.create(null)
    for (var c = 0; c < plan.cuts.length; ++c)
        cutByFace[plan.cuts[c].faceIndex] = plan.cuts[c]
    var oldFaceCount = mesh.faces.length
    var faces = []
    var cutPairs = []
    for (var f = 0; f < mesh.faces.length; ++f) {
        var cut = cutByFace[f]
        if (!cut) {
            faces.push(mesh.faces[f].slice())
            continue
        }
        var face = mesh.faces[f]
        var v0 = face[cut.at]
        var v1 = face[(cut.at + 1) % 4]
        var v2 = face[(cut.at + 2) % 4]
        var v3 = face[(cut.at + 3) % 4]
        var p = splitIndices[edgeKey(v0, v1)]
        var q = splitIndices[edgeKey(v3, v2)]
        if (p === undefined || q === undefined)
            return null
        faces.push([v0, p, q, v3])
        faces.push([p, v1, v2, q])
        cutPairs.push([p, q])
    }
    _applyTopology(mesh, positions, faces)
    var selected = []
    for (var cp = 0; cp < cutPairs.length; ++cp) {
        var wanted = edgeKey(cutPairs[cp][0], cutPairs[cp][1])
        for (var e = 0; e < mesh.edges.length; e += 2) {
            if (edgeKey(mesh.edges[e], mesh.edges[e + 1]) === wanted) {
                selected.push(e / 2)
                break
            }
        }
    }
    return { selectedEdges: selected, cutFaces: plan.cuts.length,
             faceDelta: mesh.faces.length - oldFaceCount,
             splitEdges: Object.keys(plan.splitMap).length }
}

// Cut every polygon whose projected boundary crosses a screen-space polyline.
// The stroke is interpreted as a view-aligned cutting surface, so both front
// and back faces can be cut in one gesture. Exactly two boundary crossings are
// required per face; that keeps the result free of T-junctions.
function polylineSelfIntersects(screenPoints) {
    if (!screenPoints || screenPoints.length < 4)
        return false
    var points = []
    for (var i = 0; i < screenPoints.length; ++i) {
        var p = screenPoints[i]
        if (!p || !isFinite(p.x) || !isFinite(p.y))
            continue
        if (points.length === 0
                || Math.abs(points[points.length - 1].x - p.x) > 0.01
                || Math.abs(points[points.length - 1].y - p.y) > 0.01)
            points.push({ x: p.x, y: p.y })
    }
    if (points.length < 4)
        return false
    function cross(o, a, b) {
        return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
    }
    for (var a = 0; a + 1 < points.length; ++a) {
        for (var b = a + 2; b + 1 < points.length; ++b) {
            if (a === 0 && b + 1 === points.length)
                continue
            var p1 = points[a], p2 = points[a + 1]
            var p3 = points[b], p4 = points[b + 1]
            var d1 = cross(p3, p4, p1)
            var d2 = cross(p3, p4, p2)
            var d3 = cross(p1, p2, p3)
            var d4 = cross(p1, p2, p4)
            if (((d1 > 1e-9 && d2 < -1e-9) || (d1 < -1e-9 && d2 > 1e-9))
                    && ((d3 > 1e-9 && d4 < -1e-9) || (d3 < -1e-9 && d4 > 1e-9)))
                return true
        }
    }
    return false
}

function freeformCut(mesh, screenPoints, projectLocal) {
    if (!mesh || !mesh.faces || mesh.faces.length === 0
            || !screenPoints || screenPoints.length < 2 || !projectLocal)
        return null
    var points = []
    for (var sp = 0; sp < screenPoints.length; ++sp) {
        var p = screenPoints[sp]
        if (!p || !isFinite(p.x) || !isFinite(p.y))
            continue
        if (points.length === 0
                || Math.abs(points[points.length - 1].x - p.x) > 0.5
                || Math.abs(points[points.length - 1].y - p.y) > 0.5)
            points.push({ x: p.x, y: p.y })
    }
    if (points.length < 2)
        return null
    // Extend the ends slightly so a stroke that starts/ends just inside a
    // polygon still crosses its boundary. This is a screen-space extension;
    // the visible stroke itself remains exactly where the user drew it.
    var first = points[0]
    var second = points[1]
    var last = points[points.length - 1]
    var prev = points[points.length - 2]
    var e0x = first.x - second.x
    var e0y = first.y - second.y
    var e0l = Math.sqrt(e0x * e0x + e0y * e0y)
    var e1x = last.x - prev.x
    var e1y = last.y - prev.y
    var e1l = Math.sqrt(e1x * e1x + e1y * e1y)
    if (e0l > 1e-6 && e1l > 1e-6) {
        // Replace the endpoints instead of keeping the original joints: a
        // boundary edge exactly at a stroke endpoint is otherwise missed by
        // the strict segment-intersection test.
        var extended = [{ x: first.x + e0x / e0l * 24,
                          y: first.y + e0y / e0l * 24 }]
        for (var ep = 1; ep + 1 < points.length; ++ep)
            extended.push(points[ep])
        extended.push({ x: last.x + e1x / e1l * 24,
                        y: last.y + e1y / e1l * 24 })
        points = extended
    }
    function cross(o, a, b) {
        return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
    }
    function segmentHit(a, b, c, d) {
        var d1 = cross(c, d, a)
        var d2 = cross(c, d, b)
        var d3 = cross(a, b, c)
        var d4 = cross(a, b, d)
        if (((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0))
                && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0))) {
            var denom = (b.x - a.x) * (d.y - c.y) - (b.y - a.y) * (d.x - c.x)
            if (Math.abs(denom) < 1e-10)
                return null
            var t = ((c.x - a.x) * (d.y - c.y) - (c.y - a.y) * (d.x - c.x)) / denom
            return t
        }
        return null
    }
    var positions = mesh.uniquePositions
    var projected = []
    for (var v = 0; v < positions.length / 3; ++v) {
        var screen = projectLocal([positions[v * 3], positions[v * 3 + 1],
                                   positions[v * 3 + 2]])
        projected.push(screen && isFinite(screen.x) && isFinite(screen.y)
                       ? screen : null)
    }
    var splitMap = Object.create(null)
    var splitEdges = []
    for (var e = 0; e < mesh.edges.length; e += 2) {
        var a = mesh.edges[e]
        var b = mesh.edges[e + 1]
        var sa = projected[a]
        var sb = projected[b]
        if (!sa || !sb)
            continue
        var best = null
        for (var q = 0; q + 1 < points.length; ++q) {
            var t = segmentHit(sa, sb, points[q], points[q + 1])
            if (t !== null && t >= 0.0001 && t <= 0.9999) {
                best = t
                break
            }
        }
        if (best === null)
            continue
        var key = edgeKey(a, b)
        if (splitMap[key])
            continue
        splitMap[key] = {
            a: a, b: b, t: best, index: -1,
            position: [positions[a * 3] + (positions[b * 3] - positions[a * 3]) * best,
                       positions[a * 3 + 1] + (positions[b * 3 + 1] - positions[a * 3 + 1]) * best,
                       positions[a * 3 + 2] + (positions[b * 3 + 2] - positions[a * 3 + 2]) * best]
        }
        splitEdges.push(key)
    }
    if (splitEdges.length === 0)
        return null
    var newPositions = Array.prototype.slice.call(positions)
    for (var sk = 0; sk < splitEdges.length; ++sk) {
        var entry = splitMap[splitEdges[sk]]
        entry.index = newPositions.length / 3
        newPositions.push(entry.position[0], entry.position[1], entry.position[2])
    }
    var faces = []
    var cutPairs = []
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = mesh.faces[f]
        var expanded = []
        var found = []
        for (var i = 0; i < face.length; ++i) {
            var va = face[i]
            expanded.push(va)
            var vb = face[(i + 1) % face.length]
            var hit = splitMap[edgeKey(va, vb)]
            if (hit) {
                expanded.push(hit.index)
                found.push(hit.index)
            }
        }
        if (found.length === 0) {
            faces.push(face.slice())
            continue
        }
        if (found.length !== 2) {
            // A stroke endpoint inside a face would leave a T-junction; reject
            // the whole cut rather than modifying only part of the ring.
            return null
        }
        var i1 = expanded.indexOf(found[0])
        var i2 = expanded.indexOf(found[1])
        if (i1 > i2) {
            var tmp = i1; i1 = i2; i2 = tmp
        }
        var first = expanded.slice(i1, i2 + 1)
        var second = expanded.slice(i2).concat(expanded.slice(0, i1 + 1))
        if (first.length >= 3)
            faces.push(first)
        if (second.length >= 3)
            faces.push(second)
        cutPairs.push([found[0], found[1]])
    }
    if (cutPairs.length === 0)
        return null
    _applyTopology(mesh, newPositions, faces)
    var selected = []
    for (var cp = 0; cp < cutPairs.length; ++cp) {
        var wanted = edgeKey(cutPairs[cp][0], cutPairs[cp][1])
        for (var me = 0; me < mesh.edges.length; me += 2) {
            if (edgeKey(mesh.edges[me], mesh.edges[me + 1]) === wanted) {
                selected.push(me / 2)
                break
            }
        }
    }
    return { selectedEdges: selected, cutFaces: cutPairs.length,
             splitEdges: splitEdges.length, cutPairs: cutPairs }
}

function faceAreaForPositions(positions, face) {
    if (!face || face.length < 3)
        return 0
    var area = 0
    var ai = face[0] * 3
    for (var i = 1; i + 1 < face.length; ++i) {
        var bi = face[i] * 3
        var ci = face[i + 1] * 3
        var ax = positions[bi] - positions[ai]
        var ay = positions[bi + 1] - positions[ai + 1]
        var az = positions[bi + 2] - positions[ai + 2]
        var bx = positions[ci] - positions[ai]
        var by = positions[ci + 1] - positions[ai + 1]
        var bz = positions[ci + 2] - positions[ai + 2]
        var nx = ay * bz - az * by
        var ny = az * bx - ax * bz
        var nz = ax * by - ay * bx
        area += Math.sqrt(nx * nx + ny * ny + nz * nz) * 0.5
    }
    return area
}

// Returns the nearest polygon face to a point in object-local space. Used by
// the viewport after Quick3D gives us an exact hit position. Polygons are
// tested as a triangle fan against the hit point.
function faceAtPoint(mesh, point) {
    if (!mesh || !mesh.faces)
        return -1
    var best = -1
    var bestDistance = 1e9
    var p = mesh.uniquePositions
    for (var f = 0; f < mesh.faces.length; ++f) {
        var face = mesh.faces[f]
        if (!face || face.length < 3)
            continue
        var ai0 = face[0] * 3
        var ax = p[ai0], ay = p[ai0 + 1], az = p[ai0 + 2]
        for (var t = 1; t + 1 < face.length; ++t) {
            var bi0 = face[t] * 3
            var ci0 = face[t + 1] * 3
            var bx = p[bi0], by = p[bi0 + 1], bz = p[bi0 + 2]
            var cx = p[ci0], cy = p[ci0 + 1], cz = p[ci0 + 2]
            var v0x = bx - ax, v0y = by - ay, v0z = bz - az
            var v1x = cx - ax, v1y = cy - ay, v1z = cz - az
            var v2x = point[0] - ax, v2y = point[1] - ay, v2z = point[2] - az
            var d00 = v0x * v0x + v0y * v0y + v0z * v0z
            var d01 = v0x * v1x + v0y * v1y + v0z * v1z
            var d11 = v1x * v1x + v1y * v1y + v1z * v1z
            var d20 = v2x * v0x + v2y * v0y + v2z * v0z
            var d21 = v2x * v1x + v2y * v1y + v2z * v1z
            var denom = d00 * d11 - d01 * d01
            if (Math.abs(denom) < 1e-14)
                continue
            var v = (d11 * d20 - d01 * d21) / denom
            var w = (d00 * d21 - d01 * d20) / denom
            var u = 1 - v - w
            if (u >= -1e-4 && v >= -1e-4 && w >= -1e-4) {
                var nx = v0y * v1z - v0z * v1y
                var ny = v0z * v1x - v0x * v1z
                var nz = v0x * v1y - v0y * v1x
                var nl = Math.sqrt(nx * nx + ny * ny + nz * nz)
                var dist = nl < 1e-12 ? 1e9
                           : Math.abs((point[0] - ax) * nx + (point[1] - ay) * ny
                                      + (point[2] - az) * nz) / nl
                if (dist < bestDistance) {
                    bestDistance = dist
                    best = f
                }
            }
        }
    }
    return best
}

// ---------------------------------------------------------------------------
// Render buffers

function texturedTriangleVertexData(mesh, positions, normals, uvPositions, uvNormals) {
    var srcPos = positions || mesh.vertices
    var srcNormals = normals || mesh.normals
    var uvPos = uvPositions || srcPos
    var uvNorm = uvNormals || srcNormals
    var count = mesh.vertexCount
    var importedUVs = mesh.uvs && mesh.uvs.length === count * 2 ? mesh.uvs : null
    var bounds = positionsBounds(uvPos)
    var out = new Float32Array(count * 8)
    var min = bounds.min
    var max = bounds.max
    var range = [Math.max(1e-8, max[0] - min[0]),
                 Math.max(1e-8, max[1] - min[1]),
                 Math.max(1e-8, max[2] - min[2])]
    for (var i = 0; i < count; ++i) {
        var o = i * 8
        var o3 = i * 3
        var x = srcPos[o3], y = srcPos[o3 + 1], z = srcPos[o3 + 2]
        var ux = uvPos[o3], uy = uvPos[o3 + 1], uz = uvPos[o3 + 2]
        var nx = Math.abs(uvNorm[o3])
        var ny = Math.abs(uvNorm[o3 + 1])
        var nz = Math.abs(uvNorm[o3 + 2])
        var uAxis, vAxis
        if (nx >= ny && nx >= nz) {
            uAxis = 2; vAxis = 1
        } else if (ny >= nx && ny >= nz) {
            uAxis = 0; vAxis = 2
        } else {
            uAxis = 0; vAxis = 1
        }
        var pos = [ux, uy, uz]
        out[o] = x
        out[o + 1] = y
        out[o + 2] = z
        out[o + 3] = srcNormals[o3]
        out[o + 4] = srcNormals[o3 + 1]
        out[o + 5] = srcNormals[o3 + 2]
        out[o + 6] = importedUVs ? importedUVs[i * 2]
                                 : (pos[uAxis] - min[uAxis]) / range[uAxis]
        out[o + 7] = importedUVs ? importedUVs[i * 2 + 1]
                                 : (pos[vAxis] - min[vAxis]) / range[vAxis]
    }
    return out
}

function triangleVertexData(mesh, positions, normals) {
    var srcPos = positions || mesh.vertices
    var srcNormals = normals || mesh.normals
    var count = mesh.vertexCount
    var out = new Float32Array(count * 6)
    for (var i = 0; i < count; ++i) {
        var o = i * 6
        out[o] = srcPos[i * 3]
        out[o + 1] = srcPos[i * 3 + 1]
        out[o + 2] = srcPos[i * 3 + 2]
        out[o + 3] = srcNormals[i * 3]
        out[o + 4] = srcNormals[i * 3 + 1]
        out[o + 5] = srcNormals[i * 3 + 2]
    }
    return out
}

function wireVertexData(mesh, uniquePositions) {
    var positions = uniquePositions || mesh.uniquePositions
    var count = positions.length / 3
    var out = new Float32Array(count * 7)
    for (var i = 0; i < count; ++i) {
        var o = i * 7
        out[o] = positions[i * 3]
        out[o + 1] = positions[i * 3 + 1]
        out[o + 2] = positions[i * 3 + 2]
        out[o + 3] = 1
        out[o + 4] = 1
        out[o + 5] = 1
        out[o + 6] = 1
    }
    return out
}

function lineData(positions, colors, indices) {
    var count = positions.length / 3
    var out = new Float32Array(count * 7)
    for (var i = 0; i < count; ++i) {
        var o = i * 7
        out[o] = positions[i * 3]
        out[o + 1] = positions[i * 3 + 1]
        out[o + 2] = positions[i * 3 + 2]
        if (colors) {
            out[o + 3] = colors[i * 4]
            out[o + 4] = colors[i * 4 + 1]
            out[o + 5] = colors[i * 4 + 2]
            out[o + 6] = colors[i * 4 + 3]
        } else {
            out[o + 3] = 1
            out[o + 4] = 1
            out[o + 5] = 1
            out[o + 6] = 1
        }
    }
    return out
}

function boundsMin3(bounds) {
    return Qt.vector3d(bounds.min[0], bounds.min[1], bounds.min[2])
}

function boundsMax3(bounds) {
    return Qt.vector3d(bounds.max[0], bounds.max[1], bounds.max[2])
}

// ---------------------------------------------------------------------------
// Primitive builders

function buildBox(w, h, d) {
    var hx = w * 0.5, hy = h * 0.5, hz = d * 0.5
    var faces = [
        { u: [0, 0, -hz], v: [0, hy, 0], c: [hx, 0, 0] },
        { u: [0, 0, hz], v: [0, hy, 0], c: [-hx, 0, 0] },
        { u: [0, 0, hz], v: [hx, 0, 0], c: [0, hy, 0] },
        { u: [hx, 0, 0], v: [0, 0, hz], c: [0, -hy, 0] },
        { u: [hx, 0, 0], v: [0, hy, 0], c: [0, 0, hz] },
        { u: [-hx, 0, 0], v: [0, hy, 0], c: [0, 0, -hz] }
    ]
    var positions = []
    var indices = []
    for (var f = 0; f < faces.length; ++f) {
        var face = faces[f]
        var base = positions.length / 3
        var p0 = M.sub(M.sub(face.c, face.u), face.v)
        var p1 = M.sub(M.add(face.c, face.u), face.v)
        var p2 = M.add(M.add(face.c, face.u), face.v)
        var p3 = M.add(M.sub(face.c, face.u), face.v)
        positions.push(p0[0], p0[1], p0[2], p1[0], p1[1], p1[2],
                       p2[0], p2[1], p2[2], p3[0], p3[1], p3[2])
        indices.push(base, base + 1, base + 2, base, base + 2, base + 3)
    }
    return makeMesh(positions, indices, 6)
}

function buildSphere(radius, rings, segments) {
    rings = Math.max(3, rings || 16)
    segments = Math.max(3, segments || 24)
    var positions = []
    var indices = []
    for (var i = 0; i <= rings; ++i) {
        var theta = Math.PI * i / rings
        var st = Math.sin(theta), ct = Math.cos(theta)
        for (var j = 0; j <= segments; ++j) {
            var phi = Math.PI * 2 * j / segments
            positions.push(radius * st * Math.cos(phi), radius * ct,
                           radius * st * Math.sin(phi))
        }
    }
    var row = segments + 1
    for (var r = 0; r < rings; ++r) {
        for (var s = 0; s < segments; ++s) {
            var a = r * row + s
            var b = a + 1
            var c = (r + 1) * row + s
            var d = c + 1
            indices.push(a, b, d, a, d, c)
        }
    }
    return makeMesh(positions, indices, rings * segments)
}

function buildCylinder(radius, height, segments) {
    segments = Math.max(3, segments || 24)
    var hy = height * 0.5
    var positions = []
    var indices = []
    var row = segments + 1
    // Sides (seam duplicates keep smooth normals clean).
    for (var j = 0; j <= segments; ++j) {
        var phi = Math.PI * 2 * j / segments
        var x = radius * Math.cos(phi)
        var z = radius * Math.sin(phi)
        positions.push(x, -hy, z)
        positions.push(x, hy, z)
    }
    for (var s = 0; s < segments; ++s) {
        var b0 = s * 2
        var t0 = b0 + 1
        var b1 = b0 + 2
        var t1 = b0 + 3
        indices.push(b0, t0, t1, b0, t1, b1)
    }
    // Caps use their own vertices so the shading remains crisp.
    function addCap(y, upward) {
        var center = positions.length / 3
        positions.push(0, y, 0)
        var ringStart = positions.length / 3
        for (var j = 0; j <= segments; ++j) {
            var phi = Math.PI * 2 * j / segments
            positions.push(radius * Math.cos(phi), y, radius * Math.sin(phi))
        }
        for (var j2 = 0; j2 < segments; ++j2) {
            if (upward)
                indices.push(center, ringStart + j2 + 1, ringStart + j2)
            else
                indices.push(center, ringStart + j2, ringStart + j2 + 1)
        }
    }
    addCap(hy, true)
    addCap(-hy, false)
    return makeMesh(positions, indices, segments)
}

function buildCone(radius, height, segments) {
    segments = Math.max(3, segments || 24)
    var hy = height * 0.5
    var positions = []
    var indices = []
    var baseStart = 0
    for (var j = 0; j <= segments; ++j) {
        var phi = Math.PI * 2 * j / segments
        positions.push(radius * Math.cos(phi), -hy, radius * Math.sin(phi))
    }
    var apex = positions.length / 3
    positions.push(0, hy, 0)
    for (var s = 0; s < segments; ++s)
        indices.push(baseStart + s, apex, baseStart + s + 1)

    // Base cap.
    var center = positions.length / 3
    positions.push(0, -hy, 0)
    var capStart = positions.length / 3
    for (var k = 0; k <= segments; ++k) {
        var phi2 = Math.PI * 2 * k / segments
        positions.push(radius * Math.cos(phi2), -hy, radius * Math.sin(phi2))
    }
    for (var k2 = 0; k2 < segments; ++k2)
        indices.push(center, capStart + k2, capStart + k2 + 1)
    return makeMesh(positions, indices, 0)
}

function buildTorus(majorRadius, minorRadius, majorSegments, minorSegments) {
    majorSegments = Math.max(8, majorSegments || 32)
    minorSegments = Math.max(5, minorSegments || 12)
    var positions = []
    var indices = []
    for (var i = 0; i <= majorSegments; ++i) {
        var u = Math.PI * 2 * i / majorSegments
        var cu = Math.cos(u), su = Math.sin(u)
        for (var j = 0; j <= minorSegments; ++j) {
            var v = Math.PI * 2 * j / minorSegments
            var cv = Math.cos(v), sv = Math.sin(v)
            var r = majorRadius + minorRadius * cv
            positions.push(r * cu, minorRadius * sv, r * su)
        }
    }
    var row = minorSegments + 1
    for (var a = 0; a < majorSegments; ++a) {
        for (var b = 0; b < minorSegments; ++b) {
            var i0 = a * row + b
            var i1 = i0 + 1
            var i2 = (a + 1) * row + b
            var i3 = i2 + 1
            indices.push(i0, i2, i1, i1, i2, i3)
        }
    }
    return makeMesh(positions, indices, majorSegments * minorSegments)
}

function buildPlane(size, divisions) {
    size = size || 1
    divisions = Math.max(1, divisions || 1)
    var positions = []
    var indices = []
    var half = size * 0.5
    var cols = divisions + 1
    for (var z = 0; z <= divisions; ++z) {
        for (var x = 0; x <= divisions; ++x) {
            positions.push(-half + size * x / divisions, 0,
                           -half + size * z / divisions)
        }
    }
    for (var iz = 0; iz < divisions; ++iz) {
        for (var ix = 0; ix < divisions; ++ix) {
            var a = iz * cols + ix
            var b = (iz + 1) * cols + ix
            var c = b + 1
            var d = a + 1
            indices.push(a, b, c, a, c, d)
        }
    }
    return makeMesh(positions, indices, divisions * divisions)
}

function buildRoundedBox(w, h, d, radius, segments) {
    radius = Math.max(0.0001, Math.min(radius === undefined ? 0.08 : radius,
                                         Math.min(w, h, d) * 0.49))
    segments = Math.max(2, Math.min(10, segments || 4))
    var half = [w * 0.5, h * 0.5, d * 0.5]
    var faces = [
        { u: [0, 0, -1], v: [0, 1, 0], c: [1, 0, 0] },
        { u: [0, 0, 1], v: [0, 1, 0], c: [-1, 0, 0] },
        { u: [0, 0, 1], v: [1, 0, 0], c: [0, 1, 0] },
        { u: [1, 0, 0], v: [0, 0, 1], c: [0, -1, 0] },
        { u: [1, 0, 0], v: [0, 1, 0], c: [0, 0, 1] },
        { u: [-1, 0, 0], v: [0, 1, 0], c: [0, 0, -1] }
    ]
    var positions = []
    var indices = []
    for (var f = 0; f < faces.length; ++f) {
        var face = faces[f]
        var center = [face.c[0] * half[0], face.c[1] * half[1], face.c[2] * half[2]]
        var uAxis = [face.u[0] * half[0], face.u[1] * half[1], face.u[2] * half[2]]
        var vAxis = [face.v[0] * half[0], face.v[1] * half[1], face.v[2] * half[2]]
        var base = positions.length / 3
        for (var iv = 0; iv <= segments; ++iv) {
            for (var iu = 0; iu <= segments; ++iu) {
                var fu = -1 + 2 * iu / segments
                var fv = -1 + 2 * iv / segments
                var raw = [
                    center[0] + uAxis[0] * fu + vAxis[0] * fv,
                    center[1] + uAxis[1] * fu + vAxis[1] * fv,
                    center[2] + uAxis[2] * fu + vAxis[2] * fv
                ]
                var rounded = roundBoxPoint(raw, half, radius)
                positions.push(rounded[0], rounded[1], rounded[2])
            }
        }
        var cols = segments + 1
        for (var iz = 0; iz < segments; ++iz) {
            for (var ix = 0; ix < segments; ++ix) {
                var a = base + iz * cols + ix
                var b = a + 1
                var c = base + (iz + 1) * cols + ix
                var d = c + 1
                // The face bases are chosen with cross(u, v) pointing outwards.
                indices.push(a, b, d, a, d, c)
            }
        }
    }
    return makeMesh(positions, indices, 6 * segments * segments)
}

function roundBoxPoint(p, half, radius) {
    var inner = [half[0] - radius, half[1] - radius, half[2] - radius]
    var q = [
        M.clamp(p[0], -inner[0], inner[0]),
        M.clamp(p[1], -inner[1], inner[1]),
        M.clamp(p[2], -inner[2], inner[2])
    ]
    var delta = [p[0] - q[0], p[1] - q[1], p[2] - q[2]]
    var l = M.length(delta)
    if (l < 1e-9)
        return p
    var dir = [delta[0] / l, delta[1] / l, delta[2] / l]
    return [q[0] + dir[0] * radius, q[1] + dir[1] * radius, q[2] + dir[2] * radius]
}

// A chest-lid shell: local origin is the back hinge, +Z is forward, +Y up.
function buildBarrelLid(width, depth, height, segments) {
    segments = Math.max(6, segments || 16)
    var hx = width * 0.5
    var positions = []
    var indices = []

    // Curved outer shell (two rows along X for better shape editing).
    var xs = [-hx, 0, hx]
    var row = segments + 1
    for (var xi = 0; xi < xs.length; ++xi) {
        var base = positions.length / 3
        for (var i = 0; i <= segments; ++i) {
            var t = Math.PI * i / segments
            var z = depth * 0.5 * (1 - Math.cos(t))
            var y = height * Math.sin(t)
            positions.push(xs[xi], y, z)
        }
        if (xi > 0) {
            var prev = base - row
            for (var j = 0; j < segments; ++j) {
                var a = prev + j
                var b = prev + j + 1
                var c = base + j
                var d = base + j + 1
                // Outward normal points up/out from the arch.
                indices.push(a, b, d, a, d, c)
            }
        }
    }

    // Flat underside.
    var under = positions.length / 3
    var corners = [[-hx, 0, 0], [hx, 0, 0], [hx, 0, depth], [-hx, 0, depth]]
    for (var ci = 0; ci < 4; ++ci)
        positions.push(corners[ci][0], corners[ci][1], corners[ci][2])
    indices.push(under, under + 1, under + 2, under, under + 2, under + 3)

    // End caps, each built from an arc and a fan.
    for (var side = 0; side < 2; ++side) {
        var sx = side === 0 ? -hx : hx
        var center = positions.length / 3
        positions.push(sx, 0, depth * 0.5)
        var arcStart = positions.length / 3
        for (var s = 0; s <= segments; ++s) {
            var ts = Math.PI * s / segments
            positions.push(sx, height * Math.sin(ts),
                           depth * 0.5 * (1 - Math.cos(ts)))
        }
        for (var s2 = 0; s2 < segments; ++s2) {
            if (side === 0)
                indices.push(center, arcStart + s2 + 1, arcStart + s2)
            else
                indices.push(center, arcStart + s2, arcStart + s2 + 1)
        }
    }

    return makeMesh(positions, indices, 2 * segments + 1)
}

// Two glowing eyes combined into one mesh.
function buildEyePair(radius, separation, z) {
    var positions = []
    var indices = []
    var rings = 12, segments = 16
    for (var side = 0; side < 2; ++side) {
        var cx = (side === 0 ? -1 : 1) * separation
        var base = positions.length / 3
        for (var i = 0; i <= rings; ++i) {
            var theta = Math.PI * i / rings
            for (var j = 0; j <= segments; ++j) {
                var phi = Math.PI * 2 * j / segments
                positions.push(cx + radius * Math.sin(theta) * Math.cos(phi),
                               radius * Math.cos(theta),
                               z + radius * Math.sin(theta) * Math.sin(phi))
            }
        }
        var row = segments + 1
        for (var r = 0; r < rings; ++r) {
            for (var s = 0; s < segments; ++s) {
                var a = base + r * row + s
                var b = a + 1
                var c = base + (r + 1) * row + s
                var d = c + 1
                indices.push(a, b, d, a, d, c)
            }
        }
    }
    return makeMesh(positions, indices, 2 * rings * segments)
}

function create(kind, options) {
    options = options || {}
    var mesh = null
    if (kind === "box")
        mesh = buildBox(options.width || 1, options.height || 1, options.depth || 1)
    else if (kind === "sphere")
        mesh = buildSphere(options.radius || 0.5, 18, 28)
    else if (kind === "cylinder")
        mesh = buildCylinder(options.radius || 0.5, options.height || 1, 28)
    else if (kind === "cone")
        mesh = buildCone(options.radius || 0.5, options.height || 1, 28)
    else if (kind === "torus")
        mesh = buildTorus(options.radius || 0.5, options.minorRadius || 0.16, 36, 14)
    else if (kind === "plane")
        mesh = buildPlane(options.size || 2, options.divisions || 1)
    else if (kind === "roundedBox")
        mesh = buildRoundedBox(options.width || 1, options.height || 1, options.depth || 1,
                               options.radius === undefined ? 0.1 : options.radius,
                               options.segments || 4)
    else if (kind === "barrelLid")
        mesh = buildBarrelLid(options.width || 2, options.depth || 1.4,
                              options.height || 0.7, options.segments || 20)
    else if (kind === "eyePair")
        mesh = buildEyePair(options.radius || 0.16, options.separation || 0.38,
                            options.z || 0)
    else if (kind === "toothStrip")
        mesh = buildToothStrip(options.width || 1.8, options.count || 8,
                               options.toothHeight || 0.16, options.depth || 0.1)
    else
        mesh = buildBox(1, 1, 1)
    return mesh
}

// World-space bounding-box corners for framing and marquee tests.
function boundsCorners(bounds) {
    var min = bounds.min
    var max = bounds.max
    return [
        [min[0], min[1], min[2]], [max[0], min[1], min[2]],
        [max[0], min[1], max[2]], [min[0], min[1], max[2]],
        [min[0], max[1], min[2]], [max[0], max[1], min[2]],
        [max[0], max[1], max[2]], [min[0], max[1], max[2]]
    ]
}

// ---------------------------------------------------------------------------
// Grid helpers

function buildGridData(extent, spacing) {
    var positions = []
    var colors = []
    var indices = []
    var half = extent * 0.5
    var majorEvery = 5
    var steps = Math.round(extent / spacing)
    function addLine(x1, z1, x2, z2, color) {
        var base = positions.length / 3
        positions.push(x1, 0, z1, x2, 0, z2)
        for (var i = 0; i < 2; ++i) {
            colors.push(color[0], color[1], color[2], color[3])
        }
        indices.push(base, base + 1)
    }
    var normalColor = [0.20, 0.23, 0.27, 0.8]
    var majorColor = [0.27, 0.30, 0.35, 0.95]
    for (var i = 0; i <= steps; ++i) {
        var v = -half + i * spacing
        var isMajor = Math.abs(v) < 1e-6 || i % majorEvery === 0
        var color = isMajor ? majorColor : normalColor
        // Lines parallel to X, except the center X axis which is colored below.
        addLine(-half, v, half, v, color)
        addLine(v, -half, v, half, color)
    }
    // Axis lines.
    addLine(-half, 0, half, 0, [0.85, 0.32, 0.32, 0.9])   // X (runs along X, z=0)
    addLine(0, -half, 0, half, [0.32, 0.55, 0.95, 0.9])   // Z (runs along Z, x=0)
    return {
        data: lineData(positions, colors, []).buffer,
        indices: new Uint32Array(indices).buffer,
        min: Qt.vector3d(-half, 0, -half),
        max: Qt.vector3d(half, 0, half)
    }
}

function buildGizmoArrowData() {
    // Unit arrow along +Y, origin at 0. The base starts slightly above the
    // pivot so the three shafts do not z-fight.
    var shaft = buildCylinder(0.015, 0.8, 12)
    var tip = buildCone(0.055, 0.18, 16)
    var positions = []
    var indices = []
    appendMesh(positions, indices, shaft, [0, 0.55, 0])
    appendMesh(positions, indices, tip, [0, 1.0, 0])
    var mesh = makeMesh(positions, indices)
    return {
        data: triangleVertexData(mesh).buffer,
        indices: mesh.indices.buffer,
        min: boundsMin3(mesh.bounds),
        max: boundsMax3(mesh.bounds)
    }
}

function appendMesh(positions, indices, mesh, offset) {
    var base = positions.length / 3
    for (var i = 0; i < mesh.vertexCount; ++i) {
        positions.push(mesh.vertices[i * 3] + offset[0],
                       mesh.vertices[i * 3 + 1] + offset[1],
                       mesh.vertices[i * 3 + 2] + offset[2])
    }
    for (var j = 0; j < mesh.indices.length; ++j)
        indices.push(mesh.indices[j] + base)
}

function buildCircleLineData(radius, segments, color) {
    segments = segments || 64
    var positions = []
    var colors = []
    var indices = []
    for (var i = 0; i <= segments; ++i) {
        var a = Math.PI * 2 * i / segments
        positions.push(radius * Math.cos(a), 0, radius * Math.sin(a))
        colors.push(color[0], color[1], color[2], color[3])
        if (i > 0)
            indices.push(i - 1, i)
    }
    return {
        data: lineData(positions, colors, []).buffer,
        indices: new Uint32Array(indices).buffer,
        min: Qt.vector3d(-radius, 0, -radius),
        max: Qt.vector3d(radius, 0, radius)
    }
}

function buildCubeData(size) {
    var mesh = buildBox(size, size, size)
    return {
        data: triangleVertexData(mesh).buffer,
        indices: mesh.indices.buffer,
        min: boundsMin3(mesh.bounds),
        max: boundsMax3(mesh.bounds)
    }
}

function positionsBounds(positions) {
    if (!positions || positions.length < 3)
        return { min: [0, 0, 0], max: [0, 0, 0] }
    var min = [positions[0], positions[1], positions[2]]
    var max = [positions[0], positions[1], positions[2]]
    for (var i = 3; i < positions.length; i += 3) {
        for (var a = 0; a < 3; ++a) {
            var v = positions[i + a]
            if (v < min[a]) min[a] = v
            if (v > max[a]) max[a] = v
        }
    }
    return { min: min, max: max }
}

// A row of little fang-like wedges used by the starter mimic scene. Each tooth
// is a four-sided pyramid sharing a common baseline. Base faces are omitted
// because they sit inside the chest rim.
function buildToothStrip(width, count, height, depth) {
    count = Math.max(2, count || 8)
    width = Math.max(0.1, width || 1.8)
    height = Math.max(0.01, height || 0.16)
    depth = Math.max(0.01, depth || 0.1)
    var step = width / count
    var halfTooth = step * 0.42
    var positions = []
    var indices = []
    for (var i = 0; i < count; ++i) {
        var cx = -width * 0.5 + step * (i + 0.5)
        var base = positions.length / 3
        var frontZ = depth * 0.5
        var backZ = -depth * 0.5
        positions.push(
            cx - halfTooth, 0, frontZ,
            cx + halfTooth, 0, frontZ,
            cx + halfTooth, 0, backZ,
            cx - halfTooth, 0, backZ,
            cx, height, 0
        )
        indices.push(
            base, base + 1, base + 4,
            base + 1, base + 2, base + 4,
            base + 2, base + 3, base + 4,
            base + 3, base, base + 4
        )
    }
    return makeMesh(positions, indices, 0)
}
