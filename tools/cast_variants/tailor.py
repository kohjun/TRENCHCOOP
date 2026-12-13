"""Garment patterns for Trenchcoop. Lengths in metres, +Z up, wearer faces -Y.

The outer shell, piping and back yoke use the same cutting pattern. Each row
of the coat follows a horizontal loop, interrupted only by the front split.
"""
from math import sin, cos, pi, tau, exp, copysign
from mathutils import Vector
from parts import palette, pivot, mats, block as _box
from superette import mesh

palette(dict(brass="f7b836", outsole="352038", canvas="ffefd0"))


def block(*args):
    box=_box(*args)
    box.modifiers["Piping"].segments=2
    return box


def _panel(parent, name, rows, mat, *, wrap=True, ends=True, reverse=False):
    """Quads with an unwelded UV seam, but a welded geometric seam."""
    n, h = len(rows[0]), len(rows)
    count = n if wrap else n-1
    faces = []
    uv = []
    for j in range(h-1):
        for i in range(count):
            a, b = j*n+i, j*n+(i+1)%n
            faces.append((a,b,b+n,a+n))
            uv.extend(((i/count,j/(h-1)),((i+1)/count,j/(h-1)),
                       ((i+1)/count,(j+1)/(h-1)),(i/count,(j+1)/(h-1))))
    if wrap and ends:
        for end in (0,h-1):
            ring = list(range(n)) if end else list(reversed(range(n)))
            faces.append(tuple(end*n+i for i in ring))
            uv.extend((.5+.48*cos(tau*i/n),.5+.48*sin(tau*i/n)) for i in ring)
    if reverse:
        faces = [f[::-1] for f in faces]
        uv = [v for i in range(0,4*count*(h-1),4) for v in uv[i:i+4][::-1]] + (
            uv[-2*n:-n][::-1]+uv[-n:][::-1] if wrap and ends else [])
    ob = mesh(parent,name,[p for row in rows for p in row],faces,mat)
    layer = ob.data.uv_layers.new(name='UVMap')
    layer.data.foreach_set('uv',[v for pair in uv for v in pair])
    if wrap and ends:
        for face in ob.data.polygons[-2:]:
            face.use_smooth=False
    return ob


def _lined(ob, depth=.03, edge=.009, lining=None):
    mod = ob.modifiers.new("Self facing","SOLIDIFY")
    mod.thickness=depth
    if lining:
        ob.data.materials.append(mats[lining])
        mod.material_offset=1
        mod.material_offset_rim=1
    bevel=ob.modifiers.new("Pressed edge","BEVEL")
    bevel.width,bevel.segments=edge,1 if edge<.01 else 2
    return ob


def _tube(parent,name,path,mat,n=10):
    """Sweep a variable radius profile with parallel transport across elbows."""
    ctr = [Vector(pt[:3]) for pt in path]
    x = Vector((1,0,0))
    rings = []
    for i,p in enumerate(ctr):
        t = (ctr[min(i+1,len(ctr)-1)]-ctr[max(0,i-1)]).normalized()
        y = t.cross(x)
        if y.length_squared < .001:
            y = t.orthogonal()
        y.normalize()
        x = y.cross(t)
        r = path[i][3]
        ry = path[i][-1]
        rings.append([p + x*(r*cos(tau*k/n)) + y*(ry*sin(tau*k/n)) for k in range(n)])
    return _panel(parent,name,rings,mat)


def _cord(p,name,points,r,mat):
    return _tube(p,name,[(*v,r) for v in points],mat,7)


def _stud(p,x,y,z,r,mat,depth=.015,sign=-1,n=12):
    _tube(p,"Snap",[(x,y+sign*depth*d,z,r*q) for d,q in
                    ((-.7,.77),(-.4,.96),(.35,1),(.85,.84),(1,.49))],mat,n)


def _stitches(p, points, r=.0054, mat="canvas"):
    """Each pair of coordinates describes one little lockstitch."""
    vs,fs=[],[]
    for a,b in points:
        a,b=Vector(a),Vector(b)
        axis=(b-a).normalized()
        u=axis.orthogonal().normalized()*r
        v=axis.cross(u)
        j=len(vs)
        for mid in (a,b):
            vs.extend((mid+u,mid+v,mid-u,mid-v))
        for k in range(4):
            e=j+k
            f=j+(k+1)%4
            fs.append((e,f,f+4,e+4))
        fs.extend(((j+3,j+2,j+1,j),(j+4,j+5,j+6,j+7)))
    return mesh(p,"Topstitch",vs,fs,mat,False)


# Hem to neck. z, width, depth, open width at centre, fold amplitude.
_CUT = [
    (.051,.801,.484,.283,.032),(.067,.813,.493,.283,.032),
    (.102,.818,.501,.28,.031),(.148,.811,.497,.277,.03),
    (.28,.779,.487,.272,.029),(.432,.757,.488,.29,.023),
    (.56,.756,.479,.319,.021),(.718,.732,.472,.29,.017),
    (.827,.709,.447,.25,.012),(.864,.706,.446,.216,.011),
    (.902,.677,.438,.186,.008),(.95,.644,.43,.174,.004),
    (1.043,.655,.428,.17,.006),(1.089,.679,.443,.194,.011),
    (1.136,.706,.448,.211,.018),(1.232,.703,.452,.27,.02),
    (1.42,.721,.459,.288,.017),(1.592,.746,.46,.254,.009),
    (1.728,.72,.436,.191,.006),(1.816,.67,.406,.13,.004),
    (1.877,.524,.352,.115,.002),(1.92,.369,.334,.112,0),
    (1.948,.267,.277,.117,0)]


def _pattern(row, u, advance=0):
    """Hem fall, crown and bias of one cut. u spans from one lapel to the other."""
    z,w,d,opening,depth = row
    a = opening/w
    t = a+(tau-2*a)*u
    billow = depth*(.75*sin(10*t+.43+z*.43)+.46*cos(5*t-z)+.38*sin(16*t+z*2))
    hem = max(0.,1-z/.48)**2
    vent= .118*exp(-((u-.5)/.025)**2)
    z+=hem*(.032*sin(4*t+.32)-.014*sin(8*t)+vent)
    return ((w+billow+advance)*sin(t),-(d+.83*billow+advance)*cos(t),z)


def _button(coat,x,y,z,r=.064):
    # The button shank reaches the curved cloth beneath each rigid disc.
    _tube(coat,"Shank",[(x,y+.052,z,r*.53),(x,y,z,r*.65)],"belt",8)
    _stud(coat,x,y,z,r,"belt",.019)
    _stud(coat,x,y-.016,z,r*.765,"gold",.013)
    _stud(coat,x,y-.027,z,r*.528,"brass",.007)
    for s in [-1,1]:
        _cord(coat,"Cross stitch",[(x+s*.016,y-.038,z-.016),
                                  (x-s*.016,y-.038,z+.016)],.006,"canvas")


def _shell(coat):
    us = [i/56 for i in range(57)]
    shell = _panel(coat,"Twilled cotton",
                   [[_pattern(row,t) for t in us] for row in _CUT],"cloth",wrap=False)
    _lined(shell,.031,.008,"inner")
    # Coordinated facing with a lifted centre-back kick vent.
    band = _panel(coat,"Turned hem",
                  [[_pattern(row,t,.009) for t in us] for row in _CUT[:3]],"hem",wrap=False)
    _lined(band,.014,.006)
    for edge in (0,1):
        _cord(coat,"Placket",[_pattern(row,edge,.006) for row in _CUT[:19]],.012,"hem")
    for t in (.247,.753,.50):
        _cord(coat,"French seam",[_pattern(row,t,.002) for row in _CUT[2:18]],.007,"hem")
    # Overlapping shoulder cape, a buttoned back vent and storm shield.
    sections=[]
    for z,w,d,delta in [(1.374,.755,.495,1),(1.409,.763,.505,1),
                        (1.613,.775,.50,.61),(1.766,.744,.463,.23),
                        (1.856,.635,.398,.09),(1.918,.406,.352,0)]:
        ring=[]
        for j in range(35):
            a = pi+(j-17)/17*1.74
            ring.append((w*sin(a),-d*cos(a),z+delta*(.164*abs(sin(a*.5-pi*.5))-.043*cos(4*a))))
        sections.append(ring)
    _lined(_panel(coat,"Storm flap",sections,"cloth",wrap=False),.037,.012,"hem")
    _cord(coat,"Back piping",sections[0],.013,"lapel")
    _stud(coat,0,.508,1.442,.057,"belt",.023,1)
    _stud(coat,0,.532,1.442,.031,"gold",.01,1)
    # High collar opens away from Nuri's chin.
    collar = []
    for z,w,d in [(1.828,.398,.331),(1.887,.407,.34),(2.016,.461,.421),(2.038,.46,.42)]:
        collar.append([(sin(a)*w,-cos(a)*d,z-.092*cos(a)) for a in
                       [.82+(tau-1.64)*i/36 for i in range(37)]])
    _lined(_panel(coat,"Stand",collar,"lapel",wrap=False),.035,.009,"hem")
    _cord(coat,"Back binding",collar[-1],.009,"belt")


def _lapel(coat,s):
    # Both pieces are wound with their face out. Extra edges bow the lapel
    # away from the chest so the silhouette remains readable from the side.
    rows=[]
    for z,xi,yi,xo,yo in [(1.102,.182,-.475,.203,-.478),
             (1.168,.189,-.481,.286,-.47),(1.39,.179,-.509,.519,-.432),
             (1.551,.175,-.494,.642,-.417),(1.643,.166,-.471,.502,-.407),
             (1.799,.214,-.427,.396,-.362)]:
        rows.append([(s*(xi+u*(xo-xi)),yi+u*(yo-yi)-.036*sin(pi*u),z)
                    for u in (0,.23,.51,.79,1)])
    _lined(_panel(coat,"Collar",rows,"lapel",wrap=False,reverse=s<0),.079,.013,"hem")
    _cord(coat,"Lapel edge",[r[-1] for r in rows],.009,"hem")
    accents=[]
    for k in range(6):
        def stitch(t):
            return (s*(.252+.325*t),-.508+.063*t,1.176+.358*t)
        accents.append((stitch(k/6),stitch((k+.54)/6)))
    _stitches(coat,accents)
    top=[]
    for xi,yi,zi,xo,yo,zo in [(.169,-.496,1.663,.661,-.419,1.646),
                  (.141,-.487,1.756,.622,-.414,1.72),
                  (.173,-.434,1.845,.512,-.36,1.834),
                  (.257,-.355,1.934,.39,-.296,1.927)]:
        top.append([((xi+(xo-xi)*t)*s,yi+(yo-yi)*t-.045*sin(t*pi),zi+(zo-zi)*t)
                    for t in (0,.26,.55,.79,1)])
    _lined(_panel(coat,"Collar",top,"lapel",wrap=False,reverse=s<0),.109,.012,"hem")
    _button(coat,s*.424,-.477,1.512,.073)
    _button(coat,s*.391,-.407,1.166,.056)


def _belt(coat):
    # Belt and keepers sit outside the fabric. A tapered free end goes
    # through the buckle from right to left.
    rings=[]
    for z,w,d in [(.894,.695,.472),(.901,.721,.493),(.921,.733,.50),
                  (1.039,.733,.50),(1.053,.72,.493),(1.06,.713,.485)]:
        rings.append([(w*sin(a),-d*cos(a),z+.019*sin(a)) for a in
                      [tau*i/48 for i in range(48)]])
    _lined(_panel(coat,"Leather strap",rings,"belt",ends=False),.047,.005)
    for a in [-2.69,2.69,-1.78,1.78,-.677,.677]:
        panel = [[(w*sin(t),-d*cos(t),z+.019*sin(t)) for t in
                     [a-.071,a-.034,a,a+.034,a+.071]]
                 for z,w,d in [(.859,.708,.466),(.884,.744,.507),
                                (.94,.752,.519),(1.04,.752,.519),(1.087,.706,.454)]]
        _lined(_panel(coat,"Keeper",panel,"hem",wrap=False),.028,.008)
    block(coat,"Buckle",(.037,-.518,.985),(.309,.076,.188),"brass",.029,-.03)
    block(coat,"Buckle rim",(.037,-.548,.99),(.308,.048,.187),"gold",.022,-.03)
    block(coat,"Leather",(.037,-.576,.99),(.188,.028,.097),"belt",.013,-.03)
    block(coat,"Tongue",(.106,-.599,.99),(.131,.026,.027),"brass",.011,-.03)
    for i in range(3):
        _stud(coat,-.176-i*.071,-.5*cos((.176+i*.071)/.733),.972,.017,"inner",.01,n=10)


def _pocket(coat,s):
    rows = []
    for z,xi,xo in [(.22,.478,.617),(.23,.446,.652),(.27,.419,.679),
                    (.491,.393,.687),(.542,.392,.669),(.593,.391,.661)]:
        row=[]
        for u in (0,.18,.45,.72,.9,1):
            x=xi+u*(xo-xi)
            row.append((s*x,-.495+.77*(x-.381)-.036*sin(pi*u),z+.105*u))
        rows.append(row)
    _lined(_panel(coat,"Cargo pocket",rows,"cloth",wrap=False,reverse=s<0),.056,.011,"hem")
    _cord(coat,"Edge cord",[r[-1] for r in rows[::-1]]+rows[0][-2::-1]+[r[0] for r in rows[1:]],.009,"hem")
    flap = []
    for z,xi,xo,beak in [(.488,.39,.679,.052),(.521,.377,.685,.042),
                        (.624,.38,.679,0),(.643,.392,.66,0)]:
        row=[]
        for u in (0,.18,.46,.7,.86,1):
            x=xi+u*(xo-xi)
            row.append((s*x,-.523+.77*(x-.381)-.039*sin(pi*u),z+.105*u-beak*sin(pi*u)))
        flap.append(row)
    _lined(_panel(coat,"Pocket flap",flap,"lapel",wrap=False,reverse=s<0),.053,.012,"hem")
    _stud(coat,s*.503,-.474,.581,.039,"belt")
    _stud(coat,s*.503,-.488,.581,.024,"gold")
    _button(coat,s*.344,-.452,.235,.049)


def outfit(coat):
    _shell(coat)
    _belt(coat)
    for s in (-1,1):
        _lapel(coat,s)
        _pocket(coat,s)


def _shoe(shoe,side):
    def last(name,mat,profile):
        rows=[]
        for z,w,d,mid,rise in profile:
            row=[]
            for i in range(28):
                a=tau*i/28
                x=copysign(abs(sin(a))**.77,sin(a))
                y=-copysign(abs(cos(a))**.76,cos(a))
                row.append((w*x*(1-.102*y),mid+d*y,z+rise*y))
            rows.append(row)
        _panel(shoe,name,rows,mat)

    last("Rubber sole","outsole",[
        (-.145,.222,.339,-.091,0),(-.137,.247,.369,-.091,0),
        (-.119,.26,.381,-.091,0),(-.084,.258,.378,-.091,0)])
    last("Foxing","canvas",[
        (-.105,.251,.371,-.094,0),(-.091,.267,.393,-.094,-.004),
        (-.054,.267,.393,-.094,-.008),(-.034,.256,.384,-.094,-.011)])
    last("Racing stripe","cherry",[
        (-.079,.269,.395,-.094,-.006),(-.066,.269,.395,-.094,-.007)])
    last("High top","cherry",[
        (-.049,.252,.377,-.093,-.012),(.005,.251,.375,-.092,-.01),
        (.079,.235,.346,-.083,.004),(.126,.209,.281,-.041,.028),
        (.17,.178,.213,-.006,.032),(.193,.16,.169,.013,.023),
        (.186,.128,.145,.012,.016)])
    last("Toe cap","melon",[
        (-.043,.225,.169,-.315,0),(-.012,.23,.164,-.317,0),
        (.049,.223,.157,-.308,0),(.085,.192,.139,-.299,0),
        (.105,.14,.102,-.286,0),(.111,.082,.083,-.29,0)])
    last("Padded collar","outsole",[
        (.155,.153,.183,.011,.022),(.187,.169,.185,.013,.024),
        (.205,.162,.17,.014,.023),(.201,.131,.139,.017,.021)])
    _tube(shoe,"Ankle",[(0,.023,.133,.093),(0,.046,.234,.101)],"canvas",14)
    _tube(shoe,"Ribbed sock",[(0,.023,.166,.131),(0,.025,.217,.138),
         (0,.028,.233,.139),(0,.032,.241,.125)],"snow",18)
    _tube(shoe,"Ankle stripe",[(0,.026,.216,.14),(0,.028,.229,.141)],"denim",18)
    # Contrasting heel counters, a pull loop and knotted lacing.
    block(shoe,"Pull tab",(0,.229,.135),(.089,.046,.184),"melon",.015)
    _cord(shoe,"Heel loop",[(-.028,.224,.218),(-.028,.244,.268),
                             (.028,.244,.268),(.028,.224,.218)],.013,"apricot")
    for i in range(3):
        y,z = -.161-.063*i,.181-.029*i
        _tube(shoe,"Shoelace",[(-.123,y,z-.028,.012),(-.107,y,z-.018,.018),
              (0,y,z+.006,.018),(.107,y,z-.018,.018),(.123,y,z-.028,.012)],"canvas")
    _stud(shoe,0,-.458,.038,.092,"outsole",.026)
    _stud(shoe,0,-.483,.038,.051,"bluebell",.015)
    _cord(shoe,"Orbit",[(-.077,-.49,.038-.035*side),(-.05,-.499,.038-.02*side),
                          (0,-.509,.038),(.05,-.499,.038+.02*side),
                          (.077,-.49,.038+.035*side)],.011,"star")
    _stud(shoe,-.016,-.498,.057,.012,"snow",.006,n=8)


def sneakers(root):
    for s in (-1,1):
        shoe=pivot("BootL" if s<0 else "BootR",(s*.355,-.063,.145),root)
        shoe.rotation_euler.z=s*.26
        _shoe(shoe,s)


def _wave(wave):
    """Five-finger glove with a continuous palm and separate thumb root."""
    verts, faces, rings = [],[],[]
    # Front and back, five vertices across the palm for four finger roots.
    for z,w,h in [(-.163,.087,.081),(-.121,.119,.098),(-.067,.168,.115),
                  (.058,.179,.118),(.103,.169,.091)]:
        n = len(verts)
        for side in (-1,1):
            verts.extend([(w*x,side*h*(1.04-.31*abs(x)**2),z) for x in (-1,-.5,0,.5,1)])
        ring=[n+k for k in (0,1,2,3,4,9,8,7,6,5)]
        if rings:
            prev = rings[-1]
            for i in range(10):
                if z==.058 and i==9:
                    thumb=(prev[9],prev[0],ring[0],ring[9])
                    continue
                j=(i+1)%10
                faces.append((prev[i],prev[j],ring[j],ring[i]))
        rings.append(ring)
    for i,height in enumerate([.29,.32,.283,.226]):
        faces.append((i+5,i+6,i+1,i))
        root=(n+i,n+i+1,n+i+6,n+i+5)
        sign=i-1.5
        for a,r in ((.26,.043),(.56,.047),(.74,.049),(.96,.032),(1,.017)):
            x=sign*(.084+.045*a)
            y=.019*sin(a*pi)
            z=.103+(height-.103)*a
            j=len(verts)
            verts.extend([(x-r,y-r,z),(x+r,y-r,z),(x+r,y+r,z),(x-r,y+r,z)])
            for k in range(4):
                l=(k+1)%4
                faces.append((root[k],root[l],j+l,j+k))
            root=tuple(range(j,j+4))
        faces.append(root)
    for x,y,z,r in [(-.207,-.025,.014,.059),(-.259,-.034,.062,.081),
                    (-.284,-.038,.085,.041)]:
        j=len(verts)
        verts.extend([(x-.69*r,y+r,z-.72*r),(x-.69*r,y-r,z-.72*r),
                      (x+.69*r,y-r,z+.72*r),(x+.69*r,y+r,z+.72*r)])
        for k in range(4):
            l=(k+1)%4
            faces.append((thumb[k],thumb[l],j+l,j+k))
        thumb=tuple(range(j,j+4))
    faces.append(thumb)
    palm=mesh(wave,"Palm",verts,faces,"canvas")
    palm.location=(.552,-.486,.013)
    sub=palm.modifiers.new("Webbing","SUBSURF")
    sub.levels=sub.render_levels=2
    for dx in [-.063,0,.063]:
        _stud(wave,.552+dx,-.594+abs(dx)*.091,.044-abs(dx)*.43,
              .019 if not dx else .015,"hem",.012,n=10)


def _checklist(carry):
    _tube(carry,"Palm",[(-.343,-.338,-.51,.082),(-.389,-.407,-.559,.128),
                        (-.465,-.445,-.606,.107),(-.483,-.451,-.623,.073)],"canvas",14)
    paper = pivot("Shopping list",(-.299,-.535,-.707),carry)
    paper.rotation_euler.y=-.187
    paper.rotation_euler.z=-.225
    block(paper,"Paper",(0,0,0),(.359,.045,.465),"milk",.021)
    block(paper,"Tape",(0,-.025,.218),(.181,.016,.063),"apricot",.008,.07)
    for i in range(3):
        z=.107-i*.113
        block(paper,"Box",(-.071,-.026,z),(.066,.018,.066),"spruce",.009)
        block(paper,"Inset",(-.071,-.039,z),(.043,.014,.043),"snow",.005)
        if i<2:
            _cord(paper,"Tick",[(-.102,-.048,z+.01),(-.07,-.052,z-.013),
                                 (-.022,-.048,z+.055)],.013,"cherry")
        block(paper,"Scribble",(.075,-.028,z),(.127-.015*i,.013,.025),"ink",.006)
    _tube(paper,"Mitten",[(-.209,.054,-.039,.041),(-.209,.053,-.018,.082),
          (-.21,.049,.079,.102),(-.21,.05,.152,.081),(-.21,.05,.18,.043)],"canvas")
    for k in range(3):
        z=.157-k*.077
        _tube(paper,"Finger",[(-.249,.044,z,.039),(-.243,.002,z,.045),
                (-.22,-.031,z,.043),(-.189,-.053,z,.044),(-.157,-.055,z,.042),
                (-.131,-.055,z,.022)],"canvas")


def _turnback(owner,center,direction):
    axis=Vector(direction).normalized()
    for mat,profile in [("lapel",[(-.108,.173),(-.092,.204),(-.063,.213),
                                       (.059,.213),(.092,.206),(.109,.177)]),
                        ("hem",[(-.051,.211),(-.041,.217),(.041,.217),(.05,.211)])]:
        path=[(*(Vector(center)+t*axis),r) for t,r in profile]
        _tube(owner,"Cuff",path,mat,18)


def sleeves(coat):
    carry=pivot("Carry",(-.527,0,1.67),coat)
    _tube(carry,"Left sleeve",[
        (.081,.013,.069,.164),(-.051,.003,.007,.202),(-.123,-.018,-.067,.225),
        (-.179,-.049,-.155,.228),(-.209,-.066,-.21,.219),
        (-.238,-.078,-.247,.192),(-.253,-.098,-.283,.216),
        (-.284,-.136,-.348,.23),(-.326,-.212,-.443,.215),
        (-.361,-.277,-.496,.181),(-.392,-.355,-.559,.167)],"cloth",18)
    _turnback(carry,(-.358,-.304,-.501),(-.24,-.73,-.662))
    _button(carry,-.473,-.457,-.41,.044)
    _checklist(carry)

    wave=pivot("Wave",(.50,.035,1.674),coat)
    _tube(wave,"Right sleeve",[
        (-.077,.013,.089,.132),(.046,.007,.021,.208),(.111,-.016,-.045,.223),
        (.166,-.042,-.108,.223),(.206,-.079,-.164,.208),
        (.23,-.109,-.196,.19),(.262,-.145,-.236,.221),
        (.324,-.213,-.276,.227),(.386,-.281,-.288,.213),
        (.455,-.346,-.265,.193),(.502,-.399,-.212,.174),
        (.536,-.445,-.147,.164)],"cloth",18)
    _turnback(wave,(.516,-.429,-.17),(.303,-.374,.877))
    _button(wave,.504,-.631,-.236,.048)
    _wave(wave)
