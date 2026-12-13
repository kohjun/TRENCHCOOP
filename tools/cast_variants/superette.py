"""골목 슈퍼. The proprietor and the overstuffed trio trying to pass for her."""
import math
import bpy
from mathutils import Vector
from math import sin, cos, pi, tau
from parts import pivot, ball, pill, block, shell, finish, mats, palette

palette(dict(
    aubergine="432443", violet="603158", wave="86476c", brow="321932",
    skin="ee9d64", nose="ee7646", line="a83e33", red="dc1339", jam="970b34",
    coral="ff5548", pink="ff3888", lightpink="ffabe2", grape="9360c1", lilac="d69ae7",
    jadegreen="1a795b", sea="45be89", pale="a4edbd", rice="fff5d0", butter="ffd34f",
    prune="3a2441", sock="ffd077", shadow="261433", orchid="b76df4", gum="8d4dd1",
    root="7244cc", acid="d3ff65", darkmint="0a7065", ice="83fcd9", indigo="48337b",
    cloth="e79b49", lapel="ffcc72", belt="894328", hem="b86636", bark="56263c",
    leaf="77cb39", kraft="e26035", redbag="cc302c", dough="ffc153", avocado="24854c",
))


def mesh(p,name,vertices,faces,hue,smooth=True):
    geo = bpy.data.meshes.new(name)
    geo.from_pydata(vertices,[],faces)
    geo.update()
    ob = bpy.data.objects.new(name,geo)
    bpy.context.scene.collection.objects.link(ob)
    return finish(ob,name,hue,p,smooth)


def stroke(p,name,hue,knots,steps=4):
    """An ink stroke or tube with varying radius and a rounded bend."""
    pts = [Vector(k) for k in knots]
    frames = []
    for j in range(len(pts)-1):
        a,b,c,d=pts[max(j-1,0)],pts[j],pts[j+1],pts[min(j+2,len(pts)-1)]
        for i in range(steps):
            t=i/steps
            frames.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t*t*t))
    frames.append(pts[-1])
    vs,fs=[],[]
    n=10
    for i,f in enumerate(frames):
        axis=(frames[min(i+1,len(frames)-1)].xyz-frames[max(i-1,0)].xyz).normalized()
        side=axis.cross(Vector((0,1,0))).normalized()
        if side.length < .01:
            side=axis.cross(Vector((1,0,0))).normalized()
        up=axis.cross(side)
        for j in range(n):
            vs.append(tuple(f.xyz+max(.001,f.w)*(side*cos(tau*j/n)+up*sin(tau*j/n))))
            if i:
                a,b=i*n+j,i*n+(j+1)%n
                fs.append((a-n,b-n,b,a))
    fs += [tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))]
    return mesh(p,name,vs,fs,hue)


def bean(p,name,pos,radii,hue,power=.81,taper=0.,roll=0):
    ob = ball(p,name,pos,radii,hue,roll)
    for v in ob.data.vertices:
        x,y,z=[math.copysign(abs(c)**power,c) for c in v.co]
        v.co=(x*(1-taper*z),y,z)
    ob.data.update()
    return ob


def flower(p,x,y,z,r=.05):
    for i in range(5):
        a=1.257*i
        ball(p,"Blossom",(x+sin(a)*r*.56,y,z+cos(a)*r*.56),(r*.34,.012,r*.5),"lilac",a,10)
    ball(p,"Embroidered heart",(x,y-.009,z),(r*.34,.016,r*.34),"butter",seg=10)


def perm(p,hue="aubergine",high="violet"):
    # Base of this hairpiece sits at eyebrow level, in local coordinates.
    ball(p,"Cloud of curls",(0,.098,.036),(.499,.387,.233),hue)
    for s in [-1,1]:
        for x,y,z,r in [(.416,.072,-.176,.143),(.466,-.071,-.037,.136),
                         (.458,.082,.061,.155),(.385,-.143,.114,.151),
                         (.326,.081,.177,.147),(.224,-.19,.174,.143),
                         (.22,.199,.103,.181),(.084,-.005,.202,.132)]:
            ball(p,"Perm",(x*s,y,z),(r,r*.94,r*.99),hue)
        for x,y,z,r in [(.439,-.199,-.032,.107),(.36,-.28,.114,.115),(.198,-.32,.158,.09)]:
            ball(p,"Rolled lock",(s*x,y+.033,z),(r,r*.8,r),hue)
            knots=[]
            for i in range(11):
                a=5.46*i/10-1.
                rad=r*(.88-.058*i)
                knots.append(((x+rad*cos(a))*s,y-.03-r*.14*sin(i*pi/10),z+rad*sin(a),
                              .004+.015*sin(i*pi/10)))
            stroke(p,"Perm stroke",high,knots,2)
    ball(p,"Crown",(0,.09,.149),(.303,.223,.149),hue)
    # Tilted barrel roller, open end and spring clip.
    roller=pivot("Salon roller",(-.018,-.321,.173),p)
    roller.rotation_euler.y=-.19
    roller.rotation_euler.z=.18
    bean(roller,"Roller",(0,0,0),(.184,.105,.104),"pink",.63)
    for s in [-1,1]:
        ball(roller,"Rim",(s*.17,0,0),(.023,.115,.115),"lightpink")
        ball(roller,"Open core",(s*.19,0,0),(.008,.074,.074),"jam")
    for x in [-.105,-.049,.008,.065,.122]:
        block(roller,"Vented edge",(x,-.102,0),(.017,.016,.072),"jam",.007)
    pill(roller,"Clip",(-.194,-.102,.047),(.201,-.102,.047),.014,"butter")


def frames(p,y,z,spacing=.168):
    # Oversized flared cat-eye reading glasses, no opaque discs.
    for s in [-1,1]:
        path=[(.039,.024,.015),(.102,.041,.023),(.237,.043,.028),(.369,.089,.006),
              (.318,.028,.026),(.277,-.06,.018),(.188,-.095,.017),(.089,-.077,.014),(.039,.024,.016)]
        stroke(p,"Reading glasses","red",[(s*x,y+.21*x*x,z+h,r) for x,h,r in path])
        ball(p,"Hinge",(s*.295,y-.013,z+.05),(.023,.015,.016),"butter",seg=12)
        pill(p,"Temple",(s*.315,y+.022,z+.042),(s*.453,-.103,z+.128),.013,"red")
    stroke(p,"Bridge","jam",[(-.066,y,z,.017),(0,y-.027,z+.029,.019),(.066,y,z,.017)])


def apron(p):
    # Conformal gingham, aligned at the waist seam.
    n=13
    rows=[(.337,.49,.402),(.433,.485,.41),(.528,.481,.418),(.62,.477,.421),(.715,.474,.422),
          (.81,.452,.416),(.905,.417,.39),(.999,.4,.374),(1.087,.398,.35),(1.173,.385,.307)]
    vs,fs=[],[]
    for j,(z,rx,ry) in enumerate(rows):
        for i in range(n+1):
            a=((i/n)*2-1)*1.056
            vs.append((rx*sin(a),-.029-ry*cos(a),z))
            if j and i:
                k=j*(n+1)+i
                fs.append((k-n-2,k-n-1,k,k-1))
    ob=mesh(p,"Gingham",vs,fs,"red")
    ob.data.materials.append(mats["coral"])
    ob.data.materials.append(mats["sock"])
    for face in ob.data.polygons:
        j,i=divmod(face.index,n)
        face.material_index=i%2+j%2
    for j in [0,5,9]:
        stroke(p,"Bound seam","rice",[(x,y-.005,z,.016 if j!=5 else .028)
             for x,y,z in vs[j*(n+1):(j+1)*(n+1)]],2)
    block(p,"Apron pouch",(0,-.437,.603),(.46,.072,.208),"jam",.052)
    block(p,"Piping",(0,-.466,.684),(.459,.039,.035),"red",.017)
    flower(p,.005,-.472,.582,.075)
    block(p,"Badge",(-.131,-.413,1.043),(.233,.042,.108),"rice",.021,-.08)
    ball(p,"Shop mark",(-.195,-.437,1.038),(.032,.009,.032),"jadegreen")
    block(p,"Signature",(-.092,-.437,1.046),(.094,.01,.023),"prune",.005,-.08)


def build_clerk():
    body=pivot("clerk_Body",(0,0,0))
    bean(body,"Dress",(0,.035,.768),(.468,.393,.512),"grape",.76,.08)
    ball(body,"Neck",(0,0,1.235),(.197,.177,.176),"skin")
    apron(body)
    for s,side in [(-1,"Left"),(1,"Right")]:
        pill(body,"Apron tie",(.265*s,-.198,1.24),(.221*s,-.293,1.104),.051,"red")
        ball(body,"Tie button",(s*.245,-.304,1.155),(.032,.013,.032),"butter")
        arm=pivot("clerk_Arm"+side,(.392*s,0,1.111),body)
        stroke(arm,"Puffed sleeve","grape",[(s*-.101,.04,.015,.117),(s*.046,0,.004,.145),
             (s*.125,-.013,-.19,.163),(s*.18,-.066,-.29,.126)])
        for x,y,z,r in [(.034,-.144,.001,.047),(.147,-.17,-.171,.064),(.209,-.12,-.087,.048)]:
            flower(arm,x*s,y,z,r)
        pill(arm,"Sleeve trim",(.183*s,-.067,-.29),(.154*s,-.105,-.339),.127,"lilac")
        pill(arm,"Elbow",(.175*s,-.082,-.318),(.104*s,-.212,-.493),.097,"skin")
        bean(arm,"Fist",(.099*s,-.22,-.501),(.125,.103,.133),"skin",.75)
        ball(arm,"Thumb",(.041*s,-.291,-.459),(.058,.045,.082),"skin",s*.33)
        leg=pivot("clerk_Leg"+side,(s*.218,0,.51),body)
        bean(leg,"Slacks",(0,.018,-.165),(.186,.17,.235),"prune",.73)
        ball(leg,"Sock",(0,-.036,-.35),(.138,.172,.115),"sock")
        block(leg,"Sandal sole",(0,-.062,-.475),(.324,.525,.066),"prune",.031)
        bean(leg,"Slide",(0,-.125,-.412),(.156,.199,.081),"jadegreen",.66)
        for i in range(3):
            block(leg,"Stripes",(0,-.222+i*.045,-.34+.005*i),(.222,.021,.024),"rice",.009)
    head=pivot("clerk_Head",(0,0,1.325),body)
    bean(head,"Jowls",(0,0,.281),(.456,.366,.355),"skin",.84,.093)
    wig=pivot("Permanent",(0,0,.574),head)
    perm(wig)
    eyes=pivot("clerk_Eyes",(0,-.375,.364),head)
    brows=pivot("clerk_Brows",(0,-.375,.469),head)
    smile=pivot("clerk_Smile",(0,-.36,.116),head)
    gasp=pivot("clerk_Gasp",(0,-.36,.116),head)
    for s in [-1,1]:
        ball(head,"Ear",(s*.442,-.055,.248),(.078,.078,.109),"skin")
        ball(head,"Ear stud",(s*.453,-.126,.183),(.041,.026,.041),"butter")
        stroke(head,"Earring","gold",[(s*(.456+.047*sin(i*tau/12)),-.13,.111+.076*cos(i*tau/12),.014) for i in range(13)],2)
        rise=.047 if s==1 else -.016
        stroke(brows,"Arched brow","brow",[(s*.056,-.01,-.018+rise,.011),(s*.161,0,.031+rise,.03),
              (s*.231,.006,.032+rise,.023),(s*.301,.047,.013+rise,.002)])
        b=ball(eyes,"Whites",(s*.168,.033,0),(.121,.039,.057 if s==1 else .045),"rice",-s*.18)
        b.rotation_euler.z=s*.33
        ball(eyes,"Side eye",(s*.164-.046,-.019,-.001),(.03,.018,.044),"shadow")
        stroke(eyes,"Lid","brow",[(s*.048,-.013,-.002,.006),(s*.157,-.024,.026,.018),
              (s*.246,-.018,.041,.015),(s*.315,.015,.084,.001)])
        for j in [0,1]:
            pill(head,"Smile crease",(s*(.263+j*.026),-.324+j*.014,.164),
                 (s*(.288+j*.022),-.301+j*.012,.133),.006,"line")
    ball(head,"Nose",(0,-.365,.233),(.088,.089,.061),"nose")
    frames(head,-.444,.264)
    for s in [-1,1]:
        ball(smile,"Rose lipstick",(s*.038,-.001,.01),(.061,.024,.028),"red",s*.21)
    ball(smile,"Pout",(0,0,-.022),(.059,.016,.026),"jam")
    pill(smile,"Compressed lips",(-.083,-.023,-.004),(.084,-.023,-.004),.008,"prune")
    ball(head,"Beauty mark",(.151,-.341,.108),(.013,.011,.013),"prune")
    ball(gasp,"Lipstick",(0,.003,-.003),(.076,.019,.079),"red")
    ball(gasp,"Oh",(0,-.013,-.004),(.053,.015,.062),"shadow")
    ball(gasp,"Tongue",(0,-.026,-.029),(.034,.011,.024),"pink")
    return body


def sucker(p,x,y,z,r=.035):
    ball(p,"Sucker lip",(x,y,z),(r,.017,r),"lightpink",seg=12)
    ball(p,"Cup",(x,y-.015,z),(r*.53,.009,r*.53),"gum",seg=10)


def captain(coat):
    cap=pivot("Captain",(-.126,-.08,2.244),coat)
    cap.rotation_euler.y=-.12
    bean(cap,"Octopus",(0,0,.011),(.469,.394,.42),"orchid",.84,-.05)
    wig=pivot("Fedora",(0,0,.292),cap)
    perm(wig,"prune","wave")
    eyes=pivot("CaptainEyes",(0,-.388,.105),cap)
    for s in (-1,1):
        ball(eyes,"Sclera",(s*.18,.017,0),(.143,.064,.115),"acid")
        ball(eyes,"Slit",(s*.176+.029,-.047,-.014),(.023,.012,.076),"shadow")
        stroke(cap,"Panic","indigo",[(.08*s,-.391,.254,.016),(.149*s,-.389,.27,.02),
             (.283*s,-.339,.207,.004)])
        stroke(cap,"Side curl","gum",[(s*.36,-.09,-.001,.091),(s*.434,-.27,-.113,.091),
             (s*.532,-.392,-.108,.068),(s*.574,-.409,-.018,.042),(s*.514,-.401,.022,.004)])
        stroke(cap,"Twirly moustache","root",[(s*.08,-.379,-.14,.106),(s*.17,-.411,-.252,.089),
             (s*.292,-.448,-.259,.085),(s*.366,-.462,-.158,.057),(s*.303,-.451,-.135,.003)])
        for x,y,z in [(.135,-.509,-.21),(.2,-.516,-.266),(.272,-.532,-.263)]:
            sucker(cap,s*x,y,z,.026)
    frames(cap,-.463,-.024)
    ball(cap,"False nose",(0,-.461,-.096),(.086,.081,.078),"nose")
    ball(cap,"Pucker",(0,-.392,-.242),(.092,.076,.082),"pink")
    ball(cap,"Oh no",(0,-.46,-.241),(.058,.02,.045),"shadow")
    stroke(cap,"Alien feeler","gum",[(.397,.026,.303,.038),(.56,.012,.492,.036),(.65,-.011,.62,.024)])
    ball(cap,"Lamp",(.654,-.012,.617),(.075,.075,.075),"acid")
    ball(cap,"Reflection",(.637,-.079,.645),(.016,.011,.019),"snow")
    ball(cap,"Sweat",(.422,-.32,.159),(.038,.024,.084),"ice",-.32)


def picker(coat):
    p=pivot("Picker",(.327,-.418,1.48),coat)
    p.rotation_euler.y=.21
    bean(p,"Saucer",(0,0,0),(.374,.277,.307),"gum",.97,-.34)
    eyes=pivot("PickerEyes",(0,-.209,.03),p)
    for s in (-1,1):
        ball(eyes,"Eye stalk",(.164*s,.053,.166),(.113,.122,.144),"orchid",.3*s)
        ball(eyes,"Greedy eyes",(.164*s,-.037,.163),(.092,.061,.09),"rice")
        ball(eyes,"Side glance",(.164*s-.036,-.088,.138),(.045,.023,.055),"shadow")
    ball(p,"Mouth",(-.034,-.272,-.022),(.128,.031,.083),"shadow",.18)
    ball(p,"Tongue",(-.018,-.295,-.056),(.071,.019,.035),"pink")
    block(p,"Tooth",(-.069,-.305,.021),(.056,.018,.037),"rice",.005,.12)
    stroke(p,"Loose arm","orchid",[(-.204,-.131,-.026,.091),(-.318,-.184,-.131,.088),
         (-.242,-.255,-.224,.086),(-.153,-.26,-.189,.048),(-.154,-.269,-.141,.006)])
    stroke(p,"Pocket arm","gum",[(.203,-.012,.041,.106),(.345,-.065,-.023,.131),
         (.403,-.11,-.204,.086),(.321,-.145,-.331,.045),(.244,-.159,-.291,.002)])
    for x,y,z in [(.332,-.204,-.048),(.38,-.205,-.125),(.398,-.198,-.209)]:
        sucker(p,x,y,z,.033)


def scout(coat):
    p=pivot("Scout",(-.265,-.472,.476),coat)
    p.rotation_euler.y=-.22
    bean(p,"Squashed squid",(0,0,0),(.348,.239,.229),"root",.81)
    eyes=pivot("ScoutEyes",(0,-.246,.024),p)
    ball(eyes,"Spotlight",(0,0,0),(.236,.048,.113),"acid")
    ball(eyes,"Horizontal pupil",(-.045,-.044,-.007),(.121,.02,.043),"shadow")
    block(eyes,"Catchlight",(-.072,-.063,.022),(.034,.011,.036),"snow",.008,.45)
    for s in [-1,1]:
        stroke(p,"Trailing feeler","orchid",[(s*.191,-.099,-.051,.076),(s*.268,-.178,-.157,.065),
            (s*.232,-.235,-.237,.051),(s*.168,-.247,-.239,.025),(s*.155,-.249,-.194,.003)])
    stroke(p,"Sour mouth","shadow",[(-.091,-.231,-.133,.004),
           (0,-.239,-.111,.014),(.069,-.226,-.138,.004)])


def groceries(parent):
    bag=pivot("Market tote",(-.027,-.02,-.508),parent)
    bag.rotation_euler.y=-.017
    bean(bag,"Tote",(0,0,.252),(.308,.253,.32),"kraft",.62,-.068)
    block(bag,"Hem",(0,-.214,.048),(.543,.048,.056),"redbag",.022)
    block(bag,"Rim",(0,0,.551),(.64,.48,.091),"redbag",.041)
    for j in [-1,0,1]:
        x=j*.077
        stroke(bag,"Leek","rice",[(x-.092,0,.565,.042),(x-.16,0,.765,.052),
              (.093*j-.239,0,1.075-.142*j,.048)])
        for s in [-1,1]:
            stroke(bag,"Green tip","avocado" if s<0 else "leaf",[
                (.093*j-.239,0,1.062-.142*j,.048),(.109*j-.27+s*.035,0,1.211-.133*j,.05),
                (.114*j-.28+s*.109,0,1.375-.143*j,.004)])
    ball(bag,"Mandarin",(.124,-.036,.579),(.169,.152,.155),"honey")
    pill(bag,"Leaf",(.139,-.04,.715),(.256,-.049,.752),.056,"avocado",.44)
    for s in [-1,1]:
        stroke(bag,"Handles","rice",[(s*.197,-.245,.546,.033),(s*.122,-.24,.741,.033),
              (0,-.166,.812,.029)])
    block(bag,"Label",(0,-.25,.293),(.442,.047,.288),"rice",.027,-.073)
    for s in [-1,1]:
        ball(bag,"Love groceries",(s*.054,-.281,.287),(.069,.017,.101),"red",s*.56)


def build_trio():
    root=pivot("Trio",(0,0,0))
    coat=pivot("Coat",(0,0,.298),root)
    shell(coat,"Mac",[(.049,.811,.569),(.091,.843,.593),(.439,.818,.592),
         (.819,.733,.552),(1.031,.614,.451),(1.259,.696,.532),(1.633,.714,.508),
         (1.83,.643,.414),(1.961,.501,.331),(1.976,.352,.265)],"cloth",.27,tau-.54)
    bean(coat,"Inside",(0,0,1.001),(.594,.43,.966),"shadow",.81)
    shell(coat,"Cinched belt",[(.864,.712,.546),(.983,.675,.522),(1.032,.634,.491)],"belt")
    block(coat,"Clasp",(.125,-.516,.956),(.321,.092,.206),"butter",.027,.089)
    block(coat,"Leather",(.123,-.564,.957),(.21,.024,.115),"bark",.011,.089)
    # Double lapels with asymmetric collar and the shopkeeper's gingham scarf.
    for s in [-1,1]:
        bean(coat,"Riding collar",(s*.487,-.19,1.903),(.137,.219,.303),"hem",.52,0,.53*s)
        bean(coat,"Turned lapel",(s*.329,-.417,1.608),(.16,.089,.472),"lapel",.49,0,.553*s)
        bean(coat,"Notch",(s*.409,-.387,1.756),(.22,.096,.103),"lapel",.63,0,-s*.249)
        block(coat,"Breast strap",(s*.536,-.394,1.018),(.094,.094,.307),"hem",.031,-s*.11)
        block(coat,"Pockets",(s*.55,-.421,.481),(.302,.146,.406),"hem",.049,.197*s)
        block(coat,"Pocket flap",(s*.547,-.507,.619),(.34,.08,.125),"lapel",.036,.197*s)
        for z in [.619,1.257]:
            ball(coat,"Button",(s*(.547 if z<1 else .379),-.56 if z<1 else -.463,z),
                 (.048,.026,.048),"bark")
        shoe=pivot("BootL" if s<0 else "BootR",(s*.319,-.118,.125),root)
        shoe.rotation_euler.z=.335*s
        pill(shoe,"Ankle",(0,0,.076),(.022*s,.018,.348),.135,"gum")
        block(shoe,"Sole",(0,-.06,-.08),(.481,.702,.09),"belt",.039)
        bean(shoe,"Slipper",(0,-.055,.016),(.237,.366,.117),"jadegreen",.65)
        for i in range(3):
            block(shoe,"Slipper band",(0,-.198+.073*i,.124),(.342,.042,.023),"rice",.009)
    # A long tentacle pours out the cuff on the right and loops right back in.
    shoulder=pivot("Wave",(.569,-.066,1.776),coat)
    arm=pivot("Rolled sleeve",(0,0,0),shoulder)
    arm.rotation_euler.z=-.535
    stroke(arm,"Baggy sleeve","cloth",[(0,.021,0,.157),(.172,-.035,-.254,.218),
           (.251,-.121,-.599,.183),(.281,-.174,-.817,.176)])
    bean(arm,"Cuff",(.28,-.169,-.813),(.212,.219,.118),"lapel",.7)
    stroke(arm,"Runaway arm","gum",[(.277,-.174,-.87,.124),(.356,-.23,-1.05,.118),
        (.554,-.278,-1.058,.098),(.65,-.296,-.919,.079),(.593,-.312,-.751,.061),
        (.47,-.326,-.758,.045),(.478,-.333,-.874,.009)])
    for x,y,z in [(.33,-.342,-1.008),(.417,-.363,-1.084),(.51,-.381,-1.082),(.597,-.383,-1.019)]:
        sucker(arm,x,y,z,.037)
    hand=pivot("Carry",(-.582,-.04,1.773),coat)
    stroke(hand,"Elbow","cloth",[(0,.032,-.006,.134),(-.193,0,-.17,.212),
           (-.282,-.06,-.477,.19),(-.236,-.265,-.667,.173),(-.236,-.32,-.762,.153)])
    bean(hand,"Cuff",(-.229,-.315,-.707),(.193,.175,.104),"lapel",.67)
    goods=pivot("Basket",(-.263,-.389,-1.092),hand)
    groceries(goods)
    stroke(hand,"Carrying arm","orchid",[(-.262,-.351,-.714,.119),(-.253,-.495,-.785,.102),
        (-.321,-.657,-.79,.093),(-.445,-.64,-.715,.066),(-.419,-.589,-.645,.018)])
    captain(coat)
    picker(coat)
    scout(coat)
    return root
