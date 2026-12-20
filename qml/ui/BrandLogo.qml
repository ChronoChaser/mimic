import QtQuick

// Horizontal Mimic wordmark for the dark application chrome.
Item {
    id: logo
    implicitWidth: 158
    implicitHeight: 43

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/branding/logo-on-dark.png")
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }
}
