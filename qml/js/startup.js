.pragma library

// Standalone projects may use relative textures within the MCP output directory.
function read(io, args, extensions) {
    var name = args.fileName
    if (typeof name !== "string" || !name.trim() || /[\\/:]/.test(name))
        throw new Error("Provide a plain filename in the MCP output directory.")
    var ext = name.trim().toLowerCase().split(".").pop()
    if (name.indexOf(".") < 1 || extensions.indexOf(ext) < 0)
        throw new Error("Supported files: " + extensions.join(", "))
    var path = io.resolveMcpOutputPath(name)
    if (!path) throw new Error(io.lastError)
    var url = io.fromLocalPath(path)
    var text = io.readText(url)
    if (!text) throw new Error(io.lastError || "Empty file.")
    if (ext === "mimic") {
        var scene = JSON.parse(text)
        function check(material) {
            if (material && material.texture && (typeof material.texture!=="string" || !io.isMcpTexture(material.texture)))
                throw new Error("Open scenes with external textures from the UI.")
        }
        for (var material of scene.materials || []) check(material)
        for (var obj of scene.objects || []) check(obj.material)
    }
    return {extension:ext, path:path, url:url, text:text}
}
