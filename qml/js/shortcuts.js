.pragma library

// The common rows stay identical in both apps. Each pair is [action, input].
function sections(whack) {
    var view = { title: qsTr("视口"), rows: [
        [qsTr("聚焦所选 / 显示全部"), "F / A"],
        [qsTr("环绕视角"), qsTr("Alt + 左键拖动")],
        [qsTr("平移视角"), qsTr("Alt + 中键拖动")],
        [qsTr("缩放视角"), qsTr("Alt + 右键拖动 / 滚轮")]
    ] }
    var tools = { title: qsTr("工具与选择"), rows: [
        [qsTr("选择 / 移动 / 旋转 / 缩放"), "Q / W / E / R"]
    ] }
    var edit = { title: qsTr("编辑"), rows: [
        [qsTr("撤销"), "Ctrl + Z"],
        [qsTr("重做"), "Ctrl + Shift + Z / Ctrl + Y"]
    ] }
    var files = { title: qsTr("文件"), rows: [
        [whack ? qsTr("打开项目或导入 Mimic 场景") : qsTr("打开场景"), "Ctrl + O"],
        [qsTr("保存"), "Ctrl + S"],
        [qsTr("另存为"), "Ctrl + Shift + S"]
    ] }

    if (whack) {
        var time = { title: qsTr("时间线与播放"), rows: [
            [qsTr("播放 / 暂停"), qsTr("空格")],
            [qsTr("上一帧 / 下一帧"), "← / →"],
            [qsTr("上一个 / 下一个关键帧"), "Shift + ← / →"],
            [qsTr("定位播放头"), qsTr("单击或拖动时间尺")]
        ] }
        var keys = { title: qsTr("姿势与关键帧"), rows: [
            [qsTr("记录所选部件或骨骼的姿势"), "S"],
            [qsTr("FK 旋转当前骨骼"), qsTr("内环绕 XYZ 轴，外环绕视线，左上切换世界 / 局部")],
            [qsTr("IK 调整骨链"), qsTr("拖动高亮末端")],
            [qsTr("还原当前帧的临时姿势"), "Esc"],
            [qsTr("选中关键帧和通道"), qsTr("单击菱形")],
            [qsTr("移动关键帧"), qsTr("左右拖动菱形")],
            [qsTr("删除当前通道的关键帧"), "Del"],
            [qsTr("调整出段曲线"), qsTr("拖动贝塞尔控制点")]
        ] }
        return [time, keys, tools, view, edit, files]
    }

    tools.rows.push(
        [qsTr("打开上下文菜单 / 切换模式"), qsTr("右键单击 / 拖动")],
        [qsTr("切换对象与组件模式"), "F8"],
        [qsTr("顶点 / 边 / 面"), "F9 / F10 / F11"],
        [qsTr("加选 / 切换选择"), "Shift / Ctrl"],
        [qsTr("框选"), qsTr("左键拖动")],
        [qsTr("编辑注记"), qsTr("双击注记")],
        [qsTr("确认注记"), "Ctrl + Enter"],
        [qsTr("取消操作或退出工具"), "Esc"]
    )
    var mesh = { title: qsTr("建模"), rows: [
        [qsTr("合并顶点"), "M"],
        [qsTr("挤出"), "Ctrl + E"],
        [qsTr("环切"), "Ctrl + R"],
        [qsTr("多切割"), qsTr("拖动切割线")],
        [qsTr("确认生成面 / 撤回上一点"), "Enter / Backspace"]
    ] }
    view.rows.push([qsTr("线框 / 实体 / 材质"), "4 / 5 / 6"])
    edit.rows.push(
        [qsTr("删除"), "Del / Backspace"],
        [qsTr("复制对象"), "Ctrl + D"],
        [qsTr("分组"), "Ctrl + G"],
        [qsTr("取消分组"), "Ctrl + Shift + G"],
        [qsTr("全选 / 取消选择"), "Ctrl + A / Esc"]
    )
    files.rows.unshift([qsTr("新建场景"), "Ctrl + N"])
    files.rows.push([qsTr("退出"), "Ctrl + Q"])
    return [tools, mesh, view, edit, files]
}
