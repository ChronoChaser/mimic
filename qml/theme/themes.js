.pragma library

// Every look Mimic and Whack can wear, one table per theme. All tables define the
// same keys (tests/tst_theme.qml checks this); Ui.qml turns them into bindings.
// Colours are "#RRGGBB" or "#AARRGGBB" strings so Ui.alpha() can work on them.

var table = {
    // Mimic's quiet, warm studio palette. The gold accent is taken from the
    // treasure-chest mascot, while the surfaces stay neutral so material colours
    // remain the most saturated thing on screen.
    mimic: {
        bg: "#0D0F13",
        bgSoft: "#111419",
        surface: "#15191F",
        surfaceRaised: "#1A1F27",
        surfaceHigh: "#202730",
        surfaceHover: "#242C36",
        border: "#2A313B",
        borderStrong: "#38414D",
        borderSoft: "#20262E",
        text: "#EDEAE3",
        textSecondary: "#9BA3AE",
        textMuted: "#86909D",
        textFaint: "#727E8D",
        inverseText: "#191307",

        // What is chosen or being worked on.
        accent: "#E6B35C",
        accentBright: "#F4C978",
        accentDeep: "#C18B37",
        accentSoft: "#3A2E1A",
        // The main button of a dialog and the "unsaved" dot.
        primary: "#E6B35C",
        primaryBright: "#F4C978",
        // Selected parts in the viewport and the UV pane.
        picked: "#E6B35C",
        pickedBright: "#F4C978",
        // Disabled, hidden and placeholder words; empty keeps the colour written
        // in the component.
        textInactive: "",

        danger: "#E2786F",
        success: "#84C9A2",
        info: "#7FAEE1",
        axisX: "#E36F67",
        axisY: "#7CC78C",
        axisZ: "#6D9BE8",

        // Bars, panel headers and controls.
        barFill: "#15191F",
        barLine: "#20262E",
        statusFill: "#0A0C0F",
        headerFill: "transparent",
        headerHover: "#242C36",
        headerChip: "#111419",
        headerInk: "",
        buttonFill: "transparent",
        trackFill: "#111419",
        chosenBorder: 1,
        rowActive: "#17E6B35C",
        rowSelected: "#0EE6B35C",
        toolFill: "#3A2E1A",
        toolInk: "#F4C978",
        toolRing: 0,
        tooltipBg: "#242B34",
        hairline: "#FFFFFF",
        hairlineGain: 1,

        // Viewport.
        stageDefault: "",
        plainStage: false,
        grid: { minor: [0.20, 0.23, 0.27, 0.8], major: [0.27, 0.30, 0.35, 0.95] },
        hudFill: "#0B0D11",
        scrim: "#080A0D",
        handleRim: "#0B1118",
        wireIdle: "#94A2B4",
        wireMode: "#B5C1D0",
        wireEdit: "#C4D0DF",
        bone: "#A87B3F",
        joint: "#B68A46",
        checkLight: "#2A303A",
        checkDark: "#20252D",

        // Shape. Corners list [up to this radius, use this radius]; empty keeps
        // the radius written in the component.
        cards: false,
        cardRadius: 0,
        margin: 0,
        gap: 0,
        rowInset: 0,
        rowRadius: 0,
        roundControls: false,
        corners: []
    },

    // Sage: panels as rounded cards on one plain green desk. Whatever is chosen
    // turns cream, parts of the model turn gold so they show on any material, and
    // coral is kept for the main button and the "unsaved" dot.
    sage: {
        bg: "#556C62",
        bgSoft: "#5A7066",
        surface: "#4E645A",
        surfaceRaised: "#465B51",
        surfaceHigh: "#6A7E74",
        surfaceHover: "#24F6F0E8",
        border: "#74877E",
        borderStrong: "#8C9B94",
        borderSoft: "#6D8077",
        text: "#F6F0E8",
        textSecondary: "#EFE9EC",
        textMuted: "#EBE4EA",
        textFaint: "#DAD3DB",
        inverseText: "#34463E",

        accent: "#F6F1EB",
        accentBright: "#F6F0E8",
        accentDeep: "#F6F1EB",
        accentSoft: "#64786E",
        primary: "#ECAA94",
        primaryBright: "#F6C7B4",
        picked: "#E6B35C",
        pickedBright: "#F4C978",
        textInactive: "#C8D3CD",

        danger: "#F4BFBB",
        success: "#BCD4C4",
        info: "#A0CEDE",
        axisX: "#FFB3C1",
        axisY: "#CDE58C",
        axisZ: "#A6DCF5",

        barFill: "#556C62",
        barLine: "transparent",
        statusFill: "#556C62",
        headerFill: "#F6F1EB",
        headerHover: "#1A485C53",
        headerChip: "transparent",
        headerInk: "#485C53",
        buttonFill: "#17F6F0E8",
        trackFill: "#465B51",
        chosenBorder: 1,
        rowActive: "#64786E",
        rowSelected: "#14F6F0E8",
        toolFill: "#F6F1EB",
        toolInk: "#485C53",
        toolRing: 1.5,
        tooltipBg: "#26332D",
        hairline: "#F6F0E8",
        hairlineGain: 2.4,

        stageDefault: "#556C62",
        plainStage: true,
        grid: { minor: [0.15, 0.22, 0.19, 0.8], major: [0.21, 0.29, 0.25, 0.95] },
        hudFill: "#465B51",
        scrim: "#26332D",
        handleRim: "#26332D",
        wireIdle: "#D9CCD7",
        wireMode: "#D9CCD7",
        wireEdit: "#F6F1EB",
        bone: "#E4CFA0",
        joint: "#E4CFA0",
        checkLight: "#5A7066",
        checkDark: "#4A6056",

        cards: true,
        cardRadius: 20,
        margin: 10,
        gap: 8,
        rowInset: 6,
        rowRadius: 8,
        roundControls: true,
        corners: [[4, 6], [7, 8], [10, 14], [99, 20]]
    }
}

// What Whack changes in the table of the same name: its own purple instead of
// the gold.
var whack = {
    mimic: {
        accent: "#B598FF",
        accentBright: "#D7C4FF",
        accentDeep: "#916ADF",
        accentSoft: "#372C54",
        primary: "#B598FF",
        primaryBright: "#D7C4FF",
        picked: "#B598FF",
        pickedBright: "#D7C4FF",
        rowActive: "#17B598FF",
        rowSelected: "#0EB598FF",
        toolFill: "#372C54",
        toolInk: "#D7C4FF"
    }
}

// An unknown name falls back to the default theme.
function tableFor(name, forWhack) {
    var known = table[name] ? name : "mimic"
    return forWhack ? Object.assign({}, table[known], whack[known]) : table[known]
}
