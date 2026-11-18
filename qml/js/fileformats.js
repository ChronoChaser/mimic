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

function _buildPart(name, positions, faces, faceUVs, materialName, material) {
    var compact = []
    var remap = Object.create(null)
    var validFaces = []
    var validUVs = []
    var anyUV = false
    for (var f = 0; f < faces.length; ++f) {
        var face = []
        var faceUV = []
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
            var uv = faceUVs && faceUVs[f] ? faceUVs[f][i] : null
            if (uv && isFinite(uv[0]) && isFinite(uv[1])) {
                faceUV.push([uv[0], uv[1]])
                anyUV = true
            } else {
                faceUV.push([0, 0])
            }
        }
        if (face.length >= 3) {
            validFaces.push(face)
            validUVs.push(faceUV)
        }
    }
    if (validFaces.length === 0)
        return null
    var mesh = Mesh.fromFaces(compact, validFaces, anyUV ? validUVs : null)
    if (!mesh)
        return null
    if (!material && materialName !== "")
        material = {}
    var payload = material ? {
        color: material.color || "#C48D68",
        roughness: material.roughness === undefined ? 0.55 : material.roughness,
        metalness: material.metalness === undefined ? 0.0 : material.metalness,
        opacity: material.opacity === undefined ? 1.0 : material.opacity,
        emissive: material.emissive === undefined ? 0.0 : material.emissive,
        emissiveColor: material.emissiveColor || "#000000",
        texture: material.texture || "",
        texturePath: material.texturePath || "",
        preset: ""
    } : null
    return { name: _safeName(name, "Imported Mesh"), mesh: mesh,
             materialName: materialName || "", material: payload }
}

function parseMTL(text) {
    var result = Object.create(null)
    if (!text)
        return result
    var lines = String(text).replace(/\r\n/g, "\n").replace(/\r/g, "\n").split("\n")
    var current = null
    for (var i = 0; i < lines.length; ++i) {
        var line = lines[i].trim()
        if (line === "" || line.charAt(0) === "#")
            continue
        var space = line.indexOf(" ")
        var tag = space < 0 ? line : line.substring(0, space)
        var rest = space < 0 ? "" : line.substring(space + 1).trim()
        if (tag === "newmtl") {
            current = { color: "#C48D68", roughness: 0.55, metalness: 0.0,
                        opacity: 1.0, emissive: 0.0, emissiveColor: "#000000",
                        texture: "", texturePath: "" }
            result[rest] = current
        } else if (!current) {
            continue
        } else if (tag === "Kd") {
            var kd = rest.split(/\s+/)
            if (kd.length >= 3) {
                var r = Math.max(0, Math.min(255, Math.round(parseFloat(kd[0]) * 255)))
                var g = Math.max(0, Math.min(255, Math.round(parseFloat(kd[1]) * 255)))
                var b = Math.max(0, Math.min(255, Math.round(parseFloat(kd[2]) * 255)))
                current.color = "#" + ((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1).toUpperCase()
            }
        } else if (tag === "Ns") {
            var n = parseFloat(rest)
            if (isFinite(n))
                current.roughness = Math.max(0.02, Math.min(1, 1 - n / 1000))
        } else if (tag === "d") {
            var d = parseFloat(rest)
            if (isFinite(d)) current.opacity = Math.max(0.02, Math.min(1, d))
        } else if (tag === "Tr") {
            var tr = parseFloat(rest)
            if (isFinite(tr)) current.opacity = Math.max(0.02, Math.min(1, 1 - tr))
        } else if (tag === "Ke") {
            var ke = rest.split(/\s+/)
            if (ke.length >= 3) {
                var er = Math.max(0, Math.min(255, Math.round(parseFloat(ke[0]) * 255)))
                var eg = Math.max(0, Math.min(255, Math.round(parseFloat(ke[1]) * 255)))
                var eb = Math.max(0, Math.min(255, Math.round(parseFloat(ke[2]) * 255)))
                current.emissiveColor = "#" + ((1 << 24) + (er << 16) + (eg << 8) + eb).toString(16).slice(1).toUpperCase()
                current.emissive = 0.35
            }
        } else if (tag === "map_Kd") {
            // Ignore common map_Kd options and take the final path token.
            var tokens = rest.split(/\s+/)
            var path = tokens.length > 0 ? tokens[tokens.length - 1] : ""
            if (path !== "" && path.charAt(0) !== "-")
                current.texturePath = path
        }
    }
    return result
}

function objMaterialLibraries(text) {
    var result = []
    var lines = String(text || "").split(/\r?\n/)
    for (var i = 0; i < lines.length; ++i) {
        var line = lines[i].trim()
        if (line.indexOf("mtllib ") === 0) {
            var value = line.substring(7).trim()
            if (value !== "") {
                var tokens = value.split(/\s+/)
                for (var t = 0; t < tokens.length; ++t) {
                    if (tokens[t] !== "")
                        result.push(tokens[t])
                }
            }
        }
    }
    return result
}

// Wavefront OBJ ------------------------------------------------------------
function parseOBJ(text, fallbackName, mtlText) {
    if (!text || typeof text !== "string")
        throw new Error("OBJ 文件为空")
    var lines = text.replace(/\r\n/g, "\n").replace(/\r/g, "\n").split("\n")
    var positions = []
    var uvs = []
    var parts = []
    var materials = parseMTL(mtlText || "")
    var current = { name: "", faces: [], faceUVs: [], material: "" }
    var material = ""
    function flush() {
        if (current.faces.length > 0) {
            var part = _buildPart(current.name || (fallbackName || "OBJ") + " " + (parts.length + 1),
                                  positions, current.faces, current.faceUVs,
                                  current.material, materials[current.material])
            if (part)
                parts.push(part)
        }
        current = { name: "", faces: [], faceUVs: [], material: "" }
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
        } else if (tag === "vt" && fields.length >= 3) {
            uvs.push(parseFloat(fields[1]), parseFloat(fields[2]))
        } else if (tag === "o" || tag === "g") {
            if (current.faces.length > 0)
                flush()
            current.name = fields.slice(1).join(" ")
            current.material = material
        } else if (tag === "usemtl") {
            var nextMaterial = fields.slice(1).join(" ")
            if (nextMaterial !== material) {
                var oldName = current.name
                if (current.faces.length > 0)
                    flush()
                material = nextMaterial
                current.name = oldName
            }
            current.material = material
        } else if (tag === "f") {
            var face = []
            var faceUV = []
            for (var k = 1; k < fields.length; ++k) {
                var tokens = fields[k].split("/")
                var index = parseInt(tokens[0], 10)
                if (!isFinite(index) || index === 0)
                    continue
                if (index < 0)
                    index = positions.length / 3 + index
                else
                    index -= 1
                if (index < 0 || index * 3 >= positions.length)
                    continue
                face.push(index)
                var uvIndex = tokens.length > 1 ? parseInt(tokens[1], 10) : NaN
                if (isFinite(uvIndex) && uvIndex !== 0) {
                    if (uvIndex < 0)
                        uvIndex = uvs.length / 2 + uvIndex
                    else
                        uvIndex -= 1
                    if (uvIndex >= 0 && uvIndex * 2 + 1 < uvs.length)
                        faceUV.push([uvs[uvIndex * 2], uvs[uvIndex * 2 + 1]])
                    else
                        faceUV.push([0, 0])
                } else {
                    faceUV.push([0, 0])
                }
            }
            if (face.length >= 3) {
                current.faces.push(face)
                current.faceUVs.push(faceUV)
            }
        }
    }
    flush()
    if (parts.length === 0)
        throw new Error("OBJ 中没有可导入的面")
    return parts
}

function _objectWorldTransform(object, byId) {
    var localQ = M.quatFromEuler(object.rotation || [0, 0, 0])
    var parent = object.parentId && byId ? byId[object.parentId] : null
    if (!parent)
        return { position: object.position.slice(), rotation: object.rotation.slice(),
                 quaternion: localQ, scale: object.scale.slice() }
    var pw = _objectWorldTransform(parent, byId)
    var q = M.quatMul(pw.quaternion, localQ)
    return {
        position: M.add(pw.position, M.quatRotate(pw.quaternion,
                                                  M.hadamard(pw.scale, object.position))),
        rotation: M.eulerFromQuat(q),
        quaternion: q,
        scale: M.hadamard(pw.scale, object.scale)
    }
}

function _worldVertices(object, byId) {
    var mesh = object.mesh
    var world = _objectWorldTransform(object, byId)
    var result = []
    for (var i = 0; i < mesh.uniquePositions.length / 3; ++i) {
        var p = M.transformPoint(world.position, world.rotation, world.scale,
                                 [mesh.uniquePositions[i * 3],
                                  mesh.uniquePositions[i * 3 + 1],
                                  mesh.uniquePositions[i * 3 + 2]])
        result.push(p[0], p[1], p[2])
    }
    return result
}

function _objectMap(objects) {
    var result = Object.create(null)
    for (var i = 0; i < objects.length; ++i)
        result[objects[i].id] = objects[i]
    return result
}

function stringifyOBJ(objects) {
    var lines = ["# Mimic Wavefront OBJ", "# Units: metres"]
    var vertexOffset = 1
    var byId = _objectMap(objects)
    for (var o = 0; o < objects.length; ++o) {
        var object = objects[o]
        if (!object || !object.mesh || object.visible === false)
            continue
        var positions = _worldVertices(object, byId)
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

function _fbxArray(block, name) {
    var index = block.indexOf(name + ":")
    if (index < 0)
        return null
    var match = block.substring(index).match(
        new RegExp('^' + name + '\\s*:\\s*\\*?\\d*\\s*\\{\\s*a\\s*:\\s*([^}]*)', 'm'))
    return match ? _numbersIn(match[1]) : null
}

function _fbxAttr(block, name) {
    var match = block.match(new RegExp(name + '\\s*:\\s*"?([^"\\r\\n]+)"?'))
    return match ? match[1].trim() : ""
}

function _fbxString(block, names) {
    for (var i = 0; i < names.length; ++i) {
        var match = block.match(
            new RegExp('(?:^|\\n)\\s*' + names[i] + '\\s*:\\s*"([^"]*)"'))
        if (match && match[1].trim() !== "")
            return match[1].trim()
    }
    var propertyMatch = block.match(
        /P:\s*"(?:FileName|RelativeFilename|Filename)"[^\n]*"([^"]+)"/)
    return propertyMatch ? propertyMatch[1].trim() : ""
}

function _fbxColor(block, property) {
    var match = block.match(new RegExp(
        'P:\\s*"' + property + '"[^\\n]*?([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)'))
    if (!match)
        return ""
    function channel(text) {
        return Math.max(0, Math.min(255, Math.round(parseFloat(text) * 255)))
    }
    var r = channel(match[1]), g = channel(match[2]), b = channel(match[3])
    return ("#" + ((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1)).toUpperCase()
}

function _fbxNumber(block, property) {
    var match = block.match(new RegExp('P:\\s*"' + property + '"[^\\n]*?([-0-9.]+)'))
    return match ? parseFloat(match[1]) : NaN
}

function _fbxMaterialTables(text) {
    var materials = Object.create(null)
    var textures = Object.create(null)
    var videos = Object.create(null)
    var materialToNode = Object.create(null)
    var textureToMaterial = Object.create(null)
    var videoToTexture = Object.create(null)

    var materialRe = /^[ \t]*Material:\s*(\d+),\s*"Material::([^"]*)"/gm
    var materialMatch
    while ((materialMatch = materialRe.exec(text)) !== null) {
        var block = _blockFor(text, materialMatch.index)
        var id = materialMatch[1]
        var name = materialMatch[2]
        var color = _fbxColor(block, "DiffuseColor") || "#C48D68"
        var transparency = _fbxNumber(block, "TransparencyFactor")
        var opacity = _fbxNumber(block, "Opacity")
        var shininess = _fbxNumber(block, "Shininess")
        if (!isFinite(shininess)) shininess = _fbxNumber(block, "ShininessExponent")
        var roughness = isFinite(shininess)
                         ? Math.max(0.02, Math.min(1, 1 - shininess / 100)) : 0.55
        if (!isFinite(opacity))
            opacity = isFinite(transparency) ? 1 - transparency : 1
        var emissiveColor = _fbxColor(block, "EmissiveColor") || "#000000"
        materials[id] = {
            name: name || "FBX Material",
            color: color,
            roughness: roughness,
            metalness: 0,
            opacity: Math.max(0.02, Math.min(1, opacity)),
            emissive: emissiveColor !== "#000000" ? 0.35 : 0,
            emissiveColor: emissiveColor,
            texturePath: "",
            preset: ""
        }
    }

    var textureRe = /^[ \t]*Texture:\s*(\d+),\s*"Texture::([^"]*)"/gm
    var textureMatch
    while ((textureMatch = textureRe.exec(text)) !== null) {
        var textureBlock = _blockFor(text, textureMatch.index)
        textures[textureMatch[1]] = _fbxString(textureBlock,
                                                ["FileName", "RelativeFilename", "Filename"])
    }

    var videoRe = /^[ \t]*Video:\s*(\d+),\s*"Video::([^"]*)"/gm
    var videoMatch
    while ((videoMatch = videoRe.exec(text)) !== null) {
        var videoBlock = _blockFor(text, videoMatch.index)
        videos[videoMatch[1]] = _fbxString(videoBlock,
                                            ["Filename", "FileName", "RelativeFilename"])
    }

    var connectionsIndex = text.indexOf("Connections:")
    if (connectionsIndex >= 0) {
        var cblock = _blockFor(text, connectionsIndex)
        var re = /C:\s*"(\w+)",\s*(\d+),\s*(\d+)(?:\s*,\s*"([^"]*)")?/g
        var match
        while ((match = re.exec(cblock)) !== null) {
            var child = match[2], parent = match[3], prop = match[4] || ""
            if (materials[child]) {
                if (!materialToNode[parent]) materialToNode[parent] = []
                if (materialToNode[parent].indexOf(child) < 0)
                    materialToNode[parent].push(child)
            } else if (textures[child] !== undefined && materials[parent]) {
                if (prop === "" || prop === "DiffuseColor")
                    textureToMaterial[child] = parent
            } else if (videos[child] !== undefined && textures[parent] !== undefined) {
                videoToTexture[child] = parent
            }
        }
    }

    for (var videoId in videoToTexture) {
        var textureId = videoToTexture[videoId]
        if (!textures[textureId] && videos[videoId])
            textures[textureId] = videos[videoId]
    }
    for (var textureId2 in textureToMaterial) {
        var material = materials[textureToMaterial[textureId2]]
        if (material && texturePathFor(textureId2))
            material.texturePath = texturePathFor(textureId2)
    }
    function texturePathFor(id) {
        return textures[id] || ""
    }
    return { materials: materials, materialToNode: materialToNode }
}

function _fbxUVLayer(block, faces) {
    var at = block.indexOf("LayerElementUV:")
    if (at < 0)
        return null
    var uvBlock = _blockFor(block, at)
    var uv = _fbxArray(uvBlock, "UV")
    if (!uv || uv.length < 2)
        return null
    var indices = _fbxArray(uvBlock, "UVIndex")
    var mapping = _fbxAttr(uvBlock, "MappingInformationType") || "ByPolygonVertex"
    var corner = 0
    var result = []
    for (var f = 0; f < faces.length; ++f) {
        var faceUV = []
        for (var c = 0; c < faces[f].length; ++c, ++corner) {
            var index = 0
            if (mapping === "ByPolygonVertex")
                index = corner
            else if (mapping === "ByVertice" || mapping === "ByVertex")
                index = faces[f][c]
            else if (mapping === "ByPolygon")
                index = f
            if (indices && indices.length > 0) {
                var source = mapping === "ByVertice" || mapping === "ByVertex"
                             ? faces[f][c] : (mapping === "ByPolygon" ? f : corner)
                if (source >= 0 && source < indices.length)
                    index = Math.round(indices[source])
            }
            if (index < 0 || index * 2 + 1 >= uv.length)
                index = 0
            faceUV.push([uv[index * 2], uv[index * 2 + 1]])
        }
        result.push(faceUV)
    }
    return result
}

function _fbxMaterialLayer(block, faces) {
    var at = block.indexOf("LayerElementMaterial:")
    if (at < 0)
        return null
    var materialBlock = _blockFor(block, at)
    var materials = _fbxArray(materialBlock, "Materials")
    if (!materials || materials.length === 0)
        return null
    var mapping = _fbxAttr(materialBlock, "MappingInformationType") || "AllSame"
    var indices = []
    for (var f = 0; f < faces.length; ++f) {
        if (mapping === "ByPolygon" && f < materials.length)
            indices.push(Math.round(materials[f]))
        else
            indices.push(Math.round(materials[0]))
    }
    return indices
}

function _fbxModelVector(block, key) {
    var match = block.match(new RegExp('P:\\s*"' + key
        + '"[^\\n]*?,\\s*(-?[\\d.eE+]+),\\s*(-?[\\d.eE+]+),\\s*(-?[\\d.eE+]+)'))
    if (!match)
        return null
    return [Number(match[1]), Number(match[2]), Number(match[3])]
}

function _fbxModels(text) {
    var models = Object.create(null)
    var order = []
    var re = /Model:\s*(\d+)\s*,\s*"Model::([^"]*)"\s*,\s*"([^"]*)"/g
    var match
    while ((match = re.exec(text)) !== null) {
        var id = match[1]
        var block = _blockFor(text, match.index)
        models[id] = {
            id: id,
            name: match[2] || "FBX Model",
            type: match[3] || "Mesh",
            parentId: "",
            position: _fbxModelVector(block, "Lcl Translation") || [0, 0, 0],
            rotation: _fbxModelVector(block, "Lcl Rotation") || [0, 0, 0],
            scale: _fbxModelVector(block, "Lcl Scaling") || [1, 1, 1]
        }
        order.push(id)
    }
    return { models: models, order: order }
}

function _isFbxBone(model) {
    if (!model)
        return false
    return model.type === "LimbNode" || model.type === "Limb"
           || /(^|[^a-z])(bone|joint)([^a-z]|$)/i.test(model.name)
}

function _fbxNodeWorld(model, models, depth) {
    if (!model)
        return null
    var localQ = M.quatFromEuler(model.rotation)
    var parent = model.parentId ? models[model.parentId] : null
    if (!parent || depth > 128)
        return { position: model.position.slice(), quaternion: localQ,
                 scale: model.scale.slice(), rotation: model.rotation.slice() }
    var pw = _fbxNodeWorld(parent, models, (depth || 0) + 1)
    var q = M.quatMul(pw.quaternion, localQ)
    return {
        position: M.add(pw.position, M.quatRotate(pw.quaternion,
                                                  M.hadamard(pw.scale, model.position))),
        quaternion: q,
        rotation: M.eulerFromQuat(q),
        scale: M.hadamard(pw.scale, model.scale)
    }
}

function _fbxHierarchy(parsed, skinBoneIds) {
    var nodes = []
    var bones = []
    var models = parsed.models
    var skinBones = skinBoneIds || Object.create(null)
    function isBone(model) {
        return !!model && (_isFbxBone(model) || skinBones[model.id] === true)
    }
    for (var i = 0; i < parsed.order.length; ++i) {
        var model = models[parsed.order[i]]
        nodes.push({
            id: "fbx-node-" + model.id,
            name: model.name,
            type: model.type,
            parentId: model.parentId ? "fbx-node-" + model.parentId : "",
            position: model.position.slice(),
            rotation: model.rotation.slice(),
            scale: model.scale.slice()
        })
    }
    for (var b = 0; b < parsed.order.length; ++b) {
        var boneModel = models[parsed.order[b]]
        if (!isBone(boneModel))
            continue
        var world = _fbxNodeWorld(boneModel, models, 0)
        var parentBone = null
        var parentId = boneModel.parentId
        var guard = 0
        while (parentId && guard++ < 128) {
            var candidate = models[parentId]
            if (!candidate)
                break
            if (isBone(candidate)) {
                parentBone = candidate
                break
            }
            parentId = candidate.parentId
        }
        var length = 0
        for (var c = 0; c < parsed.order.length; ++c) {
            var child = models[parsed.order[c]]
            if (child.parentId === boneModel.id && isBone(child)) {
                var childWorld = _fbxNodeWorld(child, models, 0)
                length = M.distance(childWorld.position, world.position)
                break
            }
        }
        bones.push({
            id: "fbx-bone-" + boneModel.id,
            nodeId: "fbx-node-" + boneModel.id,
            name: boneModel.name,
            parentId: parentBone ? "fbx-bone-" + parentBone.id : "",
            head: world.position.slice(),
            quat: world.quaternion.slice(),
            length: length > 0.0001 ? length : 0.25,
            limit: 75
        })
    }
    return { nodes: nodes, bones: bones }
}

function _fbxDeformers(text) {
    var deformers = Object.create(null)
    var re = /Deformer:\s*(\d+)\s*,\s*"[^"]*"\s*,\s*"([^"]*)"/g
    var match
    while ((match = re.exec(text)) !== null) {
        var block = _blockFor(text, match.index)
        deformers[match[1]] = {
            type: match[2],
            indexes: _fbxArray(block, "Indexes") || [],
            weights: _fbxArray(block, "Weights") || []
        }
    }
    return deformers
}

function _fbxSkinPayload(deformers, skinToGeometry, clusterToSkin,
                         boneToCluster, geometryId, vertexCount) {
    var skinId = skinToGeometry[geometryId]
    if (!skinId || vertexCount <= 0)
        return null
    var clusterBone = Object.create(null)
    for (var boneId in boneToCluster)
        clusterBone[boneToCluster[boneId]] = boneId
    var influences = []
    for (var v = 0; v < vertexCount; ++v)
        influences.push(Object.create(null))
    for (var clusterId in clusterToSkin) {
        if (clusterToSkin[clusterId] !== skinId)
            continue
        var modelId = clusterBone[clusterId]
        var cluster = deformers[clusterId]
        if (!modelId || !cluster)
            continue
        var count = Math.min(cluster.indexes.length, cluster.weights.length)
        for (var i = 0; i < count; ++i) {
            var index = Math.round(cluster.indexes[i])
            var weight = Number(cluster.weights[i])
            if (index < 0 || index >= vertexCount || !(weight > 0))
                continue
            influences[index][modelId] = (influences[index][modelId] || 0) + weight
        }
    }
    var boneOrder = []
    for (var vi = 0; vi < vertexCount; ++vi) {
        for (var bid in influences[vi]) {
            if (boneOrder.indexOf(bid) < 0)
                boneOrder.push(bid)
        }
    }
    if (boneOrder.length === 0)
        return null
    var slots = Object.create(null)
    var boneNodeIds = []
    for (var bo = 0; bo < boneOrder.length; ++bo) {
        slots[boneOrder[bo]] = bo
        boneNodeIds.push("fbx-bone-" + boneOrder[bo])
    }
    var indices = []
    var weights = []
    for (var cp = 0; cp < vertexCount; ++cp) {
        var entries = []
        var total = 0
        for (var bmid in influences[cp]) {
            entries.push([Number(influences[cp][bmid]), bmid])
            total += influences[cp][bmid]
        }
        entries.sort(function(a, b) { return b[0] - a[0] })
        for (var k = 0; k < 4; ++k) {
            if (k < entries.length && total > 1e-9) {
                indices.push(slots[entries[k][1]])
                weights.push(entries[k][0] / total)
            } else {
                indices.push(0)
                weights.push(0)
            }
        }
    }
    return { boneNodeIds: boneNodeIds, indices: indices, weights: weights,
             maxInfluences: 4 }
}

function parseFBX(text, fallbackName) {
    if (!text || typeof text !== "string")
        throw new Error("FBX 文件为空")
    if (text.indexOf("Kaydara FBX Binary") >= 0)
        throw new Error("目前仅支持 ASCII FBX；请将文件另存为 ASCII FBX 后重试")
    var tables = _fbxMaterialTables(text)
    var parsedHierarchy = _fbxModels(text)
    var fbxModels = parsedHierarchy.models
    var deformers = _fbxDeformers(text)
    var skinToGeometry = Object.create(null)
    var clusterToSkin = Object.create(null)
    var boneToCluster = Object.create(null)
    var geometryToModel = Object.create(null)
    var geometryIds = Object.create(null)
    var geometryAt = 0
    while (true) {
        var geometryHead = text.indexOf("Geometry:", geometryAt)
        if (geometryHead < 0)
            break
        var geometryIdMatch = text.substring(geometryHead, geometryHead + 80).match(/Geometry:\s*(\d+)/)
        if (geometryIdMatch)
            geometryIds[geometryIdMatch[1]] = true
        geometryAt = geometryHead + 9
    }
    var connectionsIndex = text.indexOf("Connections:")
    if (connectionsIndex >= 0) {
        var cblock = _blockFor(text, connectionsIndex)
        var connectionRe = /C:\s*"OO",\s*(\d+),\s*(\d+)/g
        var connection
        while ((connection = connectionRe.exec(cblock)) !== null) {
            var child = connection[1], parent = connection[2]
            if (fbxModels[child] && (parent === "0" || fbxModels[parent]))
                fbxModels[child].parentId = parent === "0" ? "" : parent
            if (geometryIds[child])
                geometryToModel[child] = parent
            if (deformers[child] && geometryIds[parent])
                skinToGeometry[parent] = child
            else if (deformers[child] && deformers[parent])
                clusterToSkin[child] = parent
            else if (fbxModels[child] && deformers[parent])
                boneToCluster[child] = parent
        }
    }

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
        var idMatch = head.match(/Geometry:\s*(\d+)/)
        var geometryId = idMatch ? idMatch[1] : ""
        var nameMatch = head.match(/"Geometry::([^"]+)"/)
        var name = nameMatch ? nameMatch[1] : (fallbackName || "FBX")
        var vertices = _fbxArray(block, "Vertices")
        var raw = _fbxArray(block, "PolygonVertexIndex")
        if (!vertices || !raw || vertices.length < 3 || raw.length < 3)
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
        if (faces.length === 0)
            continue
        var faceUVs = _fbxUVLayer(block, faces)
        var faceMaterials = _fbxMaterialLayer(block, faces)
        var modelId = geometryToModel[geometryId] || ""
        var geometrySkin = _fbxSkinPayload(deformers, skinToGeometry, clusterToSkin,
                                           boneToCluster, geometryId, positions.length / 3)
        var materialIds = tables.materialToNode[modelId] || []
        var groups = Object.create(null)
        var groupOrder = []
        for (var f = 0; f < faces.length; ++f) {
            var materialIndex = faceMaterials ? faceMaterials[f] : 0
            var groupKey = String(materialIndex)
            if (!groups[groupKey]) {
                groups[groupKey] = []
                groupOrder.push(groupKey)
            }
            groups[groupKey].push(f)
        }
        for (var g = 0; g < groupOrder.length; ++g) {
            var groupKey2 = groupOrder[g]
            var faceList = groups[groupKey2]
            var materialIndex2 = parseInt(groupKey2, 10)
            var materialId = materialIds.length > 0
                             ? (materialIds[materialIndex2] || materialIds[0]) : ""
            var material = materialId !== "" ? tables.materials[materialId] : null
            var groupFaces = []
            var groupUVs = faceUVs ? [] : null
            for (var gf = 0; gf < faceList.length; ++gf) {
                groupFaces.push(faces[faceList[gf]])
                if (groupUVs)
                    groupUVs.push(faceUVs[faceList[gf]])
            }
            var partName = name || (fallbackName || "FBX")
            if (groupOrder.length > 1 && material && material.name)
                partName += " · " + material.name
            var part = _buildPart(partName, positions, groupFaces, groupUVs,
                                  material ? material.name : "", material)
            if (part) {
                part.nodeId = modelId ? "fbx-node-" + modelId : ""
                if (geometrySkin)
                    part.skin = geometrySkin
                parts.push(part)
            }
        }
    }
    var skinBoneIds = Object.create(null)
    for (var skinBoneId in boneToCluster)
        skinBoneIds[skinBoneId] = true
    var hierarchy = _fbxHierarchy(parsedHierarchy, skinBoneIds)
    parts.nodes = hierarchy.nodes
    parts.bones = hierarchy.bones
    if (parts.length === 0 && parts.bones.length === 0)
        throw new Error("FBX 中没有可导入的网格或骨骼")
    return parts
}

// Convert the C++ binary FBX reader's geometry payload into editor meshes.
// The reader returns FBX polygon indices (last index of a polygon is negative).
function _partsFromBinaryMesh(result, label) {
    if (!result || result.valid !== true
            || ((!result.parts || result.parts.length === 0)
                && (!result.bones || result.bones.length === 0)))
        throw new Error(result && result.error ? result.error : label + " 中没有网格")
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
        var faceUVs = null
        if (source.faceUVs && source.faceUVs.length === faces.length) {
            faceUVs = []
            for (var uf = 0; uf < source.faceUVs.length; ++uf) {
                var sourceUV = source.faceUVs[uf] || []
                var faceUV = []
                for (var uc = 0; uc < sourceUV.length; ++uc) {
                    var pair = sourceUV[uc] || [0, 0]
                    faceUV.push([Number(pair[0]), Number(pair[1])])
                }
                faceUVs.push(faceUV)
            }
        }
        var mesh = Mesh.fromFaces(positions, faces, faceUVs)
        if (!mesh)
            continue
        parts.push({ name: source.name || (label + " " + (parts.length + 1)),
                     mesh: mesh,
                     materialName: source.materialName || "",
                     material: source.material || null,
                     nodeId: source.nodeId || "",
                     skin: source.skin || null })
    }
    if (parts.length === 0 && (!result.bones || result.bones.length === 0))
        throw new Error(label + " 中没有可导入的网格")
    parts.nodes = result.nodes || []
    parts.bones = result.bones || []
    return parts
}

function partsFromBinaryFbx(result) {
    return _partsFromBinaryMesh(result, "FBX")
}

function partsFromBinaryGlb(result) {
    return _partsFromBinaryMesh(result, "GLB")
}

function stringifyFBX(objects, sceneName) {
    var body = []
    var connections = []
    var byId = _objectMap(objects)
    var nextGeometry = 100000
    var nextModel = 200000
    var count = 0
    for (var o = 0; o < objects.length; ++o) {
        var object = objects[o]
        if (!object || !object.mesh || object.visible === false)
            continue
        var positions = _worldVertices(object, byId)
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
