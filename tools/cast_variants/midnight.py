"""Midnight Express / B. Graphic silhouettes, swept ink curls and electric blues."""
import bpy
from math import pi, tau, cos, sin, copysign
from mathutils import Vector
from parts import pivot, ball, pill, block, shell, finish, palette

palette(dict(
    bink='1b1637', hair='30285e', streak='6151ae', fade='201840',
    volt='ffe341', tang='ff7626', cream='fff7d8', peach='ffb483', rose='ff6267',
    ocean='2551c6', pop='5786ff', foam='50fbea', leaf='b1fa44', grape='cd8aff',
    iced='aff9ff', line='af3a55', cocoa='6a2d47'
))

def mesh(par, name, v, f, col, smooth=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata(v, [], f)
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    return finish(ob, name, col, par, smooth)


def patch(p, name, x, y, z, points, color, d=.03, r=.008):
    """Raised enamel and hard-edged graphic hair shapes in the XZ plane."""
    pts = list(points)
    n = len(pts)
    if sum(a*h-b*g for (a,b),(g,h) in zip(pts,pts[1:]+pts[:1])) < 0:
        pts.reverse()
    v = [(x+a,y+dy,z+b) for dy in (-d/2,d/2) for a,b in pts]
    f = [tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j=(i+1)%n
        f.append((i,n+i,n+j,j))
    obj = mesh(p,name,v,f,color,False)
    if r:
        mod = obj.modifiers.new('Enamel edge','BEVEL')
        mod.width, mod.segments = min(r,d*.45), 3
        mod.harden_normals = True
        obj.modifiers.new('Face normals','WEIGHTED_NORMAL')
    return obj


def tuft(p, name, knots, color, depth=1.0, steps=5, sides=12):
    """Sweep tapered round locks using a cubic through (x, y, z, radius) knots."""
    keys=[Vector(k) for k in knots]
    ext=[keys[0]]+keys+[keys[-1]]
    rings=[]
    for a,b,c,d in zip(ext,ext[1:],ext[2:],ext[3:]):
        for j in range(steps):
            t=j/steps
            rings.append(b+(c-a)*(.5*t)+(2*a-5*b+4*c-d)*(.5*t*t)+(-a+3*b-3*c+d)*(.5*t**3))
    rings.append(keys[-1])
    v,f=[],[]
    for i,k in enumerate(rings):
        tan=(rings[min(i+1,len(rings)-1)]-rings[max(i-1,0)]).xyz.normalized()
        right=tan.cross(Vector((0,1,0))).normalized()
        up=tan.cross(right)
        for j in range(sides):
            a=tau*j/sides
            v.append(k.xyz+max(k.w,.001)*(right*cos(a)+up*sin(a)*depth))
            if i:
                idx=i*sides+j
                nxt=i*sides+(j+1)%sides
                f.append((idx-sides,nxt-sides,nxt,idx))
    f.extend([tuple(reversed(range(sides))),tuple(range(len(v)-sides,len(v)))])
    return mesh(p,name,v,f,color)


def roundhead(p, xyz, size, col, k=.74, taper=0):
    a=ball(p,'Rounded silhouette',xyz,size,col,seg=40)
    for v in a.data.vertices:
        x,y,z=[copysign(abs(t)**k,t) for t in v.co]
        v.co=(x*(1+taper*z),y,z)
    return a


def bolt(p,x,y,z,r,col):
    patch(p,'Flash',x,y,z,[(r*u,r*v) for u,v in [(-.15,.95),(.69,.95),(.05,.13),(.59,.13),(-.59,-1.1),(-.13,-.17),(-.69,-.17)]],col,r*.26,r*.055)


def star(p,x,y,z,r,col):
    patch(p,'Spark',x,y,z,[(r*(.4 if i%2 else 1.)*sin(i*pi/4),r*(.4 if i%2 else 1.)*cos(i*pi/4)) for i in range(8)],col,r*.24,r*.04)


def eye(p,x,y,z,rx,rz,gaze,angle=0,twinkle=False):
    a=pivot('Eye socket',(x,y,z),p)
    a.rotation_euler.y=angle
    ball(a,'Kohl',(0,0,0),(rx+.01,.035,rz+.013),'bink')
    ball(a,'Sclera',(0,-.009,-.003),(rx,.037,rz),'cream')
    pupil=gaze*rx
    ball(a,'Pupil',(pupil,-.043,0),(rx*.54,.022,rz*.8),'bink')
    if twinkle:
        star(a,pupil,-.067,.005,rx*.44,'volt')
    else:
        ball(a,'Reflection',(pupil-rx*.16,-.065,rz*.32),(rx*.16,.008,rx*.175),'cream',seg=12)
    return a


def build_clerk():
    body=pivot('clerk_Body',(0,0,0))
    # Letterman jacket with contrast raglan sleeves and rust-orange utility pouch.
    roundhead(body,(0,0,.874),(.31,.246,.39),'ocean',.64,-.13)
    ball(body,'Neck',(0,0,1.293),(.142,.128,.129),'peach')
    ball(body,'Shirt collar',(0,-.006,1.25),(.185,.173,.054),'cream')
    block(body,'Ribbed hem',(0,0,.595),(.644,.484,.116),'bink',.056)
    block(body,'Gold piping',(0,-.25,.596),(.535,.022,.026),'volt',.009)
    block(body,'Zip',(0,-.245,.945),(.026,.022,.57),'fade',.009)
    block(body,'Pull',(0,-.27,1.139),(.048,.046,.097),'volt',.019)
    patch(body,'Collar',0,-.226,1.205,[(-.235,.047),(-.16,-.112),(0,-.006),(.16,-.112),(.235,.047)],'cream',.08,.023)
    block(body,'ID',( .162,-.244,1.016),(.184,.041,.10),'cream',.02,-.063)
    block(body,'ID strip',(.186,-.269,1.016),(.081,.01,.025),'ocean',.004,-.063)
    ball(body,'ID dot',(.109,-.269,1.015),(.024,.012,.024),'rose')
    block(body,'Front pocket',(0,-.235,.782),(.431,.085,.184),'pop',.043)
    block(body,'Pocket opening',(0,-.28,.846),(.39,.03,.037),'bink',.014)
    bolt(body,-.147,-.264,1.01,.076,'volt')
    for s,side in [(-1,'Left'),(1,'Right')]:
        leg=pivot('clerk_Leg'+side,(s*.174,0,.583),body)
        roundhead(leg,(0,0,-.193),(.136,.129,.261),'bink',.69,.024)
        block(leg,'Sock stripe',(0,0,-.315),(.271,.255,.069),'pop',.03)
        foot=pivot('High-top',(0,-.061,-.478),leg)
        foot.rotation_euler.z=s*.18
        block(foot,'Sole',(0,0,-.057),(.299,.462,.091),'cream',.042)
        roundhead(foot,(0,.007,.037),(.144,.217,.109),'tang',.66)
        block(foot,'Lace',(0,-.071,.133),(.166,.055,.034),'cream',.014)
        arm=pivot('clerk_Arm'+side,(s*.291,0,1.149),body)
        tuft(arm,'Sleeve',[(-s*.033,0,.085,.055),(s*.063,0,.003,.14),(s*.135,0,-.165,.143),(s*.165,-.039,-.28,.106)],'tang')
        ball(arm,'Piping',(s*.151,-.02,-.237),(.141,.14,.051),'volt',s*-.2)
        ball(arm,'Cuff',(s*.168,-.037,-.297),(.125,.125,.065),'bink',s*-.2)
        roundhead(arm,(s*.179,-.07,-.406),(.108,.097,.116),'peach')
        ball(arm,'Thumb',(s*.111,-.147,-.375),(.047,.053,.069),'peach',s*.41)
    h=pivot('clerk_Head',(0,0,1.325),body)
    roundhead(h,(0,.081,.36),(.469,.374,.404),'hair')
    roundhead(h,(0,-.019,.347),(.413,.351,.362),'peach',.72,.1)
    eyes=pivot('clerk_Eyes',(0,-.359,.334),h)
    brow=pivot('clerk_Brows',(0,-.364,.469),h)
    for s in (-1,1):
        # Cropped hair, flared at the nape behind the earcups.
        tuft(h,'Side lock',[(s*.347,.06,.45,.109),(s*.404,.05,.248,.135),(s*.456,.02,.096,.088),(s*.591,0,.053,.002)],'hair',1.55)
        tuft(h,'Kick',[(s*.296,.077,.204,.134),(s*.329,.047,.079,.073),(s*.423,.047,-.018,.001)],'fade',1.4)
        ball(h,'Ear cushion',(s*.436,-.055,.295),(.116,.184,.198),'bink',-s*.13)
        ball(h,'Ear shell',(s*.494,-.115,.296),(.094,.149,.167),'tang',-s*.13)
        ball(h,'Ear disc',(s*.517,-.191,.295),(.073,.09,.123),'volt')
        bolt(h,s*.521,-.282,.299,.069,'bink')
        tuft(h,'Side bang',[(s*.354,-.191,.57,.081),(s*.388,-.221,.434,.063),(s*.339,-.249,.282,.003)],'hair',1.42)
        ball(h,'Blush',(s*.263,-.315,.222),(.078,.017,.032),'rose',-.17*s).rotation_euler.z=s*.55
        for i in range(2):
            ball(h,'Cheek shine',(s*(.24+.029*i),-.341+.013*i,.226),(.007,.009,.009),'cream',seg=10)
        eye(eyes,s*.157,0,0,.096,.087 if s==1 else .105,.23,s*.12)
        tuft(eyes,'Lash',[(s*.065,-.02,.026,.005),(s*.164,-.036,.084 if s==1 else .1,.018),(s*.25,-.026,.063,.019),(s*.303,-.024,.078,.001)],'bink')
        rise=.032 if s<0 else -.008
        tuft(brow,'Brow',[(s*.057,-.015,-.012+rise,.009),(s*.157,-.01,.022+rise,.025),(s*.253,.027,.017+rise,.002)],'fade')
    ball(h,'Nose',(.008,-.373,.262),(.04,.031,.024),'rose')
    smile=pivot('clerk_Smile',(0,-.353,.168),h)
    tuft(smile,'Smirk',[(-.056,-.01,.016,.003),(.009,-.019,-.004,.013),(.085,-.014,.009,.013),(.121,0,.041,.003)],'bink')
    gasp=pivot('clerk_Gasp',(0,-.353,.17),h)
    ball(gasp,'Open',(0,0,0),(.053,.024,.066),'bink')
    ball(gasp,'Tongue',(0,-.021,-.03),(.031,.008,.022),'rose')
    # Asymmetric forelock under a tipped service visor.
    tuft(h,'Fringe',[(.212,-.32,.646,.093),(.052,-.346,.626,.105),(-.106,-.358,.578,.073),(-.286,-.35,.55,.002)],'hair',1.19)
    tuft(h,'Fringe',[(.157,-.277,.657,.109),(.26,-.292,.566,.081),(.364,-.282,.49,.002)],'hair')
    tuft(h,'Glint',[(.058,-.475,.607,.003),(-.041,-.463,.591,.014),(-.103,-.453,.592,.001)],'streak',.47)
    cap=pivot('Snapback',(0,.015,.633),h)
    cap.rotation_euler.y=-.09
    roundhead(cap,(0,0,.041),(.484,.422,.205),'ocean',.68)
    ball(cap,'Button',(0,0,.253),(.06,.064,.028),'tang')
    ball(cap,'Visor shadow',(0,-.298,-.006),(.516,.299,.062),'bink',seg=36)
    ball(cap,'Visor',(0,-.303,.02),(.523,.31,.057),'tang',seg=36)
    ball(cap,'Roundel',(-.059,-.403,.138),(.124,.042,.119),'bink')
    bolt(cap,-.059,-.45,.138,.091,'volt')
    return body


def build_trio():
    root=pivot('Trio',(0,0,0))
    coat=pivot('Coat',(0,0,.255),root)
    # Wide flares and lapels around two cutaway windows.
    shell(coat,'Storm coat',[(.095,.773,.51),(.14,.785,.526),(.52,.684,.504),
                              (.978,.568,.424),(1.66,.644,.442),(1.89,.689,.471),
                              (1.978,.62,.42),(2.04,.357,.31)],'ocean',.57,tau-1.14)
    roundhead(coat,(0,.031,1.068),(.586,.429,.965),'bink',.66)
    shell(coat,'Belt',[(.914,.569,.442),(.946,.607,.471),(1.089,.61,.468),(1.111,.565,.44)],'fade')
    block(coat,'Buckle',(0,-.507,1.019),(.323,.112,.192),'tang',.046)
    block(coat,'Buckle inset',(0,-.579,1.019),(.249,.045,.141),'bink',.034)
    bolt(coat,0,-.618,1.019,.094,'volt')
    for s,side in [(-1,'L'),(1,'R')]:
        boot=pivot('Boot'+side,(.307*s,-.132,.136),root)
        boot.rotation_euler.z=s*.362
        pill(boot,'Ankle',(0,0,.057),(0,.032,.378),.125,'leaf')
        block(boot,'Gum',(0,-.034,-.077),(.448,.675,.118),'bink',.055)
        block(boot,'Sole',(0,-.042,-.033),(.455,.681,.095),'cream',.045)
        roundhead(boot,(0,-.038,.056),(.211,.315,.149),'tang',.67)
        ball(boot,'Toecap',(0,-.238,.048),(.201,.132,.106),'volt')
        block(boot,'Lace',(0,-.11,.198),(.279,.064,.034),'cream',.016)
        patch(coat,'Notched lapel',0,-.406,0,[(s*x,z) for x,z in [
            (.24,1.956),(.74,2.124),(.628,1.882),(.78,1.799),(.363,1.188),(.476,1.719)]],'tang',.13,.023)
        patch(coat,'Lapel accent',0,-.477,0,[(s*x,z) for x,z in [
            (.37,1.946),(.69,2.058),(.604,1.887),(.45,1.848)]],'volt',.031,.009)
        pill(coat,'Hem',(s*.432,-.452,.151),(s*.323,-.39,.906),.041,'pop')
        patch(coat,'Pocket',0,-.401,0,[(s*x,z) for x,z in [
            (.453,.704),(.651,.623),(.704,.401),(.514,.44)]],'fade',.075,.022)
        block(coat,'Pocket flap',(s*.562,-.458,.656),(.258,.068,.094),'tang',.027,s*.386)
        for z in (.315,.784,1.237):
            ball(coat,'Snap',(s*(.493 if z<.4 else .412),-.437,z),(.045,.029,.045),'volt')
        arm=pivot('Wave' if s>0 else 'Carry',(s*.54,-.043,1.78),coat)
        tuft(arm,'Bent sleeve',[(0,0,.104,.144),(s*.135,0,-.043,.189),
             (s*.261,-.129,-.402,.183),(s*.392,-.314,-.366,.161),(s*.466,-.398,-.184,.155)],'ocean')
        pill(arm,'Cuff',(s*.444,-.38,-.235),(s*.471,-.408,-.152),.182,'tang')
        hand=pivot('Hand',(s*.503,-.463,-.02),arm)
        ball(hand,'Glove',(0,0,0),(.171,.115,.163),'grape')
        if s>0:
            # Two raised fingers, a folded finger and thumb.
            for side in (-1,1):
                pill(hand,'Finger',(.067*side,0,.079),(.155*side,-.015,.343),.066,'grape')
                ball(hand,'Pad',(.16*side,-.018,.35),(.083,.081,.087),'iced')
            pill(hand,'Finger',(.139,-.043,.091),(.048,-.144,.012),.068,'grape')
            pill(hand,'Thumb',(-.142,-.052,.071),(-.017,-.165,.007),.072,'grape')
        else:
            can=pivot('Comet can',(0,-.136,.154),hand)
            can.rotation_euler.y=-.235
            shell(can,'Can', [(-.237,.004,.004),(-.23,.143,.143),(-.17,.172,.172),
                   (.187,.172,.172),(.228,.148,.148),(.231,.001,.001)],'rose')
            for z in (-.235,.241):
                ball(can,'Rim',(0,0,z),(.159,.159,.022),'iced')
            ball(can,'Decal',(0,-.162,.032),(.121,.024,.126),'cream')
            bolt(can,0,-.192,.035,.103,'tang')
            for i in range(3):
                pill(hand,'Finger',(-.146,-.076,.09-i*.074),(-.099,-.271,.108-i*.074),.042,'grape')
    # Wide-eyed captain, floating in a fedora like a flying saucer.
    c=pivot('Captain',(-.012,-.086,2.319),coat)
    c.rotation_euler.y=-.089
    roundhead(c,(0,0,0),(.539,.437,.433),'foam',.82,.17)
    eyes=pivot('CaptainEyes',(0,-.42,.051),c)
    for s in (-1,1):
        eye(eyes,.176*s,0,.01*s,.154,.157 if s>0 else .14,-.19,-s*.22)
        tuft(c,'Brow',[(s*.042,-.46,.169,.012),(s*.155,-.455,.22,.038),(s*.332,-.392,.227,.002)],'bink')
        tuft(c,'Handlebar',[(0,-.483,-.129,.037),(.118*s,-.5,-.123,.089),
            (.247*s,-.492,-.176,.091),(.372*s,-.466,-.166,.054),(.426*s,-.441,-.083,.022),
            (.381*s,-.451,-.046,.001)],'bink',.75)
        ball(c,'Cheek',(.377*s,-.338,-.036),(.084,.025,.042),'rose',-.23*s)
        tuft(c,'Ear fin',[(s*.434,.02,-.009,.133),(s*.601,.01,.042,.091),(s*.704,.058,.142,.001)],'foam')
    ball(c,'Nose',(0,-.551,-.081),(.075,.06,.053),'tang')
    hat=pivot('Fedora',(0,0,.292),c)
    hat.rotation_euler.y=-.089
    ball(hat,'Brim',(0,0,.003),(.798,.587,.058),'bink',seg=40)
    ball(hat,'Lip',(0,-.01,.023),(.792,.585,.044),'pop',seg=40)
    shell(hat,'Crown',[(.024,.517,.398),(.135,.462,.37),(.356,.414,.297),
              (.392,.388,.272),(.34,.233,.16),(.308,.004,.004)],'ocean')
    shell(hat,'Band',[(.055,.521,.409),(.185,.476,.382)],'tang')
    bolt(hat,-.049,-.417,.167,.131,'volt')
    for s in (-1,1):
        tuft(hat,'Aerial',[(.462*s,.011,.081,.038),(.517*s,.014,.252,.028),(.624*s,.01,.357,.019)],'bink')
        ball(hat,'Emitter',(.632*s,.01,.37),(.087,.078,.084),'volt')
        star(hat,.621*s,-.066,.396,.037,'cream')
    # Picker is a giggly one-eyed daredevil. The legs squint at the floor plan.
    p=pivot('Picker',(.018,-.406,1.529),coat)
    p.rotation_euler.y=.124
    roundhead(p,(0,0,0),(.395,.301,.34),'grape',.81,-.089)
    pe=pivot('PickerEyes',(0,-.302,.07),p)
    eye(pe,0,0,0,.202,.164,.061,0,True)
    ball(p,'Laugh',(0,-.279,-.144),(.132,.047,.089),'bink',-.086)
    ball(p,'Tongue',(.014,-.311,-.179),(.079,.025,.043),'rose')
    block(p,'Tooth',(-.046,-.322,-.09),(.065,.018,.05),'cream',.008,-.092)
    q=pivot('Scout',(-.024,-.426,.551),coat)
    q.rotation_euler.y=-.106
    roundhead(q,(0,0,0),(.388,.317,.302),'leaf',.65,-.079)
    qe=pivot('ScoutEyes',(0,-.306,.049),q)
    eye(qe,-.129,0,0,.099,.118,.19)
    tuft(qe,'Wink',[(.231,-.018,.057,.001),(.081,-.042,-.008,.028),(.224,-.025,-.041,.002)],'bink')
    tuft(q,'Grin',[(-.094,-.309,-.085,.009),(-.016,-.313,-.128,.019),(.084,-.301,-.076,.003)],'bink')
    for s in (-1,1):
        ball(p,'Dimple',(s*.244,-.238,-.084),(.069,.024,.04),'rose',-.224*s)
        tuft(p,'Horn',[(.235*s,0,.204,.078),(.323*s,0,.284,.045),(.341*s,0,.381,.002)],'iced')
        ball(q,'Earpiece',(.357*s,-.047,.032),(.091,.139,.153),'tang')
        ball(q,'Cheek',(.252*s,-.278,-.062),(.053,.018,.027),'rose',-.15*s)
    return root
