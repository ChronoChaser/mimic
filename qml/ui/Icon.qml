import QtQuick

// A compact, hand-drawn line icon set. Keeping the paths in QML avoids an
// external icon-font dependency and lets every glyph follow the theme colour.
Item {
    id: icon
    property string name: "cube"
    property color color: "#EDEAE3"
    property real strokeWidth: 1.6
    property real size: 18

    implicitWidth: size
    implicitHeight: size

    onNameChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onStrokeWidthChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Immediate

        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var scale = Math.min(width, height) / 24
            ctx.save()
            ctx.scale(scale, scale)
            ctx.strokeStyle = icon.color
            ctx.fillStyle = icon.color
            ctx.lineWidth = icon.strokeWidth
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            function path(points, close) {
                ctx.beginPath()
                ctx.moveTo(points[0], points[1])
                for (var i = 2; i < points.length; i += 2)
                    ctx.lineTo(points[i], points[i + 1])
                if (close)
                    ctx.closePath()
                ctx.stroke()
            }
            function line(x1, y1, x2, y2) {
                ctx.beginPath()
                ctx.moveTo(x1, y1)
                ctx.lineTo(x2, y2)
                ctx.stroke()
            }
            function circle(x, y, r, fill) {
                ctx.beginPath()
                ctx.arc(x, y, r, 0, Math.PI * 2)
                if (fill)
                    ctx.fill()
                else
                    ctx.stroke()
            }
            function dot(x, y, r) {
                ctx.beginPath()
                ctx.arc(x, y, r, 0, Math.PI * 2)
                ctx.fill()
            }
            function roundedPath(x, y, w, h, r) {
                var rr = Math.min(r || 0, Math.min(w, h) / 2)
                ctx.beginPath()
                ctx.moveTo(x + rr, y)
                ctx.lineTo(x + w - rr, y)
                ctx.quadraticCurveTo(x + w, y, x + w, y + rr)
                ctx.lineTo(x + w, y + h - rr)
                ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h)
                ctx.lineTo(x + rr, y + h)
                ctx.quadraticCurveTo(x, y + h, x, y + h - rr)
                ctx.lineTo(x, y + rr)
                ctx.quadraticCurveTo(x, y, x + rr, y)
                ctx.closePath()
            }
            function rect(x, y, w, h, r, fill) {
                roundedPath(x, y, w, h, r)
                if (fill)
                    ctx.fill()
                else
                    ctx.stroke()
            }
            function ellipse(x, y, rx, ry, rotation, start, end) {
                var a0 = start === undefined ? 0 : start
                var a1 = end === undefined ? Math.PI * 2 : end
                var rot = rotation || 0
                var steps = Math.max(12, Math.ceil(Math.abs(a1 - a0) * 14))
                var cr = Math.cos(rot), sr = Math.sin(rot)
                ctx.beginPath()
                for (var i = 0; i <= steps; ++i) {
                    var t = a0 + (a1 - a0) * i / steps
                    var lx = rx * Math.cos(t)
                    var ly = ry * Math.sin(t)
                    var px = x + lx * cr - ly * sr
                    var py = y + lx * sr + ly * cr
                    if (i === 0)
                        ctx.moveTo(px, py)
                    else
                        ctx.lineTo(px, py)
                }
            }
            function arrow(x, y, angle) {
                ctx.save()
                ctx.translate(x, y)
                ctx.rotate(angle)
                ctx.beginPath()
                ctx.moveTo(-3.4, -2.5)
                ctx.lineTo(0, 0)
                ctx.lineTo(-3.4, 2.5)
                ctx.stroke()
                ctx.restore()
            }

            function arcArrow(cx, cy, radius, start, end, counterClockwise) {
                ctx.beginPath()
                ctx.arc(cx, cy, radius, start, end, counterClockwise)
                ctx.stroke()
                // The arrowhead always follows the arc's direction of travel.
                var tx = counterClockwise ? Math.sin(end) : -Math.sin(end)
                var ty = counterClockwise ? -Math.cos(end) : Math.cos(end)
                arrow(cx + radius * Math.cos(end),
                      cy + radius * Math.sin(end),
                      Math.atan2(ty, tx))
            }

            switch (icon.name) {
            case "select":
                ctx.beginPath()
                ctx.moveTo(5.5, 2.8)
                ctx.lineTo(18.3, 12.8)
                ctx.lineTo(12.6, 13.3)
                ctx.lineTo(15.8, 20.1)
                ctx.lineTo(12.8, 21.2)
                ctx.lineTo(9.9, 14.1)
                ctx.lineTo(5.4, 18.0)
                ctx.closePath()
                ctx.fill()
                break
            case "move":
                line(12, 3, 12, 21)
                line(3, 12, 21, 12)
                arrow(12, 3, -Math.PI / 2)
                arrow(12, 21, Math.PI / 2)
                arrow(3, 12, Math.PI)
                arrow(21, 12, 0)
                dot(12, 12, 1.2)
                break
            case "rotate":
                arcArrow(12, 12, 6.8, -Math.PI * 0.15, Math.PI * 1.55, false)
                dot(12, 12, 1.15)
                break
            case "scale":
                ctx.beginPath()
                ctx.moveTo(4.5, 18.5)
                ctx.lineTo(11.2, 11.8)
                ctx.stroke()
                rect(14.5, 3.5, 6, 6, 1, false)
                rect(3.5, 14.5, 6, 6, 1, false)
                line(15.7, 8.3, 8.3, 15.7)
                break
            case "cube":
                path([12, 2.8, 20.5, 7.5, 12, 12.3, 3.5, 7.5], true)
                line(3.5, 7.5, 3.5, 16.1)
                line(20.5, 7.5, 20.5, 16.1)
                line(12, 12.3, 12, 21.2)
                line(3.5, 16.1, 12, 21.2)
                line(20.5, 16.1, 12, 21.2)
                break
            case "sphere":
                circle(12, 12, 8.2)
                ellipse(12, 12, 3.6, 8.2, 0, 0, Math.PI * 2)
                ctx.stroke()
                ellipse(12, 12, 8.2, 3.8, 0, 0, Math.PI * 2)
                ctx.stroke()
                break
            case "cylinder":
                ellipse(12, 5.7, 7.2, 2.8, 0, 0, Math.PI * 2)
                ctx.stroke()
                line(4.8, 5.7, 4.8, 18.1)
                line(19.2, 5.7, 19.2, 18.1)
                ellipse(12, 18.1, 7.2, 2.8, 0, 0, Math.PI)
                ctx.stroke()
                break
            case "cone":
                path([12, 3.5, 4.6, 17.3])
                path([12, 3.5, 19.4, 17.3])
                ellipse(12, 17.3, 7.4, 2.9, 0, 0, Math.PI * 2)
                ctx.stroke()
                break
            case "torus":
                ellipse(12, 12, 8.7, 5.2, 0, 0, Math.PI * 2)
                ctx.stroke()
                ellipse(12, 12, 3.8, 1.8, 0, 0, Math.PI * 2)
                ctx.stroke()
                break
            case "plane":
                path([4, 15.8, 10.6, 5.2, 20, 8.2, 13.4, 18.8], true)
                line(7.3, 14, 16.7, 17)
                break
            case "roundedCube":
                roundedPath(4, 4.5, 16, 15, 4)
                ctx.stroke()
                path([4.5, 8.5, 19.5, 8.5])
                line(12, 8.5, 12, 19.3)
                break
            case "vertex":
                path([5.2, 6.2, 17.7, 4.3, 19.2, 16.8, 6.9, 19.4], true)
                circle(5.2, 6.2, 1.5, true)
                circle(17.7, 4.3, 1.5, true)
                circle(19.2, 16.8, 1.5, true)
                circle(6.9, 19.4, 1.5, true)
                circle(12.1, 11.8, 1.35, true)
                break
            case "edge":
                path([5.2, 17.8, 18.8, 6.2])
                circle(5.2, 17.8, 2.3, true)
                circle(18.8, 6.2, 2.3, true)
                break
            case "face":
                ctx.globalAlpha = 0.18
                path([5, 7.2, 18.8, 4.6, 19.5, 17.2, 6.2, 19.6], true)
                ctx.fill()
                ctx.globalAlpha = 1
                path([5, 7.2, 18.8, 4.6, 19.5, 17.2, 6.2, 19.6], true)
                break
            case "bone":
                circle(6.2, 6.2, 2.6, false)
                circle(17.4, 18.1, 2.6, false)
                line(8.1, 8.1, 15.5, 16.2)
                circle(6.2, 6.2, 0.9, true)
                circle(17.4, 18.1, 0.9, true)
                break
            case "joint":
                circle(12, 7, 2.2, false)
                circle(6, 17.5, 2.2, false)
                circle(18, 17.5, 2.2, false)
                line(12, 9.2, 6, 15.3)
                line(12, 9.2, 18, 15.3)
                break
            case "mesh":
                path([4, 7, 12, 3, 20, 7, 12, 11], true)
                line(4, 7, 4, 16.5)
                line(20, 7, 20, 16.5)
                line(12, 11, 12, 20.5)
                line(4, 16.5, 12, 20.5)
                line(20, 16.5, 12, 20.5)
                line(4, 7, 12, 11)
                line(20, 7, 12, 11)
                break
            case "wireframe":
                path([12, 3, 20, 7.4, 12, 11.8, 4, 7.4], true)
                line(4, 7.4, 4, 16.3)
                line(20, 7.4, 20, 16.3)
                line(12, 11.8, 12, 20.8)
                line(4, 16.3, 12, 20.8)
                line(20, 16.3, 12, 20.8)
                line(4, 7.4, 20, 16.3)
                line(20, 7.4, 4, 16.3)
                break
            case "merge":
                path([4.2, 7.5, 8.7, 12, 4.2, 16.5])
                path([19.8, 7.5, 15.3, 12, 19.8, 16.5])
                dot(12, 12, 1.6)
                break
            case "extrude":
                path([4.2, 13.2, 11.4, 9.4, 19.8, 13.2, 11.4, 17], true)
                line(12, 10.5, 12, 3.8)
                path([8.9, 6.9, 12, 3.8, 15.1, 6.9])
                break
            case "loopCut":
                ellipse(12, 12, 8.6, 5.2, 0.38, 0, Math.PI * 2)
                ctx.stroke()
                line(4.5, 11.6, 19.5, 15.3)
                dot(4.5, 11.6, 1.2)
                dot(19.5, 15.3, 1.2)
                break
            case "multiCut":
                path([3.5, 16.5, 8.2, 7.2, 13.5, 16.2, 20.5, 5.2])
                dot(3.5, 16.5, 1.1)
                dot(20.5, 5.2, 1.1)
                break
            case "annotation":
                path([4,4,20,4,20,16,13,16,8,21,8,16,4,16], true)
                dot(8,10,1)
                dot(12,10,1)
                dot(16,10,1)
                break
            case "plus":
                line(12, 5, 12, 19)
                line(5, 12, 19, 12)
                break
            case "minus":
                line(5, 12, 19, 12)
                break
            case "trash":
                line(4.5, 7, 19.5, 7)
                path([9.2, 7, 9.2, 4.3, 14.8, 4.3, 14.8, 7])
                path([6.5, 7, 7.6, 20.2, 16.4, 20.2, 17.5, 7])
                line(10.2, 10.4, 10.5, 16.8)
                line(13.8, 10.4, 13.5, 16.8)
                break
            case "duplicate":
                rect(8.2, 4, 11.7, 11.7, 1.5, false)
                path([4.2, 8.2, 4.2, 19.8, 15.8, 19.8, 15.8, 16.5])
                break
            case "eye":
                ctx.beginPath()
                ctx.moveTo(2.8, 12)
                ctx.quadraticCurveTo(12, 3.2, 21.2, 12)
                ctx.quadraticCurveTo(12, 20.8, 2.8, 12)
                ctx.closePath()
                ctx.stroke()
                circle(12, 12, 3.1, false)
                dot(12, 12, 1.35)
                break
            case "eyeOff":
                ctx.beginPath()
                ctx.moveTo(2.8, 12)
                ctx.quadraticCurveTo(12, 3.2, 21.2, 12)
                ctx.quadraticCurveTo(12, 20.8, 2.8, 12)
                ctx.closePath()
                ctx.stroke()
                line(4, 4, 20, 20)
                break
            case "lock":
                rect(5.3, 10.2, 13.4, 10.2, 2.2, false)
                path([8.2, 10.2, 8.2, 7.7])
                ctx.beginPath()
                ctx.arc(12, 7.7, 3.8, Math.PI, 0)
                ctx.stroke()
                dot(12, 15.3, 1.2)
                break
            case "unlock":
                rect(5.3, 10.2, 13.4, 10.2, 2.2, false)
                path([8.2, 10.2, 8.2, 7.7])
                ctx.beginPath()
                ctx.arc(12, 7.7, 3.8, Math.PI, Math.PI * 1.75)
                ctx.stroke()
                dot(12, 15.3, 1.2)
                break
            case "undo":
                arcArrow(12, 12.5, 7.0, Math.PI * 0.85, -Math.PI * 0.55, true)
                break
            case "redo":
                ctx.save()
                ctx.translate(24, 0)
                ctx.scale(-1, 1)
                arcArrow(12, 12.5, 7.0, Math.PI * 0.85, -Math.PI * 0.55, true)
                ctx.restore()
                break
            case "save":
                ctx.beginPath()
                ctx.moveTo(4.2, 4.2)
                ctx.lineTo(17, 4.2)
                ctx.lineTo(20, 7.2)
                ctx.lineTo(20, 19.8)
                ctx.lineTo(4.2, 19.8)
                ctx.closePath()
                ctx.stroke()
                rect(8.2, 4.2, 7.4, 5.4, 0.8, false)
                rect(7.4, 13.2, 9.2, 6.6, 0.8, false)
                break
            case "folder":
                path([3.2, 6.2, 9.4, 6.2, 11.2, 8.4, 20.8, 8.4, 20.8, 19.2, 3.2, 19.2], true)
                break
            case "file":
                path([5, 3, 14.2, 3, 19.5, 8.2, 19.5, 21, 5, 21], true)
                path([14.2, 3, 14.2, 8.2, 19.5, 8.2])
                break
            case "newFile":
                path([4.5, 3, 13.6, 3, 18.8, 8.2, 18.8, 16])
                path([13.6, 3, 13.6, 8.2, 18.8, 8.2])
                line(4.5, 3, 4.5, 21, 12.8, 21)
                line(16, 17.2, 16, 23)
                line(13.1, 20.1, 18.9, 20.1)
                break
            case "magnet":
                ctx.beginPath()
                ctx.moveTo(7, 5)
                ctx.lineTo(7, 13)
                ctx.arc(12, 13, 5, Math.PI, 0, true)
                ctx.lineTo(17, 5)
                ctx.stroke()
                line(7, 9, 11.2, 9)
                line(17, 9, 12.8, 9)
                line(7, 5, 11.2, 5)
                line(17, 5, 12.8, 5)
                break
            case "layout":
                rect(3, 4, 18, 16, 2, false)
                line(12, 4, 12, 20)
                line(12, 12, 21, 12)
                break
            case "projection":
                path([3, 4, 21, 7, 21, 17, 3, 20], true)
                line(9, 5, 9, 19)
                break
            case "pivot":
                circle(12, 12, 6, false)
                line(2, 12, 8, 12); line(16, 12, 22, 12)
                line(12, 2, 12, 8); line(12, 16, 12, 22)
                dot(12, 12, 1.5)
                break
            case "uv":
                path([4, 5, 19, 3, 21, 18, 8, 21], true)
                path([4, 5, 13, 11, 19, 3])
                path([8, 21, 13, 11, 21, 18])
                break
            case "sliders":
                line(4, 7, 20, 7); line(4, 17, 20, 17)
                rect(7, 4, 3, 6, 1, true); rect(14, 14, 3, 6, 1, true)
                break
            case "split":
                line(3, 17, 9, 13); line(15, 10, 21, 6)
                circle(12, 12, 3, false)
                dot(3, 17, 2); dot(21, 6, 2)
                break
            case "newFace":
                path([4, 8, 13, 4, 20, 9, 17, 19, 5, 20], true)
                line(9, 12, 15, 12); line(12, 9, 12, 15)
                break
            case "keyframe":
                path([12, 3, 20, 12, 12, 21, 4, 12], true)
                break
            case "export":
                path([4, 14, 4, 20, 20, 20, 20, 14])
                line(12, 3, 12, 15); path([7, 8, 12, 3, 17, 8])
                break
            case "reset":
                ctx.beginPath()
                ctx.arc(12, 12, 8, -2.6, 2.6)
                ctx.stroke()
                path([4, 3, 4, 9, 10, 9])
                break
            case "grid":
                for (var gx = 4; gx <= 20; gx += 5.35) {
                    line(gx, 4, gx, 20)
                    line(4, gx, 20, gx)
                }
                break
            case "material":
                circle(12, 12, 8.2, false)
                ctx.beginPath()
                ctx.arc(9.5, 8.8, 3.1, 0, Math.PI * 2)
                ctx.stroke()
                break
            case "sun":
                circle(12, 12, 4.1, false)
                for (var a = 0; a < 8; ++a) {
                    var ang = a * Math.PI / 4
                    line(12 + Math.cos(ang) * 6.5, 12 + Math.sin(ang) * 6.5,
                         12 + Math.cos(ang) * 9, 12 + Math.sin(ang) * 9)
                }
                break
            case "camera":
                roundedPath(3.2, 7, 17.6, 12, 2.4)
                ctx.stroke()
                path([8.2, 7, 9.6, 4.2, 14.4, 4.2, 15.8, 7])
                circle(12, 13, 3.5, false)
                break
            case "focus":
                path([4, 9, 4, 4, 9, 4])
                path([15, 4, 20, 4, 20, 9])
                path([20, 15, 20, 20, 15, 20])
                path([9, 20, 4, 20, 4, 15])
                dot(12, 12, 1.7)
                break
            case "chevronDown":
                path([7, 10, 12, 15, 17, 10])
                break
            case "chevronRight":
                path([10, 7, 15, 12, 10, 17])
                break
            case "chevronLeft":
                path([14, 7, 9, 12, 14, 17])
                break
            case "arrowRight":
                line(4, 12, 19, 12)
                arrow(19, 12, 0)
                break
            case "close":
                line(6, 6, 18, 18)
                line(18, 6, 6, 18)
                break
            case "check":
                path([5, 12.5, 10, 17.5, 19, 6.5])
                break
            case "help":
                circle(12, 12, 8.5, false)
                ctx.beginPath()
                ctx.arc(12, 9.5, 3, Math.PI * 0.9, Math.PI * 2.2)
                ctx.stroke()
                line(12, 13.4, 12, 15.4)
                dot(12, 18, 1.1)
                break
            case "settings":
                var teeth = []
                for (var k = 0; k < 32; ++k) {
                    var angle = (k - .5)*Math.PI/16
                    var r = k%4 < 2 ? 10 : 7.5
                    teeth.push(12+r*Math.cos(angle),12+r*Math.sin(angle))
                }
                path(teeth,true)
                circle(12,12,3)
                break
            case "menu":
                line(5, 7, 19, 7)
                line(5, 12, 19, 12)
                line(5, 17, 19, 17)
                break
            case "search":
                circle(10.7, 10.7, 5.8, false)
                line(15, 15, 20, 20)
                break
            case "layer":
                path([12, 3.2, 20.5, 8, 12, 12.8, 3.5, 8], true)
                path([3.5, 12, 12, 16.8, 20.5, 12])
                path([3.5, 16, 12, 20.8, 20.5, 16])
                break
            case "spark":
                path([12, 3, 13.8, 9.4, 20.5, 12, 13.8, 14.6, 12, 21, 10.2, 14.6, 3.5, 12, 10.2, 9.4], true)
                break
            case "plug":
                path([9, 3, 9, 8])
                path([15, 3, 15, 8])
                roundedPath(4.8, 8, 14.4, 7, 3.5)
                ctx.stroke()
                line(12, 15, 12, 21)
                break
            case "info":
                circle(12, 12, 8.5, false)
                line(12, 10.5, 12, 16.5)
                dot(12, 7.5, 1.15)
                break
            case "warning":
                path([12, 3.2, 21.2, 20, 2.8, 20], true)
                line(12, 8.5, 12, 14.2)
                dot(12, 17, 1.15)
                break
            case "chevronUpDown":
                path([8, 8, 12, 4, 16, 8])
                path([8, 16, 12, 20, 16, 16])
                break
            case "minimize":
                line(5, 18, 19, 18)
                break
            case "maximize":
                rect(5, 5, 14, 14, 1, false)
                break
            case "orbit":
                circle(12, 12, 7.2, false)
                ellipse(12, 12, 10, 4.2, -0.45, 0, Math.PI * 2)
                ctx.stroke()
                dot(12, 12, 1.5)
                break
            case "frame":
                path([4, 9, 4, 4, 9, 4])
                path([15, 4, 20, 4, 20, 9])
                path([20, 15, 20, 20, 15, 20])
                path([9, 20, 4, 20, 4, 15])
                rect(8, 8, 8, 8, 1, false)
                break
            case "more":
                dot(6, 12, 1.4)
                dot(12, 12, 1.4)
                dot(18, 12, 1.4)
                break
            default:
                circle(12, 12, 7.5, false)
                break
            }
            ctx.restore()
        }
    }
}
