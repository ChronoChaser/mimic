.pragma library

// Small, dependency-free vector / quaternion helpers shared by the editor,
// mesh tools, viewport and MCP tool layer.
//
// Conventions:
//   * Right-handed, +Y up, +Z toward the default front view.
//   * Euler rotations are expressed in degrees as [x, y, z] and converted as
//     R = Rz * Ry * Rx. This order is Mimic's public convention and is used for
//     the UI, the project format and MCP; Quick3D receives quaternions.
//   * Quaternions are [w, x, y, z].

var EPSILON = 1e-9
var DEG = Math.PI / 180
var RAD = 180 / Math.PI

function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v))
}

function add(a, b) {
    return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}

function sub(a, b) {
    return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

function mul(a, s) {
    return [a[0] * s, a[1] * s, a[2] * s]
}

function hadamard(a, b) {
    return [a[0] * b[0], a[1] * b[1], a[2] * b[2]]
}

function dot(a, b) {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

function cross(a, b) {
    return [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0]
    ]
}

function lengthSquared(a) {
    return dot(a, a)
}

function length(a) {
    return Math.sqrt(lengthSquared(a))
}

function distance(a, b) {
    return length(sub(a, b))
}

function normalize(a) {
    var l = length(a)
    if (l < EPSILON)
        return [0, 0, 0]
    return [a[0] / l, a[1] / l, a[2] / l]
}

function lerp(a, b, t) {
    return [a[0] + (b[0] - a[0]) * t,
            a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t]
}

function almostEqual(a, b, eps) {
    return Math.abs(a - b) <= (eps === undefined ? 1e-6 : eps)
}

function v3(x, y, z) {
    return [x || 0, y || 0, z || 0]
}

// Closest point on segment ab to p. Returns [point, t].
function closestOnSegment(p, a, b) {
    var ab = sub(b, a)
    var denom = lengthSquared(ab)
    var t = denom < EPSILON ? 0 : clamp(dot(sub(p, a), ab) / denom, 0, 1)
    return [add(a, mul(ab, t)), t]
}

function distanceToSegment(p, a, b) {
    return distance(p, closestOnSegment(p, a, b)[0])
}

// ---------------------------------------------------------------------------
// Quaternions

function quatIdentity() {
    return [1, 0, 0, 0]
}

function quatNormalize(q) {
    var n = Math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
    if (n < EPSILON)
        return quatIdentity()
    var result = [q[0] / n, q[1] / n, q[2] / n, q[3] / n]
    // Keep the scalar component positive for stable Euler extraction.
    if (result[0] < 0)
        result = [-result[0], -result[1], -result[2], -result[3]]
    return result
}

function quatConjugate(q) {
    return [q[0], -q[1], -q[2], -q[3]]
}

function quatInverse(q) {
    var n = q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]
    if (n < EPSILON)
        return quatIdentity()
    return [q[0] / n, -q[1] / n, -q[2] / n, -q[3] / n]
}

function quatMul(a, b) {
    var aw = a[0], ax = a[1], ay = a[2], az = a[3]
    var bw = b[0], bx = b[1], by = b[2], bz = b[3]
    return [
        aw * bw - ax * bx - ay * by - az * bz,
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw
    ]
}

function quatFromAxisAngle(axis, degrees) {
    var a = normalize(axis)
    if (lengthSquared(a) < EPSILON)
        return quatIdentity()
    var half = degrees * DEG * 0.5
    var s = Math.sin(half)
    return [Math.cos(half), a[0] * s, a[1] * s, a[2] * s]
}

function quatFromEuler(euler) {
    var hx = (euler[0] || 0) * DEG * 0.5
    var hy = (euler[1] || 0) * DEG * 0.5
    var hz = (euler[2] || 0) * DEG * 0.5
    var qx = [Math.cos(hx), Math.sin(hx), 0, 0]
    var qy = [Math.cos(hy), 0, Math.sin(hy), 0]
    var qz = [Math.cos(hz), 0, 0, Math.sin(hz)]
    // R = Rz * Ry * Rx
    return quatNormalize(quatMul(qz, quatMul(qy, qx)))
}

function eulerFromQuat(q) {
    var n = quatNormalize(q)
    var w = n[0], x = n[1], y = n[2], z = n[3]
    var xx = x * x, yy = y * y, zz = z * z
    var m11 = 1 - 2 * (yy + zz)
    var m12 = 2 * (x * y - w * z)
    var m13 = 2 * (x * z + w * y)
    var m21 = 2 * (x * y + w * z)
    var m22 = 1 - 2 * (xx + zz)
    var m23 = 2 * (y * z - w * x)
    var m31 = 2 * (x * z - w * y)
    var m32 = 2 * (y * z + w * x)
    var m33 = 1 - 2 * (xx + yy)

    var ex, ey, ez
    var sinY = clamp(-m31, -1, 1)
    ey = Math.asin(sinY)
    if (Math.abs(sinY) < 0.999999) {
        ex = Math.atan2(m32, m33)
        ez = Math.atan2(m21, m11)
    } else {
        // Gimbal lock: fold the Z rotation into X.
        ez = 0
        ex = Math.atan2(-m23, m22)
    }
    return [ex * RAD, ey * RAD, ez * RAD]
}

function quatRotate(q, v) {
    // q * v * q^-1, expanded for unit quaternions.
    var w = q[0], x = q[1], y = q[2], z = q[3]
    var tx = 2 * (y * v[2] - z * v[1])
    var ty = 2 * (z * v[0] - x * v[2])
    var tz = 2 * (x * v[1] - y * v[0])
    return [
        v[0] + w * tx + (y * tz - z * ty),
        v[1] + w * ty + (z * tx - x * tz),
        v[2] + w * tz + (x * ty - y * tx)
    ]
}

function quatFromYTo(direction) {
    var d = normalize(direction)
    var dotv = clamp(d[1], -1, 1)
    if (dotv > 0.999999)
        return quatIdentity()
    if (dotv < -0.999999)
        return [0, 1, 0, 0]
    var axis = cross([0, 1, 0], d)
    var angle = Math.acos(dotv) * RAD
    return quatFromAxisAngle(axis, angle)
}

// Compose an incremental world-space rotation around `axis` onto `quat`.
function rotateQuatWorld(quat, axis, degrees) {
    return quatNormalize(quatMul(quatFromAxisAngle(axis, degrees), quat))
}

function qtQuaternion(q) {
    return Qt.quaternion(q[0], q[1], q[2], q[3])
}

// ---------------------------------------------------------------------------
// Object transforms

function transformPoint(position, rotation, scale, p) {
    var sp = [p[0] * scale[0], p[1] * scale[1], p[2] * scale[2]]
    var rp = quatRotate(quatFromEuler(rotation), sp)
    return add(position, rp)
}

function transformDirection(rotation, scale, v) {
    var sv = [v[0] * scale[0], v[1] * scale[1], v[2] * scale[2]]
    return quatRotate(quatFromEuler(rotation), sv)
}

function inverseTransformPoint(position, rotation, scale, world) {
    var q = quatFromEuler(rotation)
    var local = quatRotate(quatConjugate(q), sub(world, position))
    return [
        Math.abs(scale[0]) < EPSILON ? 0 : local[0] / scale[0],
        Math.abs(scale[1]) < EPSILON ? 0 : local[1] / scale[1],
        Math.abs(scale[2]) < EPSILON ? 0 : local[2] / scale[2]
    ]
}

function cameraPosition(target, yaw, pitch, distance) {
    var p = pitch * DEG
    var y = yaw * DEG
    return [
        target[0] + distance * Math.cos(p) * Math.sin(y),
        target[1] + distance * Math.sin(p),
        target[2] + distance * Math.cos(p) * Math.cos(y)
    ]
}

function cameraBasis(yaw, pitch) {
    var forward = normalize([
        -Math.cos(pitch * DEG) * Math.sin(yaw * DEG),
        -Math.sin(pitch * DEG),
        -Math.cos(pitch * DEG) * Math.cos(yaw * DEG)
    ])
    var right = normalize(cross(forward, [0, 1, 0]))
    if (lengthSquared(right) < EPSILON)
        right = [1, 0, 0]
    var up = normalize(cross(right, forward))
    return { forward: forward, right: right, up: up }
}

function project(view, scenePos) {
    var p = view.mapFrom3DScene(Qt.vector3d(scenePos[0], scenePos[1], scenePos[2]))
    return { x: p.x, y: p.y, z: p.z }
}

function projectVec(view, v) {
    return project(view, [v.x, v.y, v.z])
}

function screenDistance(a, b) {
    var dx = a.x - b.x
    var dy = a.y - b.y
    return Math.sqrt(dx * dx + dy * dy)
}

function screenSegmentDistance(p, a, b) {
    var abx = b.x - a.x
    var aby = b.y - a.y
    var denom = abx * abx + aby * aby
    var t = denom < 1 ? 0 : ((p.x - a.x) * abx + (p.y - a.y) * aby) / denom
    t = clamp(t, 0, 1)
    var x = a.x + abx * t
    var y = a.y + aby * t
    return Math.sqrt((p.x - x) * (p.x - x) + (p.y - y) * (p.y - y))
}

function worldPerPixel(fovDegrees, viewportHeight, pointDistance) {
    return 2 * Math.max(0.01, pointDistance) * Math.tan(fovDegrees * DEG * 0.5)
           / Math.max(1, viewportHeight)
}

// Fit a camera distance around a point cloud. Keeps a small amount of breathing
// room and respects the active field of view.
function fitDistanceForBounds(points, fovDegrees, aspect, padding) {
    if (!points || points.length === 0)
        return 5
    var min = [1e9, 1e9, 1e9]
    var max = [-1e9, -1e9, -1e9]
    for (var i = 0; i < points.length; ++i) {
        for (var a = 0; a < 3; ++a) {
            min[a] = Math.min(min[a], points[i][a])
            max[a] = Math.max(max[a], points[i][a])
        }
    }
    var center = [(min[0] + max[0]) * 0.5, (min[1] + max[1]) * 0.5, (min[2] + max[2]) * 0.5]
    var radius = 0
    for (var j = 0; j < points.length; ++j)
        radius = Math.max(radius, distance(points[j], center))
    radius = Math.max(radius, 0.35)
    var vfov = fovDegrees * DEG
    var hfov = 2 * Math.atan(Math.tan(vfov * 0.5) * Math.max(0.2, aspect || 1))
    return Math.max(1.2, radius / Math.sin(Math.min(vfov, hfov) * 0.5) * (padding || 1.25))
}

function round(value, decimals) {
    var p = Math.pow(10, decimals === undefined ? 3 : decimals)
    return Math.round(value * p) / p
}

function formatNumber(value, decimals) {
    if (value === undefined || value === null || isNaN(value))
        return "0"
    var d = decimals === undefined ? 2 : decimals
    var s = Number(value).toFixed(d)
    s = s.replace(/\.?0+$/, "")
    return s === "-0" ? "0" : s
}
