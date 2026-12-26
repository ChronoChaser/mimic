.pragma library

// Only Mimic imports resolve source files. MCP checks those references in
// startup.js first. Whack projects use only their embedded image table.
function open(anim, assets, text, importing, sourcePath, preparedMeshes) {
    var project = typeof text === "string" ? JSON.parse(text) : text
    var scene = importing ? project : project.scene
    if (!scene || scene.format !== "mimic-scene") throw new Error(qsTr("缺少 Mimic 场景"))
    var images = new Map()
    var missing = new Map()
    function restore(material) {
        var ref = material && material.texture
        if (!ref) {
            if (material && material.missingTexture) missing.set(material.id,String(material.missingTexture))
            return
        }
        if (!images.has(ref)) {
            var url
            if (importing) url = assets.importImage(assets.resolve(String(ref),sourcePath || ""))
            else if (/^image-\d+$/.test(ref) && project.images && typeof project.images[ref]==="string")
                url = assets.decode(project.images[ref])
            images.set(ref,url || "")
        }
        material.texture = images.get(ref)
        if (!material.texture) missing.set(material.id,String(ref))
    }
    for (var mat of scene.materials || []) restore(mat)
    for (var obj of scene.objects || []) restore(obj.material)
    delete project.images
    if (!(importing ? anim.importScene(project, preparedMeshes) : anim.loadProject(project, preparedMeshes)))
        throw new Error(anim.error)
    for (var mat of anim.editor.materials) {
        if (missing.has(mat.id)) mat.missingTexture = missing.get(mat.id)
    }
    if (missing.size) ++anim.revision
    return missing.size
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
