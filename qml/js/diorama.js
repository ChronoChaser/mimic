.pragma library
.import "math3d.js" as M
.import "mesh.js" as Mesh

// Small modelling vocabulary for the bundled scene. Coordinates are Y-up,
// +Z faces the camera. Each section batches related details by material.
var pi = Math.PI
var cos = Math.cos
var sin = Math.sin

function paint(name, color, gloss, metal, glow) {
    return {name:name, color:color, roughness:1-gloss, metalness:metal || 0,
            emissiveColor:color, emissive:glow || 0}
}

var ink = paint(qsTr("乌木"),"#281825",.32)
var gold = paint(qsTr("鎏金"),"#ffbf48",.65,.32)
var brass = paint(qsTr("古铜"),"#e99b42",.58,.36)
var light = paint(qsTr("星光"),"#fff5b0",.4,0,1.5)
var white = paint(qsTr("高光"),"#fffaff",.32,0,.65)
var rose = paint(qsTr("蔷薇"),"#ff6476",.3)
var leather = paint(qsTr("栗色皮革"),"#834030",.38)
var hide = paint(qsTr("鞍褐"),"#bf6534",.34)
var ivory = paint(qsTr("象牙白"),"#fff1c9",.35)
var fur = paint(qsTr("香草奶霜"),"#fff1e7",.37,0,.08)
var hair = paint(qsTr("月白"),"#ebd9df",.36)
var velvet = paint(qsTr("深青绒"),"#075063",.32)
var teal = paint(qsTr("孔雀绿"),"#17beb0",.42)
var iron = paint(qsTr("锻铁"),"#474154",.52,.2)
var plank = paint(qsTr("红橡"),"#ae5127",.33)
plank.texture = "qrc:/assets/demo/wood.png"
var oak = paint(qsTr("胡桃木"),"#783524",.31)
var moss = paint(qsTr("青苔"),"#80a248",.25)
var leaf = paint(qsTr("常春藤"),"#459263",.27)
var flame = paint(qsTr("火光"),"#ff6b0d",.2,0,1.6)

function section(name, position, yaw, parent) {
    return {name:name, position:position || [0,0,0], yaw:yaw || 0, parent:parent, parts:[]}
}

function part(group, material, label) {
    var p = {material:material, name:label || material.name, xyz:[], faces:[]}
    group.parts.push(p)
    return p
}

// Join oriented rings with quads. A single-point ring closes a pole.
function loft(p, rings, caps) {
    var prev
    for (var ring of rings) {
        var ids = []
        for (var v of ring) {
            ids.push(p.xyz.length/3)
            p.xyz.push(v[0],v[1],v[2])
        }
        if (prev) {
            for (var j=0; j<Math.max(ids.length,prev.length); ++j) {
                var a = j%prev.length, b = (j+1)%prev.length
                var c = (j+1)%ids.length, d = j%ids.length
                p.faces.push(a === b ? [prev[a],ids[c],ids[d]]
                           : c === d ? [prev[a],prev[b],ids[c]]
                           : [prev[a],prev[b],ids[c],ids[d]])
            }
        } else if (caps) cap(p,ids.slice().reverse())
        prev = ids
    }
    if (caps) cap(p,prev)
}

function cap(p, ids) {
    if (ids.length < 3) return
    var center = [0,0,0], index = p.xyz.length/3
    for (var i of ids)
        for (var k=0;k<3;++k) center[k] += p.xyz[3*i+k]/ids.length
    p.xyz.push(center[0],center[1],center[2])
    for (var j=0;j<ids.length;++j)
        p.faces.push([index,ids[j],ids[(j+1)%ids.length]])
}

function radial(n, fn) {
    var r = []
    for (var i=0;i<n;++i) {
        var a = 2*pi*i/n
        r.push(fn(cos(a),sin(a),a))
    }
    return r
}

function ball(p, center, size, n, rot) {
    n = n || 12
    var q = rot && M.quatFromEuler(rot)
    var rings = [], h = Math.ceil(n/2)
    for (var i=0;i<=h;++i) {
        var t = pi*(i/h-.5)
        rings.push(radial(i === 0 || i === h ? 1 : n,function(x,z) {
            var v = [size[0]*cos(t)*x,size[1]*sin(t),-size[2]*cos(t)*z]
            return M.add(center,q ? M.quatRotate(q,v) : v)
        }))
    }
    loft(p,rings)
}

// Sweep a tapered cross-section along a polyline. Transport the frame to
// avoid a twist at vertical tangents (especially the tail and fringe).
function sweep(p, path, n, axis) {
    var rings = [], u = axis
    for (var i=0;i<path.length;++i) {
        var pt = path[i]
        var dir = M.normalize(M.sub(path[Math.min(path.length-1,i+1)],path[Math.max(i-1,0)]))
        if (!u) u = Math.abs(dir[0]) < .9 ? [1,0,0] : [0,0,1]
        var v = M.normalize(M.cross(dir,u))
        u = M.cross(v,dir)
        rings.push(pt[3] === 0 ? [pt] : radial(n || 10,function(x,y) {
            return M.add(pt,M.add(M.mul(u,x*pt[3]),M.mul(v,y*(pt[4] || pt[3]))))
        }))
    }
    loft(p,rings,true)
}

function rod(p,a,b,r,n) {
    sweep(p,[a.concat(r),b.concat(r)],n)
}

function block(p,center,size,bevel,rot) {
    var q = rot && M.quatFromEuler(rot)
    var h = size[1]/2, r = Math.min(bevel, h*.85,size[0]*.4,size[2]*.4)
    var rings = []
    for (var t of [-h,-h+r,h-r,h]) {
        var inset = Math.abs(t) === h ? .72*r : 0
        var x = size[0]/2-inset, z = size[2]/2-inset, k = r-inset
        rings.push([[x,z-k],[x,-z+k],[x-k,-z],[-x+k,-z],[-x,-z+k],[-x,z-k],[-x+k,z],[x-k,z]].map(function(pair) {
            var v = [pair[0],t,pair[1]]
            return M.add(center,q ? M.quatRotate(q,v) : v)
        }))
    }
    loft(p,rings,true)
}

function star(p,center,w,h) {
    var ring = radial(8,function(x,y,a) {
        var r = cos(4*a) > 0 ? 1 : .34
        return M.add(center,[w*x*r,h*y*r,0])
    })
    loft(p,[[M.add(center,[0,0,-.018])],ring,[M.add(center,[0,0,.018])]])
}

function makeHead(group) {
    var skin = part(group,paint(qsTr("蜜桃"),"#ffc09e",.31,0,.24),qsTr("脸颊"))
    var dark = part(group,ink,qsTr("眼线与笑脸"))
    var blush = part(group,paint(qsTr("腮红"),"#ff896e",.25))
    var pink = part(group,rose)
    var shine = part(group,white)
    var brows = part(group,leather,qsTr("眉毛"))
    var honey = part(group,paint(qsTr("蜜糖眼"),"#ffac14",.54,0,.27))
    var iris = part(group,paint(qsTr("琥珀"),"#bb5509",.55,0,.082))
    var base = part(group,hair,qsTr("短发"))
    var fringe = part(group,fur,qsTr("刘海与猫耳"))
    ball(skin,[0,0,0],[.685,.605,.61],36)
    ball(base,[0,.105,-.15],[.76,.723,.666],32)

    // Conform layered face details to the cheeks rather than floating
    // planar decals. Positive depth follows the local face normal in Z.
    function patch(p,x,y,w,h,d,tilt) {
        function at(a,b) {
            var u = x+a*w, v = y+b*h+a*(tilt || 0)
            return [u,v,.61*Math.sqrt(Math.max(0,1-u*u/.469225-v*v/.366025))+d]
        }
        var rings = [[at(0,0)]]
        for (var r=1;r<=3;++r)
            rings.push(radial(20,function(a,b) { return at(a*r/3,-b*r/3) }))
        loft(p,rings)
    }
    patch(dark,0,-.241,.097,.108,.007)
    patch(pink,0,-.281,.077,.058,.012)
    for (var s of [-1,1]) {
        var x = s*.302
        patch(dark,x,-.033,.142,.198,.008,s*.018)
        patch(shine,x,-.048,.13,.18,.015,s*.018)
        patch(iris,x+.025,-.043,.103,.17,.022,s*.018)
        patch(honey,x+.025,-.098,.094,.109,.028,s*.018)
        patch(dark,x+.031,-.014,.067,.115,.035)
        patch(shine,x-.013,.044,.036,.043,.043)
        patch(shine,x+.071,-.118,.019,.026,.043)
        patch(shine,x+.051,.069,.011,.015,.043)
        patch(blush,s*.427,-.238,.082,.033,.011,s*.015)
        for (var j=-1;j<=1;++j) patch(pink,s*.427+.036*j,-.24,.006,.019,.016,.011)
        patch(brows,x,.214,.096,.017,.01,-s*.024)
        // The inner ear follows the same lean as the outer shell.
        sweep(fringe,[[s*.446,.42,-.055,.273,.17],[s*.49,.63,-.057,.222,.144],
                      [s*.607,.964,-.074,.081,.069],[s*.651,1.075,-.086,0]],16)
        sweep(blush,[[s*.471,.56,.096,.166,.037],[s*.547,.731,.056,.101,.035],
                     [s*.625,.969,-.015,0]],12)
        for (var i=0;i<3;++i)
            sweep(fringe,[[s*(.45+i*.044),.55,.126,.06],[s*(.49+i*.055),.64+i*.035,.127,0]],8)
        for (var k=0;k<4;++k) {
            var z = .335-.225*k
            var dx = .59-.028*k
            sweep(base,[[s*dx,.35,z*.78,.134],[s*(dx+.051),.057,z,.156],
                        [s*(dx+.056),-.25,z,.14],[s*(dx+.03),-.43,z+.02,.085],
                        [s*(dx+.129),-.495,z+.05,0]],12)
        }
        sweep(fringe,[[s*.33,.59,.23,.125],[s*.511,.396,.375,.171],
                      [s*.58,.15,.407,.126],[s*.582,-.083,.392,.085],
                      [s*.524,-.245,.398,0]],14)
        sweep(fringe,[[s*.454,.374,.37,.117],[s*.61,.225,.376,.116],
                      [s*.765,.191,.285,.054],[s*.825,.235,.29,0]],12)
    }
    for (var i=-2;i<=2;++i) {
        var x = i*.185, tip = [-.535,-.322,-.159,.048,.46][i+2]
        var length = [.175,.213,.112,.18,.234][i+2]
        sweep(fringe,[[x*.5,.74,.055,.081],[x*.72,.633,.286,.156],
                      [x,.471,.455-.021*i*i,.161,.126],
                      [x+.048,.36,.515-.023*i*i,.129,.11],
                      [(x+tip)*.5+.029,.27,.569-.026*i*i,.085,.071],
                      [tip,length,.617-.031*i*i,0]],16)
    }
    sweep(fringe,[[0,.747,-.08,.042],[.057,.901,-.069,.049],[.035,1.007,-.064,.039],
                  [-.081,1.065,-.06,.027],[-.225,1.025,-.047,.014],[-.304,.93,-.02,0]],10)
}

function makeAdventurer(group) {
    var cloth = part(group,ivory,qsTr("亚麻外衣"))
    var boots = part(group,leather,qsTr("手套与长靴"))
    var trim = part(group,hide,qsTr("皮革滚边"))
    var tights = part(group,ink,qsTr("裤袜与鞋底"))
    var metal = part(group,brass,qsTr("搭扣"))
    var cape = part(group,teal,qsTr("旅行斗篷"))
    var hem = part(group,gold,qsTr("金边"))
    var collar = part(group,velvet,qsTr("兜帽"))
    ball(cloth,[0,1.19,.057],[.316,.46,.27],18, [13,0,0])
    sweep(cloth,[[0,.797,-.02,.437,.352],[0,.885,0,.397,.314],
                 [0,1.098,.04,.301,.277]],20)
    sweep(boots,[[0,1.017,.023,.34,.302],[0,1.14,.05,.332,.29]],20)
    block(metal,[0,1.083,.341],[.155,.128,.041],.015)
    block(boots,[0,1.083,.365],[.099,.073,.01],.004)
    for (var s of [-1,1]) {
        var x = s*.175, y = s<0 ? .32 : 0, z = s<0 ? -.483 : .101
        sweep(tights,[[x,.91,0,.15],[x,.66,.08,.136],[x,.59,.073,.127],
                      [x,.245+y,z,.109]],12)
        ball(boots,[x,.143+y,z+.071],[.174,.155,.252],16)
        ball(tights,[x,.066+y,z+.067],[.18,.071,.262],16)
        sweep(boots,[[x,.141+y,z,.154],[x,.32+y,z,.137],[x,.439+y,z,.163]],14)
        rod(trim,[x,.384+y,z],[x,.463+y,z],.18,14)
        rod(trim,[x,.208+y,z],[x,.252+y,z],.16,14)
        block(metal,[x+s*.165,.421+y,z],[.042,.08,.096],.011)
        sweep(cloth,[[s*.273,1.443,.132,.16],[s*.368,1.267,.324,.146],
                     [s*.342,1.283,.422,.139],[s*.217,1.458,.62,.114]],14)
        rod(trim,[s*.241,1.407,.566],[s*.193,1.474,.649],.125,14)
        ball(boots,[s*.133,1.51,.685],[.137,.15,.125],16)
        ball(trim,[s*.194,1.55,.759],[.054,.083,.052],10)
        for (var f=0;f<3;++f)
            ball(boots,[s*(.048+.064*f),1.598,.722],[.052,.072,.071],10)
    }

    // Open, scalloped cape with a gold border, wind pulling to the rear.
    function drape(p,steps,offset) {
        var rows = []
        for (var t of steps) {
            var row = []
            for (var j=0;j<=28;++j) {
                var a = .86+(2*pi-1.72)*j/28
                var r = .34+t*.364+offset+.042*t*cos(a*8)
                row.push([r*sin(a),1.535-t*(.775-.134*cos(a)+.052*cos(a*8)),
                          .11-.33*t+r*cos(a)])
            }
            rows.push(row)
        }
        // Keep the front seam open.
        var start = p.xyz.length/3
        for (var k=0;k<rows.length;++k) {
            for (var i=0;i<=28;++i) {
                var v = rows[k][i]
                p.xyz.push(v[0],v[1],v[2])
                var b = start+k*29+i
                if (i && k) p.faces.push([b-30,b-1,b,b-29])
            }
        }
    }
    drape(cape,[0,.26,.58,.79,.938,.963,1],0)
    drape(hem,[.912,.944],.007)
    ball(collar,[0,1.485,.058],[.458,.188,.425],20)
    ball(cape,[0,1.517,.094],[.454,.163,.439],20)
    ball(hem,[-.298,1.496,.446],[.098,.095,.045],14)
    star(part(group,light),[-.298,1.496,.49],.072,.081)

    var pack = part(group,leather,qsTr("行囊"))
    block(pack,[0,1.165,-.55],[.691,.592,.432],.089, [12,0,0])
    block(trim,[0,1.296,-.748],[.7,.279,.093],.041,[12,0,0])
    block(trim,[-.36,1.134,-.54],[.122,.324,.31],.041)
    block(metal,[-.429,1.188,-.54],[.035,.081,.107],.014)
    rod(cloth,[-.421,1.547,-.532],[.421,1.547,-.532],.15,18)
    rod(trim,[-.429,1.547,-.532],[-.422,1.547,-.532],.087,16)
    for (var side of [-1,1])
        rod(boots,[side*.224-.046,1.547,-.532],[side*.224+.046,1.547,-.532],.16,16)
    var bottle = part(group,paint(qsTr("红药水"),"#f42650",.8,0,.1))
    ball(bottle,[-.427,.916,-.487],[.106,.118,.106],14)
    rod(metal,[-.427,1.004,-.487],[-.427,1.085,-.487],.057)
    ball(part(group,white),[-.515,.962,-.448],[.022,.028,.022],8)
}

function makeTail(group) {
    var path = [[0,.79,-.284,.082],[-.214,.715,-.758,.109],[-.477,.738,-1.037,.139],
                [-.669,.918,-1.24,.146],[-.789,1.192,-1.335,.142],[-.8,1.475,-1.347,.14],
                [-.814,1.701,-1.484,.144],[-.838,1.923,-1.714,.148],
                [-.838,2.18,-1.801,.157],[-.811,2.389,-1.693,.161],
                [-.796,2.453,-1.465,.151],[-.805,2.376,-1.284,.122],
                [-.826,2.234,-1.232,.064],[-.844,2.157,-1.24,0]]
    var curve = [path[0]]
    for (var i=1;i<path.length;++i) {
        for (var t of [.25,.75])
            curve.push(path[i].map(function(v,k) { return v*t+path[i-1][k]*(1-t) }))
    }
    curve.push(path[path.length-1])
    sweep(part(group,fur,qsTr("问号尾巴")),curve,16)
    return path
}

function makeChest(group,lid) {
    var studs = part(group,gold,qsTr("金钉"))
    var glints = part(group,white)
    var wood = part(group,plank,qsTr("箱体"))
    var dark = part(group,oak,qsTr("木板"))
    var pupils = part(group,ink,qsTr("瞳孔"))
    var frame = part(group,iron,qsTr("束带"))
    var trim = part(group,brass,qsTr("包角与铆钉"))
    var deep = part(group,ink,qsTr("箱口"))
    for (var i=0;i<4;++i)
        block(i%2 ? wood : dark,[0,.19+.24*i,0],[2,.241,1.42],.021)
    for (var y of [.122,.981]) {
        block(frame,[0,y,0],[2.076,.186,1.497],.022)
        for (var x of [-.516,0,.516])
            ball(trim,[x,y,.754],[.034,.034,.016],10)
        for (var s of [-1,1]) {
            for (var z of [-.63,.63]) {
                block(trim,[s*.932,y,z],[.28,.247,.297],.035)
                ball(studs,[s*.93,y,z*1.233],[.049,.049,.031],10)
            }
            ball(trim,[s*1.046,y,0],[.019,.032,.032],10)
        }
    }
    for (var bx of [-.931,0,.931])
        block(frame,[bx,.55,0],[.149,.91,1.47],.011)
    block(trim,[0,.88,.803],[.427,.488,.115],.055)
    ball(trim,[0,.954,.802],[.266,.219,.059],16)
    ball(deep,[0,.963,.863],[.081,.077,.016],14)
    block(deep,[0,.865,.865],[.072,.144,.02],.008)
    block(deep,[0,1.065,-.04],[1.97,.051,1.354],.016)
    block(deep,[0,1.186,-.062],[1.936,.254,1.194],.026,[ -8,0,0 ])
    var eyes = part(group,ivory,qsTr("偷看的眼睛"))
    for (var ex of [.19,.514]) {
        ball(eyes,[ex,1.244,.658],[.155,.153,.143],18)
        ball(pupils,[ex-.078,1.254,.778],[.064,.083,.04],14)
        ball(glints,[ex-.096,1.286,.816],[.018,.02,.012],8)
    }
    for (var tx of [-.85,-.075,.74,.86])
        sweep(eyes,[[tx,1.065,.701,.064],[tx+.01,1.112,.704,.046],[tx+.02,1.198,.705,0]],10)
    sweep(part(group,rose,qsTr("舌尖")),[[.89,1.172,.437,.091,.034],[1.024,1.18,.455,.098,.044],
          [1.107,1.13,.478,.094,.04],[1.133,1.028,.498,.088,.04],
          [1.149,.955,.491,.066,.036],[1.155,.914,.485,0]],14,[0,0,1])
    var money = part(group,gold,qsTr("诱饵"))
    for (var c=0;c<3;++c)
        rod(money,[-.367,1.089+c*.049,.657],[-.367,1.134+c*.049,.657],.145,20)
    rod(money,[-.636,1.236,.655],[-.636,1.236,.737],.17,24)
    for (var i=0;i<7;++i)
        rod(money,[-.773+i*.24,1.235,.218],[-.773+i*.24,1.294,.218],.124,16)
    var sparkle = part(group,light,qsTr("闪闪发光"))
    star(sparkle,[-.636,1.236,.742],.101,.117)
    star(sparkle,[-1.259,1.663,.743],.077,.161)
    star(sparkle,[-1.376,1.474,.699],.037,.079)

    // All pieces of the lid are bound to the same hinge at the back rim.
    var shell = part(lid,oak,qsTr("拱盖"))
    var ribs = part(lid,iron,qsTr("拱形束带"))
    var rivets = part(lid,brass,qsTr("盖钉"))
    var boards = part(lid,plank,qsTr("桶板"))
    function arch(p,x,w,r,start,end,steps) {
        var rings = []
        for (var j=0;j<=steps;++j) {
            var a = start+(end-start)*j/steps
            var z = .732+r*cos(a), y = r*sin(a)*.805
            rings.push([[x-w/2,y,z],[x+w/2,y,z],
                        [x+w/2,y*.889,.732+(z-.732)*.889],
                        [x-w/2,y*.889,.732+(z-.732)*.889]])
        }
        loft(p,rings,true)
    }
    for (var j=0;j<12;++j)
        arch(j%2 ? shell : boards,0,2,.733,j*pi/12,(j+1)*pi/12,2)
    for (var side of [-1,1]) {
        var edge = []
        for (var k=0;k<=24;++k) {
            var a = pi*k/24
            edge.push([side*1.001,.588*sin(a),.732+.733*cos(a)])
        }
        if (side<0) edge.reverse()
        var offset = shell.xyz.length/3
        for (var pt of edge) shell.xyz.push(pt[0],pt[1],pt[2])
        cap(shell,edge.map(function(_,idx){return offset+idx}))
    }
    block(ribs,[0,.052,.732],[2.075,.122,1.539],.024)
    for (var rx of [-.953,-.403,.403,.953]) {
        arch(ribs,rx,.17,.77,0,pi,24)
        for (var a of [.21,.67,1.17,1.79,2.38,2.91])
            ball(rivets,[rx,.625*sin(a),.732+.772*cos(a)],[.034,.034,.034],8)
        if (Math.abs(rx)>.9)
            for (var end of [.104,1.36]) block(rivets,[rx,.07,end],[.223,.158,.31],.029)
    }
}

function makeRuins(ruins,garden) {
    var stone = [part(ruins,paint(qsTr("蓝石"),"#6a7598",.18)),
                 part(ruins,paint(qsTr("板岩"),"#545e82",.21)),
                 part(ruins,paint(qsTr("灰岩"),"#8289a5",.23))]
    var rock = part(ruins,paint(qsTr("岩层"),"#384460",.21))
    var greens = part(garden,moss)
    var ivy = part(garden,leaf)
    var floor = paint(qsTr("青石地砖"),"#69779c",.25)
    floor.texture = "qrc:/assets/demo/paving.png"
    var tiles = part(ruins,floor)
    var wall = paint(qsTr("火光映照的拱门"),"#72799a",.24)
    wall.texture = "qrc:/assets/demo/wall.png"
    var arch = part(ruins,wall)
    var seed = 2347
    function random() {
        seed = seed*16807%2147483647
        return seed/2147483647
    }
    function brick() { return stone[Math.floor(random()*3)] }
    for (var x=-4;x<=4;++x) {
        for (var z=-2;z<=2;++z) {
            if (Math.abs(x) === 4 && Math.abs(z) === 2) continue
            var ox = x*.691, oz = z*.747 + .095*sin(x*2.2)
            block(tiles,[ox,-.123-random()*.012,oz],[.687,.246,.743],.026+random()*.023,[0,2*sin(z+x),0])
            if (Math.abs(x)>=3 || Math.abs(z)===2) {
                var h = .21+.195*random()
                block(rock,[ox,-.21-h/2,oz],[.664,h,.692],.073,[0,8*random(),0])
            }
        }
    }
    block(rock,[0,-.343,0],[3.63,.268,2.42],.066)
    // Broken Roman arch behind the chest. Keystones follow the arch radius.
    for (var side of [-1,1]) {
        var cx = 1.116+side*1.075
        for (var j=0;j<5;++j)
            block(arch,[cx,.193+.386*j,-1.464],[.534,.387,.574],.046,[0,random()*5,0])
        for (var y of [.114,1.892])
            block(arch,[cx,y,-1.464],[.69,.241,.688],.039)
    }
    for (var a=0;a<11;++a) {
        var t = pi*(a+.5)/11
        block(arch,[1.116+1.075*cos(t),1.951+1.075*sin(t),-1.464],
              [a===5 ? .647 : .523,.349,.581],.044,[0,0,180*t/pi])
    }
    for (var k=0;k<3;++k)
        for (var i=0;i<3-k;++i)
            block(brick(),[-2.367+.737*i,.183+.364*k,-1.439],[.731,.367,.552],.047,[0,random()*6,0])
    for (var b=0;b<3;++b)
        block(brick(),[2.67,.16+.316*b,-.861],[.567,.323,.724],.056,[0,6*b,0])
    for (var m=0;m<57;++m) {
        var p = [random()*5.33-2.665,.019,random()*3.35-1.675]
        if (Math.abs(p[0])<2.31 && p[2]>-1.21 && p[2]<1.64) continue
        // Keep tufts inside the stepped silhouette of the plinth.
        if (Math.abs(p[2]) > .97 && Math.abs(p[0]) > 2.21)
            p[0] *= .804
        ball(greens,p,[.075+random()*.104,.045,.091],8)
        for (var l=0;l<4;++l)
            ball(ivy,[p[0]+random()*.21-.105,.046,p[2]+random()*.13],[.043,.079,.04],6,
                 [random()*45,0,random()*108-54])
    }
    for (var row=0;row<5;++row) {
        var x0 = .956+.23*row, y0 = 3.383-.074*row
        var stem = []
        for (var n=0;n<4+(row*3)%5;++n) {
            var u = x0+.076*sin(n+row), v = y0-.134*n
            stem.push([u,v,-1.105,.016])
            var lean = n%2 ? 1 : -1
            sweep(n%2 ? greens : ivy,[[u,v,-1.075,.023,.014],
                  [u+.082*lean,v-.049,-1.044,.101,.036],
                  [u+.127*lean,v-.112,-1.025,.06,.026],
                  [u+.135*lean,v-.204,-1.059,0]],10,[1,0,0])
        }
        sweep(ivy,stem,6)
    }
    var capBlue = part(garden,paint(qsTr("月光菇"),"#23dcda",.47,0,.24))
    var stalk = part(garden,ivory,qsTr("菌柄"))
    for (var mushroom of [[-2.51,.976,1],[-2.259,1.117,.623],[2.562,.814,.89],[2.32,1.034,.5],[-2.675,.71,.52]]) {
        var mx = mushroom[0], mz = mushroom[1], s = mushroom[2]
        sweep(stalk,[[mx,0,mz,.06*s],[mx,.076*s,mz,.043*s],[mx+.031,.18*s,mz,.032*s]],10)
        sweep(capBlue,[[mx+.031,.162*s,mz,.104*s],[mx+.031,.181*s,mz,.152*s],
                       [mx+.031,.234*s,mz,.132*s],[mx+.031,.301*s,mz,.047*s],[mx+.031,.315*s,mz,0]],14)
    }
    var bowl = part(ruins,brass,qsTr("壁灯"))
    var cage = part(ruins,iron,qsTr("灯架"))
    rod(cage,[2.18,2.462,-.846],[2.18,2.506,-.846],.218,16)
    for (var i=-1;i<=1;++i)
        rod(cage,[2.18+.069*i,2.3,-.781],[2.18+.167*i,2.504,-.639-.076*Math.abs(i)],.022,8)
    rod(bowl,[2.18,2.03,-1.276],[2.18,2.335,-.848],.067)
    sweep(bowl,[[2.18,2.243,-.846,.073],[2.18,2.483,-.846,.188],
                [2.18,2.53,-.846,.2]],12)
    sweep(part(ruins,flame),[[2.18,2.487,-.846,.116],[2.143,2.672,-.846,.158],
         [2.17,2.786,-.846,.106],[2.224,2.917,-.846,.065],[2.164,3.123,-.846,0]],12)
    sweep(part(ruins,light),[[2.18,2.533,-.704,.06],[2.178,2.659,-.704,.079],
          [2.132,2.866,-.704,0]],10)
    var trail = part(garden,gold,qsTr("沿路的金币"))
    for (var c of [[-.834,1.504],[-.367,1.313],[-.191,.893],[.114,.742],[.036,.505],[.467,1.232]]) {
        // One stepped profile avoids coincident cap centres when reloaded.
        sweep(trail,[[c[0],0,c[1],.128],[c[0],.043,c[1],.128],
                     [c[0],.044,c[1],.105],[c[0],.051,c[1],.105]],20)
    }
}

function build() {
    var mimi = section("Mimi",[-1.284,0,.095],53)
    var face = section(qsTr("猫耳与表情"),[0,2.189,.217],-9,mimi)
    face.pitch = 9
    var tail = section(qsTr("尾巴"),null,0,mimi)
    var chest = section("Mimic",[1.215,0,.103],-12)
    var lid = section(qsTr("箱盖"),[0,1.086,-.732],0,chest)
    var ruins = section(qsTr("地下城遗迹"))
    var garden = section(qsTr("林下宝藏"))
    makeHead(face)
    makeAdventurer(mimi)
    var path = makeTail(tail)
    makeChest(chest,lid)
    makeRuins(ruins,garden)
    return {groups:[mimi,face,tail,chest,lid,ruins,garden],mimi:mimi,chest:chest,
            lid:lid,tail:tail,face:face,tailPath:path}
}

// Give every editable part a pivot at its own bounds centre.
function geometry(p) {
    var uv
    if (p.material.texture) {
        // Project the baked floor and firelight in section coordinates.
        // Wrap the barrel and side boards in horizontal wood grain.
        var map = p.material.texture
        var coords = []
        for (var j=0;j<p.xyz.length;j+=3) {
            var x=p.xyz[j], y=p.xyz[j+1], z=p.xyz[j+2]
            if (map.endsWith("paving.png")) coords.push([.5+x/6.5,.5-z/4])
            else if (map.endsWith("wall.png")) coords.push([.5+x/6.5,(y+.2)/3.95])
            else coords.push([.5+.38*x+.075*z,.025+.82*y+.059*z])
        }
        uv = p.faces.map(function(face) { return face.map(function(id) { return coords[id] }) })
    }
    var bounds = Mesh.positionsBounds(p.xyz)
    var center = M.mul(M.add(bounds.min,bounds.max),.5)
    for (var i=0;i<p.xyz.length;++i) p.xyz[i] -= center[i%3]
    return {mesh:Mesh.fromFaces(p.xyz,p.faces,uv),position:center}
}
