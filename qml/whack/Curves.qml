import QtQuick
import "../ui"
import "../theme"

Column {
    id: root
    required property var studio
    readonly property var anim: studio.animator
    readonly property var key: studio.currentKey
    readonly property string mode: key ? key.interpolation : anim.interpolation
    readonly property var handles: key && key.controlPoints ? key.controlPoints : anim.controlPoints
    readonly property var labels: [qsTr("保持"),qsTr("线性"),qsTr("缓入"),qsTr("缓出"),qsTr("缓入缓出"),
        "Smoothstep","Smootherstep",qsTr("回拉"),qsTr("弹跳"),qsTr("弹性"),qsTr("贝塞尔")]
    property var dragValues: null
    spacing: 8

    function apply(name, points) {
        if (key && !studio.check(anim.setInterpolation(studio.target,studio.channel,anim.frame,name,points)))
            return
        anim.interpolation = name
        if (name === "bezier") anim.controlPoints = points
    }

    Row {
        width: parent.width
        Text {
            width: parent.width - picker.width
            anchors.verticalCenter:parent.verticalCenter
            font.pixelSize: Ui.bodySize; font.weight: Ui.headingWeight; color:Ui.text
            text:root.key ? qsTr("出段插值 · %1").arg(root.studio.channelName(root.studio.channel)) : qsTr("新关键帧插值")
        }
        FlatButton {
            id:picker
            text:root.labels[root.anim.presets.indexOf(root.mode)] || ""
            icon:"chevronDown"; active:true; compact:true
            onClicked: presets.open()
            MenuPopup {
                id:presets; target:picker; alignRight:true; menuWidth:173
                items:root.anim.presets.map(function(name,i) { return {id:name,label:root.labels[i],checked:name===root.mode} })
                onTriggered:function(id){root.apply(id,root.handles)}
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 131; radius:Ui.corner(6); color:Ui.bgSoft
        Canvas {
            id: graph
            anchors.fill:parent
            property var points: root.dragValues || root.handles
            property string mode: root.mode
            property real span:height-42
            function px(t) {return 16+t*(width-32)}
            function py(y) {return height-21-y*span}
            onModeChanged: requestPaint()
            onPointsChanged: requestPaint()
            Connections { target: Ui; function onTableChanged() { graph.requestPaint() } }
            onPaint: {
                var c = getContext("2d")
                c.clearRect(0,0,width,height)
                function line(x,y,u,v) {
                    c.beginPath()
                    c.moveTo(px(x),py(y))
                    c.lineTo(px(u),py(v))
                    c.stroke()
                }
                c.lineWidth=1
                c.strokeStyle=Ui.border
                for (var j=0;j<=4;++j) {
                    line(0,j/4,1,j/4)
                    line(j/4,0,j/4,1)
                }
                c.strokeStyle=Ui.textMuted
                if (mode==="bezier") {
                    line(0,0,points[0],points[1])
                    line(1,1,points[2],points[3])
                }
                c.strokeStyle=Ui.accentBright
                c.lineWidth=2.4
                c.beginPath()
                c.moveTo(px(0),py(0))
                for(var i=1;i<=120;++i)
                    c.lineTo(px(i/120),py(root.anim.easing(mode,i/120,points)))
                c.stroke()
            }
        }
        Repeater {
            model:root.mode==="bezier" ? 2 : 0
            delegate: Rectangle {
                width:12;height:12;radius:6;color:Ui.accentBright
                x:graph.px(graph.points[index*2])-6
                y:graph.py(graph.points[index*2+1])-6
                MouseArea {
                    anchors.fill:parent; anchors.margins:-5
                    cursorShape:Qt.SizeAllCursor
                    preventStealing: true
                    onPressed:root.dragValues=root.handles.slice()
                    onPositionChanged:function(m) {
                        if(!pressed) return
                        var p=mapToItem(graph,m.x,m.y), v=root.dragValues.slice()
                        v[2*index]=Math.max(0,Math.min(1,(p.x-16)/(graph.width-32)))
                        v[2*index+1]=Math.max(-.16,Math.min(1.16,(graph.height-21-p.y)/graph.span))
                        root.dragValues=v
                    }
                    onReleased: { root.apply("bezier",root.dragValues); root.dragValues=null }
                    onCanceled:root.dragValues=null
                }
            }
        }
    }
}
