import QtQuick
import "../../ui"
import "../../theme"

Column {
    id: root
    property var editor: null
    property int rev: editor ? editor.dataRevision : 0

    width: parent ? parent.width : 278
    x: 0
    spacing: 10

    SectionHeader {
        width: parent.width
        title: qsTr("着色")
        hint: qsTr("实时视口")
        line: true
    }

    SegmentedControl {
        width: parent.width
        model: [
            { label: qsTr("材质") },
            { label: qsTr("实体") },
            { label: qsTr("线框") }
        ]
        currentIndex: root.editor ? (root.editor.shadingMode === "material" ? 0
                                    : root.editor.shadingMode === "solid" ? 1 : 2) : 0
        onActivated: function(index) {
            root.editor.shadingMode = index === 0 ? "material" : index === 1 ? "solid" : "wireframe"
        }
    }

    SectionHeader {
        width: parent.width
        title: qsTr("环境")
        line: true
    }

    Item {
        width: parent.width
        height: 30
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("背景颜色")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: Ui.captionSize
        }
        ColorField {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 148
            value: Ui.stage(root.editor ? root.editor.backgroundColor : "#15191F")
            onColorEdited: function(edited) {
                // Confirming the theme's own backdrop is not a choice for the scene.
                if (!Qt.colorEqual(edited, value))
                    root.editor.backgroundColor = edited
            }
        }
    }

    SliderField {
        width: parent.width
        label: qsTr("曝光")
        value: root.editor ? root.editor.exposure : 1
        from: 0.25
        to: 2
        valueText: "×" + (root.editor ? root.editor.exposure.toFixed(3) : "1.00")
        onEdited: function(value) { root.editor.exposure = value }
    }

    SliderField {
        width: parent.width
        label: qsTr("主光强度")
        value: root.editor ? root.editor.keyLightIntensity : 1.25
        from: 0
        to: 2.5
        valueText: (root.editor ? root.editor.keyLightIntensity.toFixed(3) : "1.25")
        onEdited: function(value) { root.editor.keyLightIntensity = value }
    }

    SliderField {
        width: parent.width
        label: qsTr("相机视野")
        value: root.editor ? root.editor.cameraFov : 38
        from: 18
        to: 85
        valueText: Math.round(root.editor ? root.editor.cameraFov : 38) + "°"
        onEdited: function(value) { root.editor.cameraFov = value }
    }

    ToggleSwitch {
        width: parent.width
        label: qsTr("阴影")
        checked: root.editor ? root.editor.shadows : true
        onToggled: function(value) { root.editor.shadows = value }
    }
    ToggleSwitch {
        width: parent.width
        label: qsTr("环境光遮蔽")
        checked: root.editor ? root.editor.ambientOcclusion : true
        onToggled: function(value) { root.editor.ambientOcclusion = value }
    }

    SectionHeader {
        width: parent.width
        title: qsTr("视口辅助")
        line: true
    }

    ToggleSwitch {
        width: parent.width
        label: qsTr("地面网格")
        checked: root.editor ? root.editor.showGrid : true
        onToggled: function(value) { root.editor.showGrid = value }
    }
    ToggleSwitch {
        width: parent.width
        label: qsTr("显示骨架")
        checked: root.editor ? root.editor.showSkeleton : true
        onToggled: function(value) { root.editor.showSkeleton = value }
    }
    ToggleSwitch {
        width: parent.width
        label: qsTr("线框叠加")
        checked: root.editor ? root.editor.wireframeOverlay : false
        onToggled: function(value) { root.editor.wireframeOverlay = value }
    }

    Row {
        width: parent.width
        spacing: 6
        FlatButton {
            text: qsTr("聚焦选中")
            icon: "focus"
            compact: true
            onClicked: root.editor.frameSelection()
        }
        FlatButton {
            text: qsTr("显示全部")
            icon: "frame"
            compact: true
            onClicked: root.editor.frameAll()
        }
    }

    SectionHeader {
        width: parent.width
        title: qsTr("相机")
        hint: qsTr("F 聚焦")
        line: true
    }

    Grid {
        width: parent.width
        columns: 3
        rowSpacing: 6
        columnSpacing: 6
        Repeater {
            model: [
                { label: qsTr("透视"), preset: "persp" },
                { label: qsTr("前"), preset: "front" },
                { label: qsTr("后"), preset: "back" },
                { label: qsTr("左"), preset: "left" },
                { label: qsTr("右"), preset: "right" },
                { label: qsTr("顶"), preset: "top" },
                { label: qsTr("底"), preset: "bottom" }
            ]
            delegate: Rectangle {
                width: Math.floor((root.width - 12) / 3)
                height: 28
                radius: Ui.corner(5)
                color: cameraHover.hovered ? Ui.surfaceHover : Ui.bgSoft
                border.width: 1
                border.color: Ui.borderSoft
                HoverHandler { id: cameraHover }
                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: Ui.textSecondary
                    font.family: Ui.fontFamily
                    font.pixelSize: Ui.captionSize
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.editor.setCameraPreset(modelData.preset)
                }
            }
        }
    }

    FlatButton {
        width: parent.width
        text: qsTr("重置渲染设置")
        icon: "reset"
        compact: true
        onClicked: {
            if (!root.editor)
                return
            root.editor.backgroundColor = "#15191F"
            root.editor.exposure = 1.0
            root.editor.keyLightIntensity = 1.25
            root.editor.cameraFov = 38
            root.editor.shadows = true
            root.editor.ambientOcclusion = true
            root.editor.showGrid = true
            root.editor.showSkeleton = true
            root.editor.wireframeOverlay = true
            root.editor.shadingMode = "material"
        }
    }

    Item { width: 1; height: 4 }
}
