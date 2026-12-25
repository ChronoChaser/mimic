import QtQuick
import QtQuick.Controls
import "../js/theme.js" as Ui

Popup {
    id: popup
    property string text: ""
    property Item target: null
    property string side: "bottom"

    parent: target
    modal: false
    focus: false
    dim: false
    padding: 7
    closePolicy: Popup.NoAutoClose
    x: {
        if (!target)
            return 0
        if (side === "right")
            return target.width + 9
        if (side === "left")
            return -width - 9
        return Math.round((target.width - width) / 2)
    }
    y: {
        if (!target)
            return 0
        if (side === "right" || side === "left")
            return Math.round((target.height - height) / 2)
        if (side === "top")
            return -height - 8
        return target.height + 8
    }
    width: Math.max(34, label.implicitWidth + 16)
    height: Math.max(25, label.implicitHeight + 12)

    background: Rectangle {
        color: Ui.tooltipBg
        radius: 5
        border.width: 1
        border.color: Ui.borderStrong
        Rectangle {
            width: 8
            height: 8
            rotation: 45
            color: Ui.tooltipBg
            border.width: 1
            border.color: Ui.borderStrong
            x: popup.side === "right" ? -4 : popup.side === "left" ? parent.width - 4
                                                                   : Math.round((parent.width - 8) / 2)
            y: popup.side === "top" ? parent.height - 4
               : popup.side === "bottom" ? -4 : Math.round((parent.height - 8) / 2)
            z: -1
        }
    }

    contentItem: Text {
        id: label
        text: popup.text
        color: Ui.text
        font.family: Ui.fontFamily
        font.pixelSize: Ui.bodySize
        font.letterSpacing: 0.1
        wrapMode: Text.NoWrap
    }

    onOpened: autoClose.restart()
    onClosed: autoClose.stop()

    Timer {
        id: autoClose
        interval: 2400
        onTriggered: popup.close()
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 90 }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 70 }
    }
}
