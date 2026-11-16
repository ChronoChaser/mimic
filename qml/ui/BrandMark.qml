import QtQuick

// The little treasure-chest mimic that gives Mimic its name. Drawn once as a
// tiny Canvas glyph so the app has no binary asset dependency.
Item {
    id: mark
    property real size: 28
    implicitWidth: size
    implicitHeight: size

    Canvas {
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var s = Math.min(width, height) / 32
            ctx.save()
            ctx.scale(s, s)

            function ellipseFill(x, y, rx, ry) {
                ctx.save()
                ctx.translate(x, y)
                ctx.scale(rx, ry)
                ctx.beginPath()
                ctx.arc(0, 0, 1, 0, Math.PI * 2)
                ctx.fill()
                ctx.restore()
            }
            function rounded(x, y, w, h, r) {
                ctx.beginPath()
                ctx.moveTo(x + r, y)
                ctx.lineTo(x + w - r, y)
                ctx.quadraticCurveTo(x + w, y, x + w, y + r)
                ctx.lineTo(x + w, y + h - r)
                ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
                ctx.lineTo(x + r, y + h)
                ctx.quadraticCurveTo(x, y + h, x, y + h - r)
                ctx.lineTo(x, y + r)
                ctx.quadraticCurveTo(x, y, x + r, y)
                ctx.closePath()
            }

            // Shadow / plinth
            ctx.fillStyle = "#0A0B0D"
            ctx.globalAlpha = 0.32
            ellipseFill(16, 28.5, 12.5, 2.6)
            ctx.globalAlpha = 1

            // Chest body
            var bodyGrad = ctx.createLinearGradient(0, 13, 0, 28)
            bodyGrad.addColorStop(0, "#D79C43")
            bodyGrad.addColorStop(1, "#8B5B23")
            ctx.fillStyle = bodyGrad
            rounded(5, 12.8, 22, 14.2, 3.4)
            ctx.fill()
            ctx.strokeStyle = "#372410"
            ctx.lineWidth = 1.2
            ctx.stroke()

            // Open lid with a hungry mouth gap
            ctx.fillStyle = "#16110B"
            ctx.beginPath()
            ctx.moveTo(5.8, 13.1)
            ctx.quadraticCurveTo(10, 9.4, 16, 9.4)
            ctx.quadraticCurveTo(22, 9.4, 26.2, 13.1)
            ctx.lineTo(5.8, 13.1)
            ctx.fill()

            // Lid
            var lidGrad = ctx.createLinearGradient(0, 5, 0, 13.5)
            lidGrad.addColorStop(0, "#F4C978")
            lidGrad.addColorStop(1, "#B77E31")
            ctx.fillStyle = lidGrad
            ctx.beginPath()
            ctx.moveTo(4.3, 12.9)
            ctx.quadraticCurveTo(5.2, 5.3, 16, 5.3)
            ctx.quadraticCurveTo(26.8, 5.3, 27.7, 12.9)
            ctx.quadraticCurveTo(22, 15.1, 16, 15.1)
            ctx.quadraticCurveTo(10, 15.1, 4.3, 12.9)
            ctx.closePath()
            ctx.fill()
            ctx.strokeStyle = "#3A2813"
            ctx.lineWidth = 1.1
            ctx.stroke()

            // Lid strap and rivets
            ctx.strokeStyle = "#5C3E16"
            ctx.lineWidth = 1.5
            ctx.beginPath()
            ctx.moveTo(16, 6.0)
            ctx.lineTo(16, 14.4)
            ctx.stroke()
            ctx.fillStyle = "#F7D998"
            ctx.beginPath()
            ctx.arc(13.1, 7.3, 0.9, 0, Math.PI * 2)
            ctx.fill()
            ctx.beginPath()
            ctx.arc(18.9, 7.3, 0.9, 0, Math.PI * 2)
            ctx.fill()

            // Eyes in the dark mouth
            ctx.fillStyle = "#FFE9A8"
            ellipseFill(11.6, 12.4, 2.0, 1.3)
            ellipseFill(20.4, 12.4, 2.0, 1.3)
            ctx.fillStyle = "#251708"
            ctx.beginPath()
            ctx.arc(11.8, 12.4, 0.72, 0, Math.PI * 2)
            ctx.fill()
            ctx.beginPath()
            ctx.arc(20.2, 12.4, 0.72, 0, Math.PI * 2)
            ctx.fill()

            // Teeth
            ctx.fillStyle = "#F3DFB4"
            for (var t = 0; t < 4; ++t) {
                var x = 9 + t * 3.9
                ctx.beginPath()
                ctx.moveTo(x, 14.0)
                ctx.lineTo(x + 2.0, 14.0)
                ctx.lineTo(x + 1.0, 15.7)
                ctx.closePath()
                ctx.fill()
            }

            // Bottom band
            ctx.strokeStyle = "#6E4A1D"
            ctx.lineWidth = 1.0
            ctx.beginPath()
            ctx.moveTo(5.2, 23.2)
            ctx.lineTo(26.8, 23.2)
            ctx.stroke()

            // Feet
            ctx.fillStyle = "#6C451C"
            rounded(7.2, 26.0, 4.2, 2.0, 1)
            ctx.fill()
            rounded(20.4, 26.0, 4.2, 2.0, 1)
            ctx.fill()

            ctx.restore()
        }
    }
}
