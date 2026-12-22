import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/mesh.js" as Mesh
import "../theme"

Node {
    id: root
    property var editor: null
    property bool ready: false

    Component.onCompleted: build()
    onEditorChanged: if (editor) build()

    function build() {
        if (!editor || ready)
            return
        var grid = Mesh.buildGridData(48, 1, Ui.grid.minor, Ui.grid.major)
        gridGeometry.setLineData(grid.data, grid.indices, grid.min, grid.max)
        ready = true
    }

    Connections {
        target: Ui
        function onGridChanged() {
            root.ready = false
            root.build()
        }
    }

    MeshGeometry { id: gridGeometry }

    // Grid only: the old opaque y=0 floor hid geometry below the ground.
    // Keeping the grid as lines preserves spatial reference without occluding
    // the model from above or below.
    Model {
        geometry: gridGeometry
        pickable: false
        castsShadows: false
        receivesShadows: false
        y: -0.001
        visible: root.editor ? root.editor.showGrid : true
        materials: PrincipledMaterial {
            baseColor: "#FFFFFF"
            vertexColorsEnabled: true
            lighting: PrincipledMaterial.NoLighting
            alphaMode: PrincipledMaterial.Blend
            opacity: 0.55
            lineWidth: 1
        }
    }
}
