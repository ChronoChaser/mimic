import QtQuick

// Standalone chest mark from the Mimic brand kit. Loading it relative to this
// component keeps both Qt resource builds and source/QML test runs working.
Item {
    id: mark
    property real size: 28
    implicitWidth: size
    implicitHeight: size

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/branding/chest-mark.png")
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }
}
