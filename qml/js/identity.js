.pragma library

// UUIDs are persistent document identifiers, never secrets or access tokens.
function uuid() {
    return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) {
        var digit = Math.floor(Math.random() * 16)
        return (c === "x" ? digit : (digit & 3) | 8).toString(16)
    })
}

function isUuid(value) {
    return typeof value === "string"
        && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value)
        && value !== "00000000-0000-0000-0000-000000000000"
}

// Cursors are disposable hints for append-only batches. Discard them
// whenever the index is replaced or entries are deleted. Advancing before
// insertion also reserves distinct IDs for bones created in a single batch.
function availableId(index, prefix, cursors) {
    var n = cursors && cursors[prefix] || 1
    while (index[prefix + "-" + n]) ++n
    if (cursors) cursors[prefix] = n + 1
    return prefix + "-" + n
}

// Operate on the parsed file, before replacing any live state. Historical
// files retain their short IDs; saving the upgraded scene persists its UUIDs.
function prepareScene(data) {
    var seen = new Set()
    function readUuid(value) {
        if (data.version < 6) value = uuid()
        if (!isUuid(value) || seen.has(value.toLowerCase()))
            throw new Error(qsTr("UUID 缺失、无效或重复"))
        seen.add(value.toLowerCase())
        return value
    }
    data.sceneUuid = readUuid(data.sceneUuid)
    for (var items of [data.objects || [], data.bones || [], data.materials || []]) {
        if (!Array.isArray(items)) throw new Error(qsTr("场景列表无效"))
        var ids = new Set()
        for (var item of items) {
            if (!item || !item.id || ids.has(String(item.id)))
                throw new Error(qsTr("短 ID 缺失或重复"))
            ids.add(String(item.id))
            item.uuid = readUuid(item.uuid)
        }
    }
    if (data.version >= 6 && data.nextAnnotationSerial !== undefined
            && (!Number.isInteger(data.nextAnnotationSerial) || data.nextAnnotationSerial < 1
                || data.nextAnnotationSerial > 10000000000))
        throw new Error(qsTr("注记编号无效"))
}
