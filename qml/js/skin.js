.pragma library

.import "math3d.js" as M

// Linear-blend skinning for Mimic's small skeleton model.
//
// Bones are absolute world-space joints with a world rotation quaternion. The
// bind pose stores each joint's head and rotation at bind time. Every skin
// influence transforms rest positions with:
//
//   p' = head_now + (q_now * q_bind^-1) * (p - head_bind)
//
// Because parent rotation edits already propagate head positions and world
// rotations to descendants in Editor, each influence is independent and no
// extra parent matrix is required.

var MAX_INFLUENCES = 2

function localBone(bone, object, objectWorld) {
    if (!object && !objectWorld) {
        return { id: bone.id, head: bone.head.slice(), quat: bone.quat.slice() }
    }
    var world = objectWorld || {
        position: object.position || [0, 0, 0],
        rotation: object.rotation || [0, 0, 0],
        scale: object.scale || [1, 1, 1],
        quaternion: M.quatFromEuler(object.rotation || [0, 0, 0])
    }
    return {
        id: bone.id,
        head: M.inverseTransformPoint(world.position, world.rotation, world.scale, bone.head),
        quat: M.quatNormalize(M.quatMul(M.quatConjugate(world.quaternion), bone.quat))
    }
}

function boneSegments(bones, object, objectWorld) {
    var map = Object.create(null)
    var converted = []
    for (var i = 0; i < bones.length; ++i) {
        var local = localBone(bones[i], object, objectWorld)
        converted.push(local)
        map[local.id] = local
    }
    var firstChild = Object.create(null)
    for (var bi = 0; bi < bones.length; ++bi) {
        var parentId = bones[bi].parentId
        if (parentId && map[parentId] && !firstChild[parentId])
            firstChild[parentId] = converted[bi]
    }
    var segments = Object.create(null)
    for (var b = 0; b < converted.length; ++b) {
        var bone = converted[b]
        // A bone owns its OUTGOING segment (head -> child head, or its length
        // for a leaf). Using parent.head -> bone.head here would shift every
        // joint's weights onto the previous segment.
        var child = firstChild[bone.id]
        var c
        if (child) {
            c = child.head
        } else {
            var dir = M.quatRotate(bone.quat, [0, 1, 0])
            c = M.add(bone.head, M.mul(dir, Math.max(0.15, bones[b].length || 0.5)))
        }
        segments[bone.id] = [bone.head.slice(), c.slice()]
    }
    return segments
}

function bind(mesh, bones, object, objectWorld) {
    if (!mesh || !bones || bones.length === 0)
        return null

    var segments = boneSegments(bones, object, objectWorld)
    var boneIds = bones.map(function(b) { return b.id })
    var vertexCount = mesh.vertexCount
    var indices = new Uint16Array(vertexCount * MAX_INFLUENCES)
    var weights = new Float32Array(vertexCount * MAX_INFLUENCES)

    // Evaluate influences once per welded point so seams stay together.
    var uniqueWeights = []
    for (var u = 0; u < mesh.uniqueToVertices.length; ++u) {
        var p = [mesh.uniquePositions[u * 3],
                 mesh.uniquePositions[u * 3 + 1],
                 mesh.uniquePositions[u * 3 + 2]]
        var scored = []
        for (var bi = 0; bi < bones.length; ++bi) {
            var seg = segments[bones[bi].id]
            var d = M.distanceToSegment(p, seg[0], seg[1])
            // Inverse-distance falloff with a soft floor. The fourth power
            // keeps joints local while still producing a smooth transition.
            var score = 1 / Math.pow(d + 0.06, 4)
            scored.push({ index: bi, score: score, distance: d })
        }
        scored.sort(function(a, b) { return b.score - a.score })
        var picked = scored.slice(0, MAX_INFLUENCES)
        var sum = 0
        for (var s = 0; s < picked.length; ++s)
            sum += picked[s].score
        var entry = []
        for (var k = 0; k < MAX_INFLUENCES; ++k) {
            if (k < picked.length && sum > 0)
                entry.push([picked[k].index, picked[k].score / sum])
            else
                entry.push([0, 0])
        }
        uniqueWeights.push(entry)
    }

    for (var v = 0; v < vertexCount; ++v) {
        var group = mesh.vertexToUnique[v]
        var influences = uniqueWeights[group]
        for (var inf = 0; inf < MAX_INFLUENCES; ++inf) {
            indices[v * MAX_INFLUENCES + inf] = influences[inf][0]
            weights[v * MAX_INFLUENCES + inf] = influences[inf][1]
        }
    }

    var bindPose = Object.create(null)
    for (var b = 0; b < bones.length; ++b) {
        var local = localBone(bones[b], object, objectWorld)
        bindPose[local.id] = {
            head: local.head,
            quat: local.quat
        }
    }

    return {
        enabled: true,
        maxInfluences: MAX_INFLUENCES,
        boneIds: boneIds,
        indices: indices,
        weights: weights,
        bindPose: bindPose,
        coordinateSpace: "object",
        revision: 1
    }
}

function clone(skin) {
    if (!skin)
        return null
    var bindPose = Object.create(null)
    for (var id in skin.bindPose) {
        bindPose[id] = {
            head: skin.bindPose[id].head.slice(),
            quat: skin.bindPose[id].quat.slice()
        }
    }
    return {
        enabled: skin.enabled,
        maxInfluences: skin.maxInfluences || MAX_INFLUENCES,
        boneIds: (skin.boneIds || []).slice(),
        indices: skin.indices ? new Uint16Array(skin.indices) : new Uint16Array(0),
        weights: skin.weights ? new Float32Array(skin.weights) : new Float32Array(0),
        bindPose: bindPose,
        coordinateSpace: skin.coordinateSpace || "object",
        revision: skin.revision || 1
    }
}

function toSerialized(skin) {
    if (!skin)
        return null
    var bindPose = Object.create(null)
    for (var id in skin.bindPose) {
        bindPose[id] = { head: skin.bindPose[id].head.slice(),
                         quat: skin.bindPose[id].quat.slice() }
    }
    return {
        enabled: skin.enabled,
        maxInfluences: skin.maxInfluences,
        boneIds: skin.boneIds.slice(),
        indices: Array.prototype.slice.call(skin.indices),
        weights: Array.prototype.slice.call(skin.weights),
        bindPose: bindPose
    }
}

function fromSerialized(data) {
    if (!data) return null
    var skin = clone({
        enabled: !!data.enabled,
        maxInfluences: data.maxInfluences || MAX_INFLUENCES,
        boneIds: data.boneIds || [],
        indices: new Uint16Array(data.indices || []),
        weights: new Float32Array(data.weights || []),
        bindPose: data.bindPose || {}
    })
    if (!skin.indices.length || !skin.weights.length)
        skin.enabled = false
    return skin
}

function validForBones(skin, bones) {
    if (!skin || !skin.enabled)
        return false
    var ids = Object.create(null)
    for (var i = 0; i < bones.length; ++i)
        ids[bones[i].id] = true
    for (var b = 0; b < skin.boneIds.length; ++b) {
        if (!ids[skin.boneIds[b]])
            return false
    }
    return true
}

function deform(mesh, skin, bones, object, objectWorld) {
    if (!mesh)
        return null
    if (!skin || !skin.enabled || !skin.boneIds || skin.boneIds.length === 0)
        return null

    var boneMap = Object.create(null)
    for (var i = 0; i < bones.length; ++i)
        boneMap[bones[i].id] = localBone(bones[i], object, objectWorld)

    var count = mesh.vertexCount
    var positions = new Float32Array(count * 3)
    var normals = new Float32Array(count * 3)
    var maxInf = skin.maxInfluences || MAX_INFLUENCES
    var boneTransforms = Object.create(null)
    for (var s = 0; s < skin.boneIds.length; ++s) {
        var id = skin.boneIds[s]
        var bone = boneMap[id]
        var bind = skin.bindPose[id]
        if (!bone || !bind)
            continue
        boneTransforms[s] = {
            head: bone.head,
            bindHead: bind.head,
            rel: M.quatNormalize(M.quatMul(bone.quat, M.quatConjugate(bind.quat)))
        }
    }

    for (var v = 0; v < count; ++v) {
        var p = [mesh.vertices[v * 3], mesh.vertices[v * 3 + 1], mesh.vertices[v * 3 + 2]]
        var n = [mesh.normals[v * 3], mesh.normals[v * 3 + 1], mesh.normals[v * 3 + 2]]
        var op = [0, 0, 0]
        var on = [0, 0, 0]
        var total = 0
        for (var inf = 0; inf < maxInf; ++inf) {
            var w = skin.weights[v * maxInf + inf]
            if (w <= 0)
                continue
            var slot = skin.indices[v * maxInf + inf]
            var tr = boneTransforms[slot]
            if (!tr)
                continue
            var local = [p[0] - tr.bindHead[0], p[1] - tr.bindHead[1], p[2] - tr.bindHead[2]]
            var rp = M.quatRotate(tr.rel, local)
            var rn = M.quatRotate(tr.rel, n)
            op[0] += w * (tr.head[0] + rp[0])
            op[1] += w * (tr.head[1] + rp[1])
            op[2] += w * (tr.head[2] + rp[2])
            on[0] += w * rn[0]
            on[1] += w * rn[1]
            on[2] += w * rn[2]
            total += w
        }
        if (total > 1e-6) {
            op[0] /= total
            op[1] /= total
            op[2] /= total
        } else {
            op = p
            on = n
        }
        positions[v * 3] = op[0]
        positions[v * 3 + 1] = op[1]
        positions[v * 3 + 2] = op[2]
        normals[v * 3] = on[0]
        normals[v * 3 + 1] = on[1]
        normals[v * 3 + 2] = on[2]
    }
    normalizeNormals(normals)

    // Average deformed duplicates for a clean welded overlay.
    var unique = new Float32Array(mesh.uniqueToVertices.length * 3)
    for (var u = 0; u < mesh.uniqueToVertices.length; ++u) {
        var groups = mesh.uniqueToVertices[u]
        var sx = 0, sy = 0, sz = 0
        for (var g = 0; g < groups.length; ++g) {
            sx += positions[groups[g] * 3]
            sy += positions[groups[g] * 3 + 1]
            sz += positions[groups[g] * 3 + 2]
        }
        unique[u * 3] = sx / groups.length
        unique[u * 3 + 1] = sy / groups.length
        unique[u * 3 + 2] = sz / groups.length
    }

    return {
        positions: positions,
        normals: normals,
        uniquePositions: unique
    }
}

function normalizeNormals(normals) {
    for (var i = 0; i < normals.length; i += 3) {
        var x = normals[i], y = normals[i + 1], z = normals[i + 2]
        var l = Math.sqrt(x * x + y * y + z * z)
        if (l < 1e-9) {
            normals[i] = 0
            normals[i + 1] = 1
            normals[i + 2] = 0
        } else {
            normals[i] = x / l
            normals[i + 1] = y / l
            normals[i + 2] = z / l
        }
    }
}

function stats(skin) {
    if (!skin || !skin.enabled)
        return { bound: false, bones: 0, vertices: 0 }
    return {
        bound: true,
        bones: skin.boneIds.length,
        vertices: skin.weights ? Math.floor(skin.weights.length / (skin.maxInfluences || MAX_INFLUENCES)) : 0
    }
}
