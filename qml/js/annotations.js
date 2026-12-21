.pragma library
.import "math3d.js" as M
.import "mesh.js" as Mesh

var outcomes = ["completed", "answered", "acknowledged", "needs_clarification", "failed", "declined"]

function status(a) {
    return a.resolution ? a.resolution.type : a.read ? "read" : "unread"
}

function done(a) {
    return outcomes.slice(0, 3).indexOf(status(a)) >= 0
}

function counts(notes) {
    var result = { total: notes.length, unread: 0, pending: 0, needsAttention: 0, resolved: 0 }
    for (var a of notes) {
        if (done(a)) result.resolved++
        else if (a.resolution) result.needsAttention++
        else if (a.read) result.pending++
        else result.unread++
    }
    return result
}

function label(a) {
    return ({ unread: qsTr("未阅"), read: qsTr("已阅"), completed: qsTr("已完成"),
              answered: qsTr("已回复"), acknowledged: qsTr("已知悉"),
              needs_clarification: qsTr("待确认"), failed: qsTr("未完成"),
              declined: qsTr("已拒绝") })[status(a)]
}

function triple(v) {
    return Array.isArray(v) && v.length === 3
            && v.every(function(n) { return typeof n === "number" && isFinite(n) })
}

function text(s) {
    return typeof s === "string" && s.trim().length > 0
}

function stamp(s) {
    return s && text(s.by) && text(s.at) && isFinite(Date.parse(s.at))
}

function validate(a, objects) {
    if (!a || typeof a.id !== "string" || !/^ann-[1-9][0-9]{0,9}$/.test(a.id))
        throw new Error(qsTr("注记编号无效"))
    if (!text(a.content)) throw new Error(qsTr("请填写注记内容"))
    if (!text(a.author) || ["user", "agent"].indexOf(a.origin) < 0)
        throw new Error(qsTr("注记发起人无效"))
    if (typeof a.reply !== "string") throw new Error(qsTr("用户回复格式无效"))
    if (!triple(a.position)) throw new Error(qsTr("注记坐标无效，请重新放置"))
    if (typeof a.objectId !== "string" || (a.objectId && !objects[a.objectId]))
        throw new Error(qsTr("找不到注记附着的对象"))
    if (["point", "vector", "sphere"].indexOf(a.type) < 0)
        throw new Error(qsTr("请选择注记类型"))
    if (a.type === "sphere" && !(typeof a.radius === "number" && isFinite(a.radius) && a.radius > 0))
        throw new Error(qsTr("球形半径必须大于零"))
    if (a.type === "vector" && (!triple(a.vector) || !M.lengthSquared(a.vector)))
        throw new Error(qsTr("请输入非零的 XYZ 矢量"))
    if (a.normal != null && !triple(a.normal)) throw new Error(qsTr("注记表面法线无效"))
    if (a.read !== null && !stamp(a.read)) throw new Error(qsTr("已阅人或已阅时间无效"))
    if (a.resolution !== null && (!a.read || !stamp(a.resolution)
            || outcomes.indexOf(a.resolution.type) < 0 || typeof a.resolution.response !== "string"))
        throw new Error(qsTr("注记处理记录无效"))
}

function validateList(notes, objects) {
    if (!Array.isArray(notes)) throw new Error(qsTr("注记列表无效"))
    var seen = Object.create(null)
    for (var note of notes) {
        validate(note, objects)
        if (seen[note.id]) throw new Error(qsTr("注记编号重复"))
        seen[note.id] = true
    }
}

// Positions and displacement vectors follow the object's TRS. Normals use
// inverse transpose. Sphere radii always use world metres.
function world(editor, note) {
    var a = Object.assign({}, note, { status: status(note) })
    var t = a.objectId && editor.objectWorldTransform(a.objectId)
    if (t) {
        a.position = editor.objectWorldPoint(a.objectId, a.position)
        if (a.vector) a.vector = M.quatRotate(t.quaternion, M.hadamard(a.vector, t.scale))
        if (a.normal) a.normal = M.normalize(M.quatRotate(t.quaternion, divide(a.normal, t.scale)))
    }
    return a
}

function divide(v, s) {
    return v.map(function(x, i) { return x / s[i] })
}

function local(editor, note) {
    var a = Object.assign({}, note)
    delete a.status
    if (a.type !== "vector") delete a.vector
    if (a.type !== "sphere") delete a.radius
    validate(a, editor.objectById)
    var t = a.objectId && editor.objectWorldTransform(a.objectId)
    if (t) {
        a.position = editor.objectWorldToLocalPoint(a.objectId, a.position)
        var inverse = M.quatConjugate(t.quaternion)
        if (a.vector) a.vector = divide(M.quatRotate(inverse, a.vector), t.scale)
        if (a.normal) a.normal = M.normalize(M.hadamard(M.quatRotate(inverse, a.normal), t.scale))
        validate(a, editor.objectById)
    }
    return a
}

// Include face interiors even when the sphere misses every vertex and edge.
function hitsTriangle(p, r, a, b, c) {
    var n = M.cross(M.sub(b, a), M.sub(c, a))
    if (M.lengthSquared(n) === 0) return false
    n = M.normalize(n)
    return Math.abs(M.dot(n, M.sub(p, a))) <= r
        && M.dot(n, M.cross(M.sub(b, a), M.sub(p, a))) >= 0
        && M.dot(n, M.cross(M.sub(c, b), M.sub(p, b))) >= 0
        && M.dot(n, M.cross(M.sub(a, c), M.sub(p, c))) >= 0
}

function inspect(editor, a, radius) {
    var r = radius === undefined ? (a.radius || 0.15) : radius
    if (typeof r !== "number" || !isFinite(r) || r <= 0) throw new Error("Expected positive radius")
    var p = a.position, nearby = []
    for (var obj of editor.objects) {
        var mesh = obj.mesh
        if (!mesh) continue
        var t = editor.objectWorldTransform(obj)
        var pts = [], vertices = [], edges = [], faces = [], nearest = null
        for (var i = 0; i < mesh.uniquePositions.length / 3; ++i) {
            var v = M.add(t.position, M.quatRotate(t.quaternion,
                        M.hadamard(t.scale, Mesh.uniqueVertexPosition(mesh, i))))
            pts.push(v)
            var d = M.distance(p, v)
            if (d <= r) vertices.push(i)
            if (!nearest || d < nearest.distance) nearest = { index: i, distance: d }
        }
        for (var j = 0; j < mesh.edges.length; j += 2)
            if (M.distanceToSegment(p, pts[mesh.edges[j]], pts[mesh.edges[j+1]]) <= r)
                edges.push(j / 2)
        for (var f = 0; f < mesh.faces.length; ++f) {
            var face = mesh.faces[f]
            for (var k = 0; k < face.length; ++k) {
                var b = pts[face[k]], c = pts[face[(k+1) % face.length]]
                if (M.distanceToSegment(p, b, c) <= r
                        || (k > 0 && k < face.length - 1 && hitsTriangle(p, r, pts[face[0]], b, c))) {
                    faces.push(f)
                    break
                }
            }
        }
        if (vertices.length || edges.length || faces.length)
            nearby.push({ id: obj.id, name: obj.name, nearestVertex: nearest,
                          vertices: vertices, edges: edges, faces: faces })
    }
    return { annotationId: a.id, worldPosition: p, radius: r, nearbyObjects: nearby }
}
