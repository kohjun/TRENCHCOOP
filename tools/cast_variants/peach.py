"""Peach soda. A candy-coloured fruit stand clerk and three would-be customers."""
import math
import bpy
from mathutils import Vector
from parts import pivot, ball, pill, block, shell, finish, mats, palette


palette(dict(
    p_skin="ffcca0", p_peach="ff9179", p_berry="ef415d", p_rose="ff6375",
    p_cherry="c72c4d", p_hair="923538", p_caramel="d65436", p_spot="fa8150",
    p_cream="fff6db", p_dark="301c39", p_toast="71384b", p_light="ffeb96",
    p_leaf="108870", p_soda="42d8b4", p_denim="37345b", p_mint="71edaa",
    p_lemon="dcf65c", p_sea="59d9dc", p_moss="189880", p_marsh="fffef8",
    p_orbit="5064ac", p_iris="9d5062", p_plum="44274f",
))


def puff(p, name, pos, size, mat, power=.85, taper=0., roll=0., n=24):
    """Superellipsoid with a soft bottom-heavy silhouette for the toy faces."""
    ob = ball(p, name, pos, size, mat, roll, n)
    for v in ob.data.vertices:
        x, y, z = [math.copysign(abs(a)**power, a) for a in v.co]
        v.co = x * (1. - taper*z), y, z
    ob.data.update()
    return ob


def curl(p, name, controls, radii, mat):
    """A stroke with a changing width, following a cubic Bézier."""
    vs, fs = [], []
    a, b, c, d = map(Vector, controls)
    n, m = 14, 10
    for i in range(n+1):
        t, q = i/n, 1.-i/n
        center = q**3*a + 3*q*q*t*b + 3*q*t*t*c + t**3*d
        r = sum(x*y for x,y in zip(radii, (q**3,3*q*q*t,3*q*t*t,t**3)))
        tangent = (q*q*(b-a)+2*q*t*(c-b)+t*t*(d-c)).normalized()
        side = tangent.cross(Vector((0,1,0))).normalized()
        up = tangent.cross(side)
        for j in range(m):
            ang = j*math.tau/m
            vs.append(tuple(center + r*(math.cos(ang)*side+math.sin(ang)*up)))
            if i:
                u,v = i*m+j,i*m+(j+1)%m
                fs.append((u-m,v-m,v,u))
    fs.extend([tuple(reversed(range(m))), tuple(range(n*m,(n+1)*m))])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vs, [], fs)
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.scene.collection.objects.link(obj)
    return finish(obj,name,mat,p)


def peach(parent, pos, scale=1.):
    """The paired peach-halves motif doubles as a little heart."""
    x,y,z = pos
    for s in [-1,1]:
        ball(parent, "Peach half", (x+s*.028*scale,y,z), (.049*scale,.023*scale,.059*scale),
             "p_rose" if s==1 else "p_berry", s*.43, 16)
    ball(parent, "Leaf", (x+.025*scale,y,z+.062*scale),
         (.044*scale,.017*scale,.02*scale),"p_leaf",-.37,16)
    ball(parent,"Dew",(x+.039*scale,y-.021*scale,z+.024*scale),
         (.013*scale,.008*scale,.011*scale),"p_cream",0.,12)


def bead_eye(p, x, h, w, iris="p_iris"):
    puff(p,"Plum", (x,0,0), (w,.042,h), "p_dark",.88,n=24)
    ball(p,"Iris", (x,-.032,-h*.49), (.67*w,.009,h*.34),iris,0,16)
    ball(p,"Window", (x-.24*w,-.041,.34*h), (.35*w,.01,.27*h),"p_marsh",0,16)
    ball(p,"Star", (x+.31*w,-.043,-.20*h), (.15*w,.008,.12*h),"p_marsh",0,12)


def build_clerk():
    body = pivot("clerk_Body",(0,0,0))
    puff(body,"Blouse",(0,0,.921),(.323,.245,.353),"p_cream",.87,.09)
    puff(body,"Pinafore",(0,-.002,.837),(.343,.273,.292),"p_berry",.75,.22)
    puff(body,"Bib",(0,-.18,.98),(.248,.106,.207),"p_rose",.65)
    ball(body,"Neck",(0,0,1.286),(.151,.138,.15),"p_skin")
    for s in (-1,1):
        ball(body,"Peter Pan collar",(s*.087,-.185,1.2),(.114,.061,.092),"p_soda",s*.42)
        pill(body,"Bib strap",(s*.177,-.128,1.245),(s*.194,-.249,1.074),.046,"p_rose")
        ball(body,"Button",(s*.186,-.274,1.091),(.027,.013,.028),"gold")
    puff(body,"Kangaroo pocket",(0,-.27,.784),(.192,.037,.108),"p_cherry",.52,.12)
    block(body,"Pocket welt",(0,-.308,.866),(.369,.029,.037),"p_peach",.014)
    for i in range(-2,3):
        block(body,"Stitch",(i*.055,-.298,.702),(.024,.013,.009),"p_peach",.004)
    peach(body,(0,-.313,.779),.82)
    block(body,"ID card",(.089,-.283,.995),(.166,.035,.081),"p_cream",.016,.08)
    ball(body,"Headshot",(.041,-.304,.997),(.023,.011,.026),"p_leaf")
    block(body,"Name",(.115,-.303,.997),(.067,.012,.014),"p_toast",.006,.08)

    for side,s in [("Left",-1),("Right",1)]:
        leg=pivot("clerk_Leg"+side,(s*.157,0,.592),body)
        puff(leg,"Denim",(0,.006,-.174),(.126,.125,.247),"p_denim",.70)
        puff(leg,"Rolled hem",(0,0,-.34),(.13,.133,.048),"p_orbit",.67)
        ball(leg,"Sock",(0,0,-.396),(.10,.101,.121),"p_cream")
        puff(leg,"Gumsole",(0,-.044,-.543),(.149,.216,.048),"p_dark",.54)
        puff(leg,"Foam",(0,-.044,-.507),(.153,.222,.042),"p_cream",.54)
        puff(leg,"Trainer",(0,-.038,-.454),(.142,.209,.089),"p_soda",.76)
        ball(leg,"Toecap",(0,-.175,-.466),(.13,.093,.058),"p_cream")
        for i in range(2):
            block(leg,"Lace",(0,-.114+i*.051,-.378-i*-.012),(.16,.026,.019),"p_cream",.009,.06*s)
        ball(body,"Shoulder",(s*.248,0,1.103),(.114,.129,.104),"p_cream")
        arm=pivot("clerk_Arm"+side,(s*.32,0,1.14),body)
        puff(arm,"Puffed sleeve",(s*.064,0,-.099),(.147,.146,.186),"p_cream",.84,.03,-s*.36)
        puff(arm,"Piped trim",(s*.108,-.005,-.207),(.135,.139,.053),"p_soda",.70,0,-s*.36)
        pill(arm,"Forearm",(s*.12,0,-.209),(s*.174,-.052,-.371),.093,"p_skin")
        ball(arm,"Mitten",(s*.183,-.078,-.422),(.115,.103,.12),"p_skin")
        pill(arm,"Thumb",(s*.133,-.127,-.431),(s*.105,-.139,-.367),.05,"p_skin")

    head = pivot("clerk_Head",(0,0,1.325),body)
    puff(head,"Back hair",(0,.079,.382),(.514,.407,.448),"p_hair",.92)
    puff(head,"Peach cheeks",(0,-.034,.333),(.471,.385,.384),"p_skin",.88,.07,n=44)
    eyes = pivot("clerk_Eyes",(0,-.396,.322),head)
    brows = pivot("clerk_Brows",(0,-.377,.469),head)
    smile = pivot("clerk_Smile",(0,-.397,.171),head)
    gasp = pivot("clerk_Gasp",(0,-.397,.171),head)
    puff(smile,"Delighted",(0,0,.003),(.078,.024,.067),"p_dark",.75,-.24)
    ball(smile,"Tongue",(0,-.018,-.022),(.057,.013,.031),"p_rose")
    ball(gasp,"Oh!",(0,0,0),(.053,.032,.074),"p_dark")
    ball(gasp,"Oops",(0,-.026,-.029),(.031,.01,.023),"p_peach")
    for s in (-1,1):
        # Slightly upturned lashes, a double catchlight and a little cheek sparkle.
        x=.172*s
        bead_eye(eyes,x,.095,.069)
        curl(eyes,"Lash",[(x+s*.026,-.011,.068),(x+s*.046,-.019,.042),
             (x+s*.078,-.007,.05),(x+s*.103,.009,.079)], [.016,.024,.018,.001],"p_dark")
        curl(brows,"Brow",[(s*.10,-.014,.002),(s*.136,-.01,.037),
             (s*.20,.008,.029),(s*.234,.033,.004)], [.009,.025,.022,.006],"p_hair")
        b=ball(head,"Freckled cheek",(s*.284,-.346,.224),(.091,.022,.048),"p_peach")
        b.rotation_euler.z = s*.58
        for dx,dz in [(-.024,.004),(.005,.017)]:
            ball(head,"Gleam",(s*(.284+dx),-.366+.61*dx,.225+dz),(.009,.008,.009),"p_cream",0,12)
        ball(head,"Ear",(s*.457,-.04,.231),(.078,.063,.101),"p_skin")
        ball(head,"Earring",(s*.485,-.09,.159),(.039,.036,.041),"gold")
        # Sweet roll buns with a hand-shaped curl and mint ribbons.
        ball(head,"Bun",(s*.472,.118,.547),(.211,.218,.209),"p_caramel",s*.2,32)
        curl(head,"Butter curl",[(s*.553,-.012,.439),(s*.765,.024,.522),
             (s*.615,-.055,.796),(s*.457,-.036,.666)],[.018,.084,.09,.012],"p_spot")
        ball(head,"Bow tail",(s*.448,-.063,.565),(.062,.057,.125),"p_soda",s*.59)
        ball(head,"Bow loop",(s*.523,-.103,.576),(.109,.057,.061),"p_soda",-s*.51)
        ball(head,"Knot",(s*.464,-.143,.536),(.057,.061,.057),"gold")
        curl(head,"Temple curl",[(s*.303,-.232,.622),(s*.498,-.231,.514),
             (s*.375,-.264,.298),(s*.464,-.184,.291)], [.113,.11,.063,.013],"p_caramel")
    curl(head,"Swoop",[(-.402,-.234,.489),(-.25,-.43,.49),
         (.07,-.453,.718),(.115,-.34,.689)],[.015,.19,.151,.04],"p_caramel")
    curl(head,"Bangs",[(.05,-.34,.657),(.101,-.421,.635),
         (.234,-.39,.466),(.352,-.284,.506)],[.095,.187,.107,.012],"p_caramel")
    curl(head,"Fringe",[(-.046,-.42,.614),(-.03,-.456,.52),
         (.021,-.48,.48),(.066,-.397,.496)],[.083,.063,.044,.004],"p_spot")
    # The open crown keeps both buns visible.
    puff(head,"Visor band",(0,0,.674),(.484,.468,.136),"p_berry",.88)
    puff(head,"Visor piping",(0,-.359,.60),(.446,.265,.042),"p_light",.85)
    puff(head,"Sun visor",(0,-.355,.619),(.452,.27,.043),"p_rose",.85)
    ball(head,"Pin",(0,-.466,.734),(.114,.034,.111),"p_cream")
    peach(head,(0,-.503,.722),1.07)
    return body


def build_trio():
    root = pivot("Trio",(0,0,0))
    coat = pivot("Coat",(0,0,.27),root)
    shell(coat,"Padded mac",[(.07,.683,.502),(.12,.748,.571),(.25,.752,.562),
                          (.73,.667,.481),(.93,.639,.462),(1.4,.672,.502),
                          (1.65,.703,.507),(1.85,.666,.464),(1.98,.464,.304)],
          "cloth",.705,math.tau-1.41)
    puff(coat,"Chocolate lining",(0,0,1),(.61,.463,.99),"inner",.77)
    shell(coat,"Contrast binding",[(.09,.71,.548),(.112,.759,.582),(.163,.76,.583)],
          "lapel",.71,math.tau-1.42)
    shell(coat,"Belt",[(.838,.65,.48),(.86,.684,.513),(.994,.678,.514),(1.005,.648,.477)],"belt")
    puff(coat,"Gold buckle",(0,-.552,.917),(.191,.048,.119),"gold",.55)
    puff(coat,"Rose enamel",(0,-.586,.917),(.143,.035,.081),"p_cream",.52)
    peach(coat,(0,-.62,.914))
    for s in (-1,1):
        shoe = pivot("BootL" if s<0 else "BootR",(s*.321,-.077,.122),root)
        shoe.rotation_euler.z=s*.24
        puff(shoe,"Sole",(0,-.052,-.061),(.271,.352,.067),"belt",.62)
        puff(shoe,"Lemon boot",(0,-.061,.055),(.258,.345,.147),"honey",.81)
        puff(shoe,"Toe cap",(0,-.23,.025),(.242,.188,.122),"p_cream",.82)
        puff(shoe,"Ankle",(0,.03,.251),(.186,.158,.197),"p_sea",.77)
        puff(shoe,"Top",(0,.019,.185),(.212,.217,.065),"hem",.74)
        for i in range(2):
            pill(shoe,"Lace",(-.101,-.235+.057*i,.169+.014*i),(.101,-.235+.057*i,.169+.014*i),.026,"p_berry")
        curl(coat,"Edge",[(s*.473,-.464,.117),(s*.471,-.452,.39),
             (s*.408,-.351,.591),(s*.391,-.409,.89)],[.044,.042,.049,.042],"lapel")
        pill(coat,"Flap",(s*.456,-.396,1.056),(s*.512,-.421,1.48),.074,"lapel")
        puff(coat,"Pocket",(s*.578,-.334,.452),(.123,.081,.192),"honey",.49,.04,.277*s)
        block(coat,"Pocket flap",(s*.597,-.39,.536),(.238,.087,.117),"lapel",.042,.285*s)
        for x,z in [(.611,.519),(.528,1.122),(.554,1.38)]:
            ball(coat,"Button",(s*x,-.448,z),(.054,.038,.054),"belt")
            ball(coat,"Dome",(s*x,-.475,z),(.033,.018,.033),"gold")
        puff(coat,"Collar",(s*.481,-.327,1.724),(.164,.165,.283),"lapel",.56,.036,s*.49)
        puff(coat,"Notch",(s*.572,-.334,1.836),(.171,.141,.124),"honey",.48,0.,-s*.40)

    # A mint captain disguised with a droopy, chocolate-tipped moustache.
    cap=pivot("Captain",(-.033,-.10,2.247),coat)
    cap.rotation_euler.y=-.078
    puff(cap,"Dumpling",(0,0,0),(.672,.489,.46),"p_mint",.88,.165,n=44)
    eyes=pivot("CaptainEyes",(0,-.462,.040),cap)
    for s in (-1,1):
        bead_eye(eyes,s*.236,.145,.12,"p_moss")
        ball(cap,"Blush",(s*.41,-.404,-.126),(.109,.029,.055),"p_peach",s*.24)
        for i in range(3):
            ball(cap,"Mint chip",(s*(.42+i*.031),-.388+.021*i,.127-.049*i),(.027,.026,.026),"p_moss",0,12)
        curl(cap,"Handlebar",[(s*.016,-.535,-.132),(s*.107,-.555,-.242),
             (s*.278,-.541,-.295),(s*.337,-.505,-.126)],
             [.053,.146,.084,.006],"p_dark")
    ball(cap,"Jelly nose",(0,-.54,-.105),(.089,.076,.083),"honey")
    ball(cap,"Dew",(-.025,-.608,-.072),(.019,.013,.019),"p_cream",0,12)
    hat=pivot("Fedora",(0,-.013,.292),cap)
    hat.rotation_euler.y=-.055
    puff(hat,"Brim",(0,0,0),(.77,.573,.074),"hem",.85,n=40)
    puff(hat,"Piped edge",(0,0,.035),(.758,.568,.058),"honey",.86,n=40)
    puff(hat,"Marshmallow crown",(0,.015,.231),(.529,.449,.248),"cloth",.76,.061,n=40)
    shell(hat,"Hat band",[(.072,.475,.396),(.098,.516,.422),(.202,.537,.451)],"belt")
    ball(hat,"Badge",(.216,-.411,.181),(.119,.031,.117),"gold")
    peach(hat,(.216,-.446,.173),1.16)
    for s in (-1,1):
        curl(hat,"Antenna",[(s*.433,-.07,.086),(s*.61,-.104,.177),
             (s*.534,-.064,.348),(s*.667,-.023,.442)],[.046,.037,.037,.038],"p_moss")
        ball(hat,"Jelly tip",(s*.666,-.022,.443),(.103,.098,.122),"p_mint",s*.44)
        ball(hat,"Dew",(s*.662-.033,-.108,.476),(.027,.016,.031),"p_marsh",0,16)

    # Two different silhouettes: the picker's chartreuse sprout and the
    # navigator's wide, sleepy sea-blue face with round pilot goggles.
    middle=pivot("Picker",(.036,-.421,1.423),coat)
    middle.rotation_euler.y=.103
    puff(middle,"Pear",(0,0,0),(.41,.319,.338),"p_lemon",.94,.22,n=32)
    eyes=pivot("PickerEyes",(0,-.308,-.013),middle)
    for s in (-1,1):
        bead_eye(eyes,s*.149,.082,.071,"p_toast")
        ball(middle,"Peach cheeks",(s*.25,-.255,-.095),(.069,.026,.039),"flush")
        pill(middle,"Leaf",(0,0,.284),(s*.151,-.023,.408 if s>0 else .373),.061,"p_leaf" if s>0 else "p_soda")
        ball(middle,"Paw",(s*.286,-.201,-.242),(.101,.077,.081),"p_lemon")
    puff(middle,"Laugh",(0,-.302,-.131),(.069,.026,.063),"p_dark",.69,-.4)
    ball(middle,"Tongue",(0,-.32,-.155),(.048,.014,.027),"p_rose")
    low=pivot("Scout",(-.064,-.418,.514),coat)
    low.rotation_euler.y=-.087
    puff(low,"Jelly",(0,0,0),(.409,.31,.286),"p_sea",.79,.095,n=32)
    eyes=pivot("ScoutEyes",(0,-.306,.006),low)
    for s in (-1,1):
        x=s*.158
        bead_eye(eyes,x,.073,.058,"p_orbit")
        for sign in (-1,1):
            curl(low,"Goggle",[(x-.131,-.345,.007),(x-.131,-.345,.007+sign*.167),
                 (x+.131,-.345,.007+sign*.167),(x+.131,-.345,.007)],
                 [.019,.019,.019,.019],"p_orbit")
        ball(low,"Fin",(s*.361,.007,.066),(.101,.073,.166),"p_moss",s*.66)
        ball(low,"Blush",(s*.26,-.24,-.122),(.059,.026,.034),"p_peach")
    pill(low,"Bridge",(-.023,-.345,.021),(.023,-.345,.021),.019,"p_orbit")
    ball(low,"Ooh",(0,-.303,-.116),(.042,.024,.051),"p_dark")

    # Puffed double sleeves end in a raised jelly hand and a peach soda can.
    for s in (-1,1):
        arm=pivot("Wave" if s>0 else "Carry",(s*.587,.019,1.658),coat)
        curl(arm,"Sleeve",[(0,0,0),(s*.205,-.059,-.696),
             (s*.423,-.298,-.633),(s*.436,-.417,-.047)],
             [.206,.234,.201,.198],"cloth")
        puff(arm,"Cuff",(s*.425,-.409,-.121),(.222,.207,.124),"lapel",.69,0,s*.22)
        ball(arm,"Stud",(s*.465,-.607,-.145),(.048,.036,.048),"belt")
        hand=pivot("Hand",(s*.449,-.49,.101),arm)
        ball(hand,"Palm",(0,0,0),(.178,.113,.187),"p_mint")
        if s>0:
            for x,z in [(-.104,.288),(.06,.338),(.204,.249),(-.21,.065)]:
                pill(hand,"Finger",(x*.47,0,.063),(x,-.046,z),.058,"p_mint")
                ball(hand,"Jelly tip",(x,-.046,z),(.074,.07,.079),"p_lemon")
            ball(hand,"Palm pad",(0,-.106,.019),(.092,.026,.074),"p_moss")
        else:
            can=pivot("Soda",(0,-.157,.119),hand)
            can.rotation_euler.y=-.205
            puff(can,"Peach soda",(0,0,0),(.187,.187,.293),"p_rose",.61)
            shell(can,"Wrap",[(-.139,.214,.214),(.134,.214,.214)],"p_cream")
            for z in (.284,-.279):
                puff(can,"Silver",(0,0,z),(.164,.164,.029),"glint",.56)
            peach(can,(0,-.219,0),1.47)
            for i in range(3):
                pill(hand,"Finger",(-.18,-.086,.047-i*.073),(-.145,-.337,.096-i*.073),.049,"p_mint")
            pill(hand,"Thumb",(.149,-.047,-.061),(.217,-.172,.096),.065,"p_mint")
    return root
