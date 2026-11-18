import QtQuick
import QtQuick3D

Node {
    id: layer
    property var editor: null
    property var nodes: ({})
    property int nodeCount: 0

    Component {
        id: meshNodeComponent
        MeshNode {
            editor: layer.editor
        }
    }

    function addNode(id) {
        if (!editor || !editor.objectById[id] || nodes[id])
            return
        if (!editor.objectById[id].mesh)
            return
        var node = meshNodeComponent.createObject(layer, {
            objectId: id,
            editor: editor
        })
        if (node)
            nodes[id] = node
    }

    function removeNode(id) {
        var node = nodes[id]
        if (!node)
            return
        delete nodes[id]
        node.destroy()
    }

    function syncAll() {
        for (var key in nodes) {
            if (nodes[key])
                nodes[key].destroy()
        }
        nodes = ({})
        if (!editor)
            return
        for (var i = 0; i < editor.objects.length; ++i)
            addNode(editor.objects[i].id)
    }

    function nodeFor(id) {
        return nodes[id] || null
    }

    Component.onCompleted: syncAll()
    onEditorChanged: syncAll()

    Connections {
        target: layer.editor
        enabled: layer.editor !== null
        function onObjectAdded(id) {
            layer.addNode(id)
        }
        function onObjectRemoved(id) {
            layer.removeNode(id)
        }
        function onSceneReloaded() {
            layer.syncAll()
        }
    }
}
