import QtQuick
import QtTest
import "../qml/whack"
import "../qml/whack/DioramaClips.js" as Demo

Item {
    width: 640
    height: 480
    Animator { id: anim }
    TestCase {
        name: "WhackAnimator"
        when: windowShown
        property var target
        property var editor: anim.editor
        function init() {
            anim.autoKey = false
            anim.interpolation = "easeInOut"
            editor.newScene()
            target = editor.addPrimitive("box",{position:[3,0,1],rotation:[0,5,0],scale:[2,1,1]})
            verify(anim.captureScene())
            anim.markSaved()
        }

        function test_scrubAndRoundTrip() {
            var uid = target.uuid
            verify(anim.setKeyframes(uid,"rotation.y",[
                {frame:50,value:720},{frame:10,value:0,interpolation:"linear"}]), anim.error)
            verify(anim.seek(30))
            compare(target.rotation[1],365)
            compare(anim.getPose(50)[0].rotation[1],725)
            compare(anim.getPose(0)[0].rotation[1],5)
            compare(target.rotation[1],365)
            verify(anim.setPose(uid,"position.x",29))
            verify(anim.poseModified)
            var serialized = anim.serializeProject()
            var project = JSON.parse(serialized)
            compare(project.scene.objects[0].position[0],3)
            compare(project.scene.objects[0].rotation[1],5)
            verify(anim.seek(60))
            compare(target.rotation[1],725)
            compare(target.position[0],3)
            verify(!anim.poseModified)
            verify(anim.seek(30))
            compare(target.rotation[1],365)
            verify(anim.loadProject(serialized), anim.error)
            verify(!anim.dirty && !anim.canUndo)
            compare(anim.clip.tracks[0].target,uid)
            compare(anim.getPose(30)[0].rotation[1],365)
            compare(anim.getPose(30)[0].position[0],3)
        }

        function test_captureAndAutoKey() {
            verify(anim.keySelection(),anim.error)
            compare(anim.clip.tracks.length,9)
            verify(anim.seek(30))
            verify(anim.setPose(target.uuid,"scale.x",6))
            verify(anim.keySelection())
            compare(anim.keysFor(target.uuid,"scale.x")[1].value,3)
            compare(anim.getPose(15)[0].scale[0],4)
            anim.autoKey = true
            verify(anim.seek(60))
            verify(anim.setPose(target.uuid,"position.x",10))
            compare(anim.keysFor(target.uuid,"position.x")[2].value,7)
            anim.markSaved()
            editor.beginUserEdit("move")
            editor.translateSelection([2,0,0])
            editor.endUserEdit()
            verify(anim.finishGizmo())
            compare(anim.getPose(60)[0].position[0],12)
            verify(!editor.canUndo())
            verify(anim.undo())
            compare(target.position[0],10)
            verify(!anim.dirty)
            verify(anim.redo())
            compare(target.position[0],12)
            verify(anim.deleteSelectionKeys())
            compare(anim.getPose(60)[0].position[0],3)
        }

        function test_multiTurnGizmo() {
            editor.setTransformTool("rotate")
            editor.beginUserEdit("rotate")
            for (var i=0;i<24;++i)
                editor.rotateSelection([0,0,1],30)
            editor.endUserEdit()
            verify(anim.finishGizmo())
            fuzzyCompare(target.rotation[2],720,.0001)
            verify(anim.keySelection())
            fuzzyCompare(anim.keysFor(target.uuid,"rotation.z")[0].value,720,.0001)
        }

        function test_curveTypes() {
            for (var preset of anim.presets) {
                compare(anim.easing(preset,0),0)
                compare(anim.easing(preset,1),1)
                verify(Number.isFinite(anim.easing(preset,.35)))
            }
            fuzzyCompare(anim.easing("bezier",.5,[.42,0,.58,1]),.5,.00001)
            fuzzyCompare(anim.easing("bezier",.125,[0,1,0,1]),.875,.00001)
            verify(anim.setKeyframes(target.uuid,"scale.x",[
                {frame:0,value:1,interpolation:"back"}, {frame:60,value:.01}]))
            verify(anim.getPose(40)[0].scale[0] > 0)
            verify(anim.setInterpolation(target.uuid,"scale.x",0,"step"))
            compare(anim.getPose(59)[0].scale[0],2)
            compare(anim.getPose(60)[0].scale[0],.02)
            verify(anim.setInterpolation(target.uuid,"scale.x",0,"bezier",[0,1,0,1]))
            var stored = anim.serializeProject()
            verify(anim.loadProject(stored),anim.error)
            compare(anim.clip.tracks[0].keys[0].controlPoints,[0,1,0,1])
        }

        function test_clipIsolationAndHistory() {
            var firstUuid = anim.clip.uuid
            verify(anim.setKeyframes(target.uuid,"position.z",[{frame:0,value:1}]))
            verify(anim.createClip("降落",20,24,true))
            verify(anim.updateClip({name:"着陆",loop:false}))
            compare(anim.clip.name,"着陆")
            compare(target.position[2],1)
            verify(anim.selectClip("clip-1"))
            compare(target.position[2],2)
            verify(anim.deleteClip())
            compare(anim.activeClipId,"clip-2")
            verify(anim.createClip())
            compare(anim.activeClipId,"clip-1")
            verify(anim.clip.uuid !== firstUuid)
            verify(anim.undo() && anim.undo())
            compare(anim.clip.uuid,firstUuid)
            compare(target.position[2],2)
        }

        function test_invalidEditsAreAtomic() {
            var uid = target.uuid, channel = "position.z"
            verify(anim.setKeyframes(uid,channel,[{frame:0,value:1},{frame:60,value:3}]))
            var stored = anim.serializeProject()
            verify(!anim.updateClip({duration:30}))
            verify(!anim.moveKey(uid,channel,0,60))
            verify(!anim.moveKey(uid,channel,0,-1))
            verify(!anim.deleteKeyframes(uid,channel,[0,10]))
            verify(!anim.setKeyframes(uid,channel,[{frame:30,value:9},{frame:32,value:NaN}]))
            verify(!anim.setKeyframes(uid,channel,[{frame:0,value:1},{frame:0,value:3}]))
            verify(!anim.setKeyframes(uid,"scale.y",[{frame:30,value:0}]))
            verify(!anim.setInterpolation(uid,channel,0,"bezier",[0,0,2,1]))
            verify(!anim.setKeyframes(target.id,channel,[{frame:30,value:9}]))
            var project = JSON.parse(stored)
            project.clips[0].tracks[0].target = target.id
            verify(!anim.loadProject(JSON.stringify(project)))
            project = JSON.parse(stored)
            delete project.scene.objects[0].position
            verify(!anim.loadProject(JSON.stringify(project)))
            compare(anim.serializeProject(),stored)
            verify(anim.moveKey(uid,channel,60,50))
            compare(anim.frame,50)
            verify(anim.undo())
            verify(anim.redo())
            compare(anim.frame,50)
            verify(anim.deleteKeyframes(uid,channel,[0,50]))
            compare(anim.clip.tracks.length,0)
            compare(target.position[2],1)
        }

        function test_diorama() {
            verify(Demo.load(anim), anim.error)
            compare(anim.clips.length,2)
            var lid = editor.activeObjectData
            compare(lid.name,qsTr("箱盖"))
            compare(lid.rotation[0],-13)
            verify(anim.seek(49))
            compare(lid.rotation[0],-51)
            verify(anim.selectClip("clip-2"))
            verify(anim.seek(32))
            compare(lid.rotation[0],-21)
            compare(anim.getPose(0),anim.getPose(90))
            verify(!anim.dirty && !anim.canUndo)
        }

        function test_playOnce() {
            verify(anim.updateClip({fps:60,duration:3,loop:false}))
            anim.markSaved()
            verify(anim.play())
            tryCompare(anim,"playing",false,2000)
            compare(anim.frame,3)
            verify(!anim.dirty)
        }
    }
}
