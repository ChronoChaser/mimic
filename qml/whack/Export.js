.pragma library
.import "animation.js" as Animation
.import "../js/math3d.js" as Math3D
.import "../js/mesh.js" as Mesh

function quaternion(euler) {
    var q = Math3D.quatFromEuler(euler)
    return [q[1], q[2], q[3], q[0]]
}

// glTF interpolates quaternions along the shortest arc. Preserve unwrapped
// Euler motion by splitting large frame deltas before converting to XYZW.
function bake(clip, group, object, budget) {
    var rotation = group.field === "rotation"
    var stepped = true
    var boundaries = new Set([0, clip.duration])
    for (var track of group.tracks) {
        for (var i = 0; i < track.keys.length; ++i) {
            boundaries.add(track.keys[i].frame)
            if (i + 1 < track.keys.length && track.keys[i].interpolation !== "step")
                stepped = false
        }
    }
    var times = [], values = []
    var previous = null
    function append(frame, vector) {
        if (--budget.remaining < 0)
            throw new Error(qsTr("动画采样过多，请缩短动作或减少轨道"))
        times.push(frame / clip.fps)
        if (rotation) {
            var q = quaternion(vector)
            if (previous && q[0]*previous[0] + q[1]*previous[1]
                    + q[2]*previous[2] + q[3]*previous[3] < 0)
                q = q.map(function(v) { return -v })
            values.push(q[0], q[1], q[2], q[3])
            previous = q
        } else {
            values.push(vector[0], vector[1], vector[2])
        }
    }

    // A glTF sampler controls all three axes. Bake mixed interpolation at
    // the authored frame rate, retaining exact STEP for purely held channels.
    var frames = stepped ? Array.from(boundaries).sort(function(a,b) { return a-b }) : null
    var count = stepped ? frames.length : clip.duration + 1
    if (count > budget.remaining)
        throw new Error(qsTr("动画采样过多，请缩短动作或减少轨道"))
    var last = null
    for (var j = 0; j < count; ++j) {
        var frame = stepped ? frames[j] : j
        var v = Animation.evaluate(group, [object], frame)[0][group.field]
        if (rotation && last && !stepped) {
            var dx = v[0]-last[0], dy = v[1]-last[1], dz = v[2]-last[2]
            var steps = Math.ceil((Math.abs(dx)+Math.abs(dy)+Math.abs(dz))/90)
            if (!Number.isFinite(steps) || steps > budget.remaining)
                throw new Error(qsTr("旋转幅度过大，无法导出"))
            for (var s = 1; s < steps; ++s) {
                var t = s / steps
                append(frame - 1 + t, [last[0]+t*dx, last[1]+t*dy, last[2]+t*dz])
            }
        }
        append(frame, v)
        last = v
    }
    return {node:group.node, path:group.field === "position" ? "translation" : group.field,
            interpolation:stepped ? "STEP" : "LINEAR", times:times, values:values}
}

// Bind heads and rotations are mesh-local. Convert each inverse bind to
// joint space, including the mesh scale. The skin itself lives at scene root.
function skinData(skin, scale, nodes, count) {
    var stride = skin.maxInfluences
    if (!skin.boneIds || !skin.boneIds.length || !Number.isInteger(stride)
            || stride < 1 || stride > 4 || skin.indices.length !== count*stride
            || skin.weights.length !== count*stride)
        throw new Error(qsTr("蒙皮权重数量无效"))
    if (scale[0]<=0 || Math.abs(scale[0]-scale[1])>1e-5 || Math.abs(scale[0]-scale[2])>1e-5)
        throw new Error(qsTr("请先在 Mimic 中烘焙蒙皮对象的非均匀或负缩放"))
    var data = {joints:[],matrices:[],indices:[],weights:[]}
    for (var id of skin.boneIds) {
        var bind = skin.bindPose[id]
        if (!bind || !nodes.has(id)) throw new Error(qsTr("缺少绑定骨骼"))
        data.joints.push(nodes.get(id))
        var inverse = Math3D.quatConjugate(Math3D.quatNormalize(bind.quat))
        for (var axis of [[1,0,0],[0,1,0],[0,0,1],Math3D.mul(bind.head,-1)]) {
            var col = Math3D.quatRotate(inverse,Math3D.mul(axis,scale[0]))
            data.matrices.push(col[0],col[1],col[2],0)
        }
        data.matrices[data.matrices.length-1] = 1
    }
    for (var v=0; v<count; ++v) {
        var sum=0
        for (var j=0; j<4; ++j) {
            var offset=v*stride+j
            var w=j<stride ? skin.weights[offset] : 0
            var joint=w ? skin.indices[offset] : 0
            if (!Number.isFinite(w) || w<0 || !Number.isInteger(joint) || joint<0 || joint>=data.joints.length)
                throw new Error(qsTr("蒙皮权重或关节编号无效"))
            data.indices.push(joint)
            data.weights.push(w)
            sum+=w
        }
        if (!(sum>1e-6)) throw new Error(qsTr("蒙皮存在未绑定顶点"))
        for (var k=0; k<4; ++k) data.weights[4*v+k] /= sum
    }
    return data
}

function parts(anim) {
    var objects = anim.scene && anim.scene.objects
    if (!objects || !objects.length) throw new Error(qsTr("场景为空"))
    var byId = new Map(), byUuid = new Map()
    objects.forEach(function(obj, i) {
        if (obj.skin && obj.skin.enabled && (obj.kind === "group" || !anim.rig))
            throw new Error(qsTr("蒙皮缺少有效骨架或网格"))
        byId.set(obj.id, i)
        byUuid.set(obj.uuid, i)
    })

    // Only take geometry and resolved material assets from the viewport.
    // The embedded rest pose is independent of the playhead and pending edits.
    var parts = objects.map(function(obj) {
        var live = anim.editor.objectById[obj.id]
        var parent = obj.parentId ? byId.get(obj.parentId) : -1
        if (!live || live.uuid !== obj.uuid || parent === undefined)
            throw new Error(qsTr("场景节点或父级缺失"))
        var part = {name:obj.name, parent:parent, group:obj.kind === "group",
                    node:{name:obj.name, translation:obj.position.slice(),
                          rotation:quaternion(obj.rotation), scale:obj.scale.slice(),
                          extras:{uuid:obj.uuid}}}
        if (!part.group) {
            var mesh = live.mesh
            if (!mesh || !mesh.indices.length) throw new Error(qsTr("网格为空，无法导出"))
            part.positions = Array.prototype.slice.call(mesh.vertices)
            part.normals = Array.prototype.slice.call(mesh.normals)
            part.indices = Array.prototype.slice.call(mesh.indices)
            part.uvs = Mesh.effectiveRenderUVs(mesh)
            part.materialId = live.materialId
            part.material = Object.assign({}, live.material)
            if (part.material.texture) part.material.color = "#ffffff"
        }
        return part
    })

    var targets = objects.slice()
    var joints = new Map()
    if (anim.rig && anim.rig.ordered.length) {
        var common = parts.length
        parts.push({name:"Skeleton",group:true,parent:-1,node:{name:"Skeleton"}})
        for (var b of anim.rig.ordered) {
            joints.set(b.id,parts.length)
            byUuid.set(b.uuid,parts.length)
            targets[parts.length]=b
            parts.push({name:b.name,group:true,parent:b.parentId ? joints.get(b.parentId) : common,
                        node:{name:b.name,translation:b.position,rotation:quaternion(b.rotation),
                              extras:{uuid:b.uuid}}})
        }
    }
    objects.forEach(function(obj,i) {
        if (!obj.skin || !obj.skin.enabled) return
        var part=parts[i]
        var world=anim.editor.objectWorldTransform(anim.editor.objectById[obj.id])
        part.skin=skinData(obj.skin,world.scale,joints,part.positions.length/3)
        // Preserve the original transform for any rigid children.
        parts[i]={name:part.name,group:true,parent:part.parent,node:part.node}
        part.parent=-1
        part.node={name:part.name+" · Skin"}
        parts.push(part)
    })

    var budget = {remaining:1000000}
    parts[0].clips = []
    for (var clip of anim.clips) {
        var groups = new Map()
        for (var track of clip.tracks) {
            var node = byUuid.get(track.target)
            if (node === undefined) throw new Error(qsTr("动作引用了不存在的节点"))
            var field = track.channel.slice(0,-2)
            var key = node + "." + field
            if (!groups.has(key)) groups.set(key, {node:node, field:field, tracks:[]})
            groups.get(key).tracks.push(track)
        }
        var channels = []
        groups.forEach(function(group) {
            channels.push(bake(clip, group, targets[group.node], budget))
        })
        if (channels.length)
            parts[0].clips.push({name:clip.name, extras:{uuid:clip.uuid, loop:clip.loop}, channels:channels})
    }
    return parts
}
