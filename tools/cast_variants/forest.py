"""Forest Night Market. The fruit seller and three tiny field researchers."""
import math
from mathutils import Vector
from parts import pivot, ball, pill, block, shell, finish, mats, palette
import bpy

palette(dict(
    cocoa="3C2031", paw="603242", rust="DD542E", spice="A53026",
    ginger="FF8835", cream="FFF2CB", salmon="FF8E7C", caramel="CB6732",
    plum="201935", milk="FFFCF1", pine="195056", fern="198579", lake="41D3AB",
    spring="C8F257", berry="EE404B", coral="FF8060", butter="FFD557",
    lagoon="4CDDC5", foam="A5FCCE", grape="9672ED", lilac="C9AAFF",
    berryblue="523788", lagoonblue="227E88", moon="FFCE48", honeydew="FF9D35",
))


def bud(p, name, at, dims, col, angle=0., taper=0., k=1., n=24):
    """Soft rounded superellipsoid, tapering towards its local north pole."""
    ob = ball(p, name, at, dims, col, angle, n)
    for v in ob.data.vertices:
        x, y, z = [math.copysign(abs(c)**k, c) for c in v.co]
        r = 1.-taper*z
        v.co = (x*r, y*r, z)
    ob.data.update()
    return ob


def sweep(p, name, points, color, segments=12):
    """Round sweep in the plane of the face. Fourth coordinate is the radius."""
    pos = [Vector(pt[:3]) for pt in points]
    verts, faces = [], []
    for i, pt in enumerate(pos):
        t = (pos[min(i+1, len(pos)-1)]-pos[max(0, i-1)]).normalized()
        u = t.cross(Vector((0.,1.,0.))).normalized()
        v = t.cross(u)
        for j in range(segments):
            a = math.tau*j/segments
            verts.append(pt+points[i][3]*(math.cos(a)*u+math.sin(a)*v))
            if i:
                a, b = i*segments+j, i*segments+(j+1)%segments
                faces.append((a-segments, b-segments, b, a))
    faces += [tuple(range(segments-1,-1,-1)), tuple(range(len(verts)-segments,len(verts)))]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    ob = bpy.data.objects.new(name,mesh)
    bpy.context.scene.collection.objects.link(ob)
    finish(ob,name,color,p)
    return ob


def leaf(p, at, size, sign=1, color="spring"):
    x,y,z = at
    bud(p,"Leaf",(x+sign*.6*size,y,z+.46*size),(.39*size,.23*size,.83*size),color,
        sign*.96,.38,.95,16)


def fruit(p, at, size):
    x,y,z = at
    bud(p,"Crabapple",at,(size,size*.7,size),"berry",0,-.14,.88)
    ball(p,"Shine",(x-size*.36,y-size*.63,z+size*.33),
         (.16*size,.08*size,.20*size),"milk",.68,12)
    leaf(p,(x,y,z+size*.87),size,1)


def eye(p, x, y, z, w, h, iris="plum"):
    ball(p,"Pupil",(x,y,z),(w,.61*w,h),iris)
    ball(p,"Catchlight",(x-.26*w,y-.56*w,z+.34*h),(.27*w,.13*w,.28*w),"milk",seg=16)
    ball(p,"Speckle",(x+.33*w,y-.53*w,z-.30*h),(.12*w,.08*w,.12*w),"cream",seg=12)


def build_clerk():
    body = pivot("clerk_Body",(0,0,0))
    # A continuous tapered fox tail with rings following the curve.
    path = []
    for i in range(37):
        t = i/36
        x = .08+.92*math.sin(t*2.03)
        z = .77-.48*math.sin(t*math.pi)+.49*t*t
        r = (.104+.114*math.sin(t*2.45))*min(1, math.sqrt((1.-t)*6)+.01)
        path.append((x,.26+.12*math.sin(math.pi*t),z,r))
    tail = sweep(body,"Tail",path,"rust",24)
    tail.data.materials.append(mats["spice"])
    tail.data.materials.append(mats["cream"])
    for f in tail.data.polygons:
        ring = f.index//24
        f.material_index = 2 if ring>=31 else int((ring//4)%2)

    bud(body,"Tunic",(0,0,.883),(.406,.337,.405),"butter",0,.14,.79)
    bud(body,"Apron",(0,-.176,.89),(.37,.205,.376),"fern",0,.25,.69)
    bud(body,"Pocket",(0,-.369,.784),(.223,.034,.13),"pine",0,-.03,.56)
    block(body,"Hem",(0,-.399,.894),(.402,.026,.035),"lake",.012)
    fruit(body,(0,-.411,.767),.064)
    for s in (-1,1):
        bud(body,"Knee",(s*.184,0,.505),(.152,.158,.21),"cocoa")
        side = "Left" if s<0 else "Right"
        leg = pivot("clerk_Leg"+side,(s*.185,0,.57),body)
        bud(leg,"Fur",(0,0,-.171),(.136,.132,.259),"cocoa",0,0,.77)
        bud(leg,"Sock",(0,0,-.342),(.142,.139,.081),"cream",0,0,.71)
        bud(leg,"Boot",(0,-.063,-.445),(.166,.224,.134),"pine",0,.11,.73)
        bud(leg,"Sole",(0,-.07,-.521),(.176,.24,.047),"ginger",0,0,.51)
        block(leg,"Strap",(0,-.172,-.351),(.241,.074,.05),"lake",.021)
        arm = pivot("clerk_Arm"+side,(s*.344,0,1.15),body)
        pill(arm,"Forearm",(0,0,0),(.155*s,-.064,-.43),.123,"cocoa")
        bud(arm,"Puff",(.068*s,0,-.134),(.168,.175,.211),"butter",-.36*s,.05,.91)
        bud(arm,"Seam",(.118*s,-.012,-.271),(.15,.159,.057),"cream",-.36*s,0,.76)
        ball(arm,"Paw",(.172*s,-.104,-.455),(.135,.135,.144),"paw")
        ball(arm,"Thumb",(.10*s,-.2,-.411),(.064,.059,.071),"cocoa")
        for i in (-1,0,1):
            ball(arm,"Digits",(.174*s+.063*i,-.156,-.535+.012*abs(i)),
                 (.054,.072,.061),"cocoa",seg=16)
        pill(body,"Bib",(.217*s,-.279,1.04),(.194*s,-.116,1.247),.058,"fern")
        ball(body,"Brass",(.215*s,-.349,1.083),(.034,.02,.034),"butter")
        bud(body,"Kerchief",(.09*s,-.315,1.19),(.121,.066,.068),"berry",-.39*s,.06,.8)
    ball(body,"Knot",(0,-.371,1.176),(.059,.04,.062),"coral")

    head = pivot("clerk_Head",(0,0,1.325),body)
    eyes = pivot("clerk_Eyes",(0,-.442,.325),head)
    brows = pivot("clerk_Brows",(0,-.406,.469),head)
    smile = pivot("clerk_Smile",(0,-.503,.16),head)
    gasp = pivot("clerk_Gasp",(0,-.503,.16),head)
    bud(head,"Flame",(0,0,.347),(.548,.406,.453),"rust",0,.085,.92,40)
    for s in (-1,1):
        for y,w,h,color in [(0,.189,.271,"cream"),(-.049,.158,.226,"spice"),(-.098,.093,.151,"paw")]:
            bud(head,"Tufted ear",(.406*s,y,.692),(w,w*.65,h),color,.56*s,.38,.93)
        # Split cream cheek whiskers sweep upward into the rust cheekbones.
        for i in range(2):
            bud(head,"Ruff",((.37+.035*i)*s,-.076,.175+.081*i),
                (.102,.192,.206),"cream",s*(1.7-.30*i),.33)
        patch = bud(head,"Porcelain",(.313*s,-.233,.266),(.194,.124,.205),
                    "cream",.73*s,-.14,.9)
        patch.rotation_euler.z = .68*s
        mask = bud(head,"Mask",(.205*s,-.337,.311),(.148,.104,.202),
                   "spice",-.46*s,.10,.91,32)
        mask.rotation_euler.z = .33*s
        eye(eyes,s*.197,0,0,.067,.092)
        ball(brows,"Brow",(.204*s,.025,.019),(.104,.039,.053),"cream",s*.18)
        ball(head,"Rouge",(.328*s,-.384,.223),(.067,.024,.032),"salmon",s*.15)
        ball(head,"Muzzle",(.065*s,-.374,.207),(.139,.11,.12),"cream")
        sweep(smile,"Dimple",[(x*s,y,z,r) for x,y,z,r in [
            (0,0,.019,.012),(.022,0,.001,.012),(.051,.002,-.006,.013),
            (.078,.003,.005,.011),(.094,.005,.025,.003)]],"cocoa")
    bud(head,"Snout",(0,-.474,.259),(.065,.043,.043),"plum",0,-.23,.8)
    ball(head,"Dew",(-.019,-.513,.274),(.018,.008,.008),"milk")
    ball(gasp,"Oh",(0,0,0),(.048,.02,.057),"cocoa")
    ball(gasp,"Tongue",(0,-.018,-.021),(.031,.01,.02),"salmon")
    # Market beret with a berry sprig tucked into the band.
    cap = pivot("Beret",(-.065,.004,.732),head)
    cap.rotation_euler[1] = -.14
    bud(cap,"Band",(0,0,0),(.335,.308,.054),"pine",0,0,.67)
    bud(cap,"Felt",(-.026,0,.069),(.369,.325,.125),"fern",0,-.14,.86)
    ball(cap,"Stem",(-.051,0,.19),(.045,.044,.036),"pine")
    fruit(cap,(.133,-.289,.059),.072)
    leaf(cap,(.128,-.292,.126),.115,-1,"lake")
    return body


def captain(coat):
    head = pivot("Captain",(-.032,-.076,2.306),coat)
    head.rotation_euler[1] = -.067
    bud(head,"Gill captain",(0,0,0),(.559,.441,.435),"lagoon",0,.14,.8,40)
    eyes = pivot("CaptainEyes",(0,-.391,.048),head)
    for s in (-1,1):
        for i in range(3):
            angle = s*(.82+.56*i)
            bud(head,"Frill",((.542+.045*(i==1))*s,-.018,.102-i*.111),
                (.072,.076,.195-.025*i),"lagoonblue",angle,.2)
            ball(head,"Tip",((.686+.063*(i==1)-.01*i)*s,-.014,.222-i*.212),
                (.067,.064,.069),"spring")
        bud(eyes,"Sclera",(.198*s,0,0),(.17,.085,.182),"milk",.17*s)
        eye(eyes,.178*s,-.071,-.006,.111,.136)
        ball(head,"Flush",(.387*s,-.353,-.088),(.079,.03,.044),"salmon")
        for i in range(2):
            ball(head,"Freckle",((.422+i*.038)*s,-.329+i*.033,.066+i*.039),
                 (.021,.022,.019),"foam",seg=12)
        sweep(head,"Dandy whisker",[(s*x,y,z,r) for x,y,z,r in [
            (0,-.467,-.129,.038),(.067,-.499,-.144,.085),(.143,-.51,-.182,.098),
            (.235,-.489,-.202,.079),(.321,-.46,-.186,.051),(.364,-.45,-.137,.029),
            (.362,-.45,-.091,.022),(.332,-.452,-.075,.009)]],"plum")
    ball(head,"Button nose",(0,-.525,-.075),(.076,.059,.06),"honeydew")
    hat = pivot("Fedora",(0,0,.292),head)
    hat.rotation_euler[1] = -.075
    bud(hat,"Felt",(0,0,0),(.72,.593,.059),"pine",0,0,.85,40)
    shell(hat,"Crown",[(0,.48,.405),(.064,.495,.417),(.276,.41,.339),(.317,.339,.305),
                      (.322,.268,.25),(.275,.198,.153),(.273,.001,.001)],"fern")
    shell(hat,"Band",[(.047,.499,.426),(.153,.472,.396)],"butter")
    fruit(hat,(-.256,-.362,.115),.086)
    for s in (-1,1):
        sweep(hat,"Signal",[(s*x,y,z,r) for x,y,z,r in [
            (.425,0,.037,.039),(.457,0,.206,.029),(.524,0,.316,.026),
            (.641,0,.375,.029)]],"lagoon")
        ball(hat,"Beacon",(.65*s,0,.379),(.087,.082,.091),"spring")
        ball(hat,"Beacon glint",(.65*s-.025,-.069,.412),(.028,.014,.029),"milk")


def companions(coat):
    picker = pivot("Picker",(.043,-.397,1.393),coat)
    picker.rotation_euler[1] = .125
    bud(picker,"Little sun",(0,0,0),(.384,.293,.344),"moon",0,-.05,.92,32)
    eye_joint = pivot("PickerEyes",(0,-.254,.036),picker)
    ball(eye_joint,"Cyclops",(0,0,0),(.207,.079,.191),"milk",seg=32)
    eye(eye_joint,.019,-.075,.025,.128,.136)
    bud(picker,"Cheer",(0,-.268,-.166),(.102,.03,.08),"plum",0,-.19,.88)
    ball(picker,"Tongue",(0,-.297,-.195),(.062,.017,.035),"salmon")
    for s in (-1,1):
        bud(picker,"Solar fin",(.35*s,-.087,.103),(.072,.085,.211),"honeydew",
            1.02*s,.38,.87)
        bud(picker,"Lower fin",(.368*s,-.077,-.025),(.061,.072,.138),"coral",
            1.56*s,.38,.9)
        ball(picker,"Cheek",(.225*s,-.225,-.08),(.066,.019,.038),"coral")
        for i in range(3):
            ball(picker,"Gripping fingers",((.226+.049*i)*s,-.188,-.22+i*.026),
                (.047,.048,.066-.005*i),"moon",.68*s,16)
    scout = pivot("Scout",(-.031,-.471,.512),coat)
    scout.rotation_euler[1] = -.123
    bud(scout,"Lotus",(0,0,0),(.394,.279,.314),"grape",0,.24,.89,32)
    blink = pivot("ScoutEyes",(0,-.266,0),scout)
    for i in (-1,0,1):
        z = -.012 if i else .048
        x = .176*i
        y = .034 if i else -.009
        ball(blink,"Sclera",(x,y,z),(.099,.054,.113),"milk",seg=24)
        eye(blink,x-.019,y-.051,z-.014,.06,.073)
    ball(scout,"Whistle",(0,-.26,-.135),(.047,.023,.047),"plum")
    for s in (-1,1):
        bud(scout,"Horns",(.237*s,-.023,.209),(.068,.08,.177),"lilac",s*.54,.31)
        ball(scout,"Cheek",(.258*s,-.211,-.119),(.047,.02,.029),"salmon")
        for i in range(2):
            bud(scout,"Tentacle",((.285+.074*i)*s,-.16,-.147+i*.126),
                (.066,.081,.147),"grape",s*(1.02+i*.46),.26)


def build_trio():
    root = pivot("Trio",(0,0,0))
    coat = pivot("Coat",(0,0,.29),root)
    profile = [(.058,.72,.564),(.112,.739,.593),(.283,.72,.552),
               (.924,.557,.446),(1.048,.56,.433),(1.539,.624,.456),
               (1.78,.633,.447),(1.924,.527,.36),(1.968,.231,.201)]
    shell(coat,"Raincoat",profile,"cloth",.56,math.tau-1.12)
    bud(coat,"Inside",(0,.031,1.021),(.54,.422,.974),"cocoa",0,.08,.8)
    shell(coat,"Trim",[(.074,.744,.593),(.106,.75,.599),(.159,.747,.598)],
          "lapel",.58,math.tau-1.16)
    for s in (-1,1):
        boot = pivot("BootL" if s<0 else "BootR",(s*.282,-.137,.14),root)
        boot.rotation_euler.z = .35*s
        bud(boot,"Wellington",(0,.018,.16),(.18,.204,.202),"pine",0,0,.69)
        bud(boot,"Toe",(0,-.119,.013),(.23,.318,.145),"fern",0,.05,.72)
        bud(boot,"Sole",(0,-.099,-.082),(.242,.343,.058),"butter",0,0,.57)
        ball(boot,"Spot",(-.066,-.387,.093),(.052,.018,.021),"lake")
        sweep(coat,"Binding",[(s*.54*rx,-.858*ry,z,.028) for z,rx,ry in profile],"hem")
        bud(coat,"Pouch",(.536*s,-.383,.472),(.136,.062,.178),"honey",.24*s,0,.46)
        block(coat,"Flap",(.518*s,-.435,.559),(.247,.091,.093),"lapel",.04,.23*s)
        ball(coat,"Snaps",(.52*s,-.484,.553),(.038,.018,.038),"belt")
        bud(coat,"Lapel",(.343*s,-.402,1.692),(.123,.104,.31),"lapel",.64*s,-.16,.65)
        bud(coat,"Collar",(.457*s,-.271,1.87),(.129,.138,.225),"honey",-.82*s,-.24,.58)
        block(coat,"Strap loop",(.4*s,-.399,.966),(.078,.079,.257),"lapel",.024)
    shell(coat,"Belt",[(.874,.559,.44),(.899,.605,.49),(1.036,.601,.484),
                       (1.064,.569,.451)],"belt")
    block(coat,"Buckle",(0,-.501,.967),(.324,.071,.213),"butter",.045)
    block(coat,"Inset",(0,-.544,.967),(.246,.053,.14),"cocoa",.028)
    leaf(coat,(-.042,-.58,.924),.093)
    for s in (-1,1):
        arm = pivot("Wave" if s>0 else "Carry",(s*.489,-.038,1.696),coat)
        sweep(arm,"Sleeve",[(s*x,y,z,r) for x,y,z,r in [
            (-.055,.011,.063,.127),(.041,0,.013,.195),(.151,-.041,-.192,.178),
            (.246,-.119,-.292,.191),(.322,-.212,-.294,.189),
            (.392,-.321,-.225,.172),(.467,-.379,-.101,.169)]],"cloth",20)
        bud(arm,"Cuff",(.465*s,-.383,-.111),(.197,.198,.085),"lapel",.53*s,0,.62)
        ball(arm,"Snap",(.511*s,-.568,-.125),(.041,.029,.041),"belt")
        hand = pivot("Flipper",(.526*s,-.433,.03),arm)
        ball(hand,"Palm",(0,0,0),(.158,.125,.158),"moon")
        if s>0:
            for x,z in [(-.145,.233),(.029,.321),(.205,.247)]:
                pill(hand,"Fingers",(.4*x,0,.043),(x,-.023,z),.052,"moon")
                ball(hand,"Pads",(x,-.021,z),(.079,.076,.079),"honeydew")
            pill(hand,"Thumb",(-.094,-.056,-.032),(-.234,-.075,.084),.067,"honeydew")
        else:
            # The team's dubious contribution to the birthday feast.
            fungus = pivot("Forest treat",(-.034,-.115,.172),hand)
            fungus.rotation_euler.y = -.247
            bud(fungus,"Stem",(0,0,-.064),(.156,.137,.252),"cream",0,.24,.85)
            bud(fungus,"Cap",(0,0,.161),(.264,.212,.19),"berry",0,.21,.79)
            for x,y,z in [(-.14,-.161,.201),(.058,-.197,.145),(.143,-.115,.252),
                          (-.04,-.127,.307),(-.249,-.046,.11)]:
                ball(fungus,"Pip",(x,y,z),(.044,.035,.042),"milk",seg=16)
            for i in range(3):
                pill(hand,"Grip",(-.126,-.096,.128-i*.076),
                     (-.05,-.24,.131-i*.071),.046,"moon")
            pill(hand,"Thumb",(.116,-.033,-.034),(.118,-.194,.076),.056,"honeydew")
    captain(coat)
    companions(coat)
    return root
