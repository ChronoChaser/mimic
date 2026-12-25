import QtQuick
import "../js/theme.js" as Ui

Item {
    id: logo
    implicitWidth: 158
    implicitHeight: 43

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl(Ui.whack ? "../../assets/branding/whack/logo-on-dark.png"
                                        : "../../assets/branding/logo-on-dark.png")
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }
}
