import QtQuick
import QtQuick3D
import "../js/annotations.js" as Notes
import "../js/math3d.js" as M
import "../theme"

Item {
    id: annotationLayer
    property var editor
    property var view
    property string hovered: ""
    anchors.fill: parent
    clip: true
    visible: !!editor && editor.annotations.length > 0

    function hit(x, y) {
        if (!visible) return ""
        for (var i = pins.count - 1; i >= 0; --i) {
            var pin = pins.itemAt(i)
            if (pin && pin.visible && Math.abs(x - pin.x - 14) <= 15 &&
                    Math.abs(y - pin.y - 13) <= 14) return pin.note.id
        }
        return ""
    }

    // Camera transform and projection changes invalidate all projected coordinates.
    property int revision: 0
    Connections {
        target: annotationLayer.view ? annotationLayer.view.camera : null
        ignoreUnknownSignals: true
        function onSceneTransformChanged() { annotationLayer.revision++ }
        function onVerticalMagnificationChanged() { annotationLayer.revision++ }
        function onFieldOfViewChanged() { annotationLayer.revision++ }
    }
    Connections {
        target: Ui
        function onTableChanged() { shape.requestPaint() }
    }
    Connections {
        target: annotationLayer.view
        function onCameraChanged() { annotationLayer.revision++ }
    }
    onWidthChanged: revision++
    onHeightChanged: revision++
    onVisibleChanged: revision++
    Connections {
        target: annotationLayer.editor
        function onDataRevisionChanged() { annotationLayer.revision++ }
        function onActiveAnnotationIdChanged() { shape.requestPaint() }
        function onAnnotationsChanged() { shape.requestPaint() }
        function onHiddenAnnotationsChanged() { shape.requestPaint() }
    }
    // Project after Quick3D has applied layout, camera and lookAt updates.
    property var projected: ({})
    onRevisionChanged: if (visible) shape.requestPaint()

    Canvas {
        id: shape
        anchors.fill: parent
        renderStrategy: Canvas.Immediate
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            if (!editor || !view) return
            ctx.lineWidth = 1.6
            var points = {}
            for (var note of editor.annotations) {
                var a = Notes.world(editor, note)
                var p = M.project(view, a.position)
                points[note.id] = p
                if (editor.hiddenAnnotations[note.id] || note.type === "point") continue
                var selected = note.id === editor.activeAnnotationId
                if (!selected && note.type === "sphere") continue
                if (p.z <= 0) continue
                ctx.strokeStyle = selected ? Ui.accent : Ui.info
                ctx.globalAlpha = selected ? 0.9 : 0.58
                ctx.beginPath()
                if (a.type === "vector") {
                    var q = M.project(view, M.add(a.position, a.vector))
                    if (q.z <= 0) continue
                    var angle = Math.atan2(q.y-p.y, q.x-p.x)
                    ctx.moveTo(p.x, p.y)
                    ctx.lineTo(q.x, q.y)
                    for (var side of [-0.45, 0.45]) {
                        ctx.moveTo(q.x, q.y)
                        ctx.lineTo(q.x - 10*Math.cos(angle+side), q.y - 10*Math.sin(angle+side))
                    }
                } else {
                    for (var axis = 0; axis < 3; ++axis) {
                        var start = true
                        for (var i = 0; i <= 64; ++i) {
                            var pos = a.position.slice()
                            pos[axis] += a.radius*Math.cos(i*Math.PI/32)
                            pos[(axis+1)%3] += a.radius*Math.sin(i*Math.PI/32)
                            var s = M.project(view, pos)
                            if (s.z <= 0) { start = true; continue }
                            if (start) ctx.moveTo(s.x, s.y)
                            else ctx.lineTo(s.x, s.y)
                            start = false
                        }
                    }
                }
                ctx.stroke()
            }
            annotationLayer.projected = points
        }
    }
    Repeater {
        id: pins
        model: editor ? editor.annotations : []
        delegate: Item {
            id: marker
            property var note: modelData
            property bool selected: editor.activeAnnotationId === note.id
            property bool hot: annotationLayer.hovered === note.id
            property var point: annotationLayer.projected[note.id] || { x: 0, y: 0, z: -1 }
            property bool behind: {
                if (!visible || !view || point.x < 0 || point.y < 0
                        || point.x >= annotationLayer.width || point.y >= annotationLayer.height) return false
                var h = view.pick(point.x, point.y)
                return !!h.objectHit && M.project(view, [h.scenePosition.x, h.scenePosition.y,
                                                        h.scenePosition.z]).z < point.z - 0.005
            }
            x: point.x - 14
            y: point.y - 36
            z: hot || selected ? 1 : 0
            visible: point.z > 0 && !editor.hiddenAnnotations[note.id]
            opacity: hot || selected ? 1 : behind ? 0.32 : Notes.done(note) ? 0.55 : 0.85
            property color tint: selected ? Ui.accent : Notes.done(note) ? Ui.success
                                  : note.resolution ? Ui.danger : Ui.info
            Rectangle { x: 13; y: 24; width: 2; height: 12; color: marker.tint }
            Rectangle { x: 11; y: 33; width: 6; height: 6; radius: 3; color: marker.tint }
            Rectangle {
                width: 28; height: 26; radius: Ui.corner(9)
                color: Ui.surfaceRaised
                border.color: marker.tint
                border.width: marker.selected ? 2 : 1
                Text {
                    anchors.centerIn: parent
                    text: Notes.done(note) ? "✓" : note.resolution ? "?" : note.id.slice(4)
                    font.pixelSize: Ui.bodySize
                    color: marker.tint
                }
            }
            Rectangle {
                visible: marker.hot
                x: marker.point.x + width + 24 < annotationLayer.width ? 34 : -width - 6
                height: 28; width: preview.width + 16; radius: Ui.corner(5)
                color: Ui.tooltipBg
                Text {
                    id: preview
                    anchors.centerIn: parent
                    width: Math.min(230, implicitWidth)
                    text: Notes.label(note) + " · " + note.content.replace(/\s+/g, " ")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Ui.bodySize; color: Ui.text
                }
            }
        }
    }
}
