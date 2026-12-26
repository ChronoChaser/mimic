import QtQuick
import "../ui"
import "../theme"

Item {
    id: root
    property var editor: null
    property var fileIo: null
    property bool pinned: false
    property int tab: 0
    property var tabLabels: [qsTr("对象"), qsTr("建模"), qsTr("材质"), qsTr("骨骼"), qsTr("渲染"), qsTr("注记")]
    property string panelId: "inspector"
    property bool floating: false
    signal uvEditRequested()
    signal panelDragStarted(string panelId, real globalX, real globalY)
    signal panelDragMoved(string panelId, real globalX, real globalY)
    signal panelDragFinished(string panelId, real globalX, real globalY)
    signal panelToggleRequested(string panelId)
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    Rectangle {
        anchors.fill: parent
        color: Ui.surface
        radius: Ui.cardRadius
        border.width: Ui.cards ? 1 : 0
        border.color: Ui.borderSoft
        Rectangle {
            visible: !Ui.cards
            width: 1
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: Ui.borderSoft
        }
    }

    Item {
        id: header
        width: parent.width
        height: 43
        Rectangle {
            anchors.fill: parent
            anchors.margins: Ui.rowInset
            radius: Ui.pill(6)
            color: Ui.headerFill
        }
        PanelDockHandle {
            x: 2 + Ui.rowInset
            y: 0
            floating: root.floating
            onDragStarted: function(gx, gy) { root.panelDragStarted(root.panelId, gx, gy) }
            onDragMoved: function(gx, gy) { root.panelDragMoved(root.panelId, gx, gy) }
            onDragFinished: function(gx, gy) { root.panelDragFinished(root.panelId, gx, gy) }
            onDoubleClicked: root.panelToggleRequested(root.panelId)
        }
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 24 + Ui.rowInset
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("属性")
            color: Ui.onHeader(Ui.text)
            font.family: Ui.fontFamily
            font.pixelSize: Ui.headingSize
            font.weight: Ui.headingWeight
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            icon: root.floating ? "minimize" : "maximize"
            onHeader: true
            tooltip: root.floating ? qsTr("停靠面板") : qsTr("浮动面板")
            buttonSize: 24
            iconSize: 12
            onClicked: root.panelToggleRequested(root.panelId)
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 39
            anchors.verticalCenter: parent.verticalCenter
            icon: root.pinned ? "lock" : "unlock"
            onHeader: true
            active: root.pinned
            buttonSize: 24
            iconSize: 13
            tooltip: root.pinned ? qsTr("恢复自动切页") : qsTr("固定当前页")
            onClicked: root.pinned = !root.pinned
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 69
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            width: modeChip.implicitWidth + 14
            radius: Ui.corner(5)
            color: Ui.headerChip
            Row {
                id: modeChip
                anchors.centerIn: parent
                spacing: 4
                Rectangle {
                    width: 5
                    height: 5
                    radius: 2.5
                    anchors.verticalCenter: parent.verticalCenter
                    color: Ui.onHeader(root.editor && root.editor.selectionMode === "bone" ? Ui.accent
                           : root.editor && (root.editor.selectionMode === "vertex"
                                             || root.editor.selectionMode === "edge"
                                             || root.editor.selectionMode === "face") ? Ui.info
                           : Ui.textFaint)
                }
                Text {
                    text: root.editor && root.editor.activeAnnotationId ? qsTr("注记")
                          : root.editor && root.editor.selectionMode === "bone" ? qsTr("骨骼")
                          : root.editor && root.editor.selectionMode === "vertex" ? qsTr("顶点")
                          : root.editor && root.editor.selectionMode === "edge" ? qsTr("边")
                          : root.editor && root.editor.selectionMode === "face" ? qsTr("面")
                          : qsTr("对象")
                    color: Ui.onHeader(Ui.textMuted)
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.captionSize
                }
            }
        }
    }

    Rectangle {
        id: tabBar
        anchors.top: parent.top
        anchors.topMargin: 43
        width: parent.width
        height: 37
        color: Ui.cards ? "transparent" : Ui.surface

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Ui.barLine
        }

        Row {
            id: tabRow
            anchors.fill: parent
            anchors.leftMargin: Ui.rowInset
            anchors.rightMargin: Ui.rowInset
            Repeater {
                model: root.tabLabels
                delegate: Item {
                    width: tabRow.width / root.tabLabels.length
                    height: tabBar.height
                    Rectangle {
                        visible: Ui.cards && root.tab === index
                        anchors.centerIn: parent
                        width: parent.width - 4
                        height: 26
                        radius: 13
                        color: Ui.accentSoft
                    }
                    Rectangle {
                        visible: !Ui.cards && root.tab === index
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(28, parent.width - 20)
                        height: 2
                        radius: 1
                        color: Ui.accent
                    }
                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: root.tab === index ? Ui.text : Ui.textMuted
                        font.family: Ui.fontFamily
                        font.pixelSize: Ui.bodySize
                        font.weight: root.tab === index ? Ui.actionWeight : Ui.bodyWeight
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.tab = index
                    }
                }
            }
        }
    }

    Flickable {
        id: flick
        anchors.top: tabBar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Ui.cards ? 1 : 0
        clip: true
        contentWidth: width
        contentHeight: pageLoader.height + 28
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Loader {
            id: pageLoader
            property var editor: root.editor
            property var fileIo: root.fileIo
            x: 14
            y: 14
            width: flick.width - 28
            height: item ? item.implicitHeight : 0
            source: root.tab === 0 ? Qt.resolvedUrl("inspector/ObjectPage.qml")
                    : root.tab === 1 ? Qt.resolvedUrl("inspector/ModelingPage.qml")
                    : root.tab === 2 ? Qt.resolvedUrl("inspector/MaterialPage.qml")
                    : root.tab === 3 ? Qt.resolvedUrl("inspector/BonePage.qml")
                    : root.tab === 5 ? Qt.resolvedUrl("inspector/AnnotationPage.qml")
                    : Qt.resolvedUrl("inspector/RenderPage.qml")
            onEditorChanged: if (item) item.editor = editor
            onFileIoChanged: if (root.tab === 2 && item) item.fileIo = root.fileIo
            onLoaded: {
                item.editor = editor
                if (root.tab === 5) {
                    item.reveal.connect(function(top, bottom) {
                        if (top < flick.contentY) flick.contentY = top
                        else if (bottom + 28 > flick.contentY + flick.height)
                            flick.contentY = bottom + 28 - flick.height
                    })
                    Qt.callLater(item.follow)
                }
                if (root.tab === 2) {
                    item.fileIo = root.fileIo
                    item.availableHeight = Qt.binding(function() {
                        return Math.max(0, flick.height - 2 * pageLoader.y)
                    })
                    if (item.uvEditRequested)
                        item.uvEditRequested.connect(root.uvEditRequested)
                }
            }
        }

        Rectangle {
            visible: flick.contentHeight > flick.height + 2
            anchors.right: parent.right
            anchors.rightMargin: 4
            y: Math.max(0, Math.min(flick.height - height,
                   flick.visibleArea.yPosition * flick.height))
            width: 3
            height: Math.max(28, flick.visibleArea.heightRatio * flick.height)
            radius: 1.5
            color: Ui.alpha(Ui.text, 0.12)
            z: 20
        }
    }

    onTabChanged: flick.contentY = 0



    Connections {
        target: root.editor
        enabled: root.editor !== null && !root.pinned
        function onSelectionModeChanged() {
            var mode = root.editor.selectionMode
            if (mode === "bone" && root.tab !== 3)
                root.tab = 3
            else if ((mode === "vertex" || mode === "edge" || mode === "face")
                     && root.tab !== 1)
                root.tab = 1
            else if (mode === "object" && (root.tab === 1 || root.tab === 3))
                root.tab = 0
        }
        function onActiveBoneIdChanged() {
            if (root.editor.selectionMode === "bone" && root.tab !== 3)
                root.tab = 3
        }
    }
}
