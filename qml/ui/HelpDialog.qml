import QtQuick
import QtQuick.Controls
import "../js/theme.js" as Ui

Popup {
    id: root
    property string mode: "shortcuts" // shortcuts | about
    signal closeRequested()

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: 520
    padding: 22
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle {
        color: Ui.surfaceRaised
        radius: 12
        border.width: 1
        border.color: Ui.borderStrong
    }

    contentItem: Column {
        spacing: 14

        Item {
            width: parent.width
            height: 34
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                BrandMark { visible: root.mode === "about"; width: 34; height: 34 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mode === "about" ? qsTr("关于 Mimic") : qsTr("操作与快捷键")
                    color: Ui.text
                    font.family: Ui.fontDisplay
                    font.pixelSize: 18
                    font.weight: 500
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                tooltip: qsTr("关闭")
                buttonSize: 28
                onClicked: root.closeRequested()
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Ui.borderSoft
        }

        // Shortcuts -----------------------------------------------------
        Item {
            id: shortcutsViewport
            visible: root.mode === "shortcuts"
            width: parent.width
            height: Math.min(shortcutsColumn.implicitHeight,
                             root.parent ? Math.max(260, root.parent.height - 290) : 420)

            Flickable {
                id: shortcutsFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: shortcutsColumn.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                id: shortcutsColumn
                width: shortcutsFlick.width - 10
                spacing: 13

                Repeater {
                    model: [
                        { title: qsTr("工具与选择"),
                          rows: [
                              { key: "Q / W / E / R", label: qsTr("选择 / 移动 / 旋转 / 缩放") },
                              { key: "顶部拓扑工具", label: qsTr("添加顶点 / 挤出 / 环切 / 生成面 / 多切割") },
                              { key: "顶部拓扑操作", label: qsTr("合并 / 删除：对当前选中组件立即执行") },
                              { key: "悬停元素", label: qsTr("工具自动高亮可操作的顶点、边或面") },
                              { key: "F8", label: qsTr("对象 / 组件模式切换") },
                              { key: "F9 / F10 / F11", label: qsTr("顶点 / 边 / 面模式") },
                              { key: "4 / 5 / 6", label: qsTr("线框 / 实体 / 材质预览") },
                              { key: "F / A", label: qsTr("聚焦选中 / 显示全部") },
                              { key: "M", label: qsTr("合并选中顶点") },
                              { key: "Ctrl + E", label: qsTr("挤出选中的边或面") },
                              { key: "Ctrl + R", label: qsTr("进入/退出边环循环切割；悬停最近边预览，点击执行") },
                              { key: "环切筛选", label: qsTr("未选对象时对鼠标下最近网格生效；有选中对象时仅限选中对象") },
                              { key: "多切割拖拽", label: qsTr("沿模型画一条不自交的屏幕曲线，松开执行自由切割") },
                              { key: "多切割筛选", label: qsTr("未选对象时对所有可见网格生效；有选中对象时仅限选中对象") },
                              { key: "Shift / Ctrl + 点击", label: qsTr("添加到选择 / 切换选择") },
                              { key: "左键拖拽", label: qsTr("框选对象或组件") },
                              { key: "Enter / Backspace", label: qsTr("生成面时完成 / 撤回顶点") },
                              { key: "空白处点击", label: qsTr("生成面时按视线创建新顶点") }
                          ] },
                        { title: qsTr("Maya 风格视口"),
                          rows: [
                              { key: "Alt + 左键拖拽", label: qsTr("环绕旋转") },
                              { key: "Alt + 中键拖拽", label: qsTr("平移视口") },
                              { key: "Alt + 右键拖拽", label: qsTr("推拉镜头") },
                              { key: "滚轮", label: qsTr("向上放大 / 向下缩小") }
                          ] },
                        { title: qsTr("编辑"),
                          rows: [
                              { key: "Ctrl + Z", label: qsTr("撤销") },
                              { key: "Ctrl + Shift + Z", label: qsTr("重做") },
                              { key: "Del / Backspace", label: qsTr("删除选中顶点、边或面") },
                              { key: "Ctrl + D", label: qsTr("复制选中对象") },
                              { key: "Ctrl + A / Esc", label: qsTr("全选 / 退出工具或取消选择") },
                              { key: "视图布局", label: qsTr("单/双/四/UV 窗格；每格可切视角与透视/平行") },
                              { key: "面板布局", label: qsTr("拖大纲/属性标题左侧点阵到左/右侧停靠或中央浮动；双击或按钮切换浮动/停靠；偏好设置可重置布局") },
                              { key: "网格 + 骨骼", label: qsTr("先选网格，再选关节；对象选择会保留，点击骨骼页「绑定选中网格」") },
                              { key: "大纲 → 父级", label: qsTr("树状显示父子节点；父级下拉可重设层级") },
                              { key: "材质 → UV 编辑", label: qsTr("切换到右侧 UV 窗格；拖动角点实时更新贴图") },
                              { key: "骨骼 → 预览 / 测试", label: qsTr("拖动关节头、尾端或旋转环摆姿势，或拖青色 IK 点；退出恢复原姿态") },
                              { key: "骨骼控制点", label: qsTr("选中关节后：头部移动整条链，尾端旋转/改长度，灰色环旋转") }
                          ] },
                        { title: qsTr("文件"),
                          rows: [
                              { key: "Mimic 品牌", label: qsTr("系统设置 / 用户偏好设置 / 关于 Mimic") },
                              { key: "Ctrl + N / O", label: qsTr("新建 / 打开场景") },
                              { key: "Ctrl + S / Ctrl + Shift + S", label: qsTr("保存 / 另存为") },
                              { key: "文件菜单", label: qsTr("最近打开的文件、示例场景；导入…、导出子菜单；退出") },
                              { key: "导入 / 导出", label: qsTr("OBJ/FBX/GLB（含 UV/材质/贴图）；导出 OBJ/ASCII FBX/GLB") },
                              { key: "材质窗格", label: qsTr("场景材质库列表；创建材质、编辑共享材质、指定给选中对象") },
                              { key: "材质 → 图像贴图", label: qsTr("BMP / JPG / PNG / PSD / TGA / TIFF / WebP") }
                          ] }
                    ]
                    delegate: Column {
                        width: parent.width
                        spacing: 5
                        Text {
                            text: modelData.title
                            color: Ui.textMuted
                            font.family: Ui.fontFamily
                            font.pixelSize: 10
                            font.letterSpacing: 0.6
                            font.capitalization: Font.AllUppercase
                        }
                        Repeater {
                            model: modelData.rows
                            delegate: Item {
                                width: parent.width
                                height: 22
                                Text {
                                    anchors.left: parent.left
                                    text: modelData.label
                                    color: Ui.textSecondary
                                    font.family: Ui.fontFamily
                                    font.pixelSize: 11
                                }
                                Text {
                                    anchors.right: parent.right
                                    text: modelData.key
                                    color: Ui.accent
                                    font.family: Ui.monoFamily
                                    font.pixelSize: 9
                                }
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: qsTr("顶部工具栏中，添加顶点/挤出/环切/生成面/多切割是工具；合并/删除是操作。工具可先于对象启用，并与移动/旋转/缩放互斥；挤出按住拖动，环切移动即预览，多切割按住画曲线。F8–F11 只负责组件选择模式。")
                    color: Ui.textFaint
                    font.family: Ui.fontFamily
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                    lineHeight: 1.35
                }
                }
            }

            Rectangle {
                visible: shortcutsFlick.contentHeight > shortcutsFlick.height
                z: 5
                width: 4
                radius: 2
                x: shortcutsViewport.width - width - 3
                height: Math.max(26, shortcutsViewport.height * shortcutsViewport.height
                                     / shortcutsFlick.contentHeight)
                y: (shortcutsViewport.height - height)
                   * Math.max(0, Math.min(1, shortcutsFlick.contentY
                       / Math.max(1, shortcutsFlick.contentHeight - shortcutsFlick.height)))
                color: Ui.alpha(Ui.accent, 0.42)
            }
        }

        // About ---------------------------------------------------------
        Column {
            visible: root.mode === "about"
            width: parent.width
            spacing: 10

            Item {
                width: parent.width
                height: 70
                BrandMark { anchors.centerIn: parent; width: 64; height: 64 }
            }
            Text {
                width: parent.width
                text: qsTr("Mimic")
                color: Ui.text
                font.family: Ui.fontDisplay
                font.pixelSize: 22
                font.weight: 600
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                text: qsTr("简单、直觉的 3D 建模工具。项目名来自 JRPG 中常见的“宝箱怪”。")
                color: Ui.textSecondary
                font.family: Ui.fontFamily
                font.pixelSize: 11
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeight: 1.45
            }
            Text {
                width: parent.width
                text: qsTr("Qt 6 · QML · Quick3D\n版本 v%1").arg(Qt.application.version)
                color: Ui.textFaint
                font.family: Ui.monoFamily
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
                lineHeight: 1.4
            }
        }

        Item {
            width: parent.width
            height: 32
            FlatButton {
                anchors.right: parent.right
                text: qsTr("关闭")
                onClicked: root.closeRequested()
            }
        }
    }

}
