import QtQuick
import QtTest 6.0
import "../qml/ui"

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
