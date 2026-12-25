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
        compare(parts.length, animator.scene.objects.length)
        compare(parts[0].clips.length, 2)
        compare(parts[0].clips[1].extras.loop, true)
        compare(parts[0].clips[0].channels.length, 4)
        compare(parts[0].clips[0].channels[0].times.length, 121)
        compare(animator.serializeProject(), original)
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

    function test_skinnedScene() {
        var anim = fixture()
        anim.scene.objects[0].skin = {enabled:true}
        var failed = false
        try { Export.parts(anim) } catch (error) { failed = true }
        verify(failed)
    }
}
