.pragma library
.import "Skeleton.js" as Skeleton
.import "Cues.js" as Cues
.import "../js/identity.js" as Identity

var channels = ["position.x", "position.y", "position.z",
                "rotation.x", "rotation.y", "rotation.z",
                "scale.x", "scale.y", "scale.z"]
var presets = ["step", "linear", "easeIn", "easeOut", "easeInOut",
               "smoothstep", "smootherstep", "back", "bounce", "elastic", "bezier"]
var defaultCurve = [.42, 0, .58, 1]

function cubic(t, a, b) {
    var u = 1 - t
    return 3*u*u*t*a + 3*u*t*t*b + t*t*t
}

// Solve the time component first. The handles' Y coordinates can overshoot.
function bezier(t, handles) {
    var lo = 0, hi = 1
    for (var i = 0; i < 28; ++i) {
        var mid = (hi + lo) / 2
        if (cubic(mid, handles[0], handles[2]) < t) lo = mid
        else hi = mid
    }
    return cubic((hi + lo) / 2, handles[1], handles[3])
}

function easing(name, t, handles) {
    if (t <= 0) return 0
    if (t >= 1) return 1
    switch (name) {
    case "step": return 0
    case "linear": return t
    case "easeIn": return t*t
    case "easeOut": return t*(2-t)
    case "easeInOut": return t < .5 ? 2*t*t : 1 - 2*(1-t)*(1-t)
    case "smoothstep": return t*t*(3-2*t)
    case "smootherstep": return t*t*t*(10+t*(6*t-15))
    case "back": return 1 + (t-1)*(t-1)*(2.70158*t - 1)
    case "elastic": return 1 - Math.pow(2, -10*t) * Math.cos(t * 20 * Math.PI / 3)
    case "bounce":
        if (t < 1/2.75) return 7.5625*t*t
        if (t < 2/2.75) return 7.5625*Math.pow(t-1.5/2.75, 2) + .75
        if (t < 2.5/2.75) return 7.5625*Math.pow(t-2.25/2.75, 2) + .9375
        return 7.5625*Math.pow(t-2.625/2.75, 2) + .984375
    case "bezier": return bezier(t, handles || defaultCurve)
    default: throw new Error(qsTr("未知的插值方式"))
    }
}

function sample(keys, frame) {
    var lo = 0, hi = keys.length - 1
    if (frame <= keys[lo].frame) return keys[lo].value
    if (frame >= keys[hi].frame) return keys[hi].value
    while (hi - lo > 1) {
        var mid = (hi + lo) >> 1
        if (keys[mid].frame <= frame) lo = mid
        else hi = mid
    }
    var a = keys[lo], b = keys[hi]
    var t = (frame - a.frame) / (b.frame - a.frame)
    return a.value + (b.value - a.value)*easing(a.interpolation, t, a.controlPoints)
}

function checkFrame(frame, duration) {
    if (!Number.isInteger(frame) || frame < 0 || frame > duration)
        throw new Error(qsTr("关键帧超出动作范围"))
}

function checkClip(clip) {
    if (typeof clip.name !== "string" || !clip.name.trim()
            || !Number.isInteger(clip.duration) || clip.duration < 1 || clip.duration > 1000000
            || !Number.isInteger(clip.fps) || clip.fps < 1 || clip.fps > 240
            || typeof clip.loop !== "boolean")
        throw new Error(qsTr("请检查动作名称、时长、帧率和循环选项"))
    for (var track of clip.tracks)
        checkFrame(track.keys[track.keys.length-1].frame, clip.duration)
}

// Normalize data at both API and file boundaries. Never keep caller-owned arrays.
function keyList(channel, duration, source, interpolation, handles) {
    if (channels.indexOf(channel) < 0 || !Array.isArray(source) || !source.length)
        throw new Error(qsTr("请选择有效通道和关键帧"))
    var seen = new Set()
    var keys = []
    for (var item of source) {
        if (!item || !Number.isFinite(item.value)
                || (channel.startsWith("scale.") && item.value <= 0))
            throw new Error(qsTr("关键帧数值无效，缩放倍率必须大于零"))
        checkFrame(item.frame, duration)
        if (seen.has(item.frame)) throw new Error(qsTr("同一通道的关键帧不能重复"))
        seen.add(item.frame)
        var mode = item.interpolation === undefined ? interpolation : item.interpolation
        if (presets.indexOf(mode) < 0) throw new Error(qsTr("未知的插值方式"))
        var key = {frame:item.frame, value:item.value, interpolation:mode}
        if (mode === "bezier") {
            var cp = item.controlPoints === undefined ? handles : item.controlPoints
            if (!Array.isArray(cp) || cp.length !== 4 || !cp.every(Number.isFinite)
                    || cp[0] < 0 || cp[0] > 1 || cp[2] < 0 || cp[2] > 1)
                throw new Error(qsTr("贝塞尔控制点必须是四个数值，横坐标介于 0 和 1"))
            key.controlPoints = cp.slice()
        }
        keys.push(key)
    }
    return keys.sort(function(a,b) { return a.frame - b.frame })
}

function newClip(clips, name, duration, fps, loop) {
    var index = Object.create(null)
    for (var clip of clips) index[clip.id] = clip
    var id = Identity.availableId(index, "clip")
    var result = {id:id, uuid:Identity.uuid(), name:name === undefined ? qsTr("动作 %1").arg(id.slice(5)) : name,
                  duration:duration === undefined ? 60 : duration, fps:fps === undefined ? 30 : fps,
                  loop:loop === undefined ? false : loop, tracks:[]}
    checkClip(result)
    return result
}

function trackFor(clip, target, channel) {
    return clip && clip.tracks.find(function(t) { return t.target === target && t.channel === channel })
}

// Copy only the changed tracks; immutable arrays can be shared by undo snapshots.
function replaceTrack(clip, target, channel, keys) {
    var old = trackFor(clip, target, channel)
    var tracks = clip.tracks.slice()
    var next = {target:target, channel:channel, keys:keys}
    if (old) {
        var i = tracks.indexOf(old)
        if (keys.length) tracks[i] = next
        else tracks.splice(i, 1)
    } else if (keys.length) tracks.push(next)
    return Object.assign({}, clip, {tracks:tracks})
}

function mergeTrack(clip, target, channel, batch, interpolation, handles) {
    var keys = keyList(channel, clip.duration, batch, interpolation, handles)
    var old = trackFor(clip, target, channel)
    if (old) {
        var changed = new Set(keys.map(function(k) { return k.frame }))
        keys = keys.concat(old.keys.filter(function(k) { return !changed.has(k.frame) }))
        keys.sort(function(a,b) { return a.frame - b.frame })
    }
    return replaceTrack(clip, target, channel, keys)
}

// Skin matrices are world-space. Moving an ancestor outside its skeleton
// would separate the geometry and bind pose.
function blockedTargets(objects) {
    var blocked = new Set(), byId = Object.create(null)
    for (var obj of objects) {
        byId[obj.id] = obj
        if (obj.locked) blocked.add(obj.uuid)
    }
    for (var child of objects) {
        if (!child.skin || !child.skin.enabled) continue
        var parent = child
        for (var depth=0; parent && depth<objects.length; ++depth) {
            blocked.add(parent.uuid)
            parent = parent.parentId && byId[parent.parentId]
        }
    }
    return blocked
}

function parseProject(text) {
    var project = typeof text === "string" ? JSON.parse(text) : text
    if (!project || project.format !== "whack-project" || ![1,2].includes(project.version)
            || !project.scene || project.scene.format !== "mimic-scene" || project.scene.version !== 6
            || !Array.isArray(project.scene.objects) || !Array.isArray(project.clips) || !project.clips.length)
        throw new Error(qsTr("无效的 Whack 项目"))
    // The sampler consumes these triples directly. Reject malformed rest
    // data before Editor.loadScene has a chance to replace a working project.
    for (var obj of project.scene.objects) {
        for (var field of ["position","rotation","scale"]) {
            var v = obj && obj[field]
            if (!Array.isArray(v) || v.length !== 3 || !v.every(Number.isFinite))
                throw new Error(qsTr("对象的初始变换无效"))
        }
    }
    var rig = Skeleton.build(project.scene)
    var blocked = blockedTargets(project.scene.objects)
    var seen = new Set(), found = false
    var clips = []
    for (var clip of project.clips) {
        if (!clip || !/^clip-[1-9][0-9]*$/.test(clip.id) || typeof clip.id !== "string"
                || !Identity.isUuid(clip.uuid) || seen.has(clip.id) || seen.has(clip.uuid.toLowerCase())
                || !Array.isArray(clip.tracks))
            throw new Error(qsTr("动作编号无效或重复"))
        seen.add(clip.id)
        seen.add(clip.uuid.toLowerCase())
        if (clip.id === project.activeClipId) found = true
        var clean = {id:clip.id, uuid:clip.uuid, name:clip.name, duration:clip.duration,
                     fps:clip.fps, loop:clip.loop, tracks:[]}
        checkClip(clean)
        if (clip.annotations !== undefined) {
            if (project.version === 1) throw new Error(qsTr("动作注记需要项目格式 v2"))
            Cues.validate(clip.annotations,project.scene,clip.duration)
            clean.annotations = clip.annotations
        }
        for (var tr of clip.tracks) {
            var obj = project.scene.objects.find(function(o) { return o.uuid === tr.target })
            var joint = rig.rest[tr.target]
            var valid = joint ? project.version === 2 && Skeleton.supports(joint,tr.channel)
                              : obj && !blocked.has(obj.uuid)
            if (!valid || trackFor(clean,tr.target,tr.channel))
                throw new Error(qsTr("轨道重复或目标无效"))
            var keys = keyList(tr.channel, clip.duration, tr.keys)
            clean.tracks.push({target:tr.target, channel:tr.channel, keys:keys})
        }
        clips.push(clean)
    }
    if (!found) throw new Error(qsTr("找不到当前动作"))
    project.clips = clips
    return project
}

function localPose(obj) {
    return {id:obj.id, uuid:obj.uuid, name:obj.name, position:obj.position.slice(),
            rotation:obj.rotation.slice(), scale:obj.scale.slice()}
}

function channelValue(pose, channel) {
    return pose[channel.slice(0,-2)]["xyz".indexOf(channel.slice(-1))]
}

function writeChannel(pose, channel, value) {
    pose[channel.slice(0,-2)]["xyz".indexOf(channel.slice(-1))] = value
}

function relative(rest, channel, value) {
    var base = channelValue(rest, channel)
    return channel.startsWith("scale.") ? value / base : value - base
}

// Always sample from the embedded rest pose, never from a previous frame.
// Euler offsets are intentionally unwrapped to support e.g. a 720° wheel.
function evaluate(clip, objects, frame) {
    var result = objects.map(localPose)
    var poses = Object.create(null)
    for (var pose of result) poses[pose.uuid] = pose
    for (var track of clip.tracks) {
        var current = poses[track.target]
        if (!current) continue // Other targets share this clip.
        var base = channelValue(current, track.channel)
        var value = sample(track.keys,frame)
        // Overshooting curves must never invert or collapse a scale axis.
        var local = track.channel.startsWith("scale.") ? base * Math.max(.0001,value) : base + value
        writeChannel(current, track.channel, local)
    }
    return result
}

// Editor.rotateSelection normalizes Euler angles after each quaternion delta.
// Choose the equivalent XYZ triple closest to the previous drag sample so
// passing through ±180° does not silently remove a full revolution.
function unwrapRotation(previous, current) {
    var alternate = [current[0]+180, 180-current[1], current[2]+180]
    var best = null, bestDistance = Infinity
    for (var candidate of [current.slice(),alternate]) {
        var distance = 0
        for (var i = 0; i < 3; ++i) {
            candidate[i] += 360*Math.round((previous[i]-candidate[i])/360)
            distance += Math.pow(previous[i]-candidate[i],2)
        }
        if (distance < bestDistance) {
            bestDistance = distance
            best = candidate
        }
    }
    return best
}
