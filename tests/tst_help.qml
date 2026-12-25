import QtQuick
import QtTest 6.0
import "../qml/ui"
import "../qml/js/shortcuts.js" as Shortcuts

Item {
    width: 800
    height: 600

    QtObject {
        id: fakeIo
        property string lastError: ""
        function readText(url) { return "TEST LICENSE TEXT" }
    }

    HelpDialog {
        id: dialog
        fileIo: fakeIo
    }

    BrandMark {
        id: brandMark
        width: 44
        height: 44
        visible: false
    }

    BrandLogo {
        id: brandLogo
        width: 190
        height: 52
        visible: false
    }

    TestCase {
        name: "HelpDialog"
        when: windowShown

        function test_shortcutsPerApp() {
            function inputs(whack) {
                var groups = Shortcuts.sections(whack)
                var result = []
                for (var group of groups) {
                    verify(group.title.length > 0 && group.rows.length > 0)
                    for (var row of group.rows) {
                        verify(row[0].length > 0 && row[1].length > 0)
                        result.push(row[1])
                    }
                }
                return result
            }
            var mimic = inputs(false)
            var whack = inputs(true)
            for (var key of ["Ctrl + S", "Q / W / E / R", "F / A"])
                verify(mimic.includes(key) && whack.includes(key))
            verify(mimic.includes("F8") && !whack.includes("F8"))
            verify(whack.includes("S") && !mimic.includes("S"))
        }

        function test_shortcutStripesAndScroll() {
            dialog.showMode("shortcuts")
            dialog.open()
            tryCompare(dialog, "opened", true)
            var list = findChild(dialog.contentItem, "shortcutList")
            var first = findChild(list, "shortcutRow-0-0")
            var second = findChild(list, "shortcutRow-0-1")
            var third = findChild(list, "shortcutRow-0-2")
            verify(first.color !== second.color)
            compare(first.color, third.color)
            compare(second.y, first.y + first.height)
            verify(list.contentHeight > list.height)
            list.contentY = 120
            dialog.close()
            dialog.open()
            tryCompare(list, "contentY", 0)
            dialog.close()
        }

        function test_licensePageLoads() {
            dialog.mode = "about"
            dialog.showMode("license")
            compare(dialog.mode, "license")
            compare(dialog.noticesText, "TEST LICENSE TEXT")
        }

        function test_missingFileIoFallsBack() {
            dialog.fileIo = null
            dialog.showMode("license")
            verify(dialog.noticesText.length > 0)
            dialog.fileIo = fakeIo
        }

        function test_aboutAndLicenseNavigation() {
            dialog.showMode("about")
            compare(dialog.mode, "about")
            dialog.showMode("license")
            compare(dialog.mode, "license")
            compare(dialog.noticesText, "TEST LICENSE TEXT")
        }

        function test_brandAssetsLoad() {
            tryVerify(function() { return brandMark.children[0].status === Image.Ready })
            tryVerify(function() { return brandLogo.children[0].status === Image.Ready })
        }
    }
}
