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

function makeMesh(positions, indices) {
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
        bounds: { min: [0, 0, 0], max: [0, 0, 0] }
    }
    rebuildDerived(mesh)
    return mesh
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
        bounds: { min: mesh.bounds.min.slice(), max: mesh.bounds.max.slice() }
    }
    for (var i = 0; i < mesh.uniqueToVertices.length; ++i)
        copy.uniqueToVertices.push(mesh.uniqueToVertices[i].slice())
    return copy
}

function fromSerialized(data) {
    if (!data || !data.vertices || !data.indices)
        return null
    try {
        var mesh = makeMesh(data.vertices, data.indices)
        if (data.normals && data.normals.length === mesh.vertices.length) {
            mesh.normals = new Float32Array(data.normals)
            normalizeAll(mesh.normals)
        }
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
        indices: Array.prototype.slice.call(mesh.indices)
    }
}

// ---------------------------------------------------------------------------
// Derived data

function rebuildDerived(mesh) {
    computeWelds(mesh)
    computeEdges(mesh)
    normalizeAll(mesh.normals)
    computeBounds(mesh)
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
    var indices = mesh.indices
    var map = mesh.vertexToUnique
    var verts = mesh.vertices
    var edgeMap = Object.create(null)
    var edges = []
    var seen = Object.create(null)

    for (var i = 0; i < indices.length; i += 3) {
        var ia = indices[i]
        var ib = indices[i + 1]
        var ic = indices[i + 2]
        var a = map[ia]
        var b = map[ib]
        var c = map[ic]
        if (a === b || b === c || a === c)
            continue

        // Face normal, used to collapse flat triangulation diagonals from the
        // display wire while retaining creases and curved topology.
        var ax = verts[ib * 3] - verts[ia * 3]
        var ay = verts[ib * 3 + 1] - verts[ia * 3 + 1]
        var az = verts[ib * 3 + 2] - verts[ia * 3 + 2]
        var bx = verts[ic * 3] - verts[ia * 3]
        var by = verts[ic * 3 + 1] - verts[ia * 3 + 1]
        var bz = verts[ic * 3 + 2] - verts[ia * 3 + 2]
        var nx = ay * bz - az * by
        var ny = az * bx - ax * bz
        var nz = ax * by - ay * bx
        var nl = Math.sqrt(nx * nx + ny * ny + nz * nz)
        if (nl < 1e-12)
            continue
        nx /= nl; ny /= nl; nz /= nl

        addEdge(edges, seen, a, b)
        addEdge(edges, seen, b, c)
        addEdge(edges, seen, c, a)
        addEdgeFace(edgeMap, a, b, [nx, ny, nz])
        addEdgeFace(edgeMap, b, c, [nx, ny, nz])
        addEdgeFace(edgeMap, c, a, [nx, ny, nz])
    }

    var feature = []
    for (var key in edgeMap) {
        var entry = edgeMap[key]
        var keep = entry.normals.length !== 2
        if (!keep) {
            var dotv = entry.normals[0][0] * entry.normals[1][0]
                       + entry.normals[0][1] * entry.normals[1][1]
                       + entry.normals[0][2] * entry.normals[1][2]
            keep = Math.abs(dotv) < 0.985
        }
        if (keep)
            feature.push(entry.a, entry.b)
    }
    mesh.edges = new Uint32Array(edges)
    mesh.featureEdges = new Uint32Array(feature)
}

function addEdgeFace(map, a, b, normal) {
    var lo = Math.min(a, b)
    var hi = Math.max(a, b)
    var key = lo + "," + hi
    var entry = map[key]
    if (!entry) {
        entry = { a: lo, b: hi, normals: [] }
        map[key] = entry
    }
    if (entry.normals.length < 2)
        entry.normals.push(normal)
}

function addEdge(edges, seen, a, b) {
    var lo = Math.min(a, b)
    var hi = Math.max(a, b)
    var key = lo + "," + hi
    if (seen[key])
        return
    seen[key] = true
    edges.push(lo, hi)
}

function computeBounds(mesh) {
    var vertices = mesh.vertices
    var count = mesh.vertexCount
    if (count === 0) {
        mesh.bounds = { min: [0, 0, 0], max: [0, 0, 0] }
        return
    }
    var min = [vertices[0], vertices[1], vertices[2]]
    var max = [vertices[0], vertices[1], vertices[2]]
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
        var vi = groups[i][0] * 3
        unique[i * 3] = mesh.vertices[vi]
        unique[i * 3 + 1] = mesh.vertices[vi + 1]
        unique[i * 3 + 2] = mesh.vertices[vi + 2]
    }
    computeBounds(mesh)
}

// ---------------------------------------------------------------------------
// Editing

function moveUniqueVertices(mesh, uniqueIndices, delta) {
    var groups = mesh.uniqueToVertices
    for (var n = 0; n < uniqueIndices.length; ++n) {
        var group = groups[uniqueIndices[n]]
        if (!group)
            continue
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
// Render buffers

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
    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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

    return makeMesh(positions, indices)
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
    return makeMesh(positions, indices)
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

function buildGroundPlaneData(size) {
    var mesh = buildPlane(size, 1)
    // Rotate is unnecessary: buildPlane already lies in XZ at y=0.
    return {
        data: triangleVertexData(mesh).buffer,
        indices: mesh.indices.buffer,
        min: boundsMin3(mesh.bounds),
        max: boundsMax3(mesh.bounds)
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
    return makeMesh(positions, indices)
}
