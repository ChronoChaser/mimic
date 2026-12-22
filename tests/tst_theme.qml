import QtQuick
import QtTest 6.0
import "../qml/theme"
import "../qml/theme/themes.js" as Themes
import "../qml/ui"

Item {
    id: host
    width: 800
    height: 600
    // Bound like any control, so it shows whether a switch reaches the UI.
    property color bound: Ui.surface

    SettingsDialog {
        id: dialog
        parent: host
        mode: "preferences"
    }

    SignalSpy {
        id: themeSpy
        target: dialog
        signalName: "themeRequested"
    }

    TestCase {
        name: "MimicTheme"
        when: windowShown

        function cleanup() {
            dialog.close()
            Ui.name = "mimic"
        }

        function find(item, test) {
            if (test(item))
                return item
            for (var i = 0; i < item.children.length; ++i) {
                var hit = find(item.children[i], test)
                if (hit)
                    return hit
            }
            return null
        }

        function test_tablesMatch() {
            var keys = Object.keys(Themes.table.mimic)
            for (var name of Object.keys(Themes.table)) {
                var table = Themes.table[name]
                compare(Object.keys(table), keys, name)
                Ui.name = name
                for (var key of keys) {
                    compare(typeof table[key], typeof Themes.table.mimic[key], name + "." + key)
                    compare(Ui[key], table[key], name + "." + key)
                    if (typeof table[key] === "string" && table[key] !== "" && table[key] !== "transparent")
                        verify(/^#([0-9A-F]{2})?[0-9A-F]{6}$/.test(table[key]), name + "." + key)
                }
            }
        }

        // The default theme must leave every number and colour in the components alone.
        function test_defaultIsUntouched() {
            compare(Ui.name, "mimic")
            for (var px = 1; px <= 16; ++px) {
                compare(Ui.corner(px), px)
                compare(Ui.pill(px), px)
            }
            compare(Ui.hairlineAt(0.07), Ui.alpha("#FFFFFF", 0.07))
            compare(Ui.onHeader(Ui.text), Ui.text)
            compare(Ui.stage("#15191F"), "#15191F")
            compare([Ui.cards, Ui.margin, Ui.gap, Ui.rowInset], [false, 0, 0, 0])
            compare(Ui.inactive(Ui.textFaint), Ui.textFaint)
            compare([Ui.primary, Ui.picked, Ui.pickedBright], [Ui.accent, Ui.accent, Ui.accentBright])
        }

        function test_switchReachesBindings() {
            var before = String(host.bound)
            Ui.name = "sage"
            verify(!Qt.colorEqual(host.bound, before))
            verify(Qt.colorEqual(host.bound, Themes.table.sage.surface))
            Ui.name = "mimic"
            verify(Qt.colorEqual(host.bound, before))
            Ui.name = "no such theme"
            verify(Qt.colorEqual(host.bound, before))
        }

        function test_defaultBackgroundFollowsTheme() {
            Ui.name = "sage"
            verify(Qt.colorEqual(Ui.stage(Qt.color("#15191F")), Ui.bg))
            verify(Qt.colorEqual(Ui.stage(Qt.color("#182238")), "#182238"))
        }

        function test_preferencesOfferThemes() {
            dialog.open()
            tryCompare(dialog, "opened", true)
            var choice = find(dialog.contentItem, function(item) {
                return item.segmentHeight !== undefined
            })
            verify(choice)
            tryVerify(function() { return dialog.height > 200 }) // laid out
            compare(dialog.themes.map(function(theme) { return theme.name }).sort(),
                    Object.keys(Themes.table).sort())
            compare(choice.model.length, dialog.themes.length)
            compare(choice.currentIndex, 0)
            themeSpy.clear()
            mouseClick(choice, choice.width - 12, choice.height / 2)
            compare(themeSpy.count, 1)
            compare(themeSpy.signalArguments[0][0], "sage")
            Ui.name = "sage"
            compare(choice.currentIndex, 1)
        }
    }
}
