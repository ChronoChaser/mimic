.pragma library

// Mimic's quiet, warm studio palette. The gold accent is taken from the
// treasure-chest mascot, while the surfaces stay neutral so material colours
// remain the most saturated thing on screen.

var bg = "#0D0F13"
var bgSoft = "#111419"
var surface = "#15191F"
var surfaceRaised = "#1A1F27"
var surfaceHigh = "#202730"
var surfaceHover = "#242C36"
var border = "#2A313B"
var borderStrong = "#38414D"
var borderSoft = "#20262E"

var text = "#EDEAE3"
var textSecondary = "#9BA3AE"
var textMuted = "#86909D"
var textFaint = "#727E8D"
var inverseText = "#191307"

var whack = Qt.application.name === "Whack"
var accent = whack ? "#B598FF" : "#E6B35C"
var accentBright = whack ? "#D7C4FF" : "#F4C978"
var accentDeep = whack ? "#916ADF" : "#C18B37"
var accentSoft = whack ? "#372C54" : "#3A2E1A"

var danger = "#E2786F"
var success = "#84C9A2"
var info = "#7FAEE1"

var axisX = "#E36F67"
var axisY = "#7CC78C"
var axisZ = "#6D9BE8"

var viewportTop = "#1A1F27"
var viewportBottom = "#0E1115"
var gridMinor = "#333A44"
var gridMajor = "#454E5A"
var tooltipBg = "#242B34"

// Always follow the host's default UI font. Qt resolves missing glyphs through
// the platform font fallback chain; Mimic does not bundle or hard-code fonts.
var fontFamily = Qt.application.font.family
var fontDisplay = fontFamily
var monoFamily = fontFamily

// Shared type scale in Qt logical pixels. Density changes padding, not type.
var captionSize = 11
var bodySize = 12
var headingSize = 13
var titleSize = 16
var displaySize = 24
var bodyWeight = 400
var actionWeight = 500
var headingWeight = 600

var radiusSmall = 4
var radius = 7
var radiusLarge = 10

var topBarHeight = 50
var railWidth = 52
var leftPanelWidth = 246
var rightPanelWidth = 306
var statusHeight = 27

function alpha(hex, a) {
    var h = hex.replace("#", "")
    if (h.length === 8)
        h = h.substring(2)
    var aa = Math.round(Math.max(0, Math.min(1, a)) * 255)
    var s = aa.toString(16)
    if (s.length < 2)
        s = "0" + s
    return "#" + s + h
}

function parseHex(hex) {
    var h = hex.replace("#", "")
    if (h.length === 8)
        h = h.substring(2)
    return [parseInt(h.substring(0, 2), 16),
            parseInt(h.substring(2, 4), 16),
            parseInt(h.substring(4, 6), 16)]
}

function component(v) {
    var s = Math.max(0, Math.min(255, v)).toString(16)
    return s.length < 2 ? "0" + s : s
}
