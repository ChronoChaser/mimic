import QtQuick
import QtQuick.Dialogs
import QtQuick.Controls
import "../../ui"
import "../../js/theme.js" as Ui
import "../../js/materials.js" as Materials

Column {
    id: root
    property var editor: null
    property var fileIo: null
    property real availableHeight: 0
    property int rev: editor ? editor.dataRevision + editor.selectionRevision : 0
    signal uvEditRequested()
    readonly property var obj: editor ? editor.activeObjectData : null
    readonly property var mat: {
        rev
        if (!editor || !editor.activeMaterialId)
            return null
        return editor.materialById[editor.activeMaterialId] || null
    }
    readonly property bool editable: !!mat
    readonly property int usageCount: {
        rev
        return mat && editor ? editor.materialUsageCount(mat.id) : 0
    }
    readonly property int selectedCount: editor ? editor.selectedObjectIds.length : 0
    readonly property color color: { rev; return mat ? mat.color : "#C48D68" }
    readonly property bool toon: { rev; return !!mat && mat.shader === "toon" }
    readonly property real roughness: { rev; return mat ? mat.roughness : 0.5 }
    readonly property real metalness: { rev; return mat ? mat.metalness : 0.0 }
    readonly property real materialOpacity: { rev; return mat ? mat.opacity : 1.0 }
    readonly property real emissive: { rev; return mat ? (mat.emissive || 0) : 0.0 }
    readonly property color emissiveColor: { rev; return mat ? (mat.emissiveColor || "#000000")
                                                             : "#000000" }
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

    width: parent ? parent.width : 278
    x: 0
    spacing: 8

    function setField(field, value) {
        if (!mat || !editor)
            return
        var patch = {}
        patch[field] = value
        editor.setMaterial(mat.id, patch)
    }

    function beginEdit() {
        if (editor)
            editor.beginUserEdit(qsTr("调整材质"))
    }

    function finishEdit() {
        if (editor)
            editor.endUserEdit()
    }

    SectionHeader {
        id: libraryHeader
        width: parent.width
        title: qsTr("材质库")
        hint: editor ? qsTr("%1 个材质").arg(editor.materials.length) : ""
        line: true
    }

    FlatButton {
        id: createMaterialButton
        width: parent.width
        text: qsTr("创建材质")
        icon: "plus"
        compact: true
        enabled: !!editor
        onClicked: createMaterialMenu.open()
    }

    ListView {
        id: library
        objectName: "materialList"
        width: parent.width
        readonly property int rowHeight: 36
        readonly property int freeHeight: root.availableHeight - libraryHeader.height
                                          - createMaterialButton.height - settings.implicitHeight
                                          - 3 * root.spacing
        readonly property int rows: Math.max(5, Math.min(count,
            Math.floor((freeHeight + spacing) / (rowHeight + spacing))))
        height: rows * (rowHeight + spacing) - spacing
        spacing: 3
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.editor ? root.editor.materials.length : 0
        readonly property int activeRow: root.mat ? root.editor.materials.indexOf(root.mat) : -1
        function follow() {
            if (activeRow >= 0 && activeRow < count)
                positionViewAtIndex(activeRow, ListView.Contain)
        }
        onActiveRowChanged: Qt.callLater(follow)
        onCountChanged: Qt.callLater(follow)
        onRowsChanged: Qt.callLater(follow)
        currentIndex: activeRow
        highlightMoveDuration: 0
        Rectangle {
            parent: library
            anchors.fill: parent
            z: -1
            radius: 6
            color: Ui.bg
            border.color: Ui.borderSoft
        }
        ScrollBar.vertical: ScrollBar {
            policy: library.count > library.rows ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            width: 10
        }

        Drag.mimeData: ({ "application/x-mimic-material": dragUuid })
        Drag.supportedActions: Qt.CopyAction
        Drag.dragType: Drag.Automatic
        Drag.onDragFinished: {
            Drag.active = false
            if (root.editor) root.editor.endMaterialDrag()
        }
        property string dragUuid: ""

        delegate: Rectangle {
            required property int index
            readonly property var modelData: root.editor.materials[index]
            width: library.width - (library.count > library.rows ? 12 : 0)
            height: library.rowHeight
            radius: 6
            color: root.editor && root.editor.activeMaterialId === modelData.id
                   ? Ui.accentSoft : (materialHover.hovered ? Ui.surfaceHover : Ui.bgSoft)
            border.width: 1
            border.color: root.editor && root.editor.activeMaterialId === modelData.id
                          ? Ui.alpha(Ui.accent, 0.40) : Ui.borderSoft
            HoverHandler { id: materialHover }
            Rectangle {
                x: 8
                width: 16
                height: 16
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: modelData.color
                border.width: 1
                border.color: Ui.alpha("#FFFFFF", 0.18)
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 32
                anchors.right: usageLabel.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.name
                color: root.editor && root.editor.activeMaterialId === modelData.id
                       ? Ui.text : Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: Ui.bodySize
                elide: Text.ElideRight
            }
            Text {
                id: usageLabel
                anchors.right: parent.right
                anchors.rightMargin: 9
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    root.rev
                    return root.editor ? root.editor.materialUsageCount(modelData.id) : 0
                }
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: Ui.captionSize
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.OpenHandCursor
                preventStealing: true
                property point start
                property bool dragged: false
                onPressed: function(mouse) {
                    start = Qt.point(mouse.x, mouse.y)
                    dragged = false
                }
                onPositionChanged: function(mouse) {
                    if (!pressed || dragged || Math.hypot(mouse.x-start.x, mouse.y-start.y)
                            < Qt.styleHints.startDragDistance)
                        return
                    dragged = true
                    library.dragUuid = modelData.uuid
                    root.editor.dragMaterialId = modelData.id
                    library.Drag.active = true
                }
                onClicked: if (!dragged) root.editor.activeMaterialId = modelData.id
            }
        }
    }

    Column {
        id: settings
        width: parent.width
        spacing: root.spacing

        Item { width: 1; height: 2 }

        SectionHeader {
            visible: !!root.mat
            width: parent.width
            title: qsTr("材质设置")
            hint: root.usageCount > 0 ? qsTr("%1 个对象使用").arg(root.usageCount) : qsTr("未指定")
            line: true
        }

        Item {
            visible: !!root.mat
            width: parent.width
            height: 30
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("名称")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
            }
            TextInputField {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 188
                text: root.mat ? root.mat.name : ""
                enabled: root.editable
                onEdited: function(text) {
                    if (root.mat)
                        root.editor.renameMaterial(root.mat.id, text)
                }
            }
        }

        Item {
            visible: !!root.mat
            width: parent.width
            height: 30
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("基础色")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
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

        SegmentedControl {
            visible: !!root.mat
            width: parent.width
            model: [{label: "PBR"}, {label: qsTr("卡通 Toon")}]
            currentIndex: root.toon ? 1 : 0
            onActivated: function(index) { root.setField("shader", index ? "toon" : "pbr") }
        }

        Row {
            visible: root.toon
            width: parent.width
            Text {
                width: parent.width - 158
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("阴影染色")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
            }
            ColorField {
                width: 158
                value: { root.rev; return root.toon ? root.mat.shadowTint : "#987EAF" }
                onColorEdited: function(value) { root.setField("shadowTint", String(value)) }
            }
        }

        Repeater {
            model: root.toon ? [{key:"threshold", title:qsTr("明暗分界")},
                                {key:"softness", title:qsTr("边界柔和度")},
                                {key:"rim", title:qsTr("轮廓光")}] : []
            delegate: SliderField {
                required property var modelData
                width: root.width
                label: modelData.title
                value: { root.rev; return root.toon ? root.mat[modelData.key] : 0 }
                valueText: value.toFixed(3)
                onEditStarted: root.beginEdit()
                onEdited: function(value) { root.setField(modelData.key, value) }
                onEditFinished: root.finishEdit()
            }
        }

        SliderField {
            visible: !!root.mat && !root.toon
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
            visible: !!root.mat && !root.toon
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
            visible: !!root.mat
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
            visible: !!root.mat
            width: parent.width
            title: qsTr("图像贴图")
            hint: root.textureName
            line: true
        }

        Item {
            visible: !!root.mat
            width: parent.width
            height: 30
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("基础色贴图")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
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

        Rectangle {
            visible: !!root.mat
            width: parent.width
            height: 92
            radius: 6
            color: Ui.bg
            border.width: 1
            border.color: Ui.borderSoft
            clip: true
            Image {
                anchors.fill: parent
                anchors.margins: 4
                source: root.textureUrl
                fillMode: Image.PreserveAspectFit
                cache: false
            }
            Text {
                visible: root.textureUrl === ""
                anchors.centerIn: parent
                text: qsTr("无贴图")
                color: Ui.textFaint
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
            }
        }

        FlatButton {
            visible: !!root.mat
            width: parent.width
            text: qsTr("UV 编辑…")
            icon: "uv"
            compact: true
            enabled: !!root.obj && root.editor
                     && !root.obj.locked && !root.editor.isSkinned(root.obj)
            onClicked: root.uvEditRequested()
        }

        SectionHeader {
            visible: !!root.mat
            width: parent.width
            title: qsTr("自发光")
            hint: root.emissive > 0 ? root.emissive.toFixed(2) : qsTr("关闭")
            line: true
        }

        SliderField {
            visible: !!root.mat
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
            visible: !!root.mat && root.emissive > 0.01
            width: parent.width
            height: 28
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("发光颜色")
                color: Ui.textMuted
                font.family: Ui.fontFamily
                font.pixelSize: Ui.captionSize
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
            visible: !!root.mat
            width: parent.width
            text: root.selectedCount > 0
                  ? qsTr("指定给 %1 个选中对象").arg(root.selectedCount)
                  : qsTr("选择对象后可指定材质")
            icon: "material"
            compact: true
            enabled: !!root.mat && root.selectedCount > 0
            onClicked: root.editor.assignMaterialToSelected(root.mat.id)
        }

        Item { width: 1; height: 4 }
    }

    MenuPopup {
        id: createMaterialMenu
        target: createMaterialButton
        header: qsTr("从预设创建材质")
        menuWidth: 190
        items: Materials.PRESETS.map(function(preset) {
            return { id: preset.id, label: preset.name, icon: "material" }
        })
        onTriggered: function(id) {
            if (root.editor)
                root.editor.createMaterial(id, root.selectedCount > 0)
        }
    }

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
