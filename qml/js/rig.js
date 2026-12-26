.pragma library
.import "math3d.js" as M

function local(bone, parent) {
    var inv = parent ? M.quatConjugate(parent.quat) : M.quatIdentity()
    return {position: parent ? M.quatRotate(inv, M.sub(bone.head, parent.head)) : bone.head.slice(),
            quat: M.quatNormalize(M.quatMul(inv, bone.quat))}
}

function limitCorrection(bone, boneById, rest) {
    var parent = bone.parentId ? boneById[bone.parentId] : null
    var parentQuat = parent ? parent.quat : M.quatIdentity()
    var local = M.quatMul(M.quatConjugate(parentQuat), bone.quat)
    var delta = M.quatMul(local, M.quatConjugate(rest))
    if (delta[0] < 0)
        delta = [-delta[0], -delta[1], -delta[2], -delta[3]]
    var w = Math.max(-1, Math.min(1, delta[0]))
    var angle = 2 * Math.acos(w) * 180 / Math.PI
    var limit = bone.limit === undefined ? 75 : Number(bone.limit)
    if (angle <= limit + 1e-5)
        return
    var axis = [delta[1], delta[2], delta[3]]
    if (M.lengthSquared(axis) < 1e-10)
        return
    var clampedLocal = M.quatMul(M.quatFromAxisAngle(axis, limit), rest)
    var desired = M.quatMul(parentQuat, clampedLocal)
    return M.quatMul(desired, M.quatConjugate(bone.quat))
}

// Mutate only the supplied pose. The caller owns history, selection and redraw.
function solve(bones, chain, restLocal, target, ikBendAxis) {
    var byId = Object.create(null), children = Object.create(null)
    for (var joint of bones) {
        byId[joint.id] = joint
        if (!children[joint.parentId]) children[joint.parentId] = []
        children[joint.parentId].push(joint)
    }
    var effector = chain[chain.length - 1]
    function tip() {
        if (children[effector.id]) return children[effector.id][0].head.slice()
        return M.add(effector.head, M.quatRotate(effector.quat, [0, effector.length || 0.5, 0]))
    }
    function rotate(pivot, delta) {
        var stack = [pivot]
        while (stack.length) {
            var b = stack.pop()
            b.quat = M.quatNormalize(M.quatMul(delta, b.quat))
            if (b !== pivot)
                b.head = M.add(pivot.head, M.quatRotate(delta, M.sub(b.head, pivot.head)))
            for (var child of children[b.id] || []) stack.push(child)
        }
    }
    function clampJoint(bone) {
        var correction = limitCorrection(bone, byId, restLocal[bone.id])
        if (correction) rotate(bone, correction)
    }
    // Return a unit vector in the plane perpendicular to direction. A
    // straight chain has no existing bend plane, so choose a stable basis.
    function _ikPerpendicular(direction, preferred) {
        var side = M.sub(preferred, M.mul(direction, M.dot(direction, preferred)))
        if (M.lengthSquared(side) < 1e-12) {
            var basis = Math.abs(direction[0]) < 0.9 ? [1, 0, 0] : [0, 0, 1]
            side = M.sub(basis, M.mul(direction, M.dot(direction, basis)))
        }
        return M.normalize(side)
    }

    function _ikAim(joint, from, to, maxAngle) {
        if (M.lengthSquared(from) < 1e-12 || M.lengthSquared(to) < 1e-12) return
        var a = M.normalize(from), b = M.normalize(to)
        var angle = Math.acos(M.clamp(M.dot(a, b), -1, 1)) * 180 / Math.PI
        if (angle < 1e-5) return
        var axis = M.cross(a, b)
        if (M.lengthSquared(axis) < 1e-12)
            axis = M.cross(a, _ikPerpendicular(a, [1, 0, 0]))
        rotate(joint, M.quatFromAxisAngle(axis, Math.min(angle, maxAngle)))
        clampJoint(joint)
    }

    // Two-link law of cosines. Also seed a fully extended longer chain
    // as two rigid spans when the target is collinear: CCD has zero torque
    // there. Subsequent CCD iterations can use all the allowed joints.
    function _seedIK(chain, target) {
        if (chain.length < 2) return
        var root = chain[0], elbow = chain[Math.floor(chain.length / 2)]
        var end = tip()
        var toTarget = M.sub(target, root.head)
        var toEnd = M.sub(end, root.head)
        var distance = M.length(toTarget)
        var direction = M.normalize(distance < 1e-6 ? toEnd : toTarget)
        if (M.lengthSquared(direction) < 0.5) return
        if (chain.length > 2) {
            for (var bone of chain) {
                if (M.lengthSquared(M.cross(direction, M.sub(bone.head, root.head))) > 1e-10)
                    return
            }
            if (M.lengthSquared(M.cross(direction, toEnd)) > 1e-10) return
        }
        var upper = M.sub(elbow.head, root.head)
        var a = M.length(upper), b = M.distance(end, elbow.head)
        if (a < 1e-6 || b < 1e-6) return
        var preferred = upper
        if (ikBendAxis) {
            preferred = [0, 0, 0]
            preferred["XYZ".indexOf(ikBendAxis[1])] = ikBendAxis[0] === "-" ? -1 : 1
        }
        var side = _ikPerpendicular(direction, preferred)
        var d = M.clamp(distance, Math.abs(a - b), a + b)
        var along = d < 1e-6 ? 0 : (a*a - b*b + d*d) / (2*d)
        var height = Math.sqrt(Math.max(0, a*a - along*along))
        var desired = M.add(M.mul(direction, along), M.mul(side, height))
        _ikAim(root, upper, desired, 180)
        _ikAim(elbow, M.sub(tip(), elbow.head),
               M.sub(target, elbow.head), 180)
        // Unequal spans folded flat can still be too long to reach a close
        // target. Bend the longer span at an internal joint so CCD can fold
        // it further rather than staying on the same line.
        if (chain.length > 2 && distance < d - 1e-6) {
            var inner = a > b ? chain[1] : chain[chain.length - 1]
            if (inner !== elbow) {
                rotate(inner, M.quatFromAxisAngle(M.cross(direction, side), 30))
                clampJoint(inner)
            }
        }
    }

    _seedIK(chain, target)
    for (var iteration = 0; iteration < 24; ++iteration) {
        var end = tip()
        if (M.length(M.sub(target, end)) < 0.004)
            break
        for (var i = chain.length - 1; i >= 0; --i) {
            var joint = chain[i]
            end = tip()
            _ikAim(joint, M.sub(end, joint.head), M.sub(target, joint.head), 18)
        }
    }
}
