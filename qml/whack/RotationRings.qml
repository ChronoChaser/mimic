import QtQuick
import "../js/math3d.js" as M
import "../js/theme.js" as Ui

// A fixed-size gizmo in camera space. Each pair of projected basis vectors
// describes the same ellipse for painting, picking and measuring the drag.
Canvas {
    id: rings
    required property var cameraBasis
    required property var orientation
    property var drag: null
    property string hoverAxis: ""
    readonly property string highlight: drag ? drag.ring.name : hoverAxis
    signal began()
    signal rotated(var axis, real degrees, bool preview)
    signal cancelled()

    width: 166; height: width
    readonly property var paths: {
        var axes = [[1,0,0],[0,1,0],[0,0,1]].map(function(a){return M.quatRotate(orientation,a)})
        function project(a) {
            return [M.dot(a,cameraBasis.right),-M.dot(a,cameraBasis.up)]
        }
        var result = []
        for (var i=0; i<3; ++i) {
            result.push({name:"XYZ"[i],color:[Ui.axisX,Ui.axisY,Ui.axisZ][i],axis:axes[i],
                         u:project(axes[(i+1)%3]),v:project(axes[(i+2)%3]),radius:55})
        }
        result.push({name:"view",color:Ui.text,axis:cameraBasis.forward,u:[1,0],v:[0,1],radius:73})
        for (var r of result) {
            r.points = []
            for (var j=0; j<=80; ++j) {
                var angle = j*Math.PI/40, c = Math.cos(angle), s = Math.sin(angle)
                r.points.push({x:width/2+r.radius*(r.u[0]*c+r.v[0]*s),
                               y:height/2+r.radius*(r.u[1]*c+r.v[1]*s)})
            }
        }
        return result
    }
    function pick(p) {
        var best = null, distance = 6
        for (var r of paths) {
            for (var i=1; i<r.points.length; ++i) {
                var d=M.screenSegmentDistance(p,r.points[i-1],r.points[i])
                if (d<distance) { distance=d; best=r }
            }
        }
        return best
    }
    function angle(r,p) {
        var x=p.x-width/2, y=p.y-height/2
        // Invert the ellipse projection. The determinant's sign adds only
        // a constant half-turn, which cancels when taking angle differences.
        return Math.atan2(r.u[0]*y-r.u[1]*x,r.v[1]*x-r.v[0]*y)
    }
    function resetDrag() {
        drag=null
        hoverAxis=""
    }
    onVisibleChanged: if (!visible) resetDrag()
    onPathsChanged: requestPaint()
    onHighlightChanged: requestPaint()
    onPaint: {
        var ctx=getContext("2d")
        ctx.clearRect(0,0,width,height)
        ctx.lineJoin="round"
        function draw(r,hot) {
            ctx.beginPath()
            ctx.moveTo(r.points[0].x,r.points[0].y)
            for (var i=1;i<r.points.length;++i) ctx.lineTo(r.points[i].x,r.points[i].y)
            ctx.strokeStyle=Ui.alpha(Ui.bg,.75)
            ctx.lineWidth=hot ? 7 : 4
            ctx.stroke()
            ctx.strokeStyle=hot ? Qt.lighter(r.color,1.35) : r.color
            ctx.lineWidth=hot ? 4.5 : 2
            ctx.stroke()
        }
        for (var r of paths) if (r.name!==highlight) draw(r,false)
        for (var active of paths) if (active.name===highlight) draw(active,true)
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled:true
        cursorShape: rings.drag ? Qt.ClosedHandCursor : rings.hoverAxis ? Qt.OpenHandCursor : Qt.ArrowCursor
        onExited: rings.hoverAxis=""
        onPressed: function(m) {
            var r=rings.pick(m)
            if (!r || (m.modifiers & Qt.AltModifier)) { m.accepted=false; return }
            var camera=rings.cameraBasis
            // Edge-on rings collapse to a line. Drag along its front tangent
            // instead of amplifying sub-pixel motion in the inverse projection.
            var tangent=M.cross(camera.forward,r.axis)
            rings.drag={ring:r,angle:rings.angle(r,m),degrees:0,x:m.x,y:m.y,
                        edge:Math.abs(M.dot(camera.forward,r.axis))<.16,
                        dx:M.dot(tangent,camera.right),dy:-M.dot(tangent,camera.up)}
            rings.began()
        }
        onPositionChanged: function(m) {
            var d=rings.drag
            if (!d) {
                rings.hoverAxis=rings.pick(m)?.name || ""
                return
            }
            if (d.edge) {
                d.degrees=((m.x-d.x)*d.dx+(m.y-d.y)*d.dy)*180/(Math.PI*d.ring.radius)
            } else {
                if (Math.hypot(m.x-width/2,m.y-height/2)<4) return
                var a=rings.angle(d.ring,m)
                var delta=a-d.angle
                d.degrees+=Math.atan2(Math.sin(delta),Math.cos(delta))*180/Math.PI
                d.angle=a
            }
            rings.rotated(d.ring.axis,d.degrees,true)
        }
        onReleased: function(m) {
            var d=rings.drag
            if (!d) return
            rings.drag=null
            rings.rotated(d.ring.axis,d.degrees,false)
            rings.hoverAxis=rings.pick(m)?.name || ""
        }
        onCanceled: {
            if (rings.drag) rings.cancelled()
            rings.resetDrag()
        }
    }
}
