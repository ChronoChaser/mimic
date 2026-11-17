import QtQuick
import QtQuick3D
import "../js/theme.js" as Ui

Node {
    id: root
    property var editor: null

    visible: editor ? ((editor.selectionMode === "vertex"
                        || editor.activeTopologyTool === "merge"
                        || editor.activeTopologyTool === "face"
                        || editor.activeTopologyTool === "delete")
                       && editor.vertexPointData.length > 0) : false

    PrincipledMaterial {
        id: idleMaterial
        baseColor: "#D8D2C5"
        lighting: PrincipledMaterial.NoLighting
        opacity: 0.82
        alphaMode: PrincipledMaterial.Blend
    }

    PrincipledMaterial {
        id: selectedMaterial
        baseColor: Ui.accentBright
        lighting: PrincipledMaterial.NoLighting
        opacity: 1.0
        alphaMode: PrincipledMaterial.Blend
    }

    PrincipledMaterial {
        id: hoverMaterial
        baseColor: Ui.info
        lighting: PrincipledMaterial.NoLighting
        opacity: 1.0
        alphaMode: PrincipledMaterial.Blend
    }

    Repeater3D {
        model: root.editor ? root.editor.vertexPointData : []
        delegate: Model {
            source: "#Sphere"
            position: Qt.vector3d(modelData.x, modelData.y, modelData.z)
            scale: {
                var r = modelData.hovered ? 0.046
                        : (modelData.selected ? 0.036 : 0.025)
                return Qt.vector3d(r / 100, r / 100, r / 100)
            }
            materials: [modelData.hovered ? hoverMaterial
                        : (modelData.selected ? selectedMaterial : idleMaterial)]
            pickable: false
            castsShadows: false
            receivesShadows: false
            depthBias: -1.0
        }
    }
}
