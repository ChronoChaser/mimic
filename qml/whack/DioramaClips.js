.pragma library
.import "../js/identity.js" as Identity
.import "animation.js" as Animation

function track(node, channel, pairs) {
    return {target:node.uuid,channel:channel,keys:pairs.map(function(pair) {
        return {frame:pair[0],value:pair[1],interpolation:pair[2] || "easeInOut"}
    })}
}

function load(anim, assets) {
    var editor = anim.editor
    var rig = editor.buildDiorama(true)
    // Leave space for the jump and for the bottom edge of the platform.
    editor.cameraDistance = Math.max(9.45, editor.cameraDistance)
    if (editor.objectCollapsedIds[rig.chest.id]) editor.toggleObjectExpanded(rig.chest.id)
    if (assets) {
        for (var mat of editor.materials)
            if (mat.texture) mat.texture = assets.importImage(mat.texture)
    }
    editor.selectObject(rig.face.id,false,false)
    var hinge=editor.bones[0], tail=editor.bones.slice(1)
    var jump=[[0,0],[50,0,"easeOut"],[58,.28,"easeIn"],[67,0],[72,.04],[78,0]]
    var lean=[[0,0],[42,.12],[50,.12],[66,-.21],[87,-.21],[120,0]]
    var surprise = Animation.newClip([],qsTr("发现宝箱了！"),120,30,false)
    // The lid stays ajar to clear the eyes. Mimi leans in, then flinches
    // a few frames after the lid springs up and the tail follows her jump.
    surprise.tracks = [
        track(hinge,"rotation.x",[[0,0],[29,-3],[42,1],[49,-38,"easeOut"],[57,-18],[66,-26],[87,-6],[120,0]]),
        track(rig.face,"rotation.x",[[0,0],[37,12],[50,12],[57,-17],[69,-7],[94,3],[120,0]]),
        track(rig.mimi,"position.y",jump),
        track(rig.mimi,"position.x",lean),
        track(tail[0],"position.y",jump),
        track(tail[0],"position.x",lean),
        track(tail[0],"rotation.y",[[0,0],[19,-9],[39,7],[52,-4],[62,15],[75,-9],[98,6],[120,0]]),
        track(rig.face,"rotation.z",[[0,0],[34,-8],[49,-8],[64,11],[93,8],[120,0]])
    ]
    // Stagger the recoil from the base of the tail to its tip.
    for (var i=0; i<tail.length; ++i) {
        var t=46+3*i
        surprise.tracks.push(track(tail[i],"rotation.z",[[0,0],[t,0],[t+8,13],[t+18,-5],[t+32,0]]))
    }
    surprise.annotations=[{uuid:Identity.uuid(),sourceId:"ann-2",target:hinge.uuid,start:42,end:58,
                            from:[0,.5,0],to:[0,.85,0],content:qsTr("箱盖弹开，尾巴从根部依次翘起")}]
    var peek = Animation.newClip([surprise],qsTr("假装没看见"),90,30,true)
    peek.tracks = [
        track(hinge,"rotation.x",[[0,0],[32,-8],[43,-8],[51,0],[90,0]]),
        track(rig.face,"rotation.y",[[0,0],[21,-16],[39,-16],[58,5],[90,0]]),
        track(tail[0],"rotation.y",[[0,0],[22,-10],[45,0],[68,10],[90,0]])
    ]
    return anim.captureExample([surprise,peek])
}
