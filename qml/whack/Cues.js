.pragma library
.import "../js/identity.js" as Identity
.import "../js/annotations.js" as Notes
.import "../js/math3d.js" as M

// Clip-local annotations never change the embedded Mimic conversation.
function validate(notes, scene, duration) {
    if (!Array.isArray(notes)) throw new Error(qsTr("动作注记列表无效"))
    var ids = new Set()
    for (var n of notes) {
        if (!n || !Identity.isUuid(n.uuid) || ids.has(n.uuid) || !Notes.text(n.content)
                || !Number.isInteger(n.start) || !Number.isInteger(n.end)
                || n.start < 0 || n.start > n.end || n.end > duration
                || !Notes.triple(n.from) || !Notes.triple(n.to)
                || typeof n.target !== "string" || typeof n.sourceId !== "string"
                || (n.target && !scene.objects.concat(scene.bones || []).some(function(o){return o.uuid===n.target}))
                || (n.sourceId && !(scene.annotations || []).some(function(a){return a.id===n.sourceId})))
            throw new Error(qsTr("请检查注记内容、帧范围及关联目标"))
        ids.add(n.uuid)
    }
}

function point(n, frame, editor) {
    var t = n.start === n.end ? 0 : (frame-n.start)/(n.end-n.start)
    var p = M.add(n.from, M.mul(M.sub(n.to,n.from),t))
    if (!n.target) return p
    var bone = editor.bones.find(function(b){return b.uuid === n.target})
    if (bone) return M.add(bone.head, M.quatRotate(bone.quat,p))
    var obj = editor.objects.find(function(o){return o.uuid === n.target})
    return obj ? editor.objectWorldPoint(obj,p) : p
}

function update(clip, scene, patch) {
    var notes = (clip.annotations || []).slice()
    var index = notes.findIndex(function(n){return n.uuid===patch.uuid})
    if (patch.uuid !== undefined && index < 0) throw new Error(qsTr("找不到动作注记"))
    var old = index < 0 ? {uuid:Identity.uuid(),target:"",sourceId:"",from:[0,0,0]} : notes[index]
    var next = Object.assign({},old,patch)
    if (next.to === undefined) next.to = next.from
    if (index < 0) notes.push(next)
    else notes[index] = next
    validate(notes,scene,clip.duration)
    next.from = next.from.slice()
    next.to = next.to.slice()
    return Object.assign({},clip,{annotations:notes})
}
