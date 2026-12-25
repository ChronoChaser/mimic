import QtQuick

DropArea {
    id: area
    required property var editor
    required property var targetAt
    anchors.fill: parent
    keys: ["application/x-mimic-material"]
    enabled: !!editor && !!editor.dragMaterialId

    function updateTarget(event) {
        editor.previewMaterialDrop(targetAt(event.x, event.y))
    }

    // Keep receiving moves over empty space, so the next mesh can become a target.
    onEntered: function(drag) { updateTarget(drag) }
    onPositionChanged: function(drag) { updateTarget(drag) }
    onExited: if (editor) editor.materialDropTarget = ""
    onDropped: function(drop) {
        var entry = editor.materialById[editor.dragMaterialId]
        if (entry && drop.getDataAsString(keys[0]) === entry.uuid
                && editor.dropMaterial(targetAt(drop.x, drop.y)))
            drop.accept(Qt.CopyAction)
    }
}
