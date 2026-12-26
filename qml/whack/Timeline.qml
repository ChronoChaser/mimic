import QtQuick
import QtQuick.Controls
import "../ui"
import "../theme"

Rectangle {
    id: root
    required property var anim
    required property var studio
    readonly property var visibleTracks: !anim.clip || studio.tab===2 ? [] :
        anim.clip.tracks.filter(function(t){return !!root.anim.rig.rest[t.target] === (root.studio.tab===1)})
    readonly property int duration: anim.clip ? anim.clip.duration : 1
    readonly property int gutter: 217
    readonly property real unit: (width-gutter-24)/duration
    readonly property int stride: Math.max(1,Math.ceil(51/unit))
    readonly property int step: {
        var mag = Math.pow(10,Math.floor(Math.log10(stride)))
        for (var scale of [1,2,5,10]) if (scale*mag >= stride) return scale*mag
        return stride
    }
    function pos(frame) { return gutter + frame*unit }
    function fromX(x) { return Math.round(Math.max(0,Math.min(duration,(x-gutter)/unit))) }
    function gotoKey(direction) {
        var best = direction > 0 ? duration : 0
        for (var t of visibleTracks)
            for (var k of t.keys)
                if ((k.frame-anim.frame)*direction>0 && (best-k.frame)*direction>0) best=k.frame
        anim.seek(best)
    }
    color: Ui.surface
    radius: Ui.cardRadius
    border.width: Ui.cards ? 1 : 0
    border.color: Ui.borderSoft
    Row {
        height: 44
        x: 12
        spacing: 5
        FlatButton {
            anchors.verticalCenter: parent.verticalCenter
            readonly property string clipName: root.anim.clip ? root.anim.clip.name : ""
            text: clipName.length > 12 ? clipName.slice(0,12)+"…" : clipName
            tooltip: clipName
            icon: "layer"
            active: true
            onClicked: listMenu.open()
            MenuPopup {
                id: listMenu; target: parent; dropUp: true
                items: root.anim.clips.map(function(c){return {id:c.id,label:c.name,checked:c.id===root.anim.activeClipId}})
                onTriggered: function(id) { root.studio.check(root.anim.selectClip(id)) }
            }
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon:"plus"; tooltip:qsTr("新建动作")
            onClicked:root.studio.addClip()
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        height:44; spacing:5
        Repeater {
            model: ["|◀","‹",root.anim.playing ? "Ⅱ" : "▶","›","▶|"]
            delegate: FlatButton {
                anchors.verticalCenter: parent.verticalCenter
                text:modelData; accent:index===2 && !Ui.cards
                active:index===2 && Ui.cards; tool:true
                tooltip:[qsTr("首帧"),qsTr("上一关键帧"),qsTr("播放 / 暂停  Space"),qsTr("下一关键帧"),qsTr("末帧")][index]
                onClicked: {
                    if(index===2) root.studio.togglePlay()
                    else if(index===0 || index===4) root.anim.seek(index===0 ? 0 : root.duration)
                    else root.gotoKey(index-2)
                }
            }
        }
        FlatButton {
            anchors.verticalCenter: parent.verticalCenter
            active: root.anim.clip ? root.anim.clip.loop : false
            text:qsTr("循环")
            onClicked:root.studio.check(root.anim.updateClip({loop:!active}))
        }
        NumberField {
            anchors.verticalCenter: parent.verticalCenter
            value:root.anim.frame; minimum:0; maximum:root.duration; step:1; width:64
            onEdited:function(value){root.anim.seek(Math.round(value))}
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text:"/  "+root.duration+"     "+(root.anim.clip ? root.anim.clip.fps : 0)+" fps"
            color:Ui.textSecondary; font.pixelSize: Ui.captionSize
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin:12
        height:44
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon:"trash"; tooltip:qsTr("删除当前关键帧  Delete")
            enabled: !!root.studio.currentKey
            onClicked:root.studio.deleteKey()
        }
        FlatButton {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("◆  记录姿势  S")
            accent:true
            enabled:root.studio.editable
            onClicked:root.studio.record()
        }
    }
    Rectangle {
        id: ruler
        y:44; width:parent.width; height:27
        color:"transparent"
        Rectangle { anchors.fill:parent; anchors.leftMargin:root.border.width; anchors.rightMargin:root.border.width; color:Ui.bgSoft }
        Text { x:18; anchors.verticalCenter:parent.verticalCenter; text:qsTr("轨道"); color:Ui.textSecondary; font.pixelSize: Ui.captionSize }
        Repeater {
            model: Math.floor(root.duration/root.step)+1
            Text {
                x: root.pos(index*root.step)-width/2; y:6
                text:index*root.step; font.pixelSize: Ui.captionSize; color:Ui.textSecondary
            }
        }
        Repeater {
            model: root.anim.annotations
            Rectangle {
                x: root.pos(modelData.start); y: parent.height-4; height: 4
                width: Math.max(4,(modelData.end-modelData.start)*root.unit)
                color: Ui.info
            }
        }
        MouseArea {
            anchors.fill:parent
            onPressed:function(m){forceActiveFocus();root.anim.seek(root.fromX(m.x))}
            onPositionChanged:function(m){if(pressed) root.anim.seek(root.fromX(m.x))}
        }
    }
    Item {
        y:71; width:parent.width; height:parent.height-y-Ui.rowInset
        Repeater {
            model:Math.floor(root.duration/root.step)+1
            Rectangle { x:root.pos(index*root.step); width:1; height:parent.height; color:Ui.borderSoft }
        }
        ListView {
            id: tracks
            anchors.fill:parent; clip:true; boundsBehavior:Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy:ScrollBar.AsNeeded }
            model:root.visibleTracks
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property var track: modelData
                readonly property var object: root.studio.objectFor(track.target)
                readonly property bool current: root.studio.target === track.target && root.studio.channel === track.channel
                readonly property string tint: [Ui.axisX,Ui.axisY,Ui.axisZ]["xyz".indexOf(track.channel.slice(-1))]
                width: tracks.width; height:30
                color: "transparent"
                function selectTrack() {
                    if (root.anim.rig.rest[track.target]) root.studio.chooseJoint(track.target)
                    else root.studio.choose(object.id)
                    root.studio.channel=track.channel
                }
                Rectangle {
                    anchors.fill:parent; anchors.leftMargin:Ui.rowInset; anchors.rightMargin:Ui.rowInset
                    radius:Ui.rowRadius; color:row.current ? Ui.rowActive : "transparent"
                }
                Rectangle { width:parent.width; height:1; y:parent.height-1; color:Ui.borderSoft }
                Rectangle { x:12; width:3; height:14; radius:1; y:8; color:row.tint }
                Text {
                    x:23; width:96; anchors.verticalCenter:parent.verticalCenter
                    text: row.object ? row.object.name : "?"
                    elide:Text.ElideRight; color:row.current ? Ui.accentBright : Ui.text; font.pixelSize: Ui.bodySize
                }
                Text {
                    x:122; text:root.studio.channelName(row.track.channel)
                    anchors.verticalCenter:parent.verticalCenter; font.pixelSize: Ui.captionSize; color:Ui.textSecondary
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked:function(m) {
                        forceActiveFocus()
                        row.selectTrack()
                        if(m.x>=root.gutter-8) root.anim.seek(root.fromX(m.x))
                    }
                }
                Rectangle {
                    height:2; y:14
                    x:row.track.keys.length ? root.pos(row.track.keys[0].frame) : 0
                    width:row.track.keys.length ? root.pos(row.track.keys[row.track.keys.length-1].frame)-x : 0
                    color:Ui.alpha(row.tint,.45)
                }
                Repeater {
                    model:row.track.keys
                    delegate: Item {
                        id: diamond
                        required property var modelData
                        property int candidate: -1
                        x: root.pos(candidate<0 ? modelData.frame : candidate)-9
                        width:18; height:30
                        Rectangle {
                            anchors.centerIn:parent; rotation:45; width:10; height:10; radius:1
                            color: (row.current && root.anim.frame===diamond.modelData.frame) || handle.pressed ? Ui.accentBright : row.tint
                            border.width:1; border.color:Ui.bg
                        }
                        MouseArea {
                            id:handle
                            anchors.fill:parent; cursorShape:Qt.SizeHorCursor; preventStealing:true
                            onPressed: {
                                forceActiveFocus()
                                row.selectTrack()
                                root.anim.seek(diamond.modelData.frame)
                            }
                            onPositionChanged:function(m) {
                                if(pressed) diamond.candidate=root.fromX(mapToItem(row,m.x,m.y).x)
                            }
                            onCanceled:diamond.candidate=-1
                            onReleased: {
                                var to=diamond.candidate, from=diamond.modelData.frame
                                diamond.candidate=-1
                                if(to>=0 && to!==from)
                                    root.studio.check(root.anim.moveKey(row.track.target,row.track.channel,from,to))
                            }
                        }
                    }
                }
            }
        }
        Text {
            anchors.centerIn:parent; visible:tracks.count===0
            text:root.studio.tab===2 ? qsTr("拖动时间尺预览动作注记") :
                 root.studio.tab===1 ? qsTr("选择骨骼，按 S 记录第一个姿势") : qsTr("选择部件，按 S 记录第一个姿势"); font.pixelSize: Ui.headingSize; color:Ui.textMuted
        }
    }
    Rectangle {
        y:44; x:root.pos(root.anim.frame)-.5; height:parent.height-y-Ui.rowInset; width:1
        color:Ui.accent
        Rectangle {
            width:Math.max(24,counter.width+10); x:-width/2; height:23; radius:Ui.corner(4)
            color:Ui.accent
            Text { id:counter; anchors.centerIn:parent; text:root.anim.frame; color:Ui.inverseText; font.pixelSize: Ui.captionSize; font.bold:true }
        }
    }
}
