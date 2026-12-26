import QtQuick
import QtTest
import "../qml/whack"
import "../qml/whack/Tools.js" as Tools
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

        function test_restSceneIndependentOfPreview() {
            var rest = anim.serializeProject()
            target.position[0] = 100
            compare(anim.scene.objects[0].position[0], 3)
            compare(anim.serializeProject(), rest)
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
            var hinge = anim.rig.ordered[0]
            fuzzyCompare(hinge.rotation[0],-13,0.001)
            verify(anim.seek(49))
            fuzzyCompare(anim.getBones(49)[0].rotation[0],-51,0.001)
            verify(anim.visibleNotes.length===1)
            var mimi = anim.scene.objects.find(function(o){return o.name==="Mimi"})
            verify(anim.canAnimate(mimi))
            var jump = anim.getPose(58).find(function(o){return o.id===mimi.id})
            fuzzyCompare(anim.getBones(58)[1].head[1]-anim.rig.ordered[1].position[1],
                         jump.position[1]-mimi.position[1],0.00001)
            verify(anim.selectClip("clip-2"))
            verify(anim.seek(32))
            fuzzyCompare(anim.getBones(32)[0].rotation[0],-21,0.001)
            compare(anim.getPose(0),anim.getPose(90))
            compare(anim.getBones(0),anim.getBones(90))
            verify(!anim.dirty && !anim.canUndo)
        }

        function test_manualIK() {
            var base = editor.addBone({head:[0,0,0], length:1, limit:180})
            var tip = editor.addBone({head:[0,1,0], length:1, limit:180})
            verify(anim.captureScene())
            anim.selectJoint(tip.uuid)
            var saved = anim.serializeProject()
            verify(anim.setIK(tip.uuid,[1,1,0],base.uuid,"+X"))
            verify(anim.poseModified && !anim.canUndo)
            compare(anim.serializeProject(),saved)
            fuzzyCompare(editor.boneTailWorld(tip.id)[0],1,0.001)
            verify(anim.seek(20))
            verify(!anim.poseModified)
            compare(editor.boneTailWorld(tip.id),[0,2,0])
            verify(anim.setIK(tip.uuid,[1,1,0],base.uuid,"+X"))
            verify(anim.keySelection())
            compare(anim.clip.tracks.map(function(t){return t.channel}),["rotation.z","rotation.z"])
            compare(anim._undo.length,1)
            verify(anim.undo())
            compare(anim.serializeProject(),saved)
            verify(anim.setIK(tip.uuid,[0,2,0],base.uuid,"+X"))
            verify(!anim.poseModified && !anim.canUndo)
            verify(anim.setFK(base.uuid,"rotation.z",90))
            verify(anim.setFK(tip.uuid,"rotation.x",15))
            verify(anim.keySelection())
            compare(anim.clip.tracks.length,2)
            compare(anim._undo.length,1)
        }

        function test_mixedRigHistory() {
            anim.autoKey = true
            var base = editor.addBone({head:[0,0,0], length:1, limit:180})
            var tip = editor.addBone({head:[0,1,0], length:1, limit:180})
            verify(anim.captureScene())
            var obj = target.uuid
            verify(anim.setKeyframes(obj,"position.x",[{frame:0,value:0},{frame:20,value:4}]))
            verify(anim.seek(20))
            verify(anim.setFK(base.uuid,"rotation.z",20))
            compare(anim.clip.tracks.length,2)
            var fk = anim.serializeProject(), count = anim._undo.length
            verify(anim.setIK(tip.uuid,[1,1,0],base.uuid,"+X",true))
            compare(anim._undo.length,count)
            compare(anim.serializeProject(),fk)
            Tools.call(anim,"solve_ik",{target:tip.uuid,point:[1,1,0],root:base.uuid,bend:"+X"})
            compare(anim._undo.length,count+1)
            compare(anim.clip.tracks.length,3)
            var end = editor.boneTailWorld(tip.id)
            fuzzyCompare(end[0],1,0.005)
            fuzzyCompare(end[1],1,0.005)
            var solved = anim.serializeProject()
            verify(anim.undo())
            compare(anim.serializeProject(),fk)
            verify(anim.redo())
            compare(anim.serializeProject(),solved)
            verify(anim.setFK(tip.uuid,"rotation.z",15))
            fuzzyCompare(editor.boneLocalEuler(tip.id)[2],15,0.001)
            verify(anim.undo())
            compare(anim.serializeProject(),solved)
            verify(!anim.setIK(base.uuid,[1,1,0],tip.uuid))
            verify(!anim.setKeyframes(tip.uuid,"position.x",[{frame:0,value:1}]))
            verify(!anim.setKeyframes(base.uuid,"scale.y",[{frame:0,value:1}]))
            compare(anim.serializeProject(),solved)
            verify(anim.loadProject(solved),anim.error)
            verify(anim.seek(20))
            compare(editor.objectById[target.id].position[0],7)
            compare(editor.boneTailWorld(tip.id),end)
            var malformed=JSON.parse(solved)
            malformed.scene.bones[0].parentId=tip.id
            verify(!anim.loadProject(JSON.stringify(malformed)))
            compare(anim.serializeProject(),solved)
        }

        function test_worldAndLocalFkWithRotatedParent() {
            var parent=editor.addBone({head:[0,0,0],length:1,limit:180})
            var child=editor.addBone({head:[0,1,0],length:1,limit:180})
            verify(anim.captureScene())
            anim.autoKey=true
            verify(anim.setFK(parent.uuid,"rotation.z",90))
            verify(anim.selectJoint(child.uuid))
            // Parent maps child-local X onto world Y.
            anim.turnBone([0,1,0],30,null,false)
            fuzzyCompare(anim.bonePose().rotation[0],30,.001)
            compare(anim.clip.tracks.length,2)
            verify(anim.undo())
            anim.turnBone([1,0,0],30,null,false)
            fuzzyCompare(anim.bonePose().rotation[1],-30,.001)
            compare(anim.clip.tracks.length,2)
            verify(anim.undo())
            compare(anim.clip.tracks.length,1)
        }

        function test_ringAndAttachedNote() {
            anim.autoKey = true
            var base = editor.addBone({head:[0,0,0],length:1})
            var tip = editor.addBone({head:[0,1,0],length:1})
            verify(anim.captureScene())
            verify(anim.selectJoint(base.uuid))
            verify(anim.saveNote({target:tip.uuid,start:0,end:30,content:"follow the hand"}))
            var initial = anim.serializeProject()
            var draft = anim.turnBone([0,0,1],45,null,true)
            compare(anim.serializeProject(),initial)
            verify(anim.seek(0))
            compare(anim.visibleNotes[0].point,[0,1,0])
            anim.turnBone([0,0,1],90,draft,false)
            compare(anim.clip.tracks.length,1)
            verify(anim.clip.tracks.every(function(t){return t.target===base.uuid}))
            fuzzyCompare(anim.visibleNotes[0].point[0],-1,0.0001)
            verify(anim.undo())
            compare(anim.serializeProject(),initial)
            var invalid = JSON.parse(initial).scene
            invalid.bones[0].parentId = tip.id
            verify(!anim.importScene(JSON.stringify(invalid)))
            compare(anim.serializeProject(),initial)
            compare(editor.bones[0].parentId,"")
        }

        function test_clipNotesAndLegacy() {
            var legacy=JSON.parse(anim.serializeProject())
            legacy.version=1
            verify(anim.loadProject(JSON.stringify(legacy)),anim.error)
            var n=Tools.call(anim,"save_annotation",{target:target.uuid,content:"turn",
                    start:5,end:15,from:[0,0,0],to:[0,2,0]}).structuredContent.annotation
            compare(anim.visibleNotes.length,0)
            verify(anim.seek(10))
            fuzzyCompare(anim.visibleNotes[0].point[1],1,0.0001)
            verify(!anim.updateClip({duration:12}))
            verify(!anim.saveNote({target:"missing",content:"broken",start:0,end:1}))
            var saved=anim.serializeProject()
            verify(anim.createClip())
            compare(anim.annotations.length,0)
            verify(anim.undo())
            compare(anim.visibleNotes[0].uuid,n.uuid)
            verify(anim.removeNote(n.uuid))
            compare(anim.annotations.length,0)
            verify(anim.undo())
            verify(anim.loadProject(saved),anim.error)
            compare(anim.annotations[0].content,"turn")
            verify(anim.seek(16))
            compare(anim.visibleNotes.length,0)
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
