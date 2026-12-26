pragma Singleton
import QtCore
import QtQuick
import "themes.js" as Themes

// The one place QML reads its look from: `import "../theme"`, then Ui.accent,
// Ui.corner(8)... choose() repaints the whole window, no restart needed.
// Values live in themes.js; canvases and other code that copies a value instead
// of binding to it listens to onTableChanged.
QtObject {
    // Kept by each application for itself, and read before any window is laid out.
    readonly property Settings saved: Settings {
        // qmltestrunner has no settings of its own; keep it off the user's.
        location: Qt.application.organization ? ""
                : StandardPaths.writableLocation(StandardPaths.TempLocation) + "/mimic-qml-tests.ini"
        category: "appearance"
        property string theme: "mimic"
    }
    property string name: saved.theme
    readonly property bool whack: Qt.application.name === "Whack"
    readonly property var table: Themes.tableFor(name, whack)

    readonly property string bg: table.bg
    readonly property string bgSoft: table.bgSoft
    readonly property string surface: table.surface
    readonly property string surfaceRaised: table.surfaceRaised
    readonly property string surfaceHigh: table.surfaceHigh
    readonly property string surfaceHover: table.surfaceHover
    readonly property string border: table.border
    readonly property string borderStrong: table.borderStrong
    readonly property string borderSoft: table.borderSoft
    readonly property string text: table.text
    readonly property string textSecondary: table.textSecondary
    readonly property string textMuted: table.textMuted
    readonly property string textFaint: table.textFaint
    readonly property string textInactive: table.textInactive
    readonly property string inverseText: table.inverseText

    readonly property string accent: table.accent
    readonly property string accentBright: table.accentBright
    readonly property string accentDeep: table.accentDeep
    readonly property string accentSoft: table.accentSoft
    readonly property string primary: table.primary
    readonly property string primaryBright: table.primaryBright
    readonly property string picked: table.picked
    readonly property string pickedBright: table.pickedBright

    readonly property string danger: table.danger
    readonly property string success: table.success
    readonly property string info: table.info
    readonly property string axisX: table.axisX
    readonly property string axisY: table.axisY
    readonly property string axisZ: table.axisZ

    readonly property string barFill: table.barFill
    readonly property string barLine: table.barLine
    readonly property string statusFill: table.statusFill
    readonly property string headerFill: table.headerFill
    readonly property string headerHover: table.headerHover
    readonly property string headerChip: table.headerChip
    readonly property string headerInk: table.headerInk
    readonly property string buttonFill: table.buttonFill
    readonly property string trackFill: table.trackFill
    readonly property real chosenBorder: table.chosenBorder
    readonly property string rowActive: table.rowActive
    readonly property string rowSelected: table.rowSelected
    readonly property string toolFill: table.toolFill
    readonly property string toolInk: table.toolInk
    readonly property real toolRing: table.toolRing
    readonly property string tooltipBg: table.tooltipBg
    readonly property string hairline: table.hairline
    readonly property real hairlineGain: table.hairlineGain

    readonly property string stageDefault: table.stageDefault
    readonly property bool plainStage: table.plainStage
    readonly property var grid: table.grid
    readonly property string hudFill: table.hudFill
    readonly property string scrim: table.scrim
    readonly property string handleRim: table.handleRim
    readonly property string wireIdle: table.wireIdle
    readonly property string wireMode: table.wireMode
    readonly property string wireEdit: table.wireEdit
    readonly property string bone: table.bone
    readonly property string joint: table.joint
    readonly property string checkLight: table.checkLight
    readonly property string checkDark: table.checkDark

    readonly property bool cards: table.cards
    readonly property real cardRadius: table.cardRadius
    readonly property real margin: table.margin
    readonly property real gap: table.gap
    readonly property real rowInset: table.rowInset
    readonly property real rowRadius: table.rowRadius
    readonly property bool roundControls: table.roundControls
    readonly property var corners: table.corners

    // Always follow the host's default UI font. Qt resolves missing glyphs through
    // the platform font fallback chain; Mimic does not bundle or hard-code fonts.
    readonly property string fontFamily: Qt.application.font.family
    readonly property string fontDisplay: fontFamily
    readonly property string monoFamily: fontFamily

    // Shared type scale in Qt logical pixels. Density changes padding, not type.
    readonly property int captionSize: 11
    readonly property int bodySize: 12
    readonly property int headingSize: 13
    readonly property int titleSize: 16
    readonly property int displaySize: 24
    readonly property int bodyWeight: 400
    readonly property int actionWeight: 500
    readonly property int headingWeight: 600

    readonly property int topBarHeight: 50

    function choose(theme) {
        saved.theme = theme
    }

    // A box radius: the number is the original look, a theme may map it to its
    // own steps.
    function corner(px) {
        for (var i = 0; i < corners.length; ++i) {
            if (px <= corners[i][0])
                return corners[i][1]
        }
        return px
    }

    // The radius of a button, chip or bar that a theme may draw as a pill.
    function pill(px) {
        return roundControls ? 99 : px
    }

    // Thin light lines on top of the viewport and around swatches.
    function hairlineAt(a) {
        return alpha(hairline, Math.min(1, a * hairlineGain))
    }

    // Text and icons on a panel header: the given colour, unless the theme fills
    // the header and needs one ink on it.
    function onHeader(color) {
        return headerInk !== "" ? headerInk : color
    }

    // Words that cannot be used now or are not a value: the given colour, unless
    // the theme's faint words are too close to normal ones to tell apart.
    function inactive(color) {
        return textInactive !== "" ? textInactive : color
    }

    // The colour drawn behind the model. The untouched default background follows
    // the theme; a colour picked by the user or saved in a scene is kept.
    function stage(color) {
        return stageDefault !== "" && String(color).toUpperCase() === "#15191F"
                ? stageDefault : color
    }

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
}
