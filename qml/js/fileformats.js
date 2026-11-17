.pragma library

.import "mesh.js" as Mesh
.import "math3d.js" as M

// Lightweight mesh interchange. OBJ covers geometry and object groups; FBX
// uses the ASCII 7.4 geometry subset so files stay inspectable and no native
// SDK is required. Object transforms are baked into exported vertices, and
// imported parts are placed at the scene origin to preserve relative layout.

function _baseName(path) {
    var base = String(path || "").replace(/\\/g, "/").split("/").pop()
    var dot = base.lastIndexOf(".")
    return dot > 0 ? base.substring(0, dot) : base
}

function _safeName(name, fallback) {
    var value = String(name || "").replace(/[\r\n]/g, " ").trim()
    return value !== "" ? value : fallback
}

function _buildPart(name, positions, faces, materialName) {
    var compact = []
    var remap = Object.create(null)
    var validFaces = []
    for (var f = 0; f < faces.length; ++f) {
        var face = []
        var seen = Object.create(null)
        for (var i = 0; i < faces[f].length; ++i) {
            var idx = faces[f][i]
            if (idx < 0 || idx * 3 >= positions.length || seen[idx])
                continue
            seen[idx] = true
            if (remap[idx] === undefined) {
                remap[idx] = compact.length / 3
                compact.push(positions[idx * 3], positions[idx * 3 + 1],
                             positions[idx * 3 + 2])
            }
            face.push(remap[idx])
        }
        if (face.length >= 3)
            validFaces.push(face)
    }
    if (validFaces.length === 0)
        return null
    var mesh = Mesh.fromFaces(compact, validFaces)
    if (!mesh)
        return null
    return { name: _safeName(name, "Imported Mesh"), mesh: mesh,
             materialName: materialName || "" }
}

// Wavefront OBJ ------------------------------------------------------------
function parseOBJ(text, fallbackName) {
    if (!text || typeof text !== "string")
        throw new Error("OBJ 文件为空")
    var lines = text.replace(/\r\n/g, "\n").replace(/\r/g, "\n").split("\n")
    var positions = []
    var parts = []
    var current = { name: "", faces: [], material: "" }
    var material = ""
    function flush() {
        if (current.faces.length > 0) {
            var part = _buildPart(current.name || (fallbackName || "OBJ") + " " + (parts.length + 1),
                                  positions, current.faces, current.material)
            if (part)
                parts.push(part)
        }
        current = { name: "", faces: [], material: "" }
    }
    for (var i = 0; i < lines.length; ++i) {
        var line = lines[i].trim()
        if (line === "" || line.charAt(0) === "#")
            continue
        var fields = line.split(/\s+/)
        var tag = fields[0]
        if (tag === "v" && fields.length >= 4) {
            positions.push(parseFloat(fields[1]), parseFloat(fields[2]),
                           parseFloat(fields[3]))
        } else if (tag === "o" || tag === "g") {
            // A new group starts a new object. Consecutive group declarations
            // without faces are harmless.
            if (current.faces.length > 0)
                flush()
            current.name = fields.slice(1).join(" ")
        } else if (tag === "usemtl") {
            material = fields.slice(1).join(" ")
            current.material = material
        } else if (tag === "f") {
            var face = []
            for (var k = 1; k < fields.length; ++k) {
                var token = fields[k].split("/")[0]
                var index = parseInt(token, 10)
                if (!isFinite(index) || index === 0)
                    continue
                if (index < 0)
                    index = positions.length / 3 + index
                else
                    index -= 1
                if (index >= 0 && index * 3 < positions.length)
                    face.push(index)
            }
            if (face.length >= 3)
                current.faces.push(face)
        }
    }
    flush()
    if (parts.length === 0)
        throw new Error("OBJ 中没有可导入的面")
    return parts
}

function _worldVertices(object) {
    var mesh = object.mesh
    var result = []
    for (var i = 0; i < mesh.uniquePositions.length / 3; ++i) {
        var p = M.transformPoint(object.position, object.rotation, object.scale,
                                 [mesh.uniquePositions[i * 3],
                                  mesh.uniquePositions[i * 3 + 1],
                                  mesh.uniquePositions[i * 3 + 2]])
        result.push(p[0], p[1], p[2])
    }
    return result
}

function stringifyOBJ(objects) {
    var lines = ["# Mimic Wavefront OBJ", "# Units: metres"]
    var vertexOffset = 1
    for (var o = 0; o < objects.length; ++o) {
        var object = objects[o]
        if (!object || !object.mesh || object.visible === false)
            continue
        var positions = _worldVertices(object)
        lines.push("o " + _safeName(object.name, "Mesh"))
        if (object.material && object.material.preset)
            lines.push("usemtl " + object.material.preset)
        for (var v = 0; v < positions.length; v += 3)
            lines.push("v " + positions[v].toFixed(6) + " "
                       + positions[v + 1].toFixed(6) + " "
                       + positions[v + 2].toFixed(6))
        for (var f = 0; f < object.mesh.faces.length; ++f) {
            var face = object.mesh.faces[f]
            var tokens = []
            for (var i = 0; i < face.length; ++i)
                tokens.push(String(vertexOffset + face[i]))
            lines.push("f " + tokens.join(" "))
        }
        vertexOffset += positions.length / 3
    }
    return lines.join("\n") + "\n"
}

// Autodesk FBX (ASCII 7.4) ------------------------------------------------
function _numbersIn(text) {
    var values = []
    var matches = String(text).match(/-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/g) || []
    for (var i = 0; i < matches.length; ++i)
        values.push(parseFloat(matches[i]))
    return values
}

function _blockFor(text, start) {
    var open = text.indexOf("{", start)
    if (open < 0)
        return ""
    var depth = 0
    for (var i = open; i < text.length; ++i) {
        var ch = text.charAt(i)
        if (ch === "{")
            ++depth
        else if (ch === "}") {
            --depth
            if (depth === 0)
                return text.substring(open + 1, i)
        }
    }
    return ""
}

function parseFBX(text, fallbackName) {
    if (!text || typeof text !== "string")
        throw new Error("FBX 文件为空")
    if (text.indexOf("Kaydara FBX Binary") === 0
            || text.indexOf("Kaydara FBX Binary") >= 0)
        throw new Error("目前仅支持 ASCII FBX；请将文件另存为 ASCII FBX 后重试")
    var parts = []
    var at = 0
    while (true) {
        var gi = text.indexOf("Geometry:", at)
        if (gi < 0)
            break
        var blockStart = text.indexOf("{", gi)
        if (blockStart < 0)
            break
        var block = _blockFor(text, gi)
        at = blockStart + block.length + 1
        var head = text.substring(gi, blockStart)
        var nameMatch = head.match(/"Geometry::([^"]+)"/)
        var name = nameMatch ? nameMatch[1] : (fallbackName || "FBX") + " " + (parts.length + 1)
        var verticesMatch = block.match(/Vertices\s*:\s*\*?\d*\s*\{\s*a\s*:\s*([^}]*)\}/)
        var indicesMatch = block.match(/PolygonVertexIndex\s*:\s*\*?\d*\s*\{\s*a\s*:\s*([^}]*)\}/)
        if (!verticesMatch || !indicesMatch)
            continue
        var vertices = _numbersIn(verticesMatch[1])
        var raw = _numbersIn(indicesMatch[1])
        if (vertices.length < 3 || raw.length < 3)
            continue
        var positions = []
        for (var v = 0; v + 2 < vertices.length; v += 3)
            positions.push(vertices[v], vertices[v + 1], vertices[v + 2])
        var faces = []
        var face = []
        for (var i = 0; i < raw.length; ++i) {
            var idx = Math.round(raw[i])
            if (idx < 0) {
                face.push(-idx - 1)
                if (face.length >= 3)
                    faces.push(face)
                face = []
            } else {
                face.push(idx)
            }
        }
        var part = _buildPart(name, positions, faces, "")
        if (part)
            parts.push(part)
    }
    if (parts.length === 0)
        throw new Error("FBX 中没有可导入的网格")
    return parts
}

// Convert the C++ binary FBX reader's geometry payload into editor meshes.
// The reader returns FBX polygon indices (last index of a polygon is negative).
function partsFromBinaryFbx(result) {
    if (!result || result.valid !== true || !result.parts || result.parts.length === 0)
        throw new Error(result && result.error ? result.error : "二进制 FBX 中没有网格")
    var parts = []
    for (var p = 0; p < result.parts.length; ++p) {
        var source = result.parts[p]
        var positions = source.positions || []
        var indices = source.indices || []
        if (positions.length < 3 || positions.length % 3 !== 0 || indices.length < 3)
            continue
        var faces = []
        var face = []
        for (var i = 0; i < indices.length; ++i) {
            var index = Math.round(Number(indices[i]))
            if (index < 0) {
                face.push(-index - 1)
                if (face.length >= 3)
                    faces.push(face)
                face = []
            } else {
                face.push(index)
            }
        }
        if (face.length >= 3)
            faces.push(face)
        var mesh = Mesh.fromFaces(positions, faces)
        if (!mesh)
            continue
        parts.push({ name: source.name || ("FBX " + (parts.length + 1)),
                     mesh: mesh, materialName: "" })
    }
    if (parts.length === 0)
        throw new Error("二进制 FBX 中没有可导入的网格")
    return parts
}

function stringifyFBX(objects, sceneName) {
    var body = []
    var connections = []
    var nextGeometry = 100000
    var nextModel = 200000
    var count = 0
    for (var o = 0; o < objects.length; ++o) {
        var object = objects[o]
        if (!object || !object.mesh || object.visible === false)
            continue
        var positions = _worldVertices(object)
        if (positions.length === 0)
            continue
        var flatIndices = []
        for (var f = 0; f < object.mesh.faces.length; ++f) {
            var face = object.mesh.faces[f]
            for (var i = 0; i < face.length; ++i)
                flatIndices.push(i === face.length - 1 ? -(face[i] + 1) : face[i])
        }
        var geometryId = nextGeometry + count
        var modelId = nextModel + count
        ++count
        body.push('    Geometry: ' + geometryId + ', "Geometry::'
                  + _safeName(object.name, "Mesh") + '", "Mesh" {')
        body.push('        Vertices: *' + positions.length + ' {')
        body.push("            a: " + positions.map(function(n) {
            return Number(n).toFixed(6)
        }).join(", "))
        body.push("        }")
        body.push('        PolygonVertexIndex: *' + flatIndices.length + ' {')
        body.push("            a: " + flatIndices.join(", "))
        body.push("        }")
        body.push("    }")
        body.push('    Model: ' + modelId + ', "Model::'
                  + _safeName(object.name, "Mesh") + '", "Mesh" {')
        body.push("        Version: 232")
        body.push("        Properties70:  {")
        body.push('            P: "Lcl Translation", "Lcl Translation", "", "A", 0, 0, 0')
        body.push("        }")
        body.push("        Shading: T")
        body.push("    }")
        connections.push('    C: "OO", ' + modelId + ", 0")
        connections.push('    C: "OO", ' + geometryId + ", " + modelId)
    }
    var header = [
        "; FBX 7.4.0 project file",
        "; Generated by Mimic",
        "FBXHeaderExtension:  {",
        "    FBXHeaderVersion: 1003",
        "    FBXVersion: 7400",
        '    Creator: "Mimic"',
        "}",
        "GlobalSettings:  {",
        "    Version: 1000",
        "}",
        "Definitions:  {",
        "    Version: 100",
        "    Count: " + (count * 2),
        "}",
        "Objects:  {"
    ]
    var footer = [
        "}",
        "Connections:  {",
        connections.join("\n"),
        "}",
        "Takes:  {",
        "    Current: \"\"",
        "}"
    ]
    return header.concat(body, footer).join("\n") + "\n"
}
