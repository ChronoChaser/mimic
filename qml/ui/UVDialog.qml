import QtQuick
import QtQuick.Controls
import "../js/theme.js" as Ui
import "../js/mesh.js" as Mesh

// A compact real-time UV editor. Dragging a UV corner moves every coincident
// corner (keeping seams together) and immediately rebuilds the textured mesh.
Popup {
    id: root
    property var editor: null
    property string objectId: ""
    property var objectData: editor ? editor.objectById[objectId] : null
    property var mesh: objectData ? objectData.mesh : null
    property var material: objectData ? objectData.material : null
    property bool editable: !!objectData && !objectData.locked
                            && !(editor && editor.isSkinned(objectData))
    property bool dragging: false
    property bool dragStarted: false
    property var dragCorners: []
    property var dragStarts: []
    property var selectedKeys: []
    property real pressX: 0
    property real pressY: 0
    property int uvRevision: 0
    readonly property string textureUrl: material ? (material.texture || "") : ""
    readonly property int canvasSide: Math.min(548, width - 32)
    signal closeRequested()

    function openFor(id) {
        objectId = id || ""
        selectedKeys = []
        dragging = false
        dragStarted = false
        if (editor && objectId !== "")
            editor.ensureObjectFaceUVs(objectId)
        open()
        refresh()
    }

    function refresh() {
        ++uvRevision
        uvCanvas.requestPaint()
    }

    function allPoints() {
        var result = []
        if (!mesh || !mesh.faceUVs || mesh.faceUVs.length !== mesh.faces.length)
            return result
        for (var f = 0; f < mesh.faceUVs.length; ++f) {
            var face = mesh.faceUVs[f]
            for (var c = 0; c < face.length; ++c) {
                var uv = face[c]
                result.push({ f: f, c: c, u: uv[0], v: uv[1],
                              x: uv[0] * canvasSide,
                              y: (1 - uv[1]) * canvasSide })
            }
        }
        return result
    }

    function keyForPoint(point) {
        return point.f + ":" + point.c
    }

    function uvKey(u, v) {
        return Math.round(u * 100000) + "|" + Math.round(v * 100000)
    }

    function groupFor(point) {
        var result = []
        var target = uvKey(point.u, point.v)
        var points = allPoints()
        for (var i = 0; i < points.length; ++i) {
            if (uvKey(points[i].u, points[i].v) === target)
                result.push(points[i])
        }
        if (result.length === 0)
            result.push(point)
        return result
    }

    function closestPoint(x, y) {
        var points = allPoints()
        var best = null
        var bestDistance = 12 * 12
        for (var i = 0; i < points.length; ++i) {
            var dx = points[i].x - x, dy = points[i].y - y
            var distance = dx * dx + dy * dy
            if (distance <= bestDistance) {
                bestDistance = distance
                best = points[i]
            }
        }
        return best
    }

    function updateDrag(x, y) {
        if (!dragging || dragCorners.length === 0 || !mesh)
            return
        var du = (x - pressX) / canvasSide
        var dv = -(y - pressY) / canvasSide
        var faceUVs = []
        for (var f = 0; f < mesh.faces.length; ++f) {
            var face = []
            for (var c = 0; c < mesh.faces[f].length; ++c) {
                var uv = mesh.faceUVs[f][c]
                face.push([uv[0], uv[1]])
            }
            faceUVs.push(face)
        }
        for (var i = 0; i < dragCorners.length; ++i) {
            var corner = dragCorners[i]
            var start = dragStarts[i]
            var u = Math.max(0, Math.min(1, start.u + du))
            var v = Math.max(0, Math.min(1, start.v + dv))
            faceUVs[corner.f][corner.c] = [u, v]
        }
        if (!dragStarted) {
            dragStarted = true
            editor.beginUserEdit(qsTr("编辑 UV"))
        }
        editor.setObjectFaceUVs(objectId, faceUVs, true)
        selectedKeys = dragCorners.map(function(corner) { return corner.f + ":" + corner.c })
        refresh()
    }

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 780
    padding: 20
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape
    background: Rectangle {
        color: Ui.surfaceRaised
        radius: 12
        border.width: 1
        border.color: Ui.borderStrong
    }

    contentItem: Column {
        width: parent.width
        spacing: 10

        Item {
            width: parent.width
            height: 34
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("UV 编辑")
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: 18
                font.weight: 500
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 82
                anchors.verticalCenter: parent.verticalCenter
                text: objectData ? objectData.name : qsTr("未选择对象")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
                width: 380
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                tooltip: qsTr("关闭")
                buttonSize: 28
                onClicked: root.closeRequested()
            }
        }

        Text {
            width: parent.width
            text: !objectData
                  ? qsTr("请先选择网格对象。")
                  : (objectData.locked
                     ? qsTr("对象已锁定，不能编辑 UV。")
                     : (editor && editor.isSkinned(objectData)
                        ? qsTr("已蒙皮对象不能编辑 UV；请先解除蒙皮。")
                        : qsTr("拖动 UV 点可移动整组重合角点；贴图会在视口实时更新。UV 范围为 0–1。")))
            color: editable ? Ui.textSecondary : Ui.danger
            font.family: Ui.fontFamily
            font.pixelSize: 10
            wrapMode: Text.WordWrap
        }

        Row {
            width: parent.width
            spacing: 7
            FlatButton {
                text: qsTr("重置盒式 UV")
                compact: true
                enabled: root.editable
                onClicked: {
                    if (root.editor.resetObjectBoxUVs(root.objectId))
                        root.refresh()
                }
            }
            FlatButton {
                text: qsTr("翻转 U")
                compact: true
                enabled: root.editable
                onClicked: {
                    if (root.editor.flipObjectUVs(root.objectId, "u"))
                        root.refresh()
                }
            }
            FlatButton {
                text: qsTr("翻转 V")
                compact: true
                enabled: root.editable
                onClicked: {
                    if (root.editor.flipObjectUVs(root.objectId, "v"))
                        root.refresh()
                }
            }
            Item { width: 18; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    root.uvRevision
                    return mesh && mesh.faceUVs
                           ? qsTr("%1 个 UV 角点").arg(allPoints().length)
                           : qsTr("无 UV")
                }
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: 9
            }
        }

        Rectangle {
            width: root.canvasSide
            height: root.canvasSide
            anchors.horizontalCenter: parent.horizontalCenter
            color: Ui.bg
            radius: 7
            border.width: 1
            border.color: Ui.borderStrong
            clip: true

            Canvas {
                id: checker
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    var cell = 22
                    for (var y = 0; y < height; y += cell) {
                        for (var x = 0; x < width; x += cell) {
                            ctx.fillStyle = ((x / cell + y / cell) % 2 === 0)
                                            ? "#2A303A" : "#20252D"
                            ctx.fillRect(x, y, cell, cell)
                        }
                    }
                }
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
            }

            Image {
                id: texturePreview
                anchors.fill: parent
                source: root.textureUrl
                fillMode: Image.Stretch
                opacity: source !== "" ? 0.92 : 0
                cache: false
            }

            Canvas {
                id: uvCanvas
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    if (!root.mesh || !root.mesh.faceUVs)
                        return
                    var side = root.canvasSide
                    var faces = root.mesh.faceUVs
                    ctx.lineWidth = 1.1
                    for (var f = 0; f < faces.length; ++f) {
                        var face = faces[f]
                        if (face.length < 3)
                            continue
                        ctx.beginPath()
                        for (var c = 0; c < face.length; ++c) {
                            var x = face[c][0] * side
                            var y = (1 - face[c][1]) * side
                            if (c === 0)
                                ctx.moveTo(x, y)
                            else
                                ctx.lineTo(x, y)
                        }
                        ctx.closePath()
                        ctx.fillStyle = Ui.alpha(Ui.accent, 0.055)
                        ctx.fill()
                        ctx.strokeStyle = Ui.alpha(Ui.accent, 0.55)
                        ctx.stroke()
                    }
                    var points = root.allPoints()
                    for (var p = 0; p < points.length; ++p) {
                        var key = root.keyForPoint(points[p])
                        var selected = root.selectedKeys.indexOf(key) !== -1
                        ctx.beginPath()
                        ctx.arc(points[p].x, points[p].y, selected ? 3.4 : 2.2,
                                0, Math.PI * 2)
                        ctx.fillStyle = selected ? Ui.accentBright
                                                 : Ui.alpha("#FFFFFF", 0.72)
                        ctx.fill()
                    }
                }
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.editable
                cursorShape: Qt.PointingHandCursor
                onPressed: function(mouse) {
                    var point = root.closestPoint(mouse.x, mouse.y)
                    if (!point)
                        return
                    root.dragging = true
                    root.dragStarted = false
                    root.pressX = mouse.x
                    root.pressY = mouse.y
                    root.dragCorners = root.groupFor(point)
                    root.dragStarts = root.dragCorners.map(function(corner) {
                        return { u: corner.u, v: corner.v }
                    })
                    root.selectedKeys = root.dragCorners.map(function(corner) {
                        return corner.f + ":" + corner.c
                    })
                    root.refresh()
                }
                onPositionChanged: function(mouse) {
                    if (root.dragging)
                        root.updateDrag(mouse.x, mouse.y)
                }
                onReleased: {
                    root.dragging = false
                    if (root.dragStarted) {
                        root.editor.endUserEdit()
                        root.dragStarted = false
                    }
                    root.refresh()
                }
            }
        }

        Row {
            width: root.canvasSide
            anchors.horizontalCenter: parent.horizontalCenter
            Text {
                text: "U 0"
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: 9
            }
            Item { width: 18; height: 1 }
            Text {
                text: "U 1"
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: 9
            }
        }

        Row {
            spacing: 8
            anchors.horizontalCenter: parent.horizontalCenter
            FlatButton {
                text: qsTr("完成")
                accent: true
                onClicked: root.closeRequested()
            }
        }
    }

    onClosed: {
        if (dragStarted && editor) {
            editor.endUserEdit()
            dragStarted = false
        }
        dragging = false
    }

    Connections {
        target: root.editor
        function onDataRevisionChanged() {
            if (root.visible)
                root.refresh()
        }
    }
}
