import QtQuick
import ".."
import "../js/math3d.js" as M
import "Skeleton.js" as Skeleton
import "Cues.js" as Cues
import "animation.js" as Animation

// The Editor is a viewport adapter, not the source of serialized transforms.
// All authored data lives in clips. Gizmo edits are a disposable pose until
// the user records them. Scrubbing never snapshots any mesh.
Item {
    id: root
    visible: false

    Editor {
        id: preview
        property var priorRotations: ({})
        onTransactionActiveChanged: {
            priorRotations = Object.create(null)
            if (transactionActive && transformTool === "rotate") {
                for (var obj of selectedObjects())
                    priorRotations[obj.id] = obj.rotation.slice()
            }
        }
        onObjectChanged: function(id, aspect) {
            if (transactionActive && aspect === "transform" && priorRotations[id]) {
                var obj = objectById[id]
                obj.rotation = Animation.unwrapRotation(priorRotations[id], obj.rotation)
                priorRotations[id] = obj.rotation.slice()
            }
        }
    }
    property alias editor: preview
    readonly property bool loaded: _scene !== null
    readonly property var clips: _document.clips
    readonly property string activeClipId: _document.active
    readonly property var clip: clips.find(function(c) { return c.id === activeClipId }) || null
    readonly property int frame: _frame
    property int _frame: 0
    readonly property bool playing: clock.running
    readonly property bool dirty: loaded && _document.serial !== _savedSerial
    readonly property bool canUndo: _undo.length > 0
    readonly property bool canRedo: _redo.length > 0
    readonly property var presets: Animation.presets
    readonly property var channels: Animation.channels
    property string interpolation: "easeInOut"
    property var controlPoints: Animation.defaultCurve.slice()
    property bool autoKey: false
    property bool poseModified: false
    property var boneDraft: null
    readonly property bool rigidDraft: poseModified && !boneDraft
    property int revision: 0
    property string error: ""

    property var _scene: null
    readonly property var scene: _scene
    property var _rest: ({})
    property var rig: ({ordered:[],rest:Object.create(null)})
    property string boneTarget: ""
    property bool draggingBone: false
    property string chainRoot: ""
    property string bend: ""
    onBoneTargetChanged: { chainRoot = ""; bend = "" }
    readonly property var joint: rig.rest[boneTarget] || null
    readonly property var annotations: clip && clip.annotations || []
    property bool showNotes: true
    readonly property var visibleNotes: {
        revision
        preview.dataRevision
        return annotations.filter(function(n){ return n.start <= frame && frame <= n.end })
                          .map(function(n){return Object.assign({},n,{point:Cues.point(n,frame,preview)})})
    }
    property var _blocked: new Set()
    property var _document: ({clips:[], active:"", frame:0, serial:0})
    property var _undo: []
    property var _redo: []
    property int _savedSerial: 0
    property int _serial: 0
    property real _elapsed: 0

    function _fail(message) {
        error = String(message)
        return false
    }

    function easing(name, t, points) {
        return Animation.easing(name, t, points || controlPoints)
    }

    function _reset(scene, entries, active, saved) {
        pause()
        var rest = Object.create(null)
        for (var obj of scene.objects) rest[obj.uuid] = obj
        boneTarget = ""
        showNotes = true
        rig = Skeleton.build(scene)
        for (var joint of rig.ordered) rest[joint.uuid] = joint
        _rest = rest
        _blocked = Animation.blockedTargets(scene.objects)
        _undo = []
        _redo = []
        _savedSerial = saved ? 1 : 0
        _serial = 1
        _scene = scene
        preview.setSelectionMode("object")
        preview.setTransformTool("select")
        preview.shadingMode = "material"
        preview.showSkeleton = false
        preview.wireframeOverlay = false
        return _restore({clips:entries, active:active, frame:0, serial:1, materials:preview.materials})
    }

    function captureExample(clips) {
        return _reset(preview.sceneData(), clips, clips[0].id, true)
    }

    function captureScene() {
        var initial = Animation.newClip([])
        return _reset(preview.sceneData(), [initial], initial.id, false)
    }

    function importScene(text, preparedMeshes) {
        if (!preview.loadScene(text, "", Skeleton.build, preparedMeshes)) return _fail(preview.lastError)
        return captureScene()
    }

    function loadProject(text, preparedMeshes) {
        // Check all tracks against their embedded source before replacing the
        // current document. A malformed animation cannot partially load.
        try {
            var project = Animation.parseProject(text)
            if (!preview.loadScene(project.scene, "", null, preparedMeshes))
                return _fail(preview.lastError)
            return _reset(project.scene, project.clips, project.activeClipId, true)
        } catch (e) {
            return _fail(e.message)
        }
    }

    function serializeProject() {
        if (!loaded) return ""
        var copy = Object.assign({}, _scene, {materials:_document.materials})
        return JSON.stringify({format:"whack-project", version:2, scene:copy,
                               clips:clips, activeClipId:activeClipId})
    }

    function markSaved() {
        _savedSerial = _document.serial
    }

    function canAnimate(obj) {
        return !!obj && !!_rest[obj.uuid] && !_blocked.has(obj.uuid)
    }

    function getPose(at) {
        if (!clip) return []
        if (at === undefined) at = frame
        Animation.checkFrame(at, clip.duration)
        return Animation.evaluate(clip, _scene.objects, at)
    }

    function getBones(at) {
        if (!clip) return []
        Animation.checkFrame(at,clip.duration)
        return Skeleton.world(rig,Animation.evaluate(clip,rig.ordered,at))
    }

    function applyBones(pose) {
        var changed = new Set()
        for (var b of pose) {
            var live = preview.boneById[b.id]
            if (live.head.every(function(v,i){return v === b.head[i]})
                    && live.quat.every(function(v,i){return v === b.quat[i]})) continue
            live.head = b.head.slice()
            live.quat = b.quat.slice()
            changed.add(b.id)
        }
        if (changed.size) preview._afterBoneTransform(changed)
    }

    function selectJoint(uuid) {
        if (uuid && !rig.rest[uuid]) return false
        if (!uuid && boneDraft) seek(frame)
        boneTarget = uuid
        preview._setActiveBone(joint ? joint.id : "")
        if (joint) preview.showSkeleton = true
        return true
    }

    // A draft stores local values only. It never owns a document snapshot,
    // and subsequent FK/IK gestures start from the last unrecorded pose.
    function localBones() {
        return boneDraft ? boneDraft.map(Animation.localPose)
                         : Animation.evaluate(clip,rig.ordered,frame)
    }

    function bonePose() {
        revision
        return joint ? Skeleton.world(rig,localBones()).find(function(b){return b.uuid===boneTarget}) : null
    }

    function finishBones(locals, forceRecord) {
        var sampled = Animation.evaluate(clip,rig.ordered,frame)
        var next = clip
        var changed = false
        for (var i=0; i<locals.length; ++i) {
            var b = locals[i]
            for (var c of channels) {
                if (!Skeleton.supports(rig.rest[b.uuid],c)) continue
                var value = Animation.channelValue(b,c)
                if (Math.abs(value-Animation.channelValue(sampled[i],c)) < 1e-6) continue
                changed = true
                if (autoKey || forceRecord) next = _record(next,b,c,value)
            }
        }
        if (!changed || autoKey || forceRecord) return _replace(next)
        pause()
        boneDraft = locals
        poseModified = true
        applyBones(Skeleton.world(rig,locals))
        error = ""
        ++revision
        return true
    }

    function setFK(target,channel,value) {
        var b = rig.rest[target]
        if (!b || !Skeleton.supports(b,channel) || channels.indexOf(channel)<0 || !Number.isFinite(value))
            return _fail(qsTr("骨骼或局部通道无效"))
        if (rigidDraft) return _fail(qsTr("请先记录或放弃临时姿势"))
        var locals = localBones()
        Animation.writeChannel(locals.find(function(o){return o.uuid===target}),channel,value)
        return finishBones(locals,false)
    }

    function turnBone(axis,degrees,previous,previewOnly) {
        var pose = bonePose()
        if (!pose || rigidDraft) return null
        var local = M.quatFromEuler(pose.rotation)
        var toLocal = M.quatMul(local,M.quatConjugate(pose.quat))
        var delta = M.quatFromAxisAngle(M.quatRotate(toLocal,axis),degrees)
        var angles = Animation.unwrapRotation(previous || pose.rotation,
                         M.eulerFromQuat(M.quatMul(delta,local)))
        var locals = localBones()
        locals.find(function(b){return b.uuid===boneTarget}).rotation = angles
        if (previewOnly) applyBones(Skeleton.world(rig,locals))
        else finishBones(locals,false)
        return angles
    }

    function recordBone() {
        if (rigidDraft) return _fail(qsTr("请先记录或放弃临时姿势"))
        var pose = bonePose(), next = clip
        try {
            for (var c of channels)
                if (Skeleton.supports(joint,c))
                    next = _record(next,joint,c,Animation.channelValue(pose,c))
            return _replace(next)
        } catch (e) { return _fail(e.message) }
    }

    function setIK(target,point,chainRoot,bend,previewOnly,forceRecord) {
        if (rigidDraft) return _fail(qsTr("请先记录或放弃临时姿势"))
        try {
            var locals = localBones()
            var pose = Skeleton.world(rig,locals)
            var solved = Skeleton.solve(rig,pose,target,point,chainRoot,bend)
            if (previewOnly) {
                applyBones(pose)
                return true
            }
            var byId = new Map(locals.map(function(b){return [b.id,b]}))
            for (var item of solved)
                byId.get(item.joint.id).rotation = Animation.unwrapRotation(item.joint.rotation,item.rotation)
            return finishBones(locals,forceRecord)
        } catch (e) { return _fail(e.message) }
    }

    function saveNote(patch) {
        if (!clip || poseModified) return _fail(qsTr("请先选择动作并记录临时姿势"))
        try { return _replace(Cues.update(clip,scene,patch)) }
        catch (e) { return _fail(e.message) }
    }

    function removeNote(uuid) {
        var keep = annotations.filter(function(n){return n.uuid!==uuid})
        if (keep.length === annotations.length || poseModified) return _fail(qsTr("无法删除动作注记"))
        return _replace(Object.assign({},clip,{annotations:keep}))
    }

    function _snapshot() {
        return Object.assign({},_document,{frame:frame})
    }

    function setTexture(id,url) {
        if (!loaded || poseModified || draggingBone) return _fail(qsTr("请先记录或放弃临时姿势"))
        var current = preview.materialById[id]
        if (!current) return _fail(qsTr("找不到材质"))
        var next = Object.assign({}, current, {texture:url})
        delete next.missingTexture
        if (url) preview.shadingMode="material"
        if (current.texture===url && !current.missingTexture) return true
        var materials = preview.materials.map(function(m){return m.id===id ? next : m})
        return _commit(clips,activeClipId,frame,materials)
    }

    function _restore(doc) {
        if (doc.materials !== preview.materials) {
            for (var m of doc.materials)
                if (preview.materialById[m.id] !== m) preview.replaceMaterial(m)
        }
        _document = doc
        return _render(doc.frame)
    }

    // Scrubbing must not replace clip/track models during timeline drags.
    function _render(at) {
        draggingBone = false
        boneDraft = null
        _frame = at
        poseModified = false
        error = ""
        var changed = []
        for (var pose of getPose(frame)) {
            var obj = preview.objectById[pose.id]
            if (!channels.some(function(c) {
                return Animation.channelValue(pose,c) !== Animation.channelValue(obj,c)
            })) continue
            obj.position = pose.position
            obj.rotation = pose.rotation
            obj.scale = pose.scale
            changed.push(obj.id)
        }
        // Notify from the highest modified parents once all local values are ready.
        if (changed.length) {
            for (var parent of preview._topLevelObjectSelection(changed)) {
                preview.objectChanged(parent.id,"transform")
                for (var id of preview.objectDescendantIds(parent.id))
                    preview.objectChanged(id,"transform")
            }
            preview.dataRevision++
            preview._refreshInteraction()
        }
        if (rig.ordered.length) applyBones(getBones(frame))
        ++revision
        return true
    }

    function _commit(entries, active, at, materials) {
        pause()
        _undo = _undo.slice(-59).concat([_snapshot()])
        _redo = []
        return _restore({clips:entries, active:active, frame:at, serial:++_serial, materials:materials || _document.materials})
    }

    function _replace(next, at) {
        if (JSON.stringify(next) === JSON.stringify(clip))
            return _render(frame)
        var entries = clips.slice()
        entries[entries.indexOf(clip)] = next
        return _commit(entries, activeClipId, at === undefined ? Math.min(frame,next.duration) : at)
    }

    function undo() {
        if (!canUndo) return _fail(qsTr("没有可撤销的操作"))
        pause()
        _redo = _redo.concat([_snapshot()])
        var doc = _undo[_undo.length-1]
        _undo = _undo.slice(0,-1)
        return _restore(doc)
    }

    function redo() {
        if (!canRedo) return _fail(qsTr("没有可重做的操作"))
        pause()
        _undo = _undo.concat([_snapshot()])
        var doc = _redo[_redo.length-1]
        _redo = _redo.slice(0,-1)
        return _restore(doc)
    }

    function createClip(name, duration, fps, loop) {
        if (!loaded) return _fail(qsTr("请先载入场景"))
        try {
            var next = Animation.newClip(clips, name, duration, fps, loop)
            return _commit(clips.concat([next]), next.id, 0)
        } catch (e) {
            return _fail(e.message)
        }
    }

    function updateClip(patch) {
        if (!clip || !patch) return _fail(qsTr("请先选择动作"))
        try {
            var next = Object.assign({}, clip)
            for (var k of ["name","duration","fps","loop"])
                if (patch[k] !== undefined) next[k] = patch[k]
            Animation.checkClip(next)
            Cues.validate(annotations,scene,next.duration)
            return _replace(next)
        } catch (e) {
            return _fail(e.message)
        }
    }

    function deleteClip() {
        if (clips.length <= 1) return _fail(qsTr("至少保留一个动作"))
        var entries = clips.slice()
        var index = entries.indexOf(clip)
        entries.splice(index,1)
        return _commit(entries, entries[Math.min(index, entries.length-1)].id, 0)
    }

    function selectClip(id) {
        if (!clips.some(function(c) { return c.id === id }))
            return _fail(qsTr("找不到动作"))
        pause()
        return _restore(Object.assign({}, _document, {active:id, frame:0}))
    }

    function seek(at) {
        if (!clip || !Number.isInteger(at) || at < 0 || at > clip.duration)
            return _fail(qsTr("帧号超出动作范围"))
        pause()
        return _render(at)
    }

    function play() {
        if (!clip) return _fail(qsTr("请先载入场景"))
        if (playing) return true
        seek(frame === clip.duration ? 0 : frame)
        _elapsed = frame
        clock.start()
        return true
    }

    function pause() {
        clock.stop()
        return true
    }

    Timer {
        id: clock
        property double last: 0
        interval: 16
        repeat: true
        onRunningChanged: last = Date.now()
        onTriggered: {
            var now = Date.now()
            root._elapsed += Math.max(0,now-last)*root.clip.fps/1000
            last = now
            if (root._elapsed >= root.clip.duration) {
                if (!root.clip.loop) {
                    root.seek(root.clip.duration)
                    return
                }
                root._elapsed %= root.clip.duration
            }
            var next = Math.floor(root._elapsed)
            if (next !== root.frame)
                root._render(next)
        }
    }

    function keysFor(target, channel) {
        var track = Animation.trackFor(clip,target,channel)
        return track ? track.keys : []
    }

    function setKeyframes(target, channel, keys) {
        if (rig.rest[target] && !Skeleton.supports(rig.rest[target],channel))
            return _fail(qsTr("仅根骨骼可平移，骨骼不可缩放"))
        if (!canAnimate(_rest[target])) return _fail(qsTr("目标不存在、已锁定或已蒙皮"))
        try {
            return _replace(Animation.mergeTrack(clip,target,channel,keys,interpolation,controlPoints))
        } catch (e) {
            return _fail(e.message)
        }
    }

    function deleteKeyframes(target, channel, frames) {
        var keys = keysFor(target,channel)
        if (!Array.isArray(frames) || !frames.length || !frames.every(function(f) {
            return keys.some(function(k) { return k.frame === f })
        })) return _fail(qsTr("找不到指定的关键帧"))
        return _replace(Animation.replaceTrack(clip,target,channel,keys.filter(function(k) {
            return frames.indexOf(k.frame) < 0
        })))
    }

    function setInterpolation(target, channel, at, name, points) {
        var key = keysFor(target,channel).find(function(k) { return k.frame === at })
        if (!key) return _fail(qsTr("请先选择关键帧"))
        return setKeyframes(target,channel,[{frame:at,value:key.value,interpolation:name,controlPoints:points}])
    }

    function moveKey(target, channel, from, to) {
        var keys = keysFor(target,channel)
        var old = keys.find(function(k) { return k.frame === from })
        if (!old) return _fail(qsTr("找不到指定的关键帧"))
        if (from === to) return true
        if (keys.some(function(k) { return k.frame === to }))
            return _fail(qsTr("该位置已有关键帧"))
        try {
            Animation.checkFrame(to,clip.duration)
            var moved = keys.filter(function(k) { return k.frame !== from })
            moved.push(Object.assign({},old,{frame:to}))
            moved.sort(function(a,b) { return a.frame-b.frame })
            return _replace(Animation.replaceTrack(clip,target,channel,moved),to)
        } catch (e) {
            return _fail(e.message)
        }
    }

    function _record(next, obj, channel, absolute) {
        var offset = Animation.relative(_rest[obj.uuid],channel,absolute)
        var old = Animation.trackFor(next,obj.uuid,channel)
        var existing = old && old.keys.find(function(k) { return k.frame === frame })
        var key = Object.assign({},existing || {},{frame:frame,value:offset})
        return Animation.mergeTrack(next,obj.uuid,channel,[key],interpolation,controlPoints)
    }

    function setPose(target, channel, value) {
        var rest = _rest[target]
        if (rig.rest[target]) return setFK(target,channel,value)
        if (!canAnimate(rest) || channels.indexOf(channel) < 0 || !Number.isFinite(value)
                || (channel.startsWith("scale.") && !(value*Animation.channelValue(rest,channel) > 0)))
            return _fail(qsTr("目标或变换值无效"))
        pause()
        var obj = preview.objectById[rest.id]
        if (Animation.channelValue(obj,channel) === value && !poseModified) return true
        if (autoKey) {
            try {
                return _replace(_record(clip,obj,channel,value))
            } catch (e) {
                return _fail(e.message)
            }
        }
        Animation.writeChannel(obj,channel,value)
        preview._touchSubtree(obj,"transform")
        preview._refreshInteraction()
        poseModified = true
        error = ""
        ++revision
        return true
    }

    function finishGizmo() {
        pause()
        // TransformGizmo committed a preview-only edit. Whack's separate
        // history holds just the authored keys, never that model snapshot.
        preview.undoStack = []
        preview.redoStack = []
        preview.dirty = false
        if (autoKey) return keySelection()
        poseModified = true
        ++revision
        return true
    }

    function keySelection() {
        if (boneDraft) return finishBones(boneDraft,true)
        if (joint) return recordBone()
        var selected = preview.selectedObjects()
        if (!selected.length) return _fail(qsTr("请先选择对象"))
        var next = clip
        try {
            for (var obj of selected) {
                if (!canAnimate(obj)) return _fail(qsTr("对象已锁定或已蒙皮"))
                for (var channel of channels)
                    next = _record(next,obj,channel,Animation.channelValue(obj,channel))
            }
            return _replace(next)
        } catch (e) {
            return _fail(e.message)
        }
    }

    function deleteSelectionKeys() {
        if (!clip) return _fail(qsTr("请先载入场景"))
        var selected = new Set(joint ? [boneTarget] : preview.selectedObjects().map(function(o) { return o.uuid }))
        var next = clip
        for (var track of clip.tracks) {
            if (!selected.has(track.target)) continue
            var keep = track.keys.filter(function(k) { return k.frame !== frame })
            if (keep.length !== track.keys.length)
                next = Animation.replaceTrack(next,track.target,track.channel,keep)
        }
        if (next === clip) return _fail(qsTr("当前帧没有选中对象的关键帧"))
        return _replace(next)
    }
}
