import QtQuick
import QtQuick3D
import Mimic.Core 1.0
import "../js/math3d.js" as M
import "../js/mesh.js" as Mesh
import "../js/skin.js" as Skin
import "../theme"

Node {
    id: root
    property var editor: null
    property string objectId: ""
    property var objectData: null
    property bool selected: false
    readonly property bool dropTarget: !!editor && editor.materialDropTarget === objectId
    readonly property bool hovered: !!editor && (editor.dragMaterialId
        ? dropTarget : editor.hoveredObjectId === objectId)
    readonly property bool allEdges: !!editor && (dropTarget || editor.shadingMode === "wireframe"
        || editor.wireframeOverlay || (editor.selectionMode === "edge" && editor.activeObjectId === objectId))
    onAllEdgesChanged: syncGeometry()
    onHoveredChanged: syncAppearance()

    onObjectIdChanged: syncAll()

    Component.onCompleted: syncAll()

    function handleChange(aspect) {
        if (aspect === "transform" || aspect === "skin") {
            syncTransform()
            if (aspect === "skin")
                syncGeometry()
            syncAppearance()
        } else if (aspect === "material") {
            if (hasUVBuffer !== !!objectData.material.texture)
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

    property bool hasUVBuffer: false
    property CustomMaterial toonMaterial: null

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
        hasUVBuffer = textureUrl !== ""
        if (hasUVBuffer) {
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
        var edgeIndices = allEdges ? mesh.edges : mesh.featureEdges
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
            var textureUrl = editor.textureSource(material.texture)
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

        var useToon = mode !== "solid" && mode !== "wireframe" && material.shader === "toon"
        if (useToon) {
            if (!toonMaterial)
                toonMaterial = toonComponent.createObject(root)
            toonMaterial.baseTint = material.color
            toonMaterial.shadeTint = material.shadowTint
            toonMaterial.bandThreshold = material.threshold
            toonMaterial.bandSoftness = material.softness
            toonMaterial.rimStrength = material.rim
            toonMaterial.alphaValue = material.opacity
            toonMaterial.glow = shapeMaterial.emissiveFactor
            toonMaterial.hasMap = !!textureUrl
        }
        var active = useToon ? toonMaterial : shapeMaterial
        if (shapeModel.materials[0] !== active)
            shapeModel.materials = [active]

        shapeModel.visible = objectData.visible !== false
        shapeModel.castsShadows = editor.shadows && mode !== "wireframe"
        shapeModel.receivesShadows = true

        var inComponentMode = (editor.selectionMode === "vertex"
                               || editor.selectionMode === "edge"
                               || editor.selectionMode === "face")
                              && editor.activeObjectId === objectId
        var showAllWire = editor.wireframeOverlay
        var showWire = hovered || mode === "wireframe" || selected || inComponentMode || showAllWire
        wireModel.visible = objectData.visible !== false && showWire
        wireModel.opacity = 1
        if (hovered) wireMaterial.baseColor = Ui.info
        else if (mode === "wireframe")
            wireMaterial.baseColor = selected ? Ui.pickedBright : Ui.wireMode
        else if (selected && !inComponentMode)
            wireMaterial.baseColor = Ui.pickedBright
        else if (inComponentMode)
            wireMaterial.baseColor = Ui.wireEdit
        else
            wireMaterial.baseColor = Ui.wireIdle
        wireMaterial.opacity = hovered || selected && !inComponentMode ? 1.0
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
        function onBonePoseChanged(changedBones) {
            var skin = root.objectData && root.objectData.skin
            if (skin && skin.enabled && skin.boneIds.some(function(id){return changedBones.has(id)}))
                root.syncGeometry()
        }
        function onSkeletonChanged() {
            if (root.objectData && Skin.validForBones(root.objectData.skin, root.editor.bones))
                root.syncGeometry()
        }
        function onTextureRefreshed(ref) {
            if (root.objectData && root.objectData.material.texture === ref) root.syncAppearance()
        }
        function onShadingModeChanged() { root.syncAppearance() }
        function onSelectionModeChanged() { root.syncAppearance() }
        function onActiveObjectIdChanged() { root.syncAppearance() }
        function onWireframeOverlayChanged() { root.syncAppearance() }
        function onShadowsChanged() {
            root.syncAppearance()
        }
    }

    Connections {
        target: Ui
        function onTableChanged() { Qt.callLater(root.syncAppearance) }
    }

    Texture {
        id: baseColorTexture
        source: ""
        generateMipmaps: true
        mipFilter: Texture.Linear
    }

    Component {
        id: toonComponent
        CustomMaterial {
            shadingMode: CustomMaterial.Shaded
            fragmentShader: "toon.frag"
            cullMode: Material.NoCulling
            property color baseTint
            property color shadeTint
            property real bandThreshold
            property real bandSoftness
            property real rimStrength
            property real alphaValue: 1
            property vector3d glow
            property bool hasMap
            property TextureInput colorMap: TextureInput { texture: baseColorTexture }
            sourceBlend: alphaValue < 0.999 ? CustomMaterial.SrcAlpha : CustomMaterial.NoBlend
            destinationBlend: alphaValue < 0.999 ? CustomMaterial.OneMinusSrcAlpha : CustomMaterial.NoBlend
        }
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
            baseColor: Ui.picked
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
