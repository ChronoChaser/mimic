import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import "../ui"
import "../theme"

Popup {
    id: dialog
    required property var anim
    required property var store
    property string targetId: ""
    property string problem: ""
    modal: true
    focus: true
    anchors.centerIn: parent
    width: 560
    height: Math.min(540,parent.height-60)
    padding: 18
    background: Rectangle { color:Ui.surfaceRaised; radius:Ui.corner(10); border.color:Ui.borderStrong }
    // Keep row positions stable while replacing or clearing a texture.
    onAboutToShow: {
        problem=""
        var selected=anim.editor.activeObjectData?.materialId
        function rank(m) {
            return m.missingTexture ? 0 : m.id===selected ? 1 : m.texture ? 2 : 3
        }
        list.model=anim.editor.materials.slice().sort(function(a,b){return rank(a)-rank(b)})
                         .map(function(m){return m.id})
    }
    onClosed: list.model=[]
    function apply(id,url) {
        problem=anim.setTexture(id,url) ? "" : anim.error
    }
    FileDialog {
        id: picker
        title: qsTr("选择基础色贴图")
        nameFilters: [qsTr("图像文件 (*.bmp *.jpg *.jpeg *.png *.psd *.tga *.tif *.tiff *.webp)"),qsTr("所有文件 (*)")]
        onAccepted: {
            var url=dialog.store.importImage(selectedFile.toString())
            if (url) dialog.apply(dialog.targetId,url)
            else dialog.problem=dialog.store.error()
        }
    }
    contentItem: Column {
        spacing: 10
        Text { text:qsTr("管理贴图"); color:Ui.text; font.pixelSize:Ui.headingSize; font.weight:Ui.headingWeight }
        Text {
            width:parent.width; color:dialog.problem ? Ui.axisX : Ui.textSecondary
            text:dialog.problem || qsTr("贴图应用于共享此材质的所有部件，保存时嵌入动画项目。")
            font.pixelSize:Ui.bodySize; wrapMode:Text.Wrap; textFormat:Text.PlainText
        }
        ListView {
            id: list
            width:parent.width; height:parent.height-y-44; clip:true
            ScrollBar.vertical: ScrollBar {}
            delegate: Rectangle {
                required property int index
                required property string modelData
                readonly property var mat: {
                    dialog.anim.revision
                    return dialog.anim.editor.materialById[modelData] || {}
                }
                width:list.width-12; height:60; radius:Ui.rowRadius
                color:index%2 ? Ui.surface : Ui.bgSoft
                Rectangle {
                    x:8; y:8; width:44; height:44; color:mat.color; radius:Ui.corner(4)
                    Image { anchors.fill:parent; source:mat.texture || ""; sourceSize:Qt.size(88,88); fillMode:Image.PreserveAspectFit }
                }
                Column {
                    x:64; width:parent.width-224; anchors.verticalCenter:parent.verticalCenter; spacing:4
                    Text {
                        width:parent.width; color:Ui.text; text:mat.name; textFormat:Text.PlainText
                        font.pixelSize:Ui.bodySize; elide:Text.ElideRight
                    }
                    Text {
                        width:parent.width; color:mat.missingTexture ? Ui.axisX : Ui.textSecondary
                        text:mat.missingTexture ? qsTr("缺失 · %1").arg(mat.missingTexture)
                              : mat.texture ? qsTr("已绑定") : qsTr("无贴图")
                        font.pixelSize:Ui.captionSize; elide:Text.ElideMiddle; textFormat:Text.PlainText
                    }
                }
                Row {
                    anchors.right:parent.right; anchors.rightMargin:8; anchors.verticalCenter:parent.verticalCenter
                    spacing:Ui.cards ? 6 : 0
                    FlatButton {
                        height:Ui.cards ? 30 : implicitHeight // its fill shows in a card
                        compact:true; text:mat.texture ? qsTr("替换…") : qsTr("选择…")
                        onClicked: { dialog.targetId=mat.id; picker.open() }
                    }
                    FlatButton {
                        text:qsTr("清除"); enabled:!!mat.texture || !!mat.missingTexture
                        onClicked:dialog.apply(mat.id,"")
                    }
                }
            }
        }
        FlatButton { anchors.right:parent.right; text:qsTr("完成"); accent:true; onClicked:dialog.close() }
    }
}
