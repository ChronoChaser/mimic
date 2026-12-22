import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/mesh.js" as Mesh
import "../theme"

Node {
    id: root
    property var editor: null

    visible: editor ? (editor.showSkeleton && editor.boneVisuals.length > 0) : false

    Component.onCompleted: rebuildVisuals()
    onEditorChanged: rebuildVisuals()

    function rebuildVisuals() {
        if (!editor) {
            lineGeometry.clearGeometry()
            return
        }
        var visuals = editor.boneVisuals
        if (visuals.length === 0) {
            lineGeometry.clearGeometry()
            return
        }
        var positions = []
        var colors = []
        var indices = []
        var activeColor = Ui.parseHex(Ui.accentBright)
        var idleColor = Ui.parseHex(Ui.bone)
        for (var i = 0; i < visuals.length; ++i) {
            var b = visuals[i]
            var base = positions.length / 3
            positions.push(b.startX, b.startY, b.startZ, b.endX, b.endY, b.endZ)
            var c = b.id === editor.activeBoneId ? activeColor : idleColor
            for (var k = 0; k < 2; ++k)
                colors.push(c[0] / 255, c[1] / 255, c[2] / 255, 1)
            indices.push(base, base + 1)
        }
        var bounds = Mesh.positionsBounds(positions)
        lineGeometry.setLineData(Mesh.lineData(positions, colors, []).buffer,
                                 new Uint32Array(indices).buffer,
                                 Qt.vector3d(bounds.min[0], bounds.min[1], bounds.min[2]),
                                 Qt.vector3d(bounds.max[0], bounds.max[1], bounds.max[2]))
    }

    MeshGeometry { id: lineGeometry }

    PrincipledMaterial {
        id: lineMaterial
        baseColor: "#FFFFFF"
        vertexColorsEnabled: true
        lighting: PrincipledMaterial.NoLighting
        alphaMode: PrincipledMaterial.Blend
        opacity: root.editor && root.editor.selectionMode === "bone" ? 0.95 : 0.45
        lineWidth: 1
    }

    PrincipledMaterial {
        id: jointIdle
        baseColor: Ui.joint
        lighting: PrincipledMaterial.NoLighting
        opacity: root.editor && root.editor.selectionMode === "bone" ? 0.9 : 0.4
        alphaMode: PrincipledMaterial.Blend
    }

    PrincipledMaterial {
        id: jointHover
        baseColor: Ui.info
        lighting: PrincipledMaterial.NoLighting
    }
    PrincipledMaterial {
        id: jointActive
        baseColor: Ui.accentBright
        lighting: PrincipledMaterial.NoLighting
        opacity: 1
        alphaMode: PrincipledMaterial.Blend
    }

    PrincipledMaterial {
        id: ikMaterial
        baseColor: "#59C3E6"
        lighting: PrincipledMaterial.NoLighting
        opacity: 1
        alphaMode: PrincipledMaterial.Blend
    }

    Model {
        geometry: lineGeometry
        materials: lineMaterial
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -1.0
    }

    Repeater3D {
        model: root.editor ? root.editor.boneVisuals : []
        delegate: Node {
            id: jointNode
            property bool active: root.editor && modelData.id === root.editor.activeBoneId
            position: Qt.vector3d(modelData.x, modelData.y, modelData.z)
            Model {
                source: "#Sphere"
                scale: {
                    var r = jointNode.active ? 0.052 : 0.032
                    return Qt.vector3d(r / 100, r / 100, r / 100)
                }
                materials: [root.editor.hoveredBoneId === modelData.id ? jointHover : jointNode.active ? jointActive : jointIdle]
                pickable: false
                castsShadows: false
                receivesShadows: false
                depthBias: -2.0
            }
        }
    }

    Model {
        visible: root.editor ? (root.editor.bonePreviewActive
                                && root.editor.ikTargetActive) : false
        position: root.editor ? root.editor.ikTargetWorld : Qt.vector3d(0, 0, 0)
        source: "#Sphere"
        scale: Qt.vector3d(0.00075, 0.00075, 0.00075)
        materials: [ikMaterial]
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -3.0
    }

    Connections {
        target: Ui
        function onTableChanged() { Qt.callLater(root.rebuildVisuals) }
    }

    Connections {
        target: root.editor
        enabled: root.editor !== null
        function onSkeletonChanged() { root.rebuildVisuals() }
        function onActiveBoneIdChanged() { root.rebuildVisuals() }
        function onSelectionModeChanged() { root.rebuildVisuals() }
    }
}
