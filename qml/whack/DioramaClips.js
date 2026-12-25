.pragma library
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
    editor.selectObject(rig.lid.id,false,false)
    var surprise = Animation.newClip([],qsTr("发现宝箱了！"),120,30,false)
    // The lid stays ajar to clear the eyes. Mimi leans in, then flinches
    // a few frames after the lid springs up and the tail follows her jump.
    surprise.tracks = [
        track(rig.lid,"rotation.x",[[0,0],[29,-3],[42,1],[49,-38,"easeOut"],[57,-18],[66,-26],[87,-6],[120,0]]),
        track(rig.face,"rotation.x",[[0,0],[37,12],[50,12],[57,-17],[69,-7],[94,3],[120,0]]),
        track(rig.mimi,"position.y",[[0,0],[50,0,"easeOut"],[58,.28,"easeIn"],[67,0],[72,.04],[78,0]]),
        track(rig.mimi,"position.x",[[0,0],[42,.12],[50,.12],[66,-.21],[87,-.21],[120,0]]),
        track(rig.tail,"rotation.y",[[0,0],[19,-9],[39,7],[52,-4],[62,15],[75,-9],[98,6],[120,0]]),
        track(rig.face,"rotation.z",[[0,0],[34,-8],[49,-8],[64,11],[93,8],[120,0]])
    ]
    var peek = Animation.newClip([surprise],qsTr("假装没看见"),90,30,true)
    peek.tracks = [
        track(rig.lid,"rotation.x",[[0,0],[32,-8],[43,-8],[51,0],[90,0]]),
        track(rig.face,"rotation.y",[[0,0],[21,-16],[39,-16],[58,5],[90,0]]),
        track(rig.tail,"rotation.y",[[0,0],[22,-10],[45,0],[68,10],[90,0]])
    ]
    return anim.captureExample([surprise,peek])
}
