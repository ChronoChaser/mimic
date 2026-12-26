.pragma library
.import "startup.js" as Startup
.import "fileformats.js" as FileFormats

.import "annotations.js" as Notes
.import "mesh.js" as Mesh
.import "materials.js" as Materials
.import "math3d.js" as M

// MCP tool catalog for Mimic. This file is the only place that maps JSON tool
// calls onto the QML editor model. The C++ McpServer knows nothing about the
// tool semantics, which keeps transport and editor concerns cleanly separated.
//
// Conventions exposed to agents:
//   * metres, right-handed Y-up scene, +Z is the default front.
//   * Euler rotations use XYZ degrees (Mimic convention: R = Rz*Ry*Rx).
//   * vertex indices refer to the welded vertex list returned by get_mesh.

var MAX_VERTEX_PAGE = 5000
var MAX_CUSTOM_VERTICES = 5000
var MAX_CUSTOM_FACES = 10000
var MAX_CUSTOM_FACE_CORNERS = 64

function annotationTools() {
    var str = { type: "string", minLength: 1 }
    var xyz = { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 }
    var radius = { type: "number", exclusiveMinimum: 0 }
    var target = { annotationId: str }
    var fields = { content: str, type: { type: "string", enum: ["point", "vector", "sphere"] },
                   objectId: { type: "string", description: "Attach to object, or empty for world." },
                   position: xyz, vector: xyz, radius: radius }
    function tool(name, description, props, required, readOnly) {
        return { name: name, description: description,
                 inputSchema: { type: "object", properties: props, required: required,
                                additionalProperties: false },
                 annotations: { readOnlyHint: !!readOnly, destructiveHint: name === "delete_annotation" } }
    }
    return [
        tool("list_annotations", "Review all scene annotations before editing. Includes world positions, authors, replies and receipts. Reading does not acknowledge them.",
             { objectId: { type: "string" }, status: { type: "string", enum: ["read", "unread"].concat(Notes.outcomes) } }, [], true),
        tool("get_annotation", "Read one annotation in world coordinates without acknowledging it.", target, ["annotationId"], true),
        tool("create_annotation", "Leave an agent annotation. Supply your name in by. World metres, point by default. Vectors need a displacement vector, spheres a radius.",
             Object.assign({ by: str }, fields), ["content", "position", "by"]),
        tool("update_annotation", "Edit content or spatial fields in world metres. Reopens on change. Use resolve_annotation to reply.",
             Object.assign({}, target, fields), ["annotationId"]),
        tool("mark_annotation_read", "Acknowledge after understanding, with your agent name. Does not resolve.",
             Object.assign({ by: str }, target), ["annotationId", "by"]),
        tool("resolve_annotation", "Record outcome and response after reading. Explain answers, failures, questions or refusals.",
             Object.assign({ by: str, outcome: { type: "string", enum: Notes.outcomes }, response: str }, target),
             ["annotationId", "by", "outcome", "response"]),
        tool("reopen_annotation", "Clear both receipts, retaining content and user reply.", target, ["annotationId"]),
        tool("delete_annotation", "Remove one annotation from the scene.", target, ["annotationId"]),
        tool("inspect_annotation_area", "Find welded vertex, edge and polygon indices intersecting a world sphere. Defaults to annotation radius or 0.15 m.",
             Object.assign({ radius: radius }, target), ["annotationId"], true)
    ]
}

function annotationCall(editor, name, args) {
    // Materialize QVariantList coordinates as native JS arrays before validation.
    args = JSON.parse(JSON.stringify(args))
    if (name === "list_annotations") {
        var list = editor.annotations.filter(function(a) {
            return (args.objectId === undefined || args.objectId === a.objectId)
                && (args.status === undefined || args.status === Notes.status(a))
        }).map(function(a) { return Notes.world(editor, a) })
        return success({ annotations: list }, JSON.stringify(list))
    }
    var a = editor.annotation(args.annotationId)
    if (name === "create_annotation") {
        a = editor.annotationDraft(args.position, args.objectId)
        a.author = args.by
        a.origin = "agent"
    }
    if (!a) throw new Error("Unknown annotation")
    var stamp = { by: args.by, at: new Date().toISOString() }
    switch (name) {
    case "get_annotation": return success(a, JSON.stringify(a))
    case "inspect_annotation_area": return success(Notes.inspect(editor, a, args.radius))
    case "delete_annotation":
        editor.deleteAnnotations([a.id])
        return success({ deleted: a.id })
    case "create_annotation":
    case "update_annotation":
        var changed = false
        for (var key of ["objectId", "position", "content", "type", "radius", "vector"]) {
            if (args[key] !== undefined && JSON.stringify(a[key]) !== JSON.stringify(args[key])) {
                a[key] = args[key]
                changed = true
            }
        }
        if (name === "update_annotation" && !changed) return success(a)
        a.read = a.resolution = null
        break
    case "mark_annotation_read": a.read = stamp; break
    case "resolve_annotation":
        if (!a.read || !Notes.text(args.response)) throw new Error("Mark as read first and supply a response")
        a.resolution = Object.assign(stamp, { type: args.outcome, response: args.response })
        break
    case "reopen_annotation": a.read = a.resolution = null; break
    default: throw new Error("Unknown annotation tool")
    }
    return success(editor.saveAnnotation(a, false))
}

function definitions() {
    var tools = annotationTools().concat([
        {
            name: "start_scene",
            title: "Start Mimic from welcome",
            description: "Welcome only. Start blank, load the example, or open a .mimic with relative textures under this directory or standalone .obj (no MTL) from the Mimic MCP output directory.",
            inputSchema: {type:"object", properties:{source:{type:"string",enum:["blank","example","file"]},
                fileName:{type:"string"}},required:["source"],additionalProperties:false}
        },
        {
            name: "get_scene",
            title: "Inspect Mimic scene",
            description: "Return the current scene: object transforms, materials, mesh statistics, skin bindings, bones, selection and camera. Use this and list_annotations before editing. Short IDs can be reused. Supply expectedUuid or expectedUuids from this response to guard subsequent edits. Coordinates are metres; rotations are XYZ Euler degrees.",
            inputSchema: { type: "object", properties: {}, additionalProperties: false },
            annotations: { readOnlyHint: true, idempotentHint: true }
        },
        {
            name: "get_mesh",
            title: "Read editable mesh data",
            description: "Return a mesh in object-local space: welded vertices, polygon faces, topology edges, render triangles and effective UVs. Polygon faces use welded vertex indices (quads are preserved). Triangle indices refer to render vertices and include triangulation diagonals; do not use them for topology edits. Vertex data may be truncated for very large meshes. UVs default to the renderer's effective mapping: stored UVs when present, otherwise automatic box projection.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string", description: "Object id from get_scene." },
                    includeEdges: { type: "boolean", description: "Include welded edge pairs." },
                    includeUVs: { type: "boolean", description: "Include effective render UVs and stored face-corner UVs. Defaults to true." },
                    arrayFormat: {
                        type: "string", enum: ["tuples", "flat"],
                        description: "Layout for coordinate/index arrays. \"tuples\" (default) returns [[x,y,z], ...], [[a,b], ...], etc.; \"flat\" returns the compact legacy buffers."
                    },
                    vertexOffset: {
                        type: "integer", minimum: 0,
                        description: "First welded vertex to return. Defaults to 0."
                    },
                    vertexLimit: {
                        type: "integer", minimum: 1, maximum: 5000,
                        description: "Maximum welded vertices to return per call. Defaults to 5000."
                    }
                },
                required: ["objectId"],
                additionalProperties: false
            },
            annotations: { readOnlyHint: true, idempotentHint: true }
        },
        {
            name: "create_primitive",
            title: "Create a mesh object",
            description: "Add a primitive mesh to the scene. Available kinds: box, sphere, cylinder, cone, torus, plane, roundedBox. The new object becomes selected.",
            inputSchema: {
                type: "object",
                properties: {
                    kind: { type: "string", enum: ["box", "sphere", "cylinder", "cone", "torus", "plane", "roundedBox"] },
                    name: { type: "string" },
                    position: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    rotation: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3,
                                description: "XYZ Euler degrees." },
                    scale: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    color: { type: "string", description: "Optional base colour, e.g. #C48D68." },
                    roughness: { type: "number", minimum: 0, maximum: 1 },
                    metalness: { type: "number", minimum: 0, maximum: 1 }
                },
                required: ["kind"],
                additionalProperties: false
            }
        },
        {
            name: "create_mesh",
            title: "Create a custom mesh",
            description: "Create a mesh object from explicit object-local vertices and polygon faces. Each vertex is [x, y, z]; each face is a counter-clockwise list of welded-vertex indices (3 or more corners; triangles and quads are preferred). The new object becomes selected. Face winding determines the rendered side/normal. Coordinates use metres and rotations use XYZ Euler degrees.",
            inputSchema: {
                type: "object",
                properties: {
                    name: { type: "string" },
                    vertices: {
                        type: "array", minItems: 3, maxItems: 5000,
                        items: {
                            type: "array", items: { type: "number" },
                            minItems: 3, maxItems: 3,
                            description: "Object-local [x, y, z] position."
                        }
                    },
                    faces: {
                        type: "array", minItems: 1, maxItems: 10000,
                        items: {
                            type: "array", items: { type: "integer", minimum: 0 },
                            minItems: 3, maxItems: 64,
                            description: "Counter-clockwise welded-vertex indices."
                        }
                    },
                    position: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    rotation: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3,
                                description: "XYZ Euler degrees." },
                    scale: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    color: { type: "string", description: "Optional base colour, e.g. #C48D68." },
                    roughness: { type: "number", minimum: 0, maximum: 1 },
                    metalness: { type: "number", minimum: 0, maximum: 1 }
                },
                required: ["vertices", "faces"],
                additionalProperties: false
            }
        },
        {
            name: "delete_objects",
            title: "Delete objects",
            description: "Delete one or more mesh objects by id. Destructive. Bone bindings on other objects are unaffected; skins attached only to deleted objects disappear with them.",
            inputSchema: {
                type: "object",
                properties: {
                    ids: { type: "array", items: { type: "string" }, minItems: 1 }
                },
                required: ["ids"],
                additionalProperties: false
            },
            annotations: { destructiveHint: true }
        },
        {
            name: "group_objects",
            title: "Group objects",
            description: "Group two or more objects under a new empty group while preserving their world transforms. Uses ids when supplied, otherwise the current object selection. Descendants of a selected ancestor are not grouped twice. The new group becomes selected.",
            inputSchema: {
                type: "object",
                properties: {
                    ids: { type: "array", items: { type: "string" }, minItems: 2 },
                    name: { type: "string" }
                },
                additionalProperties: false
            }
        },
        {
            name: "ungroup_objects",
            title: "Ungroup objects",
            description: "Remove the selected groups and move their direct children to the group's parent while preserving world transforms. Uses ids when supplied, otherwise the current object selection. Released children become selected.",
            inputSchema: {
                type: "object",
                properties: {
                    ids: { type: "array", items: { type: "string" }, minItems: 1 }
                },
                additionalProperties: false
            }
        },
        {
            name: "set_transform",
            title: "Set object transform",
            description: "Set the world position, XYZ Euler rotation and/or scale of an object. Objects that are locked or skinned reject object transforms; use bone tools for skinned meshes.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    position: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    rotation: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3,
                                description: "XYZ Euler degrees." },
                    scale: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 }
                },
                required: ["objectId"],
                additionalProperties: false
            }
        },
        {
            name: "set_object_origin",
            title: "Move object origin",
            description: "Set the local pivot without moving the geometry, children or attached notes. Use a world position, the bounds centre, or the centroid of currently selected components on the active mesh.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    mode: { type: "string", enum: ["position", "bounds", "selection"], default: "position" },
                    position: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3,
                                description: "World XYZ metres. Required only for position mode." }
                },
                required: ["objectId"],
                additionalProperties: false
            }
        },
        {
            name: "set_material",
            title: "Edit shared material",
            description: "Edit a PBR or toon material: base colour (hex), roughness, metalness, opacity, emission and an optional image texture (BMP/JPG/PNG/PSD/TGA/TIFF/WebP via Qt). Materials are shared: changes apply to every object using the same material.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    color: { type: "string", description: "Base colour in #RRGGBB or #AARRGGBB form." },
                    roughness: { type: "number", minimum: 0, maximum: 1 },
                    metalness: { type: "number", minimum: 0, maximum: 1 },
                    opacity: { type: "number", minimum: 0, maximum: 1 },
                    emissive: { type: "number", minimum: 0, maximum: 10 },
                    emissiveColor: { type: "string" },
                    shader: { type: "string", enum: ["pbr", "toon"] },
                    shadowTint: { type: "string", pattern: "^#[0-9a-fA-F]{6}$" },
                    threshold: { type: "number", minimum: 0, maximum: 1 },
                    softness: { type: "number", minimum: 0, maximum: 1 },
                    rim: { type: "number", minimum: 0, maximum: 1 },
                    texture: { type: "string",
                               description: "Local path or file URL to a base-colour image; empty clears it." }
                },
                required: ["objectId"],
                additionalProperties: false
            }
        },
        {
            name: "select_objects",
            title: "Select objects",
            description: "Replace the object selection with the given ids. The last id becomes the active object. Optionally switch selection mode.",
            inputSchema: {
                type: "object",
                properties: {
                    ids: { type: "array", items: { type: "string" } },
                    mode: { type: "string", enum: ["object", "vertex", "edge", "face", "bone"] }
                },
                required: ["ids"],
                additionalProperties: false
            }
        },
        {
            name: "move_vertices",
            title: "Move welded vertices",
            description: "Translate selected welded vertices of a mesh by a world-space delta. The object must not be skinned or locked. Use get_mesh to obtain indices and the welded vertex list.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    vertexIndices: { type: "array", items: { type: "integer" }, minItems: 1 },
                    delta: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3,
                             description: "World-space [x, y, z] translation in metres." }
                },
                required: ["objectId", "vertexIndices", "delta"],
                additionalProperties: false
            }
        },
        {
            name: "move_vertices_batch",
            title: "Move many welded vertices in one edit",
            description: "Translate many welded vertices at once with per-vertex world-space deltas. Each entry is [weldedVertexIndex, dx, dy, dz]; deltas are in metres and are applied together in a single undo step. This is intended for organic sculpting where individual move_vertices calls would be too slow. The object must not be skinned or locked.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    moves: {
                        type: "array", minItems: 1,
                        items: {
                            type: "array", minItems: 4, maxItems: 4,
                            items: { type: "number" },
                            description: "[weldedVertexIndex, dx, dy, dz] in world-space metres."
                        }
                    }
                },
                required: ["objectId", "moves"],
                additionalProperties: false
            }
        },
        {
            name: "split_edges",
            title: "Split edges to add vertices",
            description: "Add a welded midpoint vertex on each supplied edge, splitting adjacent polygons (quads become a triangle and a quad). Edge pairs use welded vertex indices from get_mesh(includeEdges=true). The editor switches to vertex mode and selects the new vertices.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    edges: { type: "array", minItems: 1,
                             items: { type: "array", items: { type: "integer" },
                                      minItems: 2, maxItems: 2 } }
                },
                required: ["objectId", "edges"],
                additionalProperties: false
            }
        },
        {
            name: "merge_vertices",
            title: "Merge vertices",
            description: "Merge two or more welded vertices into their average position. Faces collapse repeated corners instead of being dropped, so faces adjacent to a removed edge are preserved when they still have at least three unique corners (usually as triangles).",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    vertexIndices: { type: "array", items: { type: "integer" }, minItems: 2 }
                },
                required: ["objectId", "vertexIndices"],
                additionalProperties: false
            }
        },
        {
            name: "delete_vertices",
            title: "Delete vertices",
            description: "Delete welded vertices and all faces that use them. Destructive. The object remains in vertex mode.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    vertexIndices: { type: "array", items: { type: "integer" }, minItems: 1 }
                },
                required: ["objectId", "vertexIndices"],
                additionalProperties: false
            },
            annotations: { destructiveHint: true }
        },
        {
            name: "delete_faces",
            title: "Delete triangle faces",
            description: "Delete polygon faces by index from get_mesh.faces. Destructive. The object remains in face mode.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    faceIndices: { type: "array", items: { type: "integer" }, minItems: 1 }
                },
                required: ["objectId", "faceIndices"],
                additionalProperties: false
            },
            annotations: { destructiveHint: true }
        },
        {
            name: "loop_cut",
            title: "Positionable edge loop cut",
            description: "Cut the mesh with a plane whose normal follows the supplied edge. The optional offset places that plane along the edge instead of always using the midpoint; 0 and 1 are the edge ends. Edge pairs are welded vertex indices. New cut edges become selected in edge mode.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    edge: { type: "array", items: { type: "integer" },
                            minItems: 2, maxItems: 2 },
                    offset: { type: "number", exclusiveMinimum: 0, exclusiveMaximum: 1,
                              description: "Position along the edge from 0 to 1. Defaults to 0.5." }
                },
                required: ["objectId", "edge"],
                additionalProperties: false
            }
        },
        {
            name: "extrude_faces",
            title: "Extrude triangle faces",
            description: "Extrude one or more polygon faces along their averaged normal, creating quad side walls and removing the original faces. Face indices come from get_mesh.faces. New top faces are selected.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    faceIndices: { type: "array", items: { type: "integer" }, minItems: 1 },
                    distance: { type: "number", exclusiveMinimum: 0,
                                description: "Local-space extrusion distance. Defaults to 6% of the object's diagonal." }
                },
                required: ["objectId", "faceIndices"],
                additionalProperties: false
            }
        },
        {
            name: "extrude_edges",
            title: "Extrude edges",
            description: "Extrude one or more welded edges along the averaged adjacent-face normal, adding a ribbon of triangles. Edge pairs use welded vertex indices. New edges are selected.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    edges: { type: "array", minItems: 1,
                             items: { type: "array", items: { type: "integer" },
                                      minItems: 2, maxItems: 2 } },
                    distance: { type: "number", exclusiveMinimum: 0 }
                },
                required: ["objectId", "edges"],
                additionalProperties: false
            }
        },
        {
            name: "create_face",
            title: "Create a polygon face",
            description: "Create a triangle or quadrilateral from existing welded vertices. The order of vertexIndices defines the boundary/winding. Overlapping/duplicate faces are rejected. The object must be unlocked and unskinned. The new face is selected in face mode.",
            inputSchema: {
                type: "object",
                properties: {
                    objectId: { type: "string" },
                    vertexIndices: { type: "array", items: { type: "integer" },
                                     minItems: 3, maxItems: 4 }
                },
                required: ["objectId", "vertexIndices"],
                additionalProperties: false
            }
        },
        {
            name: "create_bone",
            title: "Create a joint",
            description: "Add a joint. parentId=\"\" creates a root joint. When head is omitted it is derived from the parent or the active object. Pass parentId explicitly when building chains.",
            inputSchema: {
                type: "object",
                properties: {
                    name: { type: "string" },
                    parentId: { type: "string", description: "Empty string for a root joint." },
                    head: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    length: { type: "number", minimum: 0.01 },
                    limit: { type: "number", minimum: 0, maximum: 180,
                             description: "Preview rotation constraint in degrees (default 75)." }
                },
                additionalProperties: false
            }
        },
        {
            name: "set_bone_transform",
            title: "Pose a joint",
            description: "Set a joint's world head position and/or absolute XYZ Euler rotation in degrees. Child joints follow. Bound meshes deform immediately. Does not create animation.",
            inputSchema: {
                type: "object",
                properties: {
                    boneId: { type: "string" },
                    head: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    rotation: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 }
                },
                required: ["boneId"],
                additionalProperties: false
            }
        },
        {
            name: "delete_bone",
            title: "Delete a joint",
            description: "Delete a joint and all of its descendants. Any object skin referencing removed joints is unbound. Destructive.",
            inputSchema: {
                type: "object",
                properties: { boneId: { type: "string" } },
                required: ["boneId"],
                additionalProperties: false
            },
            annotations: { destructiveHint: true }
        },
        {
            name: "bind_skin",
            title: "Bind mesh skin",
            description: "Bind one or more mesh objects to the current skeleton, capturing the current pose. Weights are generated automatically using up to two joints per vertex. Objects must have uniform scale. This locks their object transforms.",
            inputSchema: {
                type: "object",
                properties: {
                    objectIds: { type: "array", items: { type: "string" }, minItems: 1 }
                },
                additionalProperties: false
            }
        },
        {
            name: "unbind_skin",
            title: "Unbind mesh skin",
            description: "Remove skinning from one or more objects, returning them to their rest mesh.",
            inputSchema: {
                type: "object",
                properties: {
                    objectIds: { type: "array", items: { type: "string" }, minItems: 1 }
                },
                additionalProperties: false
            }
        },
        {
            name: "set_camera",
            title: "Move the editor camera",
            description: "Set the orbit camera target, yaw/pitch in degrees, distance in metres and vertical field of view. Optional preset: persp, front, back, left, right, top, bottom.",
            inputSchema: {
                type: "object",
                properties: {
                    preset: { type: "string", enum: ["persp", "front", "back", "left", "right", "top", "bottom"] },
                    target: { type: "array", items: { type: "number" }, minItems: 3, maxItems: 3 },
                    yaw: { type: "number" },
                    pitch: { type: "number", minimum: -89, maximum: 89 },
                    distance: { type: "number", minimum: 0.35 },
                    fov: { type: "number", minimum: 10, maximum: 110 }
                },
                additionalProperties: false
            }
        },
        {
            name: "focus_view",
            title: "Frame the scene",
            description: "Frame the current selection, or the whole scene when all is true.",
            inputSchema: {
                type: "object",
                properties: { all: { type: "boolean" } },
                additionalProperties: false
            }
        },
        {
            name: "render_viewport",
            title: "Render the main viewport",
            description: "Capture the main 3D viewport and return a PNG image content block plus image metadata. The capture reflects the current scene, camera, shading and selection; it does not change the document or undo history. By default HUD overlays are hidden for a clean image; pass includeHud=true to include the editor HUD. Pass includeGrid=false to omit the ground grid.",
            inputSchema: {
                type: "object",
                properties: {
                    showAnnotations: { type: "boolean", description: "Include visible annotations. Defaults to false." },
                    includeHud: { type: "boolean", description: "Include the viewport HUD overlays. Defaults to false for a clean image." },
                    includeGrid: { type: "boolean", description: "Include the ground grid. Defaults to true; pass false to omit it." }
                },
                additionalProperties: false
            },
            annotations: { readOnlyHint: true, idempotentHint: true }
        },
        {
            name: "save_scene",
            title: "Save the current scene",
            description: "Save the current scene as a .mimic file in the MCP output directory. fileName must be a plain file name without path separators; .mimic is appended when missing. Existing files with that name are replaced. The current scene path and dirty state are updated. The output directory defaults to Documents/Mimic and can be overridden with MIMIC_MCP_OUTPUT_DIR.",
            inputSchema: {
                type: "object",
                properties: {
                    fileName: { type: "string", description: "Plain file name; defaults to <scene name>.mimic." }
                },
                additionalProperties: false
            }
        },
        {
            name: "export_mesh",
            title: "Export meshes to a file",
            description: "Export the current object selection (or all objects when nothing is selected) to OBJ, ASCII FBX, or GLB in the MCP output directory. fileName must be a plain file name; the format extension is appended when missing. Existing files with that name are replaced. Only visible mesh objects are exported.",
            inputSchema: {
                type: "object",
                properties: {
                    format: { type: "string", enum: ["obj", "fbx", "glb"] },
                    fileName: { type: "string", description: "Plain file name; defaults to <scene name>.<format>." }
                },
                required: ["format"],
                additionalProperties: false
            }
        },
        {
            name: "undo",
            title: "Undo last edit",
            description: "Undo the most recent scene edit in Mimic's global history.",
            inputSchema: { type: "object", properties: {}, additionalProperties: false }
        },
        {
            name: "redo",
            title: "Redo last edit",
            description: "Redo the most recently undone edit.",
            inputSchema: { type: "object", properties: {}, additionalProperties: false }
        }
    ])
    for (var tool of tools) {
        var props = tool.inputSchema.properties
        if (props.objectId || props.boneId || props.parentId)
            props.expectedUuid = { type: "string", description:
                "Optional UUID of the explicit objectId, boneId or joint parentId from get_scene. Reject stale short IDs." }
        if (props.ids || props.objectIds)
            props.expectedUuids = { type: "array", items: { type: "string" }, minItems: 1,
                description: "Optional UUIDs in the same order as the explicit object IDs. All must match." }
    }
    return tools
}

// ---------------------------------------------------------------------------
// Tool dispatch

function checkTargetUuids(editor, name, args) {
    function check(entity, expected) {
        if (!entity || typeof expected !== "string" || entity.uuid !== expected)
            throw new Error("Target UUID mismatch. Refresh get_scene before editing.")
    }
    if (args.expectedUuid !== undefined) {
        if (name === "create_bone") check(editor.boneById[args.parentId], args.expectedUuid)
        else if (name === "set_bone_transform" || name === "delete_bone")
            check(editor.boneById[args.boneId], args.expectedUuid)
        else check(editor.objectById[args.objectId], args.expectedUuid)
    }
    if (args.expectedUuids !== undefined) {
        var ids = name === "bind_skin" || name === "unbind_skin" ? args.objectIds : args.ids
        var expected = args.expectedUuids
        if (!ids || !ids.length || !expected || ids.length !== expected.length)
            throw new Error("expectedUuids must match the list of explicit object IDs.")
        for (var i = 0; i < ids.length; ++i)
            check(editor.objectById[ids[i]], expected[i])
    }
}

function call(editor, name, args, context) {
    if (!editor)
        return errorResult("Mimic editor is not ready.")
    args = args || {}
    try {
        checkTargetUuids(editor, name, args)
        if (name.indexOf("annotation") >= 0) return annotationCall(editor, name, args)
        switch (name) {
        case "start_scene": return startScene(editor,args,context)
        case "get_scene": return getScene(editor,context)
        case "get_mesh": return getMesh(editor, args)
        case "create_primitive": return createPrimitive(editor, args)
        case "create_mesh": return createMesh(editor, args)
        case "delete_objects": return deleteObjects(editor, args)
        case "group_objects": return groupObjects(editor, args)
        case "ungroup_objects": return ungroupObjects(editor, args)
        case "set_transform": return setTransform(editor, args)
        case "set_object_origin": return setObjectOrigin(editor, args)
        case "set_material": return setMaterial(editor, args)
        case "select_objects": return selectObjects(editor, args)
        case "move_vertices": return moveVertices(editor, args)
        case "move_vertices_batch": return moveVerticesBatch(editor, args)
        case "split_edges": return splitEdgesTool(editor, args)
        case "merge_vertices": return mergeVerticesTool(editor, args)
        case "delete_vertices": return deleteVerticesTool(editor, args)
        case "delete_faces": return deleteFacesTool(editor, args)
        case "loop_cut": return loopCutTool(editor, args)
        case "extrude_faces": return extrudeFacesTool(editor, args)
        case "extrude_edges": return extrudeEdgesTool(editor, args)
        case "create_face": return createFaceTool(editor, args)
        case "create_bone": return createBone(editor, args)
        case "set_bone_transform": return setBoneTransform(editor, args)
        case "delete_bone": return deleteBone(editor, args)
        case "bind_skin": return bindSkin(editor, args)
        case "unbind_skin": return unbindSkin(editor, args)
        case "set_camera": return setCamera(editor, args)
        case "focus_view": return focusView(editor, args)
        case "render_viewport": return renderViewport(editor, args, context)
        case "save_scene": return saveScene(editor, args, context)
        case "export_mesh": return exportMesh(editor, args, context)
        case "undo": return undoEdit(editor)
        case "redo": return redoEdit(editor)
        default:
            return errorResult("Unknown tool: " + name)
        }
    } catch (exception) {
        return errorResult(exception && exception.message ? exception.message : String(exception))
    }
}

function success(data, text) {
    return {
        content: [{
            type: "text",
            text: text || "Completed. Structured result is available in structuredContent."
        }],
        structuredContent: data,
        isError: false
    }
}

function errorResult(message) {
    return {
        content: [{ type: "text", text: message }],
        structuredContent: { error: message },
        isError: true
    }
}

function renderViewport(editor, args, context) {
    if (!context || !context.viewport || !context.capture)
        throw new Error("Viewport capture is unavailable in this Mimic build.")
    var viewport = context.viewport
    var includeHud = args.includeHud === true
    var includeGrid = args.includeGrid !== false
    var previousHud = viewport.showHud
    var previousGrid = editor.showGrid
    var previousOverlays = context.window.captureHidingOverlays
    var captured = null
    if (!includeHud) {
        viewport.showHud = false
        context.window.captureHidingOverlays = true
    }
    if (!includeGrid)
        editor.showGrid = false
    try {
        var previousNotes = viewport.showAnnotations
        viewport.showAnnotations = args.showAnnotations === true
        captured = context.capture.grabPng(context.window, viewport)
    } finally {
        viewport.showAnnotations = previousNotes
        if (!includeHud) {
            viewport.showHud = previousHud
            context.window.captureHidingOverlays = previousOverlays
        }
        if (!includeGrid)
            editor.showGrid = previousGrid
    }
    if (!captured || !captured.base64)
        throw new Error(captured && captured.error ? captured.error
                       : "Could not capture the viewport.")
    var meta = {
        width: captured.width,
        height: captured.height,
        format: "png",
        mimeType: "image/png",
        showAnnotations: args.showAnnotations === true,
        includeHud: includeHud,
        includeGrid: includeGrid
    }
    return {
        content: [
            { type: "text", text: "Viewport captured: " + captured.width + "×"
                                   + captured.height + " PNG; HUD "
                                   + (includeHud ? "shown" : "hidden")
                                   + ", grid " + (includeGrid ? "shown" : "hidden") + "." },
            { type: "image", data: captured.base64, mimeType: "image/png" }
        ],
        structuredContent: meta,
        isError: false
    }
}

function _defaultFileBase(editor) {
    var base = String(editor.sceneName || "Mimic")
    base = base.replace(/[<>:"/\\|?*\x00-\x1F]/g, "_").trim()
    base = base.replace(/[ .]+$/g, "")
    if (!base)
        base = "Mimic"
    if (/^(con|prn|aux|nul|com[1-9]|lpt[1-9])$/i.test(base))
        base = "_" + base
    return base.substring(0, 120)
}

function _fileNameFor(editor, fileName, extension) {
    var supplied = fileName === undefined || fileName === null
                   ? "" : String(fileName).trim()
    if (supplied === "")
        return _defaultFileBase(editor) + "." + extension
    if (/[<>:"/\\|?*\x00-\x1F]/.test(supplied))
        throw new Error("fileName contains characters that are not portable")
    if (/[. ]$/.test(supplied))
        throw new Error("fileName must not end with a dot or space")
    if (supplied.indexOf(".") === 0)
        throw new Error("fileName must not start with a dot")
    var suffix = "." + extension.toLowerCase()
    var lower = supplied.toLowerCase()
    if (lower.length >= suffix.length
            && lower.lastIndexOf(suffix) === lower.length - suffix.length)
        return supplied
    if (supplied.indexOf(".") >= 0)
        throw new Error("fileName must end with " + suffix + " for this format")
    return supplied + "." + extension
}

function _fileContext(context) {
    if (!context || !context.fileIo)
        throw new Error("File output is unavailable in this Mimic build.")
    return context.fileIo
}

function saveScene(editor, args, context) {
    var fileIo = _fileContext(context)
    var fileName = _fileNameFor(editor, args.fileName, "mimic")
    var path = fileIo.resolveMcpOutputPath(fileName)
    if (!path)
        throw new Error(fileIo.lastError || "Could not resolve the MCP output path.")
    if (context.window && typeof context.window.saveToPath === "function") {
        if (!context.window.saveToPath(path))
            throw new Error(fileIo.lastError || "Could not save the scene.")
    } else {
        var text = editor.serializeScene(editor.sceneNameForPath(path), path)
        if (!fileIo.writeText(fileIo.fromLocalPath(path), text))
            throw new Error(fileIo.lastError || "Could not save the scene.")
        editor.markSaved(path)
        fileIo.addRecentFile(path)
    }
    return success({
        path: path,
        fileName: fileIo.fileName(fileIo.fromLocalPath(path)),
        format: "mimic",
        scene: editor.sceneName,
        dirty: editor.dirty
    }, "Saved scene to " + path + ".")
}

function exportMesh(editor, args, context) {
    var fileIo = _fileContext(context)
    var format = String(args.format || "").toLowerCase()
    if (format !== "obj" && format !== "fbx" && format !== "glb")
        throw new Error("format must be obj, fbx, or glb")
    var fileName = _fileNameFor(editor, args.fileName, format)
    var path = fileIo.resolveMcpOutputPath(fileName)
    if (!path)
        throw new Error(fileIo.lastError || "Could not resolve the MCP output path.")
    var source = editor.selectedObjectIds.length > 0
                 ? editor.selectedObjectIds.slice()
                 : editor.objects.map(function(object) { return object.id })
    var meshCount = 0
    for (var i = 0; i < source.length; ++i) {
        var object = editor.objectById[source[i]]
        if (object && object.mesh && object.visible !== false)
            ++meshCount
    }
    if (meshCount === 0)
        throw new Error("No visible mesh objects to export.")
    if (format === "glb") {
        var parts = editor.exportBinaryParts()
        if (!parts || parts.length === 0)
            throw new Error("No visible mesh objects to export.")
        if (!fileIo.writeBinaryGlb(fileIo.fromLocalPath(path), parts))
            throw new Error(fileIo.lastError || "Could not write GLB.")
    } else {
        var text = editor.exportMeshText(format)
        if (!text)
            throw new Error("No visible mesh objects to export.")
        if (!fileIo.writeText(fileIo.fromLocalPath(path), text))
            throw new Error(fileIo.lastError || "Could not write mesh text.")
    }
    return success({
        path: path,
        fileName: fileIo.fileName(fileIo.fromLocalPath(path)),
        format: format,
        objectCount: meshCount,
        source: editor.selectedObjectIds.length > 0 ? "selection" : "scene"
    }, "Exported " + meshCount + " mesh object(s) as " + format.toUpperCase()
       + " to " + path + ".")
}

function requireObject(editor, id) {
    if (!id)
        throw new Error("objectId is required")
    var object = editor.objectById[id]
    if (!object)
        throw new Error("No object with id: " + id)
    return object
}

function requireBone(editor, id) {
    if (!id)
        throw new Error("boneId is required")
    var bone = editor.boneById[id]
    if (!bone)
        throw new Error("No joint with id: " + id)
    return bone
}

function requireVec3(value, label) {
    if (value === undefined || value === null)
        return null
    if (!value || value.length !== 3)
        throw new Error(label + " must be an array of three numbers")
    var result = []
    for (var i = 0; i < 3; ++i) {
        var n = Number(value[i])
        if (!isFinite(n))
            throw new Error(label + " contains a non-finite number")
        result.push(n)
    }
    return result
}

function requireNumber(value, label, minimum, maximum) {
    var n = Number(value)
    if (!isFinite(n))
        throw new Error(label + " must be a number")
    if (minimum !== undefined && n < minimum)
        throw new Error(label + " is below the minimum " + minimum)
    if (maximum !== undefined && n > maximum)
        throw new Error(label + " is above the maximum " + maximum)
    return n
}

// ---------------------------------------------------------------------------
// Reads

function startScene(editor,args,context) {
    var win=context && context.window
    if (!win || !win.welcomeActive || !win.shortcutsEnabled || editor.transactionActive ||
            editor.dirty || editor.objects.length || editor.bones.length || editor.annotations.length)
        throw new Error("Requires an idle welcome screen.")
    if (Object.keys(args).some(function(k){return k!=="source" && k!=="fileName"}))
        throw new Error("Unknown parameter.")
    if (args.source==="file") {
        var doc=Startup.resolve(context.fileIo,args,["mimic","obj"])
        if (doc.extension==="obj") {
            var text=context.fileIo.readText(doc.url)
            if (!text) throw new Error(context.fileIo.lastError || "Empty file.")
            var parts=FileFormats.parseOBJ(text,editor.sceneNameForPath(doc.path),"")
            if (!editor.importMeshParts(parts,"OBJ",{})) throw new Error("No OBJ geometry.")
        } else {
            win.openScenePath(doc.path,context.callId)
            return null // ProjectLoader replies after the scene has been installed.
        }
        win.welcomeActive=false
    } else if ((args.source==="blank" || args.source==="example") && args.fileName===undefined) {
        win.executeAction(args.source==="blank" ? "new" : "example")
    } else throw new Error("Choose blank, example, or file with fileName.")
    return getScene(editor,context)
}

function getScene(editor,context) {
    var summary = editor.sceneSummary()
    var data = {
        welcome: !!(context && context.window && context.window.welcomeActive),
        scene: summary.scene,
        sceneUuid: summary.sceneUuid,
        path: summary.path,
        dirty: summary.dirty,
        annotations: summary.annotations,
        objects: summary.objects,
        materials: summary.materials,
        missingTextures: editor.missingTextures().map(function(m){return m.id}),
        bones: summary.bones,
        selection: summary.selection,
        camera: summary.camera,
        viewport: {
            shadingMode: editor.shadingMode,
            gridVisible: editor.showGrid,
            skeletonVisible: editor.showSkeleton,
            transformTool: editor.transformTool,
            snapEnabled: editor.snapEnabled
        },
        history: {
            canUndo: editor.undoStack.length > 0,
            canRedo: editor.redoStack.length > 0
        },
        conventions: {
            units: "metres",
            upAxis: "+Y",
            rotation: "XYZ Euler degrees (R = Rz * Ry * Rx)",
            toolCount: definitions().length
        }
    }
    var selected = summary.selection.objects
    var summaryText = 'Scene "' + summary.scene + '"'
                      + (summary.dirty ? " (unsaved)" : "")
                      + ": " + summary.objects.length + " object(s), "
                      + summary.materials.length + " material(s), "
                      + summary.bones.length + " joint(s). "
                      + (selected.length > 0
                         ? "Selected: " + selected.join(", ") + "."
                         : "Nothing selected.")
                      + " Review " + summary.annotations.total + " annotation(s) via list_annotations before editing."
                      + " Full data is in structuredContent."
    return success(data, summaryText)
}

function _arrayFormat(args) {
    var format = args.arrayFormat === undefined ? "tuples" : String(args.arrayFormat)
    if (format !== "tuples" && format !== "flat")
        throw new Error("arrayFormat must be \"tuples\" or \"flat\"")
    return format
}

function _requireInteger(value, label, minimum, maximum) {
    var number = Number(value)
    if (!isFinite(number) || Math.round(number) !== number)
        throw new Error(label + " must be an integer")
    if (minimum !== undefined && number < minimum)
        throw new Error(label + " is below the minimum " + minimum)
    if (maximum !== undefined && number > maximum)
        throw new Error(label + " is above the maximum " + maximum)
    return number
}

function _tuples(values, width) {
    var result = []
    for (var i = 0; i + width <= values.length; i += width) {
        var row = []
        for (var c = 0; c < width; ++c)
            row.push(values[i + c])
        result.push(row)
    }
    return result
}

function getMesh(editor, args) {
    var object = requireObject(editor, args.objectId)
    var mesh = object.mesh
    var arrayFormat = _arrayFormat(args)
    var total = mesh.uniqueToVertices.length
    var offset = args.vertexOffset === undefined ? 0
                 : _requireInteger(args.vertexOffset, "vertexOffset", 0)
    var limit = args.vertexLimit === undefined ? MAX_VERTEX_PAGE
                : _requireInteger(args.vertexLimit, "vertexLimit", 1,
                                  MAX_VERTEX_PAGE)
    if (offset > total)
        throw new Error("vertexOffset is beyond the mesh vertex count (" + total + ")")
    var returned = Math.min(limit, total - offset)
    var hasMoreVertices = offset + returned < total
    var vertices = []
    if (arrayFormat === "flat") {
        for (var vi = offset; vi < offset + returned; ++vi) {
            vertices.push(mesh.uniquePositions[vi * 3])
            vertices.push(mesh.uniquePositions[vi * 3 + 1])
            vertices.push(mesh.uniquePositions[vi * 3 + 2])
        }
    } else {
        for (var vj = offset; vj < offset + returned; ++vj) {
            vertices.push([
                mesh.uniquePositions[vj * 3],
                mesh.uniquePositions[vj * 3 + 1],
                mesh.uniquePositions[vj * 3 + 2]
            ])
        }
    }
    var triangles = arrayFormat === "flat"
                    ? Array.prototype.slice.call(mesh.indices)
                    : _tuples(mesh.indices, 3)
    var data = {
        objectId: object.id,
        uuid: object.uuid,
        name: object.name,
        transform: {
            position: object.position.slice(),
            rotation: object.rotation.slice(),
            scale: object.scale.slice()
        },
        coordinateSpace: "object-local",
        arrayFormat: arrayFormat,
        vertexCount: total,
        vertexOffset: offset,
        returnedVertexCount: returned,
        hasMoreVertices: hasMoreVertices,
        nextVertexOffset: hasMoreVertices ? offset + returned : null,
        truncated: hasMoreVertices,
        renderVertexCount: mesh.vertexCount,
        vertices: vertices,
        faces: mesh.faces.map(function(face) { return face.slice() }),
        faceCount: mesh.faces.length,
        quadCount: mesh.faces.filter(function(face) {
            return face.length === 4
        }).length,
        triangleCount: mesh.triangleCount,
        triangles: triangles,
        bounds: {
            min: mesh.bounds.min.slice(),
            max: mesh.bounds.max.slice()
        },
        skin: object.skin && object.skin.enabled
              ? { bound: true, bones: object.skin.boneIds.slice() }
              : { bound: false, bones: [] }
    }
    if (args.includeEdges !== false) {
        data.edgeCount = mesh.edges.length / 2
        data.edges = arrayFormat === "flat"
                     ? Array.prototype.slice.call(mesh.edges)
                     : _tuples(mesh.edges, 2)
    }
    if (args.includeUVs !== false) {
        var stored = !!(mesh.uvs && mesh.uvs.length === mesh.vertexCount * 2)
        var renderUVs = Mesh.effectiveRenderUVs(mesh)
        data.uvs = arrayFormat === "flat" ? renderUVs : _tuples(renderUVs, 2)
        data.uvSource = stored ? "stored" : "auto-box"
        data.faceUVs = mesh.faceUVs && mesh.faceUVs.length === mesh.faces.length
                       ? mesh.faceUVs.map(function(face) {
                             return face.map(function(uv) { return [uv[0], uv[1]] })
                         })
                       : []
    }
    var text = 'Mesh "' + object.name + '" (' + object.id + '): '
               + total + " welded vertex/vertices, " + mesh.faces.length
               + " face(s), " + mesh.triangleCount + " triangle(s). "
               + "Vertices " + (returned > 0 ? offset + "-" + (offset + returned - 1) : "none")
               + " returned in " + arrayFormat + " format"
               + (hasMoreVertices ? "; more vertices are available." : ".")
               + " Full data is in structuredContent."
    return success(data, text)
}

// ---------------------------------------------------------------------------
// Topology edits
//
// Topology tools take explicit object-local indices so agents can drive them
// without relying on the user's current component selection.

function _integerList(values, label, minimum) {
    if (!values || values.length < (minimum || 1))
        throw new Error(label + " needs at least " + (minimum || 1) + " values")
    var result = []
    for (var i = 0; i < values.length; ++i) {
        var n = Number(values[i])
        if (!isFinite(n) || Math.round(n) !== n)
            throw new Error(label + " contains a non-integer: " + values[i])
        result.push(n)
    }
    return result
}

function _findEdgeIndex(mesh, pair) {
    if (!pair || pair.length !== 2)
        throw new Error("edge must be a pair of welded vertex indices")
    var a = Number(pair[0])
    var b = Number(pair[1])
    for (var i = 0; i < mesh.edges.length; i += 2) {
        if ((mesh.edges[i] === a && mesh.edges[i + 1] === b)
                || (mesh.edges[i] === b && mesh.edges[i + 1] === a))
            return i / 2
    }
    throw new Error("edge (" + a + ", " + b + ") does not exist on this mesh")
}

function _topologyObject(editor, id, mode) {
    var object = requireObject(editor, id)
    if (object.locked)
        throw new Error("Object is locked: " + object.name)
    if (object.skin && object.skin.enabled)
        throw new Error("Object is skinned; unbind it before topology editing")
    editor.selectObject(object.id, false, false)
    editor.setSelectionMode(mode)
    if (editor.selectionMode !== mode)
        throw new Error("Could not switch to " + mode + " mode")
    return object
}

function _topologySummary(editor, object, extras) {
    var data = {
        objectId: object.id,
        uuid: object.uuid,
        name: object.name,
        vertexCount: object.mesh.uniqueToVertices.length,
        edgeCount: object.mesh.edges.length / 2,
        faceCount: object.mesh.faces.length,
        quadCount: object.mesh.faces.filter(function(face) {
            return face.length === 4
        }).length,
        triangleCount: object.mesh.triangleCount,
        selection: {
            mode: editor.selectionMode,
            vertices: editor.selectedVertices.slice(),
            edges: editor.selectedEdges.slice(),
            faces: editor.selectedFaces.slice()
        }
    }
    if (extras) {
        for (var key in extras)
            data[key] = extras[key]
    }
    return data
}

function splitEdgesTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "edge")
    var mesh = object.mesh
    if (!args.edges || args.edges.length === 0)
        throw new Error("edges must contain at least one edge pair")
    var indices = []
    for (var i = 0; i < args.edges.length; ++i) {
        var index = _findEdgeIndex(mesh, args.edges[i])
        if (indices.indexOf(index) < 0)
            indices.push(index)
    }
    editor.selectedEdges = indices
    if (!editor.splitSelectedEdges())
        throw new Error("Edge split failed")
    var data = _topologySummary(editor, object, {
        addedVertices: editor.selectedVertices.slice()
    })
    return success(data, "Split " + indices.length + " edge(s); selected "
                   + editor.selectedVertices.length + " new vertex/vertices.")
}

function mergeVerticesTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "vertex")
    var mesh = object.mesh
    var ids = _integerList(args.vertexIndices, "vertexIndices", 2)
    for (var i = 0; i < ids.length; ++i) {
        if (ids[i] < 0 || ids[i] >= mesh.uniqueToVertices.length)
            throw new Error("Invalid welded vertex index: " + ids[i])
    }
    editor.selectedVertices = ids
    if (!editor.mergeSelectedVertices())
        throw new Error("Vertex merge failed")
    return success(_topologySummary(editor, object),
                   "Merged vertices; selected vertex " + editor.selectedVertices[0] + ".")
}

function deleteVerticesTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "vertex")
    var mesh = object.mesh
    var ids = _integerList(args.vertexIndices, "vertexIndices", 1)
    var beforeFaces = mesh.faces.length
    for (var i = 0; i < ids.length; ++i) {
        if (ids[i] < 0 || ids[i] >= mesh.uniqueToVertices.length)
            throw new Error("Invalid welded vertex index: " + ids[i])
    }
    editor.selectedVertices = ids
    if (!editor.deleteSelectedVertices())
        throw new Error("Vertex deletion failed")
    var summary = _topologySummary(editor, object, {
        removedFaces: beforeFaces - object.mesh.faces.length
    })
    return success(summary, "Deleted " + ids.length + " vertex/vertices.")
}

function deleteFacesTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "face")
    var mesh = object.mesh
    var ids = _integerList(args.faceIndices, "faceIndices", 1)
    var beforeFaces = mesh.faces.length
    for (var i = 0; i < ids.length; ++i) {
        if (ids[i] < 0 || ids[i] >= mesh.faces.length)
            throw new Error("Invalid face index: " + ids[i])
    }
    editor.selectedFaces = ids
    if (!editor.deleteSelectedFaces())
        throw new Error("Face deletion failed")
    return success(_topologySummary(editor, object, {
        removedFaces: beforeFaces - object.mesh.faces.length
    }), "Deleted " + ids.length + " face(s).")
}

function loopCutTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "edge")
    var index = _findEdgeIndex(object.mesh, args.edge)
    var offset = args.offset === undefined ? 0.5
                 : requireNumber(args.offset, "offset", 0.001, 0.999)
    editor.selectedEdges = [index]
    if (!editor.loopCutSelectedEdge(offset))
        throw new Error("Loop cut failed")
    return success(_topologySummary(editor, object),
                   "Loop cut at " + Math.round(offset * 100)
                   + "% created/selected " + editor.selectedEdges.length
                   + " edge(s).")
}

function extrudeFacesTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "face")
    var mesh = object.mesh
    var ids = _integerList(args.faceIndices, "faceIndices", 1)
    for (var i = 0; i < ids.length; ++i) {
        if (ids[i] < 0 || ids[i] >= mesh.faces.length)
            throw new Error("Invalid face index: " + ids[i])
    }
    var distance = args.distance === undefined ? undefined
                   : requireNumber(args.distance, "distance", 0.000001, 1000)
    editor.selectedFaces = ids
    if (!editor.extrudeSelectedFaces(distance))
        throw new Error("Face extrusion failed")
    return success(_topologySummary(editor, object),
                   "Extruded " + ids.length + " face(s).")
}

function extrudeEdgesTool(editor, args) {
    var object = _topologyObject(editor, args.objectId, "edge")
    var mesh = object.mesh
    if (!args.edges || args.edges.length === 0)
        throw new Error("edges must contain at least one edge pair")
    var indices = []
    for (var i = 0; i < args.edges.length; ++i) {
        var index = _findEdgeIndex(mesh, args.edges[i])
        if (indices.indexOf(index) < 0)
            indices.push(index)
    }
    var distance = args.distance === undefined ? undefined
                   : requireNumber(args.distance, "distance", 0.000001, 1000)
    editor.selectedEdges = indices
    if (!editor.extrudeSelectedEdges(distance))
        throw new Error("Edge extrusion failed")
    return success(_topologySummary(editor, object),
                   "Extruded " + indices.length + " edge(s).")
}

// ---------------------------------------------------------------------------
// Objects

function _materialFromArgs(args) {
    var material = Materials.defaultMaterial()
    if (args.color !== undefined) {
        validateColor(args.color)
        material.color = args.color
    }
    if (args.roughness !== undefined)
        material.roughness = requireNumber(args.roughness, "roughness", 0, 1)
    if (args.metalness !== undefined)
        material.metalness = requireNumber(args.metalness, "metalness", 0, 1)
    return material
}

function createPrimitive(editor, args) {
    if (!Mesh.primitiveDef(args.kind))
        throw new Error("Unknown primitive kind: " + args.kind)
    var options = {
        name: args.name,
        position: requireVec3(args.position, "position"),
        rotation: requireVec3(args.rotation, "rotation"),
        scale: requireVec3(args.scale, "scale"),
        material: _materialFromArgs(args)
    }
    var object = editor.addPrimitive(args.kind, options)
    if (!object)
        throw new Error("Failed to create primitive")
    return success(editor.objectSummary(object.id, false),
                   "Created " + object.name + " (" + object.id + ").")
}

function createMesh(editor, args) {
    if (!args.vertices || args.vertices.length < 3)
        throw new Error("vertices must contain at least three [x, y, z] points")
    if (args.vertices.length > MAX_CUSTOM_VERTICES)
        throw new Error("vertices exceeds the limit of " + MAX_CUSTOM_VERTICES)
    if (!args.faces || args.faces.length === 0)
        throw new Error("faces must contain at least one face")
    if (args.faces.length > MAX_CUSTOM_FACES)
        throw new Error("faces exceeds the limit of " + MAX_CUSTOM_FACES)

    var vertices = []
    for (var i = 0; i < args.vertices.length; ++i) {
        var vertex = requireVec3(args.vertices[i], "vertices[" + i + "]")
        vertices.push(vertex)
    }
    var faces = []
    for (var f = 0; f < args.faces.length; ++f) {
        var face = args.faces[f]
        if (!face || face.length < 3 || face.length > MAX_CUSTOM_FACE_CORNERS)
            throw new Error("faces[" + f + "] must contain 3–"
                            + MAX_CUSTOM_FACE_CORNERS + " vertex indices")
        var clean = _integerList(face, "faces[" + f + "]", 3)
        for (var c = 0; c < clean.length; ++c) {
            if (clean[c] < 0 || clean[c] >= vertices.length)
                throw new Error("faces[" + f + "] contains an invalid vertex index: "
                                + clean[c])
        }
        faces.push(clean)
    }

    var object = editor.addCustomMesh(vertices, faces, {
        name: args.name,
        position: requireVec3(args.position, "position"),
        rotation: requireVec3(args.rotation, "rotation"),
        scale: requireVec3(args.scale, "scale"),
        material: _materialFromArgs(args)
    })
    if (!object)
        throw new Error(editor.lastError !== "" ? editor.lastError
                                               : "Failed to create custom mesh")
    return success(editor.objectSummary(object.id, false),
                   "Created custom mesh " + object.name + " (" + object.id + ").")
}

function groupObjects(editor, args) {
    var ids = args.ids
    if (ids !== undefined) {
        if (!ids || ids.length < 2)
            throw new Error("ids must contain at least two object ids")
        var checked = []
        for (var i = 0; i < ids.length; ++i) {
            if (!editor.objectById[ids[i]])
                throw new Error("No object with id: " + ids[i])
            checked.push(ids[i])
        }
        ids = checked
    } else {
        ids = editor.selectedObjectIds.slice()
    }
    var group = editor.groupSelectedObjects(ids, args.name)
    if (!group)
        throw new Error(editor.lastError !== "" ? editor.lastError
                                               : "Could not group objects")
    var children = editor.objectChildren(group.id).map(function(object) {
        return object.id
    })
    var summary = editor.objectSummary(group.id, false)
    return success({
        group: summary,
        parentId: group.parentId || "",
        children: children
    }, "Grouped " + children.length + " object(s) under " + group.name
       + " (" + group.id + ").")
}

function ungroupObjects(editor, args) {
    var ids = args.ids
    if (ids !== undefined) {
        if (!ids || ids.length === 0)
            throw new Error("ids must contain at least one group id")
        var checked = []
        for (var i = 0; i < ids.length; ++i) {
            if (!editor.objectById[ids[i]])
                throw new Error("No object with id: " + ids[i])
            checked.push(ids[i])
        }
        ids = checked
    }
    var result = editor.ungroupSelectedObjects(ids)
    if (!result || !result.groups || result.groups.length === 0)
        throw new Error(editor.lastError !== "" ? editor.lastError
                                               : "No selected group to ungroup")
    return success({
        ungrouped: result.groups.slice(),
        released: result.released.slice(),
        selection: editor.selectedObjectIds.slice()
    }, "Ungrouped " + result.groups.length + " group(s); released "
       + result.released.length + " object(s).")
}

function deleteObjects(editor, args) {
    if (!args.ids || args.ids.length === 0)
        throw new Error("ids must contain at least one object id")
    var existing = []
    for (var i = 0; i < args.ids.length; ++i) {
        if (editor.objectById[args.ids[i]])
            existing.push(args.ids[i])
    }
    if (existing.length === 0)
        throw new Error("None of the supplied object ids exist")
    editor.deleteObjects(existing)
    return success({ deleted: existing },
                   "Deleted " + existing.length + " object(s).")
}

function setTransform(editor, args) {
    var object = requireObject(editor, args.objectId)
    var patch = {}
    var position = requireVec3(args.position, "position")
    var rotation = requireVec3(args.rotation, "rotation")
    var scale = requireVec3(args.scale, "scale")
    if (position) patch.position = position
    if (rotation) patch.rotation = rotation
    if (scale) {
        for (var i = 0; i < 3; ++i) {
            if (scale[i] <= 0)
                throw new Error("scale components must be greater than zero")
        }
        patch.scale = scale
    }
    if (!patch.position && !patch.rotation && !patch.scale)
        throw new Error("Provide at least one of position, rotation or scale")
    var changed = editor.setObjectTransform(object.id, patch)
    if (!changed)
        throw new Error("Object transform could not be changed (locked or skinned).")
    return success(editor.objectSummary(object.id, false),
                   "Updated transform of " + object.name + " (" + object.id + ").")
}

function setObjectOrigin(editor, args) {
    var object = requireObject(editor, args.objectId)
    var mode = args.mode === undefined ? "position" : args.mode
    var ok
    if (mode === "position") {
        // HTTP arguments can arrive as a Qt sequence instead of a JS Array.
        var p = args.position
        if (!p || p.length !== 3 || typeof p[0] !== "number"
                || typeof p[1] !== "number" || typeof p[2] !== "number")
            throw new Error("Provide a world position [x, y, z].")
        ok = editor.setObjectOrigin(object.id, requireVec3(args.position, "position"))
    } else {
        if (args.position !== undefined)
            throw new Error("position is only valid in position mode.")
        if (mode === "bounds")
            ok = editor.centerObjectOrigin(object.id)
        else if (mode === "selection") {
            if (object.id !== editor.activeObjectId || !editor.selectedComponentVertices().length)
                throw new Error("Select vertices, edges or faces on this object first.")
            ok = editor.originToComponents()
        } else throw new Error("Unknown origin mode.")
    }
    if (!ok) throw new Error("Cannot edit this origin. Check locks, skinning, scale and preview mode.")
    var result = editor.objectSummary(object.id, false)
    result.originWorld = editor.objectWorldTransform(object).position
    return success(result, "Set origin of " + object.name + " (" + object.id + ").")
}

function setMaterial(editor, args) {
    var object = requireObject(editor, args.objectId)
    if (object.locked)
        throw new Error("Object is locked")
    var patch = {}
    if (args.shader !== undefined) {
        if (args.shader !== "toon" && args.shader !== "pbr")
            throw new Error("shader must be pbr or toon")
        patch.shader = args.shader
    }
    if (args.shadowTint !== undefined) {
        validateColor(args.shadowTint)
        if (args.shadowTint.length !== 7) throw new Error("shadowTint must be #RRGGBB")
        patch.shadowTint = args.shadowTint
    }
    for (var key of ["threshold", "softness", "rim"]) {
        if (args[key] !== undefined) patch[key] = requireNumber(args[key], key, 0, 1)
    }
    if (args.color !== undefined) {
        validateColor(args.color)
        patch.color = String(args.color)
        patch.preset = ""
    }
    if (args.roughness !== undefined)
        patch.roughness = requireNumber(args.roughness, "roughness", 0, 1)
    if (args.metalness !== undefined)
        patch.metalness = requireNumber(args.metalness, "metalness", 0, 1)
    if (args.opacity !== undefined)
        patch.opacity = requireNumber(args.opacity, "opacity", 0, 1)
    if (args.emissive !== undefined)
        patch.emissive = requireNumber(args.emissive, "emissive", 0, 10)
    if (args.emissiveColor !== undefined) {
        validateColor(args.emissiveColor)
        patch.emissiveColor = String(args.emissiveColor)
    }
    if (args.texture !== undefined) {
        if (typeof args.texture !== "string") throw new Error("Expected texture path or empty string.")
        patch.texture = args.texture
        patch.preset = ""
    }
    if (Object.keys(patch).length === 0)
        throw new Error("Provide at least one material property")
    if (!editor.setObjectMaterial(object.id, patch)) throw new Error(editor.lastError || "Cannot update material")
    return success(editor.objectSummary(object.id, false),
                   "Updated material for " + object.name + " (" + object.id + ").")
}

function validateColor(value) {
    if (typeof value !== "string" || !/^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(value))
        throw new Error("Colors must be #RRGGBB or #AARRGGBB")
}

function selectObjects(editor, args) {
    if (!args.ids || args.ids.length === 0) {
        editor.selectObjects([])
        return success({ selected: [] }, "Selection cleared.")
    }
    var existing = []
    for (var i = 0; i < args.ids.length; ++i) {
        if (editor.objectById[args.ids[i]])
            existing.push(args.ids[i])
    }
    editor.selectObjects(existing)
    if (args.mode) {
        if (args.mode !== "object" && args.mode !== "vertex"
                && args.mode !== "edge" && args.mode !== "face" && args.mode !== "bone")
            throw new Error("mode must be object, vertex, edge, face or bone")
        editor.setSelectionMode(args.mode)
    }
    var selection = editor.selectedObjectIds.slice()
    return success({
        selected: selection,
        activeObjectId: editor.activeObjectId,
        mode: editor.selectionMode
    }, "Selected " + selection.length + " object(s) in " + editor.selectionMode + " mode.")
}

function moveVertices(editor, args) {
    var object = requireObject(editor, args.objectId)
    if (!args.vertexIndices || args.vertexIndices.length === 0)
        throw new Error("vertexIndices must contain at least one index")
    var count = object.mesh.uniqueToVertices.length
    var indices = []
    for (var i = 0; i < args.vertexIndices.length; ++i) {
        var index = Number(args.vertexIndices[i])
        if (!isFinite(index) || Math.round(index) !== index
                || index < 0 || index >= count)
            throw new Error("Invalid welded vertex index: " + args.vertexIndices[i])
        indices.push(index)
    }
    var delta = requireVec3(args.delta, "delta")
    if (!delta)
        throw new Error("delta is required")
    var moved = editor.moveObjectVertices(object.id, indices, delta)
    if (!moved)
        throw new Error(editor.lastError || "Could not move vertices")
    return success({
        objectId: object.id,
        uuid: object.uuid,
        movedVertices: indices.length,
        delta: delta,
        stats: {
            vertices: object.mesh.vertexCount,
            uniqueVertices: object.mesh.uniqueToVertices.length,
            triangles: object.mesh.triangleCount
        }
    }, "Moved " + indices.length + " vertex/vertices on " + object.name + ".")
}

function moveVerticesBatch(editor, args) {
    var object = requireObject(editor, args.objectId)
    if (!object.mesh)
        throw new Error("Object has no mesh: " + object.name)
    if (!args.moves || args.moves.length === 0)
        throw new Error("moves must contain at least one [index, dx, dy, dz] entry")
    var count = object.mesh.uniqueToVertices.length
    var moves = []
    var seen = Object.create(null)
    var uniqueCount = 0
    for (var i = 0; i < args.moves.length; ++i) {
        var move = args.moves[i]
        if (!move || move.length !== 4)
            throw new Error("moves[" + i + "] must be [index, dx, dy, dz]")
        var index = Number(move[0])
        if (!isFinite(index) || Math.round(index) !== index
                || index < 0 || index >= count)
            throw new Error("Invalid welded vertex index in moves[" + i + "]: "
                            + move[0])
        if (!isFinite(Number(move[1])) || !isFinite(Number(move[2]))
                || !isFinite(Number(move[3])))
            throw new Error("moves[" + i + "] contains a non-finite delta")
        if (!seen[index]) {
            seen[index] = true
            ++uniqueCount
        }
        moves.push([index, Number(move[1]), Number(move[2]), Number(move[3])])
    }
    var moved = editor.moveObjectVerticesBatch(object.id, moves)
    if (!moved)
        throw new Error(editor.lastError || "Could not move vertices")
    return success({
        objectId: object.id,
        uuid: object.uuid,
        movedVertices: moves.length,
        uniqueVerticesMoved: uniqueCount,
        moves: moves,
        stats: {
            vertices: object.mesh.vertexCount,
            uniqueVertices: object.mesh.uniqueToVertices.length,
            triangles: object.mesh.triangleCount
        }
    }, "Moved " + moves.length + " vertices (" + uniqueCount
       + " unique) on " + object.name + " in one undo step.")
}

// ---------------------------------------------------------------------------
// Skeleton

function createFaceTool(editor, args) {
    var object = requireObject(editor, args.objectId)
    if (object.locked)
        throw new Error("Object is locked: " + object.name)
    if (object.skin && object.skin.enabled)
        throw new Error("Object is skinned; unbind it before creating topology")
    var ids = _integerList(args.vertexIndices, "vertexIndices", 3)
    if (ids.length > 4)
        throw new Error("vertexIndices must contain 3 or 4 vertices")
    var result = editor.addFaceToObject(object.id, ids, null)
    if (!result)
        throw new Error(editor.lastError !== "" ? editor.lastError
                       : "Could not create a face from those vertices")
    return success({
        objectId: object.id,
        uuid: object.uuid,
        faceIndex: result.faceIndex,
        vertices: result.vertices.slice(),
        faceCount: object.mesh.faces.length,
        edgeCount: object.mesh.edges.length / 2,
        triangleCount: object.mesh.triangleCount,
        selection: {
            mode: editor.selectionMode,
            faces: editor.selectedFaces.slice()
        }
    }, "Created a " + (result.vertices.length === 4 ? "quad" : "triangle")
       + " face on " + object.name + ".")
}

function createBone(editor, args) {
    var parentId = args.parentId === undefined ? "" : args.parentId
    if (parentId && !editor.boneById[parentId])
        throw new Error("No parent joint with id: " + parentId)
    var options = {
        parentId: parentId,
        name: args.name,
        head: requireVec3(args.head, "head")
    }
    if (args.length !== undefined)
        options.length = requireNumber(args.length, "length", 0.01, 100)
    if (args.limit !== undefined)
        options.limit = requireNumber(args.limit, "limit", 0, 180)
    var bone = editor.addBone(options)
    if (!bone)
        throw new Error("Failed to create joint")
    return success({
        id: bone.id,
        uuid: bone.uuid,
        name: bone.name,
        parentId: bone.parentId,
        head: bone.head.slice(),
        rotation: editor.boneEuler(bone.id),
        limit: bone.limit === undefined ? 75 : bone.limit
    }, "Created joint " + bone.name + " (" + bone.id + ").")
}

function setBoneTransform(editor, args) {
    var bone = requireBone(editor, args.boneId)
    var head = requireVec3(args.head, "head")
    var rotation = requireVec3(args.rotation, "rotation")
    if (!head && !rotation)
        throw new Error("Provide head and/or rotation")
    editor.beginUserEdit("MCP: 姿态")
    try {
        if (head)
            editor.setBoneHead(bone.id, head)
        if (rotation)
            editor.setBoneRotationEuler(bone.id, rotation)
    } finally {
        editor.endUserEdit()
    }
    return success({
        id: bone.id,
        uuid: bone.uuid,
        head: bone.head.slice(),
        rotation: editor.boneEuler(bone.id),
        children: editor._allDescendants(bone.id).map(function(b) { return b.id })
    }, "Posed joint " + bone.name + " (" + bone.id + ").")
}

function deleteBone(editor, args) {
    var bone = requireBone(editor, args.boneId)
    var descendants = editor._allDescendants(bone.id)
    editor.deleteBone(bone.id)
    return success({
        deleted: bone.id,
        deletedDescendants: descendants.map(function(b) { return b.id })
    }, "Deleted joint " + bone.name + " and its descendants.")
}

function bindSkin(editor, args) {
    if (editor.boneCount === 0)
        throw new Error("Create at least one joint before binding skin")
    if (args.objectIds && args.objectIds.length > 0) {
        var existing = []
        for (var i = 0; i < args.objectIds.length; ++i) {
            if (editor.objectById[args.objectIds[i]])
                existing.push(args.objectIds[i])
        }
        if (existing.length === 0)
            throw new Error("None of the supplied objects exist")
        editor.selectObjects(existing)
    }
    if (editor.selectedObjectIds.length === 0)
        throw new Error("Select at least one mesh object to bind")
    var result = editor.bindSkin()
    if (!result)
        throw new Error("Skin binding failed")
    var summaries = []
    for (var j = 0; j < editor.selectedObjectIds.length; ++j) {
        var summary = editor.objectSummary(editor.selectedObjectIds[j], false)
        if (summary)
            summaries.push(summary)
    }
    return success({ objects: summaries, boneCount: editor.boneCount },
                   "Bound " + summaries.length + " object(s) to "
                   + editor.boneCount + " joint(s).")
}

function unbindSkin(editor, args) {
    if (args.objectIds && args.objectIds.length > 0) {
        var existing = []
        for (var i = 0; i < args.objectIds.length; ++i) {
            if (editor.objectById[args.objectIds[i]])
                existing.push(args.objectIds[i])
        }
        if (existing.length === 0)
            throw new Error("None of the supplied objects exist")
        editor.selectObjects(existing)
    }
    if (editor.selectedObjectIds.length === 0)
        throw new Error("Select at least one mesh object to unbind")
    editor.unbindSkin()
    return success({
        selected: editor.selectedObjectIds.slice(),
        note: "Skin removed from the selected objects."
    }, "Removed skin binding from the selected object(s).")
}

// ---------------------------------------------------------------------------
// View

function setCamera(editor, args) {
    if (args.preset) {
        editor.setCameraPreset(args.preset)
    }
    var options = {}
    var target = requireVec3(args.target, "target")
    if (target) options.target = target
    if (args.yaw !== undefined) options.yaw = requireNumber(args.yaw, "yaw", -3600, 3600)
    if (args.pitch !== undefined) options.pitch = requireNumber(args.pitch, "pitch", -89, 89)
    if (args.distance !== undefined) options.distance = requireNumber(args.distance, "distance", 0.35, 500)
    if (args.fov !== undefined) options.fov = requireNumber(args.fov, "fov", 10, 110)
    editor.setCamera(options)
    return success({
        target: [editor.cameraTarget.x, editor.cameraTarget.y, editor.cameraTarget.z],
        yaw: editor.cameraYaw,
        pitch: editor.cameraPitch,
        distance: editor.cameraDistance,
        fov: editor.cameraFov
    }, "Camera updated.")
}

function focusView(editor, args) {
    if (args.all === true)
        editor.frameAll()
    else
        editor.frameSelection()
    return success({
        target: [editor.cameraTarget.x, editor.cameraTarget.y, editor.cameraTarget.z],
        distance: editor.cameraDistance
    }, args.all === true ? "Framed all objects." : "Framed the selection.")
}

function undoEdit(editor) {
    if (editor.undoStack.length === 0)
        throw new Error("Nothing to undo")
    editor.undo()
    return success({
        canUndo: editor.undoStack.length > 0,
        canRedo: editor.redoStack.length > 0,
        scene: editor.sceneSummary()
    }, "Undone. Current scene state is included in structuredContent.scene.")
}

function redoEdit(editor) {
    if (editor.redoStack.length === 0)
        throw new Error("Nothing to redo")
    editor.redo()
    return success({
        canUndo: editor.undoStack.length > 0,
        canRedo: editor.redoStack.length > 0,
        scene: editor.sceneSummary()
    }, "Redone. Current scene state is included in structuredContent.scene.")
}
