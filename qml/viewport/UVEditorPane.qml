import QtQuick
import "../ui"
import "../theme"

// Inline UV editor used as a viewport pane. Keeping it out of a modal dialog
// means the main 3D view stays visible while UVs are dragged.
Rectangle {
    id: root
    property var editor: null
    property string objectId: ""
    property var objectData: editor ? editor.objectById[objectId] : null
    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    property var mesh: objectData ? objectData.mesh : null
    property var material: {
        rev
        return objectData ? objectData.material : null
    }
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
    readonly property int canvasSide: Math.max(140, Math.min(width - 26, height - 170))
    signal closeRequested()

    color: Ui.surface
    radius: Ui.cardRadius
    border.width: Ui.cards ? 1 : 0
    border.color: Ui.borderSoft
    onObjectIdChanged: if (visible) prepare()
    Component.onCompleted: if (visible) prepare()

    function prepare() {
        if (!visible)
            return
        selectedKeys = []
        dragging = false
        dragStarted = false
        if (editor && objectId !== "")
            editor.ensureObjectFaceUVs(objectId)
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
        return result.length > 0 ? result : [point]
    }

    function closestPoint(x, y) {
        var points = allPoints()
        var best = null
        var bestDistance = 12 * 12
        for (var i = 0; i < points.length; ++i) {
            var dx = points[i].x - x
            var dy = points[i].y - y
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
            faceUVs[corner.f][corner.c] = [
                Math.max(0, Math.min(1, start.u + du)),
                Math.max(0, Math.min(1, start.v + dv))]
        }
        if (!dragStarted) {
            dragStarted = true
            editor.beginUserEdit(qsTr("编辑 UV"))
        }
        editor.setObjectFaceUVs(objectId, faceUVs, true)
        selectedKeys = dragCorners.map(function(corner) {
            return corner.f + ":" + corner.c
        })
        refresh()
    }

    Column {
        anchors.fill: parent
        anchors.margins: 11
        spacing: 8

        Item {
            width: parent.width
            height: 30
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("UV 编辑")
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: Ui.titleSize
                font.weight: Ui.actionWeight
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 66
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: closeButton.left
                anchors.rightMargin: 8
                text: objectData ? objectData.name : qsTr("未选择对象")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
                elide: Text.ElideRight
            }
            IconButton {
                id: closeButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                tooltip: qsTr("退出 UV 编辑")
                buttonSize: 26
                onClicked: root.closeRequested()
            }
        }

        Text {
            width: parent.width
            text: !objectData
                  ? qsTr("未选择对象")
                  : (objectData.locked ? qsTr("对象已锁定")
                     : (editor && editor.isSkinned(objectData)
                        ? qsTr("对象已蒙皮")
                        : qsTr("拖动角点")))
            color: editable ? Ui.textSecondary : Ui.danger
            font.family: Ui.fontFamily
            font.pixelSize: Ui.captionSize
            wrapMode: Text.WordWrap
        }

        Row {
            spacing: 5
            FlatButton {
                text: qsTr("重置盒式")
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
            Item { width: 4; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    root.uvRevision
                    return mesh && mesh.faceUVs
                           ? qsTr("%1 个角点").arg(root.allPoints().length)
                           : qsTr("无 UV")
                }
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: Ui.captionSize
            }
        }

        Item {
            width: parent.width
            height: Math.max(140, parent.height - 112)

            Rectangle {
                width: root.canvasSide
                height: root.canvasSide
                anchors.centerIn: parent
                color: Ui.bg
                radius: Ui.corner(6)
                border.width: 1
                border.color: Ui.borderStrong
                clip: true

                Connections {
                    target: Ui
                    function onTableChanged() {
                        checkCanvas.requestPaint()
                        uvCanvas.requestPaint()
                    }
                }

                Canvas {
                    id: checkCanvas
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var cell = 22
                        for (var y = 0; y < height; y += cell) {
                            for (var x = 0; x < width; x += cell) {
                                ctx.fillStyle = ((x / cell + y / cell) % 2 === 0)
                                                ? Ui.checkLight : Ui.checkDark
                                ctx.fillRect(x, y, cell, cell)
                            }
                        }
                    }
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                }

                Image {
                    anchors.fill: parent
                    source: root.editor ? root.editor.textureSource(root.textureUrl) : ""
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
                        var faces = root.mesh.faceUVs
                        ctx.lineWidth = 1.1
                        for (var f = 0; f < faces.length; ++f) {
                            var face = faces[f]
                            if (face.length < 3)
                                continue
                            ctx.beginPath()
                            for (var c = 0; c < face.length; ++c) {
                                var x = face[c][0] * root.canvasSide
                                var y = (1 - face[c][1]) * root.canvasSide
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
                            ctx.arc(points[p].x, points[p].y, selected ? 3.2 : 2.1,
                                    0, Math.PI * 2)
                            ctx.fillStyle = selected ? Ui.pickedBright
                                                     : Ui.alpha(Ui.hairline, 0.72)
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
        }
    }

    Connections {
        target: root.editor
        enabled: root.editor !== null
        function onDataRevisionChanged() {
            if (root.visible)
                root.refresh()
        }
    }

    onVisibleChanged: {
        if (!visible) {
            if (dragStarted && editor) {
                editor.endUserEdit()
                dragStarted = false
            }
            dragging = false
        } else {
            prepare()
        }
    }
}
