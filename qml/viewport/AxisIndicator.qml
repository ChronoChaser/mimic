import QtQuick
import "../js/math3d.js" as M
import "../theme"

Item {
    id: root
    property var editor: null
    property real yaw: editor ? editor.cameraYaw : 33
    property real pitch: editor ? editor.cameraPitch : 17
    implicitWidth: 74
    implicitHeight: 74

    Rectangle {
        anchors.fill: parent
        radius: Ui.corner(10)
        color: Ui.alpha(Ui.hudFill, 0.6)
        border.width: 1
        border.color: Ui.hairlineAt(0.06)
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var cx = width / 2
            var cy = height / 2 + 2
            var basis = M.cameraBasis(root.yaw, root.pitch)
            var axes = [
                { name: "X", dir: [1, 0, 0], color: Ui.axisX },
                { name: "Y", dir: [0, 1, 0], color: Ui.axisY },
                { name: "Z", dir: [0, 0, 1], color: Ui.axisZ }
            ]
            ctx.lineCap = "round"
            ctx.lineWidth = 1.8
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"

            for (var i = 0; i < axes.length; ++i) {
                var d = axes[i].dir
                var sx = M.dot(basis.right, d)
                var sy = -M.dot(basis.up, d)
                var len = Math.sqrt(sx * sx + sy * sy)
                var nx = len > 0.001 ? sx / len : 0
                var ny = len > 0.001 ? sy / len : 0
                var ex = cx + nx * 21 * Math.min(1, len + 0.28)
                var ey = cy + ny * 21 * Math.min(1, len + 0.28)
                ctx.strokeStyle = axes[i].color
                ctx.beginPath()
                ctx.moveTo(cx, cy)
                ctx.lineTo(ex, ey)
                ctx.stroke()
                ctx.fillStyle = axes[i].color
                ctx.fillText(axes[i].name,
                             cx + nx * 28 * Math.min(1, len + 0.28),
                             cy + ny * 28 * Math.min(1, len + 0.28))
            }

            ctx.fillStyle = Ui.alpha(Ui.text, 0.55)
            ctx.beginPath()
            ctx.arc(cx, cy, 2.1, 0, Math.PI * 2)
            ctx.fill()
        }
        Connections {
            target: root
            function onYawChanged() { canvas.requestPaint() }
            function onPitchChanged() { canvas.requestPaint() }
        }
        Connections {
            target: Ui
            function onTableChanged() { canvas.requestPaint() }
        }
        Component.onCompleted: requestPaint()
    }
}
