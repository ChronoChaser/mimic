import QtQuick
import QtQuick.Dialogs
import "../../ui"
import "../../js/theme.js" as Ui
import "../../js/materials.js" as Materials

Column {
    id: root
    property var editor: null
    property var fileIo: null
    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property var mat: {
        rev
        return obj ? obj.material : null
    }
    readonly property bool editable: obj && !obj.locked
    readonly property color color: { rev; return mat ? mat.color : "#C48D68" }
    readonly property real roughness: { rev; return mat ? mat.roughness : 0.5 }
    readonly property real metalness: { rev; return mat ? mat.metalness : 0.0 }
    readonly property real materialOpacity: { rev; return mat ? mat.opacity : 1.0 }
    readonly property real emissive: { rev; return mat ? (mat.emissive || 0) : 0.0 }
    readonly property color emissiveColor: { rev; return mat ? (mat.emissiveColor || "#000000")
                                                             : "#000000" }
    readonly property string presetName: {
        rev
        return editor && obj ? editor.materialPresetName(obj) : ""
    }
    readonly property string textureUrl: {
        rev
        return mat ? (mat.texture || "") : ""
    }
    readonly property string textureName: {
        if (textureUrl === "")
            return qsTr("无贴图")
        var name = textureUrl.split("/").pop()
        try { return decodeURIComponent(name) } catch (error) { return name }
    }

    // The inspector is a fixed 306 px side panel; content column is 278 px.
    width: 278
    x: 0
    spacing: 10

    function setField(field, value) {
        if (!obj || !editable)
            return
        var patch = {}
        patch[field] = value
        patch.preset = ""
        editor.setObjectMaterial(obj.id, patch)
    }

    function beginEdit() {
        if (editor)
            editor.beginUserEdit(qsTr("调整材质"))
    }

    function finishEdit() {
        if (editor)
            editor.endUserEdit()
    }

    function applyToSelected() {
        if (!editor || !obj)
            return
        editor.applyMaterialToSelected({
            color: String(root.color),
            roughness: root.roughness,
            metalness: root.metalness,
            opacity: root.materialOpacity,
            emissive: root.emissive,
            emissiveColor: String(root.emissiveColor),
            preset: root.mat ? root.mat.preset || "" : ""
        })
    }

    Rectangle {
        visible: !root.obj
        width: parent.width
        height: 112
        radius: 8
        color: Ui.bgSoft
        border.width: 1
        border.color: Ui.borderSoft
        Column {
            anchors.centerIn: parent
            spacing: 7
            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "material"; size: 22; color: Ui.textFaint }
            Text {
                text: qsTr("选择一个对象以编辑材质")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: 11
            }
        }
    }

    SectionHeader {
        visible: !!root.obj
        width: parent.width
        title: qsTr("材质")
        hint: root.obj ? (root.presetName !== "" ? root.presetName : qsTr("自定义")) : ""
        line: true
    }

    Item {
        visible: !!root.obj
        width: parent.width
        height: 30
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("基础色")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 10
        }
        ColorField {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 158
            value: root.color
            enabled: root.editable
            onColorEdited: function(value) {
                root.setField("color", String(value))
            }
        }
    }

    SectionHeader {
        visible: !!root.obj
        width: parent.width
        title: qsTr("预设")
    }

    Grid {
        visible: !!root.obj
        width: parent.width
        columns: 2
        rowSpacing: 5
        columnSpacing: 6
        Repeater {
            model: Materials.PRESETS
            delegate: Rectangle {
                width: Math.floor((root.width - 6) / 2)
                height: 30
                radius: 5
                color: presetHover.hovered ? Ui.surfaceHover : Ui.bgSoft
                border.width: 1
                border.color: root.mat && root.mat.preset === modelData.id
                              ? Ui.alpha(Ui.accent, 0.45) : Ui.borderSoft
                HoverHandler { id: presetHover }
                Rectangle {
                    x: 7
                    width: 16
                    height: 16
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: modelData.color
                    border.width: 1
                    border.color: Ui.alpha("#FFFFFF", 0.16)
                }
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 30
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.name
                    color: root.mat && root.mat.preset === modelData.id ? Ui.text : Ui.textSecondary
                    font.family: Ui.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.editable
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.editor.setObjectMaterial(root.obj.id,
                                                             Materials.fromPreset(modelData.id))
                }
            }
        }
    }

    Item { width: 1; height: 3 }

    SectionHeader {
        visible: !!root.obj
        width: parent.width
        title: qsTr("图像贴图")
        hint: root.textureName
        line: true
    }

    Item {
        visible: !!root.obj
        width: parent.width
        height: 30
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("基础色贴图")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 10
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            FlatButton {
                text: qsTr("选择…")
                compact: true
                enabled: root.editable
                onClicked: textureDialog.open()
            }
            FlatButton {
                text: qsTr("清除")
                compact: true
                enabled: root.editable && root.textureUrl !== ""
                onClicked: root.setField("texture", "")
            }
        }
    }

    Text {
        visible: !!root.obj
        width: parent.width
        text: qsTr("支持 BMP、JPG、PNG、PSD、TGA、TIFF、WebP 等 Qt 图像格式。")
        color: Ui.textFaint
        font.family: Ui.fontFamily
        font.pixelSize: 9
        wrapMode: Text.WordWrap
    }

    SliderField {
        visible: !!root.obj
        width: parent.width
        label: qsTr("粗糙度")
        value: root.roughness
        valueText: root.roughness.toFixed(3)
        enabled: root.editable
        onEditStarted: root.beginEdit()
        onEdited: function(value) { root.setField("roughness", value) }
        onEditFinished: root.finishEdit()
    }
    SliderField {
        visible: !!root.obj
        width: parent.width
        label: qsTr("金属度")
        value: root.metalness
        valueText: root.metalness.toFixed(3)
        enabled: root.editable
        onEditStarted: root.beginEdit()
        onEdited: function(value) { root.setField("metalness", value) }
        onEditFinished: root.finishEdit()
    }
    SliderField {
        visible: !!root.obj
        width: parent.width
        label: qsTr("不透明度")
        value: root.materialOpacity
        from: 0.02
        to: 1
        valueText: Math.round(root.materialOpacity * 100) + "%"
        enabled: root.editable
        onEditStarted: root.beginEdit()
        onEdited: function(value) { root.setField("opacity", value) }
        onEditFinished: root.finishEdit()
    }

    SectionHeader {
        visible: !!root.obj
        width: parent.width
        title: qsTr("自发光")
        hint: root.emissive > 0 ? root.emissive.toFixed(2) : qsTr("关闭")
        line: true
    }

    SliderField {
        visible: !!root.obj
        width: parent.width
        label: qsTr("强度")
        value: root.emissive
        from: 0
        to: 2
        valueText: root.emissive.toFixed(3)
        enabled: root.editable
        onEditStarted: root.beginEdit()
        onEdited: function(value) { root.setField("emissive", value) }
        onEditFinished: root.finishEdit()
    }

    Item {
        visible: !!root.obj && root.emissive > 0.01
        width: parent.width
        height: 28
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("发光颜色")
            color: Ui.textMuted
            font.family: Ui.fontFamily
            font.pixelSize: 10
        }
        ColorField {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 148
            value: root.emissiveColor
            enabled: root.editable
            onColorEdited: function(value) {
                root.setField("emissiveColor", String(value))
            }
        }
    }

    Item { width: 1; height: 3 }

    FlatButton {
        visible: !!root.obj
        width: parent.width
        text: qsTr("应用到选中对象")
        icon: "material"
        compact: true
        enabled: root.editable && root.editor && root.editor.selectedObjectIds.length > 0
        onClicked: root.applyToSelected()
    }

    Item { width: 1; height: 4 }

    FileDialog {
        id: textureDialog
        title: qsTr("选择基础色贴图")
        fileMode: FileDialog.OpenFile
        nameFilters: [
            qsTr("图像文件 (*.bmp *.jpg *.jpeg *.png *.psd *.tga *.tif *.tiff *.webp)"),
            qsTr("BMP 图像 (*.bmp)"),
            qsTr("JPEG 图像 (*.jpg *.jpeg)"),
            qsTr("PNG 图像 (*.png)"),
            qsTr("Photoshop 图像 (*.psd)"),
            qsTr("所有文件 (*)")
        ]
        onAccepted: {
            if (root.fileIo) {
                var info = root.fileIo.imageInfo(selectedFile)
                if (!info || info.valid !== true) {
                    if (root.editor)
                        root.editor.notify(root.fileIo.lastError, "error")
                    return
                }
            }
            root.setField("texture", selectedFile.toString())
        }
    }
}
