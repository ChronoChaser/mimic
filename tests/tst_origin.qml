import QtQuick
import QtTest 6.0
import "../qml"
import "../qml/panels/inspector"
import "../qml/js/math3d.js" as M
import "../qml/js/mesh.js" as Mesh
import "../qml/js/mcptools.js" as Mcp

Item {
    width: 320
    height: 800
    Editor { id: editor }
    ObjectPage { id: objectPage; editor: editor }
    TestCase {
        name: "Origin"
        when: windowShown

        function init() {
            editor.newScene()
        }

        function closeVec(a, b) {
            verify(M.distance(a,b) < 0.00001, JSON.stringify(a) + " vs " + JSON.stringify(b))
        }

        function vertexWorld(obj, i) {
            return editor.objectWorldPoint(obj,Mesh.uniqueVertexPosition(obj.mesh,i))
        }

        function test_hierarchyAndUndo() {
            var group = editor.addGroup("Assembly")
            editor.setObjectTransform(group.id, {position:[2,3,4], rotation:[5,50,-47], scale:[1,2,.5]})
            var box = editor.addPrimitive("box", {parentId:group.id,position:[1,2,3],
                                                   rotation:[32,-23,37],scale:[2,.5,3]})
            var child = editor.addPrimitive("box", {parentId:box.id,position:[-1,0,2]})
            var nested = editor.addGroup("Nested")
            editor.setObjectParent(nested.id,child.id,true)
            var note = editor.annotationDraft([3,1,-2],box.id,[0,1,0])
            note.content = "Follow"
            note.type = "vector"
            note.vector = [1,-1,2]
            var record = editor.saveAnnotation(note,false)
            verify(editor.ensureObjectFaceUVs(box.id))
            var savedMesh = Mesh.clone(box.mesh)
            var points = []
            for (var i=0; i<box.mesh.uniqueToVertices.length; ++i)
                points.push(vertexWorld(box,i))
            var corner = vertexWorld(child,0)
            var oldOrigin = editor.objectWorldTransform(box).position
            var history = editor.undoStack.length
            var target = [2.5,-4,1.75]
            verify(editor.setObjectOrigin(box.id,target))
            compare(editor.undoStack.length,history+1)
            closeVec(editor.objectWorldTransform(box).position,target)
            for (var j=0; j<points.length; ++j) closeVec(vertexWorld(box,j),points[j])
            closeVec(vertexWorld(child,0),corner)
            closeVec(editor.objectWorldTransform(nested).position,[0,0,0])
            var savedNote = editor.annotation(record.id)
            closeVec(savedNote.position,note.position)
            closeVec(savedNote.vector,note.vector)
            closeVec(savedNote.normal,note.normal)
            compare(box.mesh.normals,savedMesh.normals)
            compare(box.mesh.uvs,savedMesh.uvs)
            editor.undo()
            closeVec(editor.objectWorldTransform(box.id).position,oldOrigin)
            closeVec(editor.annotation(record.id).position,note.position)
            editor.redo()
            closeVec(editor.objectWorldTransform(box.id).position,target)
            verify(editor.loadScene(editor.serializeScene(),""))
            closeVec(editor.objectWorldTransform(box.id).position,target)
            closeVec(vertexWorld(editor.objectById[child.id],0),corner)
            closeVec(editor.annotation(record.id).position,note.position)
            verify(editor.centerObjectOrigin(box.id))
            closeVec(editor.objectWorldTransform(box.id).position,oldOrigin)
            verify(editor.setObjectOrigin(group.id,[-1,2,-3]))
            closeVec(editor.objectWorldTransform(box.id).position,oldOrigin)
            closeVec(vertexWorld(editor.objectById[child.id],0),corner)
        }

        function test_componentsAndMcp() {
            var box = editor.addPrimitive("box", {position:[1,-2,3],rotation:[0,45,0]})
            var first = vertexWorld(box,0)
            editor.setSelectionMode("vertex")
            verify(!editor.originToComponents())
            editor.selectVertex(0,false,false)
            verify(editor.originToComponents())
            closeVec(objectPage.originWorld,first)
            editor.setSelectionMode("edge")
            editor.selectEdge(0,false,false)
            var middle = M.mul(M.add(vertexWorld(box,box.mesh.edges[0]),vertexWorld(box,box.mesh.edges[1])),.5)
            verify(editor.originToComponents())
            closeVec(objectPage.originWorld,middle)
            editor.setSelectionMode("face")
            editor.selectFaces([0],false,false)
            var center = editor.objectWorldPoint(box,Mesh.faceCenter(box.mesh,0))
            var result = Mcp.call(editor,"set_object_origin",{objectId:box.id,mode:"selection"})
            verify(!result.isError)
            closeVec(result.structuredContent.originWorld,center)
            closeVec(vertexWorld(box,0),first)
            var depth = editor.undoStack.length
            for (var args of [{position:["1",2,3]}, {mode:"bounds",position:[0,0,0]}, {mode:"missing"}]) {
                args.objectId = box.id
                verify(Mcp.call(editor,"set_object_origin",args).isError)
            }
            compare(editor.undoStack.length,depth)
        }

        function test_protectedOrigins() {
            var box = editor.addPrimitive("box")
            var target = [4,5,6]
            var depth = editor.undoStack.length
            verify(!editor.setObjectOrigin(box.id,[NaN,0,0]))
            verify(editor.setObjectOrigin(box.id,box.position))
            compare(editor.undoStack.length,depth)
            editor.setObjectLocked(box.id,true)
            verify(!editor.setObjectOrigin(box.id,target))
            editor.setObjectLocked(box.id,false)
            editor.addBone({head:[0,0,0]})
            verify(editor.enterBonePreview())
            verify(!editor.setObjectOrigin(box.id,target))
            editor.exitBonePreview()
            verify(editor.bindSkin())
            verify(!editor.setObjectOrigin(box.id,target))
        }
    }
}
