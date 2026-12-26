import QtQuick
import QtTest 6.0
import "../qml/whack"
import "../qml/whack/DioramaClips.js" as Demo
import "../qml/whack/Export.js" as Export
import "../qml/js/mesh.js" as Mesh

TestCase {
    name: "WhackExport"
    Animator { id: animator }

    function test_embeddedDemo() {
        verify(Demo.load(animator), animator.error)
        var original = animator.serializeProject()
        var parts = Export.parts(animator)
        verify(parts.length > animator.scene.objects.length)
        compare(parts[0].clips.length, 2)
        compare(parts[0].clips[1].extras.loop, true)
        verify(parts[0].clips[0].channels.length > 4)
        compare(parts[0].clips[0].channels[0].times.length, 121)
        verify(animator.seek(49))
        compare(animator.visibleNotes.length,1)
        var skins = parts.filter(function(p){return !!p.skin})
        verify(skins.length>1)
        var hinge = animator.rig.ordered[0]
        var lid = skins.find(function(p){return p.skin.joints.length===1})
        compare(lid.skin.matrices.length,16)
        compare(lid.skin.weights.length,lid.positions.length/3*4)
        compare(parts[lid.skin.joints[0]].node.extras.uuid,hinge.uuid)
        compare(parts[0].clips[0].channels[0].node,lid.skin.joints[0])
        compare(animator.serializeProject(),original)
        verify(animator.loadProject(original),animator.error)
        verify(animator.seek(49))
        verify(animator.selectJoint(hinge.uuid))
        verify(animator.recordBone())
    }

    function test_skinnedScene() {
        var anim = fixture()
        anim.scene.objects[0].skin = {enabled:true}
        var failed = false
        try { Export.parts(anim) } catch (error) { failed = true }
        verify(failed)
    }

    function fixture() {
        var root = {kind:"group", id:"group-1", uuid:"a", name:"Parent",
                    position:[3,0,0], rotation:[0,0,0], scale:[1,1,1]}
        var box = {kind:"box", id:"box-1", uuid:"b", name:"Child", parentId:root.id,
                   position:[0,4,0], rotation:[0,0,0], scale:[1,1,1]}
        var live = {uuid:box.uuid, position:[10,9,8], mesh:Mesh.create("box",{}), material:{}}
        var clip = {name:"Turn", duration:1, fps:30, uuid:"test", loop:false, tracks:[
            {target:"b",channel:"rotation.z",keys:[
                {frame:0,value:0,interpolation:"linear"}, {frame:1,value:720}]},
            {target:"a",channel:"position.y",keys:[
                {frame:0,value:0,interpolation:"step"}, {frame:1,value:10}]}]}
        return {scene:{objects:[box,root]}, clips:[clip],
                editor:{objectById:{"box-1":live, "group-1":root}}}
    }

    function test_fastTurnAndStep() {
        var parts = Export.parts(fixture())
        compare(parts[0].parent, 1)
        compare(parts[0].node.translation, [0,4,0])
        compare(parts[1].parent, -1)
        verify(parts[1].group)
        var turn = parts[0].clips[0].channels[0]
        compare(turn.path, "rotation")
        compare(turn.times.length, 9)
        compare(turn.times[8], 1/30)
        for (var i = 0; i < turn.times.length; ++i) {
            fuzzyCompare(turn.values[4*i+2], Math.sin(i*Math.PI/4), .00001)
            fuzzyCompare(turn.values[4*i+3], Math.cos(i*Math.PI/4), .00001)
        }
        var step = parts[0].clips[0].channels[1]
        compare(step.path, "translation")
        compare(step.interpolation, "STEP")
        compare(step.values, [3,0,0,3,10,0])
    }
}
