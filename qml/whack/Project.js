.pragma library

// Only explicit UI imports can resolve local images. Project loads and
// MCP saves never dereference an external URL supplied by project data.
function open(anim, assets, text, importing) {
    var project = JSON.parse(text)
    var scene = importing ? project : project.scene
    if (!scene || scene.format !== "mimic-scene") throw new Error(qsTr("缺少 Mimic 场景"))
    var images = new Map()
    function restore(material) {
        var ref = material && material.texture
        if (!ref) return
        if (!images.has(ref)) {
            var url
            if (importing) url = assets.importImage(ref)
            else if (/^image-\d+$/.test(ref) && project.images && typeof project.images[ref]==="string")
                url = assets.decode(project.images[ref])
            if (!url) throw new Error(qsTr("无法载入贴图：%1").arg(ref))
            images.set(ref,url)
        }
        material.texture = images.get(ref)
    }
    for (var mat of scene.materials || []) restore(mat)
    for (var obj of scene.objects || []) restore(obj.material)
    delete project.images
    var content = JSON.stringify(project)
    if (!(importing ? anim.importScene(content) : anim.loadProject(content))) throw new Error(anim.error)
}

function serialize(anim, assets) {
    var doc = JSON.parse(anim.serializeProject())
    var ids = new Map()
    doc.images = {}
    function embed(mat) {
        if (!mat || !mat.texture) return
        if (!ids.has(mat.texture)) {
            var value = assets.encode(mat.texture)
            if (!value) throw new Error(qsTr("贴图不可用：%1").arg(mat.name))
            var ref = "image-"+(ids.size+1)
            doc.images[ref] = value
            ids.set(mat.texture,ref)
        }
        mat.texture = ids.get(mat.texture)
    }
    for (var mat of doc.scene.materials || []) embed(mat)
    for (var obj of doc.scene.objects) embed(obj.material)
    return JSON.stringify(doc)
}
