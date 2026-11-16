import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/mesh.js" as Mesh
import "../js/theme.js" as Ui

Node {
    id: root
    property var editor: null
    property bool ready: false

    Component.onCompleted: build()
    onEditorChanged: if (editor) build()

    function build() {
        if (!editor || ready)
            return
        var floor = Mesh.buildGroundPlaneData(220)
        floorGeometry.setTriangleData(floor.data, floor.indices, floor.min, floor.max)
        var grid = Mesh.buildGridData(48, 1)
        gridGeometry.setLineData(grid.data, grid.indices, grid.min, grid.max)
        ready = true
    }

    MeshGeometry { id: floorGeometry }
    MeshGeometry { id: gridGeometry }

    Model {
        geometry: floorGeometry
        pickable: false
        castsShadows: false
        receivesShadows: true
        y: -0.006
        materials: PrincipledMaterial {
            baseColor: "#171B21"
            roughness: 0.94
            metalness: 0.0
            specularAmount: 0.08
            lighting: PrincipledMaterial.FragmentLighting
        }
    }

    Model {
        geometry: gridGeometry
        pickable: false
        castsShadows: false
        receivesShadows: false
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
