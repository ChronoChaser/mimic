import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/math3d.js" as M
import "../js/mesh.js" as Mesh
import "../js/skin.js" as Skin
import "../js/theme.js" as Ui

Node {
    id: root
    property var editor: null
    property string objectId: ""
    property var objectData: null
    property bool selected: false
    property bool syncing: false

    onObjectIdChanged: syncAll()

    Component.onCompleted: syncAll()

    function handleChange(aspect) {
        if (aspect === "transform" || aspect === "skin") {
            syncTransform()
            if (aspect === "skin")
                syncGeometry()
            syncAppearance()
        } else if (aspect === "material") {
            syncGeometry()
            syncAppearance()
        } else if (aspect === "mesh") {
            syncGeometry()
            syncAppearance()
        } else if (aspect === "visibility" || aspect === "lock") {
            syncTransform()
            syncAppearance()
        }
    }

    function syncAll() {
        if (!editor || !objectId)
            return
        objectData = editor.objectById[objectId] || null
        if (!objectData) {
            visible = false
            return
        }
        syncTransform()
        syncGeometry()
        syncAppearance()
    }

    function syncTransform() {
        if (!objectData)
            return
        visible = editor ? editor.isObjectEffectiveVisible(objectData)
                         : objectData.visible !== false
        var world = editor ? editor.objectWorldTransform(objectData) : null
        if (!world)
            return
        position = Qt.vector3d(world.position[0], world.position[1], world.position[2])
        rotation = M.qtQuaternion(world.quaternion)
        scale = Qt.vector3d(world.scale[0], world.scale[1], world.scale[2])
    }

    function syncSelection() {
        selected = editor.isObjectSelected(objectId)
        syncAppearance()
    }

    function syncGeometry() {
        if (!objectData || !objectData.mesh)
            return
        var mesh = objectData.mesh
        var positions = mesh.vertices
        var normals = mesh.normals
        var uniquePositions = mesh.uniquePositions
        var skin = objectData.skin
        if (editor && Skin.validForBones(skin, editor.bones)) {
            var deformed = Skin.deform(mesh, skin, editor.bones, objectData,
                                                            editor.objectWorldTransform(objectData))
            if (deformed) {
                positions = deformed.positions
                normals = deformed.normals
                uniquePositions = deformed.uniquePositions
            }
        }

        var bounds = Mesh.positionsBounds(positions)
        var textureUrl = objectData.material ? (objectData.material.texture || "") : ""
        if (textureUrl !== "") {
            var texturedData = Mesh.texturedTriangleVertexData(mesh, positions, normals,
                                                              mesh.vertices, mesh.normals)
            shapeGeometry.setTexturedTriangleData(
                        texturedData.buffer, mesh.indices.buffer,
                        Qt.vector3d(bounds.min[0], bounds.min[1], bounds.min[2]),
                        Qt.vector3d(bounds.max[0], bounds.max[1], bounds.max[2]))
        } else {
            var triangleData = Mesh.triangleVertexData(mesh, positions, normals)
            shapeGeometry.setTriangleData(
                        triangleData.buffer, mesh.indices.buffer,
                        Qt.vector3d(bounds.min[0], bounds.min[1], bounds.min[2]),
                        Qt.vector3d(bounds.max[0], bounds.max[1], bounds.max[2]))
        }

        var wireBounds = Mesh.positionsBounds(uniquePositions)
        var wireData = Mesh.wireVertexData(mesh, uniquePositions)
        var activeComponents = editor.activeObjectId === objectId
                               && (editor.selectionMode === "vertex"
                                   || editor.selectionMode === "edge"
                                   || editor.selectionMode === "face")
        var mode = editor.shadingMode
        var edgeIndices = (mode === "wireframe"
                           || (editor.selectionMode === "edge" && activeComponents)
                           || editor.wireframeOverlay)
                          ? mesh.edges : mesh.featureEdges
        wireGeometry.setLineData(wireData.buffer, edgeIndices.buffer,
                                 Qt.vector3d(wireBounds.min[0], wireBounds.min[1], wireBounds.min[2]),
                                 Qt.vector3d(wireBounds.max[0], wireBounds.max[1], wireBounds.max[2]))
    }

    function syncAppearance() {
        if (!objectData)
            return
        selected = editor.isObjectSelected(objectId)
        var mode = editor.shadingMode
        var material = objectData.material

        if (mode === "solid") {
            shapeMaterial.baseColor = "#B8B1A5"
            shapeMaterial.baseColorMap = null
            shapeMaterial.roughness = 0.68
            shapeMaterial.metalness = 0.0
            shapeMaterial.opacity = 1
            shapeMaterial.alphaMode = PrincipledMaterial.Opaque
            shapeMaterial.emissiveFactor = Qt.vector3d(0, 0, 0)
        } else if (mode === "wireframe") {
            shapeMaterial.baseColor = "#101318"
            shapeMaterial.baseColorMap = null
            shapeMaterial.roughness = 1
            shapeMaterial.metalness = 0
            shapeMaterial.opacity = 0.02
            shapeMaterial.alphaMode = PrincipledMaterial.Blend
            shapeMaterial.emissiveFactor = Qt.vector3d(0, 0, 0)
        } else {
            var textureUrl = material.texture || ""
            baseColorTexture.source = textureUrl
            shapeMaterial.baseColorMap = textureUrl !== "" ? baseColorTexture : null
            shapeMaterial.baseColor = textureUrl !== "" ? "#FFFFFF" : material.color
            shapeMaterial.roughness = material.roughness
            shapeMaterial.metalness = material.metalness
            shapeMaterial.opacity = material.opacity
            shapeMaterial.alphaMode = material.opacity < 0.999
                                    ? PrincipledMaterial.Blend
                                    : PrincipledMaterial.Opaque
            var e = Math.max(0, material.emissive || 0)
            var ec = Qt.color(material.emissiveColor || "#000000")
            shapeMaterial.emissiveFactor = Qt.vector3d(ec.r * e, ec.g * e, ec.b * e)
        }

        shapeModel.visible = objectData.visible !== false
        shapeModel.castsShadows = editor.shadows && mode !== "wireframe"
        shapeModel.receivesShadows = true

        var inComponentMode = (editor.selectionMode === "vertex"
                               || editor.selectionMode === "edge"
                               || editor.selectionMode === "face")
                              && editor.activeObjectId === objectId
        var showAllWire = editor.wireframeOverlay
        var showWire = mode === "wireframe" || selected || inComponentMode || showAllWire
        wireModel.visible = objectData.visible !== false && showWire
        wireModel.opacity = 1
        if (mode === "wireframe")
            wireMaterial.baseColor = selected ? Ui.accentBright : "#B5C1D0"
        else if (selected && !inComponentMode)
            wireMaterial.baseColor = Ui.accentBright
        else if (inComponentMode)
            wireMaterial.baseColor = "#C4D0DF"
        else
            wireMaterial.baseColor = "#94A2B4"
        wireMaterial.opacity = selected && !inComponentMode ? 1.0
                              : (mode === "wireframe" ? 0.9
                                 : (inComponentMode ? 0.82
                                    : (showAllWire ? 0.30 : 0.55)))
    }

    Connections {
        target: root.editor
        enabled: root.editor !== null
        function onObjectChanged(id, aspect) {
            if (id !== root.objectId)
                return
            root.objectData = root.editor.objectById[id] || root.objectData
            root.handleChange(aspect)
        }
        function onSelectionChanged() {
            root.syncSelection()
        }
        function onSkeletonChanged() {
            if (root.objectData && Skin.validForBones(root.objectData.skin, root.editor.bones))
                root.syncGeometry()
        }
        function onShadingModeChanged() {
            root.syncGeometry()
            root.syncAppearance()
        }
        function onSelectionModeChanged() {
            root.syncGeometry()
            root.syncAppearance()
        }
        function onActiveObjectIdChanged() {
            root.syncGeometry()
            root.syncAppearance()
        }
        function onWireframeOverlayChanged() {
            root.syncGeometry()
            root.syncAppearance()
        }
        function onShadowsChanged() {
            root.syncAppearance()
        }
    }

    Texture {
        id: baseColorTexture
        source: ""
        generateMipmaps: true
        mipFilter: Texture.Linear
    }

    Model {
        id: shapeModel
        objectName: "mesh:" + root.objectId
        geometry: MeshGeometry { id: shapeGeometry }
        materials: PrincipledMaterial {
            id: shapeMaterial
            baseColor: "#C48D68"
            roughness: 0.55
            metalness: 0.0
            opacity: 1
            cullMode: PrincipledMaterial.NoCulling
        }
        pickable: true
        receivesShadows: true
    }

    Model {
        id: wireModel
        geometry: MeshGeometry { id: wireGeometry }
        materials: PrincipledMaterial {
            id: wireMaterial
            baseColor: Ui.accent
            lighting: PrincipledMaterial.NoLighting
            opacity: 0.9
            alphaMode: PrincipledMaterial.Blend
            lineWidth: 1
        }
        pickable: false
        castsShadows: false
        receivesShadows: false
        depthBias: -1.0
    }
}
