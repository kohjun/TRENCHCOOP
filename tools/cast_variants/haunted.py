"""After the last bus. The spectral night cashier and three rain-spattered stowaways."""
import math
import bpy
from mathutils import Vector
from parts import palette, ball, pill, pivot, block, finish

palette(dict(
    night='160e2d', coal='170f26', smoke='332057', haze='50338b', iris='8f71e9',
    wisp='74ffdf', cold='25cfba', sea='148e97', aqua='aefff0', ghost='3ff3cd',
    milk='fffcdc', star='fff771', tangerine='ff7933', candy='ff425b', rose='bd2258',
    coral='ff8374', plum='6d2054', bruise='372350', thunder='422368', gum='ea6127',
    cloth='ffb420', lapel='ffdb37', hem='cc5b1d', belt='221a39', safety='d9ffbd',
))


def surface(parent, name, color, verts, rings, n, smooth=True):
    fs = [tuple(reversed(range(n)))]
    for j in range(rings-1):
        for i in range(n):
            a, b = j*n+i, j*n+(i+1)%n
            fs.append((a,b,b+n,a+n))
    fs.append(tuple(range((rings-1)*n,rings*n)))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],fs)
    mesh.update()
    ob = bpy.data.objects.new(name,mesh)
    bpy.context.scene.collection.objects.link(ob)
    return finish(ob,name,color,parent,smooth)


def interp(path,steps=3):
    pts = [Vector(p) for p in path]
    line = [pts[0]] + pts + [pts[-1]]
    for i in range(1,len(line)-2):
        a,b,c,d = line[i-1:i+3]
        for j in range(steps):
            t = j/steps
            yield b + ((c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-3*c+d-a)*t**3)*.5
    yield pts[-1]


def sweep(p,name,col,path,fat=1.,n=14):
    # Rounded stroke with controlled taper and an oval section.
    pts = list(interp(path))
    verts = []
    for i,q in enumerate(pts):
        tangent = (pts[min(i+1,len(pts)-1)].xyz-pts[max(0,i-1)].xyz).normalized()
        u = tangent.cross(Vector((0,1,0))).normalized()
        if u.length < .5:
            u = tangent.cross(Vector((0,0,1))).normalized()
        v = tangent.cross(u)
        for k in range(n):
            t = math.tau*k/n
            verts.append(q.xyz+max(.001,q[3])*(math.cos(t)*u+math.sin(t)*v*fat))
    return surface(p,name,col,verts,len(pts),n)


def loft(p,name,col,profile,n=40):
    verts = []
    for z,x,y,rx,ry in profile:
        for k in range(n):
            a = math.tau*k/n
            verts.append((x+rx*math.sin(a),y-ry*math.cos(a),z))
    return surface(p,name,col,verts,len(profile),n)


def cut(p,name,col,points,depth=.03,r=.008):
    # Folded graphic details in a vertical plane. Points wind counterclockwise in XZ.
    if sum(a[0]*b[2]-a[2]*b[0] for a,b in zip(points,points[1:]+points[:1])) > 0:
        points = points[::-1]
    verts = points + [(x,y+depth,z) for x,y,z in points]
    ob = surface(p,name,col,verts,2,len(points),False)
    if r:
        m=ob.modifiers.new("Rounded edge","BEVEL")
        m.width,m.segments=r,3
        ob.modifiers.new("Normals","WEIGHTED_NORMAL")
    return ob


def flame(p,at,scale):
    f=pivot('Cold fire',at,p)
    f.scale=(scale,)*3
    sweep(f,'Ghost light','ghost',[(0,0,0,.004),(-.01,0,.059,.074),(.017,0,.148,.046),(-.01,0,.212,.024),(.027,0,.3,.001)])
    sweep(f,'Tongue','cold',[(.01,.01,.053,.041),(.072,0,.14,.03),(.066,0,.216,.001)])
    sweep(f,'Core','milk',[(0,-.062,.025,.012),(0,-.071,.059,.038),(.014,-.053,.112,.007)],.42)
    ball(f,'Ember',(-.069,0,.213),(.015,.015,.027),'aqua',-.44,12)


def build_clerk():
    body=pivot("clerk_Body",(0,0,0))
    # She floats, her lower half unravelling into two drifting whorls.
    sweep(body,'Vapour skirt','cold',[(.47,.09,.37,.001),(.53,.076,.25,.051),
        (.442,.065,.16,.083),(.249,.054,.139,.097),(.02,.03,.222,.137),
        (-.055,.012,.415,.19),(-.008,.0,.616,.166),(.00,0,.849,.141)],.84,24)
    sweep(body,'Foam','wisp',[(-.218,-.045,.44,.001),(-.104,-.164,.29,.049),
        (.108,-.096,.165,.049),(.339,-.014,.13,.033),(.462,0,.154,.001)],.45)
    for s,side in [(-1,'Left'),(1,'Right')]:
        vapor=pivot('clerk_Leg'+side,(s*.25,0,.61),body)
        sweep(vapor,'Trailing smoke','ghost',[(-.121*s,.04,.12,.067),(.026*s,0,-.014,.062),
              (.036*s,0,-.128,.039),(.113*s,0,-.22,.001)],.84)
    # Flared convenience store smock and a folded pointed collar.
    loft(body,'Smock','smoke',[(.555,0,0,.262,.175),(.573,0,0,.307,.211),
         (.679,0,0,.271,.201),(.865,0,0,.192,.167),(1.055,0,0,.245,.207),
         (1.19,0,0,.303,.195),(1.243,0,0,.265,.158),(1.29,0,0,.115,.107)])
    loft(body,'Contrast edge','iris',[(.559,0,0,.299,.201),(.58,0,0,.312,.216),(.618,0,0,.298,.214)])
    ball(body,'Neck',(0,-.022,1.318),(.115,.11,.186),'cold')
    cut(body,'Vest','haze',[(-.154,-.226,1.23),(.157,-.226,1.23),(.106,-.236,.61),(0,-.244,.566),(-.113,-.236,.61)])
    for s,side in [(-1,'Left'),(1,'Right')]:
        cut(body,'Collar','milk',[(0,-.253,1.213),(.125*s,-.216,1.312),(.207*s,-.244,1.236),(.124*s,-.266,1.107)])
        arm=pivot("clerk_Arm"+side,(s*.261,0,1.179),body)
        sweep(arm,'Dropped shoulder','smoke',[(-s*.067,0,0,.046),(.024*s,0,-.023,.117),
            (.076*s,0,-.183,.091),(.105*s,0,-.324,.118)],1.10)
        pill(arm,'Turn up',(.092*s,0,-.245),(.104*s,0,-.316),.124,'haze')
        pill(arm,'Light strip',(.1*s,0,-.303),(.1*s,0,-.32),.11,'iris')
        sweep(arm,'Wrist','cold',[(.11*s,0,-.306,.063),(.132*s,-.035,-.428,.046),(.135*s,-.086,-.521,.059)])
        ball(arm,'Hand',(.135*s,-.086,-.525),(.078,.051,.09),'wisp')
        for j in range(3):
            x=.135+(j-1)*.052
            sweep(arm,'Talon','wisp',[(s*x,-.099,-.55,.027),(s*(x+.011),-.11,-.62+.019*j,.019),
                (s*(x-.017),-.139,-.661+.02*j,.002)],n=9)
        ball(arm,'Thumb',(.072*s,-.122,-.512),(.03,.029,.062),'wisp',s*.57)
    cut(body,'Tie','candy',[(-.033,-.236,1.17),(.033,-.236,1.167),(.068,-.246,.929),(.014,-.246,.855),(-.047,-.246,.933)])
    block(body,'Knot',(.003,-.245,1.174),(.078,.053,.08),'tangerine',.016,.74)
    block(body,'Badge',(.17,-.246,1.047),(.146,.035,.081),'milk',.008,-.11)
    block(body,'Strip',(.19,-.269,1.045),(.071,.011,.023),'smoke',.004,-.11)
    ball(body,'Punch',(.125,-.269,1.045),(.014,.008,.014),'candy')
    head=pivot("clerk_Head",(0,0,1.325),body)
    ball(head,'Bob',(-.018,.102,.373),(.41,.351,.425),'night',-.1,36)
    loft(head,'Jaw','wisp',[(.027,.016,-.125,.018,.02),(.064,.025,-.117,.108,.12),
        (.153,.022,-.08,.24,.212),(.225,.019,-.064,.299,.254),
        (.373,0,-.046,.35,.296),(.559,0,-.023,.31,.269),(.65,0,0,.10,.09)])
    for s in [-1,1]:
        cut(head,'Ear','cold',[(.237*s,-.056,.217),(.302*s,-.093,.387),(.535*s,-.09,.453),(.376*s,-.07,.277)],.091,.022)
        cut(head,'Inset','sea',[(.303*s,-.106,.273),(.325*s,-.109,.351),(.443*s,-.106,.398)],.022)
        ball(head,'Stud',(.369*s,-.12,.295),(.031,.024,.032),'star')
        block(head,'Charm',(.369*s,-.107,.218),(.049,.029,.049),'tangerine',.008,.785)
    # A single open eye, with the other concealed under the sweeping fringe.
    eyes=pivot("clerk_Eyes",(.124,-.324,.333),head)
    ball(eyes,'Socket',(0,-.003,.002),(.134,.042,.109),'night',-.11)
    ball(eyes,'Iris',(0,-.021,-.004),(.121,.043,.096),'star',-.11)
    ball(eyes,'Cat pupil',(.031,-.06,-.003),(.023,.012,.075),'night',-.056)
    cut(eyes,'Droopy lid','sea',[(-.141,-.075,.006),(-.039,-.075,.135),(.084,-.075,.13),(.133,-.075,.073),(.157,-.075,.042)],.051)
    sweep(eyes,'Eyeliner','night',[(-.151,-.087,.007,.006),(-.002,-.09,.025,.014),(.133,-.087,.045,.022),(.195,-.073,.083,.001)],.8)
    sweep(eyes,'Lower lid','sea',[(-.087,-.025,-.087,.001),(-.007,-.032,-.116,.012),(.089,-.016,-.101,.001)])
    brow=pivot("clerk_Brows",(0,-.32,.469),head)
    sweep(brow,'Brow','night',[(.041,-.094,.002,.004),(.107,-.086,.021,.019),(.193,-.063,.02,.013),(.238,-.037,.001,.001)])
    smile=pivot("clerk_Smile",(.024,-.316,.18),head)
    sweep(smile,'Half-smile','night',[(-.102,.009,.017,.003),(-.021,-.003,-.004,.011),(.047,0,0,.01),(.073,.004,.016,.002)])
    cut(smile,'Fang','milk',[(-.06,-.015,.007),(-.046,-.018,-.038),(-.022,-.017,.004)],.015,.003)
    gasp=pivot("clerk_Gasp",(.026,-.307,.159),head)
    ball(gasp,'Open',(0,0,0),(.052,.031,.064),'night')
    ball(gasp,'Tongue',(0,-.028,-.028),(.033,.008,.022),'candy')
    # Chunky asymmetric hair lobes, with tips carved like the tails of small flames.
    sweep(head,'Side lock','night',[(-.07,-.17,.599,.15),(-.219,-.214,.477,.129),
        (-.266,-.197,.304,.084),(-.28,-.17,.191,.001)],.8)
    for s in [-1,1]:
        sweep(head,'Bob wave','night',[(s*.14,.102,.601,.16),(s*.296,.083,.482,.139),
            (.341*s,.067,.211,.102),(.436*s,.087,.09,.081),(.558*s,.088,.167,.001)],1.33)
        sweep(head,'Cut edge','haze',[(s*.289,.024,.26,.056),(s*.322,-.014,.116,.059),
            (.403*s,.011,.043,.042),(.514*s,.032,.053,.001)])
    sweep(head,'Fringe','smoke',[(.233,-.236,.634,.098),(.042,-.268,.584,.19),
        (-.102,-.313,.434,.181),(-.223,-.331,.236,.105),(-.299,-.319,.039,.001)],.70,24)
    sweep(head,'Streak','haze',[(.112,-.397,.677,.004),(-.072,-.439,.544,.051),
        (-.151,-.46,.381,.032),(-.236,-.423,.271,.002)],.29)
    sweep(head,'Flyaway','smoke',[(.196,-.23,.624,.119),(.264,-.238,.541,.107),
        (.31,-.231,.42,.054),(.308,-.209,.335,.001)],.87)
    for i in range(2):
        block(head,'Hairpin',(-.234+i*.025,-.457,.459-i*.056),(.136,.035,.023),'star',.008,.49)
    hat=pivot("Service cap",(-.055,.009,.674),head)
    hat.rotation_euler.y=-.17
    loft(hat,'Cap','haze',[(0,0,0,.34,.347),(.03,0,0,.381,.366),(.158,0,0,.325,.31),(.166,0,0,.01,.01)])
    ball(hat,'Peak',(0,-.307,-.006),(.351,.208,.037),'night')
    block(hat,'Bar',(.066,-.347,.083),(.194,.031,.076),'night',.013)
    for i in range(3):
        block(hat,'Slashes',(.014+.049*i,-.37,.084),(.022,.019,.056),'wisp',.004,.37)
    flame(head,(-.485,-.05,.613),.94)
    flame(head,(.493,.0,.45),.59)
    return body


def drop(p,x,y,z,size,c):
    b=pivot("Raindrop",(x,y,z),p)
    b.rotation_euler.y=.33
    b.scale=(size,)*3
    loft(b,"Glimmer",c,[(-.051,0,0,.008,.006),(-.041,0,0,.032,.014),
        (-.005,0,0,.039,.018),(.096,0,0,.001,.001)],16)


def build_trio():
    root=pivot("Trio",(0,0,0))
    coat=pivot("Coat",(0,0,.21),root)
    for s,key in [(-1,'BootL'),(1,'BootR')]:
        boot=pivot(key,(s*.31,-.10,.04),root)
        boot.rotation_euler.z=.44*s
        block(boot,'Tread',(0,-.063,.006),(.369,.639,.083),'night',.04)
        ball(boot,'Boot',(0,-.078,.105),(.179,.343,.131),'candy')
        loft(boot,'Welly','candy',[(.072,0,.006,.163,.196),(.359,0,.012,.17,.166),(.408,0,.012,.195,.184)])
        loft(boot,'Binding','plum',[(.298,0,.016,.178,.181),(.354,0,.016,.178,.184)])
    loft(coat,'Slicker','cloth',[(.098,0,0,.747,.461),(.108,0,0,.806,.506),
         (.156,0,0,.803,.502),(.82,.065,0,.588,.446),(1.19,.079,0,.533,.408),
         (1.68,-.045,0,.562,.414),(1.924,-.114,.013,.652,.425),
         (2.08,-.116,.019,.536,.355),(2.16,-.103,.014,.231,.195)])
    loft(coat,'Waterproof seam','hem',[(.105,0,0,.81,.51),(.134,0,0,.812,.513)])
    loft(coat,'Reflection','safety',[(.189,.004,0,.802,.508),(.244,.012,0,.782,.505)])
    loft(coat,'Punched belt','belt',[(.885,.071,0,.604,.467),(.992,.071,0,.588,.451)])
    block(coat,'Buckle',(.186,-.465,.932),(.237,.065,.153),'sea',.03,-.05)
    block(coat,'Tongue',(.186,-.503,.932),(.157,.035,.077),'night',.013)
    for i in range(2):
        block(coat,'Bars',(.155+i*.061,-.523,.933),(.029,.018,.067),'wisp',.005,.23)
    # Slanted pocket. A nervous scout peers from behind the flap.
    flap=pivot("Secret pocket",(-.205,-.431,.456),coat)
    flap.rotation_euler.y=.195
    block(flap,'Pocket',(.024,-.047,-.041),(.765,.108,.335),'hem',.041)
    block(flap,'Pocket lip',(.024,-.109,-.044),(.773,.075,.285),'cloth',.046)
    scout=pivot("Scout",(0,-.116,.207),flap)
    ball(scout,'Bean',(0,0,-.067),(.307,.121,.213),'night')
    eyes=pivot("ScoutEyes",(-.05,-.116,-.016),scout)
    for s in (-1,1):
        sweep(scout,'Ear','night',[(s*.171,0,-.006,.079),(s*.234,-.012,.126,.049),(s*.179,0,.203,.002)])
        ball(eyes,'Moon',(s*.102,-.006,0),(.046,.024,.078),'wisp',s*.16)
        for j in range(2):
            ball(scout,'Digits',(s*(.166+.062*j),-.083,-.123),(.037,.059,.064),'bruise')
    block(flap,'Turn up',(.024,-.154,.068),(.817,.058,.091),'lapel',.025)
    for s in (-1,1):
        ball(flap,'Stud',(.024+s*.353,-.198,.063),(.026,.013,.027),'belt')
    # A bat-eared gourmand is stuck in the gap under the zipper.
    picker=pivot("Picker",(.274,-.343,1.37),coat)
    picker.rotation_euler.y=-.22
    ball(picker,'Inside',(0,.029,0),(.386,.152,.357),'hem')
    ball(picker,'Seam',(0,-.011,0),(.365,.154,.322),'belt')
    ball(picker,'Bat',(0,-.15,-.025),(.293,.204,.251),'night')
    eyes=pivot('PickerEyes',(.03,-.334,.012),picker)
    ball(eyes,'Sclera',(0,0,0),(.129,.042,.124),'coral')
    ball(eyes,'Slit',(.043,-.042,.021),(.029,.013,.079),'night')
    sweep(picker,'Smile','candy',[(-.119,-.347,-.115,.003),(.019,-.347,-.157,.016),(.147,-.325,-.092,.004)])
    for s in (-1,1):
        cut(picker,'Canine','milk',[(.065*s,-.356,-.146),(.08*s,-.353,-.106),(.114*s,-.354,-.132)],.017,.002)
        sweep(picker,'Fin','night',[(s*.183,-.169,.084,.084),(s*.267,-.144,.166,.087),
            (s*.363,-.121,.285,.051),(s*.389,-.128,.344,.002)],.66)
        for j in range(2):
            ball(picker,'Paws',(s*(.213+j*.057),-.171,-.197+.019*j),(.049,.074,.062),'smoke',.35*s)
    # Hood bulges behind the disguise. Reflections are built into the goggles.
    head=pivot('Captain',(-.094,-.022,2.359),coat)
    head.rotation_euler.y=-.108
    hood=pivot('Fedora',(0,0,.292),head)
    loft(hood,'Sou wester','cloth',[(-.698,0,0,.378,.292),(-.646,0,0,.546,.441),
          (-.583,0,0,.612,.466),(-.264,0,.015,.589,.531),(.027,0,.043,.501,.415),
          (.169,0,.039,.37,.311),(.248,0,.036,.168,.147),(.282,0,.042,.006,.006)])
    ball(head,'Binding',(0,-.362,-.013),(.577,.234,.464),'lapel',seg=40)
    ball(head,'Lining',(0,-.399,-.021),(.534,.232,.417),'hem',seg=40)
    ball(head,'Shadow',(0,-.431,-.028),(.516,.225,.39),'night',seg=40)
    for s in (-1,1):
        sweep(hood,'Wires','night',[(.35*s,-.125,.033,.044),(.483*s,-.082,.174,.032),
                (.662*s,-.055,.191,.024),(.733*s,-.042,.132,.02)])
        ball(hood,'Bulb',(.736*s,-.041,.107),(.071,.075,.079),'wisp')
        ball(hood,'Tip',(.722*s,-.106,.142),(.028,.018,.029),'milk')
        sweep(head,'Cord','lapel',[(.434*s,-.416,-.203,.038),(.418*s,-.528,-.339,.024),
                (.376*s,-.501,-.484,.021),(.403*s,-.495,-.627,.021)])
        ball(head,'Cord end',(.403*s,-.495,-.633),(.039,.039,.07),'belt')
    eyes=pivot('CaptainEyes',(0,-.695,-.023),head)
    for s in (-1,1):
        ball(head,'Frames',(s*.208,-.588,.003),(.201,.097,.204),'haze')
        ball(head,'Lenses',(s*.208,-.619,.003),(.179,.075,.177),'bruise')
        ball(eyes,'Eyes',(s*.219-.024,-.004,.032),(.041,.015,.094),'star',s*.136)
        pill(head,'Glare',(s*.208+.056,-.689,.129),(s*.208+.109,-.689,.076),.013,'iris')
        sweep(head,'Brows','night',[(s*.099,-.577,.238,.013),(s*.194,-.579,.273,.049),(s*.331,-.556,.24,.013)])
    ball(head,'Nose',(-.006,-.667,-.092),(.077,.09,.123),'coral')
    for s in (-1,1):
        sweep(head,'Paper moustache','smoke',[(0,-.638,-.191,.034),(.103*s,-.666,-.203,.067),(.225*s,-.607,-.238,.025),(.276*s,-.571,-.279,.005)])
    drop(hood,-.296,-.354,.092,.81,'milk')
    drop(hood,-.192,-.32,.161,.37,'milk')
    # One sleeve carries a closed umbrella. The other tries to push the middle one in.
    carry=pivot('Carry',(-.558,0,1.885),coat)
    sweep(carry,'Sleeve','cloth',[(.063,.03,.015,.12),(-.103,.011,-.043,.228),
        (-.276,-.034,-.463,.162),(-.393,-.244,-.51,.165),(-.44,-.456,-.401,.149)])
    ball(carry,'Trim',(-.443,-.431,-.419),(.163,.131,.151),'lapel')
    hook=pivot('Umbrella',(-.524,-.539,-.354),carry)
    hook.rotation_euler.y=.087
    sweep(hook,'Crook','belt',[(0,0,-.49,.033),(0,0,.191,.039),(.052,0,.292,.039),
        (.149,0,.302,.039),(.211,0,.226,.039),(.214,0,.167,.029)])
    pill(hook,'Tip',(0,0,-1.62),(0,0,-1.289),.033,'belt')
    loft(hook,'Parasol','candy',[(-1.471,0,0,.034,.034),(-.708,0,0,.106,.109),
        (-.301,0,0,.178,.169),(-.273,0,0,.162,.155),(-.25,0,0,.024,.025)],10)
    for x in [-1,0,1]:
        sweep(hook,'Ribs','rose',[(.029*x,-.027,-1.415,.004),(.062*x,-.08,-.712,.013),(.12*x,-.128,-.277,.014)])
    loft(hook,'Belt','belt',[(-.867,0,0,.106,.104),(-.791,0,0,.108,.112)],16)
    for j in range(3):
        pill(carry,'Digits',(-.587,-.599,-.293-.07*j),(-.449,-.594,-.297-.07*j),.043,'smoke')
    wave=pivot('Wave',(.387,.014,1.831),coat)
    sweep(wave,'Sleeve','cloth',[(-.094,0,.031,.15),(.104,.003,-.016,.235),
        (.402,-.043,-.225,.191),(.532,-.158,-.496,.16),(.403,-.302,-.671,.164)])
    ball(wave,'Cuff',(.388,-.314,-.677),(.149,.147,.126),'lapel')
    ball(wave,'Mitten',(.295,-.403,-.708),(.121,.105,.112),'night')
    for i in range(3):
        pill(wave,'Digits',(.294,-.474,-.646-.061*i),(.19,-.492,-.68-.068*i),.04,'bruise')
    return root
