.pragma library
.import "../js/rig.js" as Rig
.import "../js/math3d.js" as M
.import "../js/identity.js" as Identity
.import "../js/annotations.js" as Notes

function build(scene) {
    var bones = scene.bones || []
    var rest = Object.create(null), rotations = Object.create(null)
    var ordered = [], byId = Object.create(null), children = Object.create(null)
    var used = new Set(scene.objects.map(function(o) {return o.uuid}))
    for (var b of bones) {
        if (!b || !Identity.isUuid(b.uuid) || used.has(b.uuid) || !b.id || byId[b.id]
                || !Notes.triple(b.head) || !Array.isArray(b.quat) || b.quat.length !== 4
                || !b.quat.every(Number.isFinite) || Math.abs(Math.hypot.apply(null,b.quat)-1) > 0.001
                || !Number.isFinite(b.length) || b.length <= 0 || !Number.isFinite(b.limit))
            throw new Error(qsTr("骨骼初始姿态或标识无效"))
        used.add(b.uuid)
        byId[b.id] = b
        var parent = b.parentId || ""
        if (!children[parent]) children[parent] = []
        children[parent].push(b)
    }
    var queue = (children[""] || []).slice()
    for (var i=0; i<queue.length; ++i) {
        var bone = queue[i]
        var local = Rig.local(bone, byId[bone.parentId])
        var joint = {id:bone.id, uuid:bone.uuid, name:bone.name, parentId:bone.parentId,
                     length:bone.length, limit:bone.limit, position:local.position,
                     rotation:M.eulerFromQuat(local.quat), scale:[1,1,1]}
        rest[bone.uuid] = joint
        rotations[bone.id] = local.quat
        ordered.push(joint)
        for (var child of children[bone.id] || []) queue.push(child)
    }
    if (ordered.length !== bones.length) throw new Error(qsTr("骨架存在循环或父级缺失"))
    return {ordered:ordered, rest:rest, rotations:rotations, byId:byId}
}

function supports(joint, channel) {
    return typeof channel === "string" && (channel.startsWith("rotation.")
            || (!joint.parentId && channel.startsWith("position.")))
}

function world(rig, poses) {
    var byId = Object.create(null)
    return poses.map(function(local) {
        var joint = rig.rest[local.uuid], parent = byId[joint.parentId]
        var q = M.quatFromEuler(local.rotation)
        var result = {id:local.id, uuid:local.uuid, name:local.name, parentId:joint.parentId,
                      length:joint.length, limit:joint.limit, rotation:local.rotation,
                      position:local.position, head:parent
                        ? M.add(parent.head,M.quatRotate(parent.quat,local.position)) : local.position.slice(),
                      quat:parent ? M.quatNormalize(M.quatMul(parent.quat,q)) : q}
        byId[result.id] = result
        return result
    })
}

// After solving, local rotations are sufficient to reconstruct every world head.
// Descendants outside the chain inherit the delta without receiving spurious keys.
function solve(rig, pose, target, point, root, bend) {
    if (!rig.rest[target] || !Notes.triple(point)
            || (root !== undefined && typeof root !== "string")
            || (bend !== undefined && (typeof bend !== "string" || (bend && !/^[+-][XYZ]$/.test(bend)))))
        throw new Error(qsTr("IK 目标或弯曲方向无效"))
    var byId = Object.create(null), chain = []
    for (var b of pose) byId[b.id] = b
    for (var joint=byId[rig.rest[target].id]; joint; joint=byId[joint.parentId]) {
        chain.unshift(joint)
        if (joint.uuid === root) break
    }
    if (root && chain[0].uuid !== root) throw new Error(qsTr("链根必须是当前骨骼或其祖先"))
    Rig.solve(pose, chain, rig.rotations, point, bend)
    return chain.map(function(bone) {
        var local = Rig.local(bone, byId[bone.parentId])
        // Equivalent Euler triples (especially at gimbal lock) must not create tracks.
        var before = M.quatFromEuler(bone.rotation)
        var dot = before.reduce(function(sum,v,i){ return sum+v*local.quat[i] },0)
        return {joint:bone, rotation:Math.abs(dot)>1-1e-15 ? bone.rotation : M.eulerFromQuat(local.quat)}
    })
}
