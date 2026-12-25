import QtQuick
import "../js/theme.js" as Ui

Item {
    id: mark
    property real size: 28
    implicitWidth: size
    implicitHeight: size

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl(Ui.whack ? "../../assets/branding/whack/spellbook-mark.png"
                                        : "../../assets/branding/chest-mark.png")
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }
}
