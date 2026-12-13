"""Night deli. A very patient frog and three rather overstuffed impostors."""
from math import sin, cos, pi, tau, copysign
import bpy
from mathutils import Vector
from parts import pivot, ball, pill, block, shell, finish, mats, palette

palette(dict(
    chalk="FFF8DB", paper="FFFEF4", pitch="231A31", coffee="70283D", coral="FF5E4C",
    red="E5303F", paprika="A82D3E", orange="FF9226", mustard="FFBE2B",
    reed="699D38", frog="A1D43F", melon="DBE859", moss="33623F", bog="164B44",
    berry="F4447B", rhubarb="AD2A68", floss="FF86B1", wool="FF7031",
    pool="60F2C7", aqua="32BBA9", purple="5C3F97", iris="AB7BFC",
    cloth="24668A", lapel="218CA1", hem="253859", belt="18324C",
    lining="251F40", strawberry="FD4A58", toast="DA4A21", jam="941347",
    cheddar="FFD050", indigo="232550", bluejean="527EAF",
))


def mesh(parent, name, vertices, faces, colour):
    m = bpy.data.meshes.new(name)
    m.from_pydata(vertices, [], faces)
    m.update()
    o = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(o)
    return finish(o, name, colour, parent)


def thread(p, name, knots, colour, n=10):
    """A varying-width line of yarn. Section normals follow the previous ring."""
    verts, faces = [], []
    pts = [Vector(k[:3]) for k in knots]
    axis = Vector((0,-1,0))
    for i, pos in enumerate(pts):
        t = (pts[min(i+1,len(pts)-1)] - pts[max(0,i-1)]).normalized()
        u = axis.cross(t)
        if u.length < .001:
            u = t.orthogonal()
        u.normalize()
        axis = t.cross(u).normalized()
        j = len(verts)
        for k in range(n):
            angle = tau*k/n
            verts.append(pos+knots[i][3]*(cos(angle)*u+sin(angle)*axis))
            if i:
                a, b = j+k, j+(k+1)%n
                faces.append((a-n,b-n,b,a))
    faces.extend([tuple(reversed(range(n))), tuple(range(j,j+n))])
    return mesh(p,name,verts,faces,colour)


def soft(p, name, xyz, dims, colour, lean=0., power=.86, taper=0., n=24):
    o = ball(p,name,xyz,dims,colour,lean,n)
    for v in o.data.vertices:
        x,y,z = (copysign(abs(u)**power,u) for u in v.co)
        v.co = (x*(1.+taper*z), y, z)
    o.data.update()
    return o


def cut(p, name, points, col, depth=.03, edge=.012):
    vertices = list(points) + [(x,y+depth,z) for x,y,z in points]
    n = len(points)
    faces = [tuple(range(n)), tuple(reversed(range(n,n*2)))]
    for i in range(n):
        j = (i+1)%n
        faces.append((i,i+n,j+n,j))
    if sum(points[i-1][0]*xyz[2]-points[i-1][2]*xyz[0] for i,xyz in enumerate(points)) < 0:
        faces = [tuple(reversed(f)) for f in faces]
    ob = mesh(p,name,vertices,faces,col)
    m = ob.modifiers.new("Rolled edge","BEVEL")
    m.width,m.segments=edge,3
    ob.modifiers.new("Stiff felt","WEIGHTED_NORMAL")
    return ob


def dash(p,x,y,z,dx,dz,r,col="chalk"):
    thread(p,"Blanket stitch",[(x-dx,y+.003,z-dz,.66*r),(x,y,z,r),(x+dx,y+.003,z+dz,.66*r)],col,7)


def eye(p,x,y,z,r,dx,dz,pr=.32):
    ball(p,"Sewn eye",(x,y,z),(r,r*.83,r),"paper",seg=28)
    pupil = ball(p,"Off-centre pupil",(x+r*dx,y-r*.785,z+r*dz),(r*pr,r*.112,r*pr),"pitch",seg=20)
    pupil.rotation_euler.z = .78*dx
    pupil.rotation_euler.x = -.78*dz


def apron(body):
    # Red and cream vertical panels on a pleated, bell-shaped apron.
    rows = [(.445,.353,.284),(.46,.377,.3),(.53,.37,.302),(.742,.319,.278),
            (.85,.287,.269),(1.02,.273,.219),(1.113,.258,.208)]
    strips = 17
    for i in range(strips):
        verts,faces = [],[]
        for j,(z,w,d) in enumerate(rows):
            for k in range(4):
                a = ((i+k/3.)/strips-.5)*2.76
                ridge = .007*cos((i+k/3.)*pi)*(1.-j/7.)
                verts.append((w*sin(a),-(d+ridge)*cos(a)-.036,z))
                b = len(verts)-1
                if k*j:
                    faces.append((b-5,b-4,b,b-1))
        m = mesh(body,"Striped ticking",verts,faces,"strawberry" if not i%2 else "chalk")
        m.modifiers.new("Woven backing","SOLIDIFY").thickness=.009
    for h,w,d in [(1.115,.258,.208),(.458,.377,.3)]:
        thread(body,"Piped hem",[(w*sin(i*.115),-d*cos(i*.115)-.044,h,.017) for i in range(-12,13)],"paprika")
    soft(body,"Apron pocket",(0,-.327,.671),(.154,.032,.105),"red",power=.46)
    block(body,"Fold",(0,-.354,.739),(.318,.035,.046),"paprika",.015)
    for i in range(-2,3):
        dash(body,i*.053,-.361,.603,.014,.002,.005)
    # Little golden house fly, embroidered over the name plate.
    tag = pivot("Fly badge",(.021,-.284,.979),body)
    tag.rotation_euler.y = .095
    block(tag,"Bakelite",(0,0,0),(.252,.045,.107),"bog",.021)
    for s in (-1,1):
        ball(tag,"Wing",(-.072+.032*s,-.029,.011),(.024,.01,.013),"paper",-.39*s,12)
    ball(tag,"Fly",(-.072,-.031,-.003),(.015,.014,.032),"mustard",0,12)
    block(tag,"Name",(.042,-.025,0),(.104,.013,.018),"chalk",.006)


def build_clerk():
    body = pivot("clerk_Body",(0,0,0))
    soft(body,"Baggy jumper",(0,.014,.819),(.342,.257,.39),"bog",power=.86,taper=-.17)
    soft(body,"Chest",(0,0,1.13),(.271,.202,.204),"frog")
    soft(body,"Throat",(0,-.12,1.277),(.293,.18,.183),"melon",power=.92)
    apron(body)
    for s,side in [(-1,"Left"),(1,"Right")]:
        pill(body,"Suspender",(s*.13,-.204,1.062),(s*.197,-.078,1.23),.038,"paprika")
        leg=pivot("clerk_Leg"+side,(s*.158,.025,.525),body)
        thread(leg,"Bow legs",[(0,0,.06,.106),(.064*s,.014,-.136,.068),(.101*s,-.02,-.205,.08),
                              (.092*s,-.024,-.234,.069),(.035*s,0,-.425,.049)],"frog",14)
        soft(leg,"Sock",(.044*s,.003,-.376),(.078,.082,.084),"reed")
        ball(leg,"Foot",(.058*s,-.048,-.46),(.141,.165,.061),"frog",.0,18)
        for i in (-1,0,1):
            x = .09*s+.147*i
            pill(leg,"Fin",(.058*s,-.099,-.46),(x,-.257+.03*abs(i),-.48),.057,"frog")
            ball(leg,"Pad",(x,-.257+.03*abs(i),-.48),(.062,.074,.043),"melon",0,14)
        arm=pivot("clerk_Arm"+side,(s*.24,.002,1.119),body)
        thread(arm,"Bent arm",[(0,0,0,.093),(.124*s,0,-.143,.063),(.227*s,.019,-.236,.061),
                             (.226*s,.006,-.275,.056),(.152*s,-.092,-.461,.045)],"frog",14)
        soft(arm,"Sleeve",(s*.056,.005,-.047),(.117,.124,.135),"bog",-.53*s,.76)
        soft(arm,"Trim",(s*.112,0,-.138),(.123,.114,.04),"pool",-.56*s,.69)
        soft(arm,"Hand",(s*.164,-.108,-.475),(.079,.068,.097),"frog")
        for i in range(-1,2):
            x = s*(.171+.065*i)
            z = -.636+.035*abs(i)
            pill(arm,"Finger",(.157*s,-.117,-.486),(x,-.153,z),.023,"frog")
            ball(arm,"Suction cup",(x,-.154,z),(.033,.029,.043),"melon",0,12)
    h=pivot("clerk_Head",(0,0,1.325),body)
    soft(h,"Frog",(0,0,.286),(.621,.387,.237),"frog",power=.85,taper=-.16,n=40)
    soft(h,"Baggy chin",(0,-.053,.149),(.532,.359,.15),"melon",power=.84,n=32)
    eyes=pivot("clerk_Eyes",(0,-.188,.466),h)
    brows=pivot("clerk_Brows",(0,-.198,.469),h)
    for s in [-1,1]:
        r = .162 if s==-1 else .146
        x = s*.302
        z = -.012 if s==-1 else .026
        ball(h,"Green sock",(x,-.126,.461+z),(r+.042,r+.014,r+.035),"reed")
        eye(eyes,x,-.019,z,r,-.27 if s==-1 else .08,.067 if s==-1 else -.084,.205)
        # Each green arch moves independently of the blinking eyes.
        thread(brows,"Arch",[(x+r*1.08*cos(k*pi/10),-.06,z+r*1.08*sin(k*pi/10),.025)
                               for k in range(11)],"frog",12)
        ball(h,"Nostril",(s*.065,-.374,.332),(.018,.013,.031),"bog",s*.46,14)
        for i in range(3):
            ball(h,"Mark",(s*(.45+.039*i),-.287+.026*i,.33-.055*(i%2)),(.026,.018,.022),"reed",0,12)
    smile=pivot("clerk_Smile",(0,0,.164),h)
    gasp=pivot("clerk_Gasp",(0,0,.164),h)
    for mouth,opened in [(smile,False),(gasp,True)]:
        if opened:
            soft(mouth,"Startled",(0,-.411,-.001),(.215,.04,.117),"coffee",power=.78)
            ball(mouth,"Tongue",(0,-.449,-.062),(.105,.014,.046),"coral")
        for name,col,weight,dz in [("Lip","melon",.053,-.032),("Purse","pitch",.018,.008)]:
            knots=[]
            for k in range(-16,17):
                t=k/16
                drop = (.116 if name=="Purse" else -.101)*max(0.,1-(t/.456)**2)**.5 if opened else 0.
                knots.append((.526*t,-.436+.205*t*t,dz+.023*t+.03*t*t+drop,weight*(1-.61*t**4)))
            thread(mouth,name,knots,col,14)
        for i in range(-7,8):
            t = i/8
            if not opened or abs(t)>.5:
                dash(mouth,.526*t,-.492+.205*t*t,-.043+.023*t+.03*t*t,.007,.014,.006,"reed")
    hat=pivot("Folded paper",(0,.062,.508),h)
    hat.rotation_euler.y=.103
    hat.rotation_euler.z=-.15
    cut(hat,"Paper boat",[(-.324,-.102,.027),(.32,-.102,.028),(.37,-.102,.296),
         (.064,-.102,.26),(-.394,-.102,.339)],"chalk",.292,.009)
    cut(hat,"Tuck",[(-.387,-.116,.328),(-.055,-.116,.251),(-.309,-.116,.053)],"paper",.01,.003)
    block(hat,"Turn-up",(0,-.061,.068),(.685,.251,.142),"paper",.017)
    for z in [.096,.123]:
        block(hat,"Racing stripe",(0,-.192,z),(.673,.014,.016),"red",.006)
    ball(hat,"Pickle",(0,-.123,.202),(.086,.015,.056),"red")
    for i in [-1,0,1]:
        dash(hat,i*.034,-.141,.202,.007,.023,.006,"paper")
    return body


def fur(p,x,y,z,length,col,reverse=False):
    """Cut a zigzag lock of felt with two or three soft tufts."""
    scale = abs(length)
    for k in range(3):
        u = -1 if length<0 else 1
        h = (1 if reverse else -1)
        kx = x+u*scale*(.17 if k==1 else 0.)
        kz = z+h*k*scale*.55
        thread(p,"Fleece",[(kx-u*scale*.45,y,kz,scale*.56),
               (kx+u*.23*scale,y-.02,kz+h*scale*.11,scale*.45),
               (kx+u*.56*scale,y,kz+h*scale*.25,scale*.33),
               (kx+u*.9*scale,y,kz+h*scale*.21,scale*.03)],col,12)


def build_trio():
    root=pivot("Trio",(0,0,0))
    coat=pivot("Coat",(0,0,.25),root)
    profile=[(.07,.795,.455),(.1,.822,.492),(.24,.785,.511),(.73,.683,.476),
             (1.32,.528,.41),(1.77,.635,.422),(1.888,.525,.351),(1.91,.22,.259)]
    pelisse = shell(coat,"Big coat",profile,"cloth",.16,tau-.32)
    for v in pelisse.data.vertices:
        x,y,z=v.co
        v.co.x += .09*sin(z*3.61)
        v.co.z += .069*x
    soft(coat,"Lining",(0,.013,.975),(.604,.392,.908),"lining",power=.74)
    for s in (-1,1):
        boot=pivot("BootL" if s==-1 else "BootR",(.374*s,-.089,.139),root)
        boot.rotation_euler.z=s*.31
        pill(boot,"Sock",(0,0,-.015),(0,.07,.344),.123,"pool")
        soft(boot,"Slipper",(0,-.048,-.066),(.252,.371,.067),"belt",power=.59)
        soft(boot,"Toe",(0,-.092,.029),(.248,.34,.129),"strawberry",power=.68)
        ball(boot,"Toe darn",(s*.041,-.298,.009),(.208,.156,.111),"mustard")
        for i in range(-1,2):
            dash(boot,.09*i,-.416,.059,.013,.037,.013,"coffee")
    # The seam zigzags from left to right between the three snouts.
    thread(coat,"Binding",[(-.31,-.465,.096,.045),(-.21,-.502,.57,.046),
         (.143,-.512,.846,.048),(.034,-.487,1.17,.053),(-.175,-.391,1.688,.046)],"belt")
    for i in range(5):
        dash(coat,-.369+.021*i,-.482,.163+.085*i,.034,-.007,.009,"mustard")
    # Worn-out fabric patch and a big folded-down collar.
    patch=pivot("Mend",(-.523,-.409,.412),coat)
    patch.rotation_euler.y = -.18
    patch.rotation_euler.z = -.52
    block(patch,"Patch",(0,0,0),(.293,.07,.265),"mustard",.029)
    for s in [-1,1]:
        for k in range(-1,2):
            dash(patch,k*.082,-.043,.117*s,.004,.033,.011,"coffee")
        dash(patch,.14*s,-.043,.0,.033,.004,.01,"coffee")
    cut(coat,"Lapel",[(-.567,-.468,1.878),(-.692,-.436,1.617),(-.501,-.446,1.634),
        (-.59,-.417,1.47),(-.04,-.417,1.272),(-.056,-.458,1.676)],"lapel",.12,.038)
    cut(coat,"Lapel",[(.574,-.463,1.886),(.657,-.485,1.601),(.482,-.476,1.642),
        (.625,-.489,1.437),(.134,-.499,.994),(.179,-.467,1.705)],"lapel",.13,.035)
    for i in range(4):
        dash(coat,.253+.088*i,-.52,1.14+i*.081,.019,.018,.011)
    # Crossed lacing through two very large tagua-nut buttons.
    for x,y,z in [(.35,-.518,1.698),(-.164,-.522,.837)]:
        ball(coat,"Horn button",(x,y,z),(.111,.037,.108),"toast")
        ball(coat,"Nut",(x,y-.028,z),(.087,.017,.087),"cheddar")
        for s in [-1,1]:
            dash(coat,x,y-.052,z,.035,.031*s,.012,"pitch")
    tab=pivot("Fold-over",(.038,-.449,.908),coat)
    tab.rotation_euler.y=-.092
    block(tab,"Tie",(0,0,0),(1.18,.084,.124),"belt",.038)
    block(tab,"Buckle",(.252,-.046,0),(.321,.074,.203),"mustard",.03)
    block(tab,"Buckle hole",(.252,-.088,0),(.189,.026,.084),"hem",.011)
    # The pink creature's sleeve slides down. A trailing skein escapes one cuff.
    for s in [-1,1]:
        arm=pivot("Carry" if s<0 else "Wave",(s*.49,0,1.674),coat)
        if s>0:
            arm=pivot("Forward reach",(0,0,0),arm)
            arm.rotation_euler.z=-.61
            arm.rotation_euler.y=.133
        tip=.507 if s<0 else .647
        z=-1.025 if s<0 else -.817
        thread(arm,"Sleeve",[(-.075*s,0,.059,.122),(.092*s,0,-.001,.199),
               (.249*s,0,-.168,.211),(.27*s,-.012,-.396,.188),
               (.37*s,-.072,-.558,.228),(.394*s,-.09,-.63,.176),
               (tip*s,-.15,z,.169)],"cloth",20)
        soft(arm,"Cuff",(tip*s,-.152,z),(.214,.209,.101),"lapel",-s*.4,.7)
        for k in [-1,0,1]:
            dash(arm,tip*s+.097*k,-.36+.023*abs(k),z-.028+.033*k*s,.006,.024,.01)
        if s<0:
            thread(arm,"Unravelled seam",[(-tip,-.174,z,.024),(-.52,-.174,z-.177,.023),
                (-.476,-.185,z-.215,.022),(-.506,-.17,z-.29,.021),(-.617,-.16,z-.34,.02),
                (-.625,-.135,z-.411,.011)],"mustard")
        else:
            soft(arm,"Fist",(.698,-.161,z-.137),(.137,.134,.175),"berry",-.27)
            for i in range(3):
                pill(arm,"Finger",(.638+i*.068,-.241,z-.219),
                     (.602+i*.076,-.27,z-.35+.021*abs(i-1)),.045,"floss")
            ball(arm,"Thumb",(.559,-.23,z-.192),(.073,.079,.111),"berry",.35)
    # A large shaggy almost-human foreman. His eyes do not quite agree.
    c=pivot("Captain",(.084,-.024,2.173),coat)
    c.rotation_euler.y=.15
    soft(c,"Orange fleece",(0,0,.002),(.541,.407,.384),"wool",power=.79,taper=-.16,n=36)
    for s in [-1,1]:
        fur(c,.47*s,-.092,.093,.225*s,"wool")
        fur(c,.424*s,-.244,.019,.163*s,"orange")
        thread(c,"Ears",[(.365*s,.019,.099,.082),(.608*s,0,.157,.117),(.737*s,.036,.277,.069),
               (.711*s,.06,.391,.018)],"orange",16)
    soft(c,"Open jaw",(.039,-.384,-.096),(.317,.084,.159),"pitch",-.084,.83,-.26)
    ball(c,"Lip",(.089,-.457,-.192),(.147,.023,.053),"berry",-.07)
    for x,z in [(-.15,-.052),(-.041,-.029),(.125,-.021)]:
        block(c,"Wrong size tooth",(x,-.469,z),(.106,.058,.128),"chalk",.022,-.17 if x<0 else .162)
    e=pivot("CaptainEyes",(0,-.319,.129),c)
    eye(e,-.192,.002,.015,.194,.19,-.16,.319)
    eye(e,.187,-.024,-.013,.155,.27,.217,.41)
    ball(c,"Snout",(.006,-.497,.041),(.103,.101,.079),"red")
    # A loose stocking cap, complete with raised ribbing and a floppy yarn pom.
    cap=pivot("Fedora",(0,0,.292),c)
    cap.rotation_euler.y = -.32
    thread(cap,"Beanie",[(0,.124,-.023,.432),(-.05,.116,.106,.384),
             (-.16,.076,.209,.292),(-.329,.048,.246,.183),(-.539,.01,.232,.077),
             (-.615,-.009,.14,.052)],"paprika",28)
    soft(cap,"Cuff",(0,0,.044),(.533,.417,.116),"strawberry",power=.79,n=36)
    for i in range(-6,7):
        a=i*.221
        pill(cap,"Rib",(.505*sin(a),-.397*cos(a),-.021),(.505*sin(a),-.397*cos(a),.113),.037,"coral")
    ball(cap,"Pom",(-.641,-.06,.112),(.164,.151,.163),"cheddar")
    for j in range(12):
        a = tau*j/12
        ball(cap,"Yarn",(-.642+.13*cos(a),-.091,.116+.131*sin(a)),(.078,.078,.069),"mustard",a,12)
    # Second puppet pokes out sideways, pink nose and a single bottom tooth.
    p=pivot("Picker",(-.246,-.493,1.261),coat)
    p.rotation_euler.y=-.26
    soft(p,"Wild thing",(0,0,0),(.405,.252,.29),"berry",power=.79,taper=.14)
    fur(p,-.33,-.041,.066,-.168,"berry")
    fur(p,.305,-.059,.074,.126,"floss")
    for k in range(3):
        thread(p,"Tuft",[(-.217+k*.081,.015,.19,.068),(-.276+k*.075,.0,.324,.049),
                         (-.366+k*.12,.009,.36+.062*(k%2),.003)],"floss")
    ep=pivot("PickerEyes",(0,-.231,.086),p)
    eye(ep,-.157,0,.032,.137,-.18,.31,.28)
    eye(ep,.064,-.014,.01,.121,.017,.339,.26)
    soft(p,"Jaw",(-.018,-.24,-.112),(.234,.04,.078),"jam",.04,.67)
    block(p,"Snaggle",(.093,-.285,-.142),(.064,.033,.09),"paper",.014,.22)
    pill(p,"Sniffer",(-.06,-.319,-.018),(.161,-.324,-.019),.056,"mustard")
    # A low, wide lookout hangs from the coat's ragged bottom opening.
    q=pivot("Scout",(.218,-.504,.422),coat)
    q.rotation_euler.y=.143
    soft(q,"Bean",(0,0,0),(.377,.22,.258),"aqua",power=.66,taper=-.12)
    for s in [-1,1]:
        fur(q,.314*s,-.022,.082,s*.122,"pool")
        thread(q,"Feeler",[(s*.222,0,.123,.049),(s*.293,0,.263,.028),(s*.318,0,.3,.019)],"aqua")
        ball(q,"Bulb",(s*.318,0,.305),(.056,.054,.069),"pool",.1*s)
    e=pivot("ScoutEyes",(0,-.186,.06),q)
    eye(e,.019,0,.0,.176,-.221,.013,.48)
    ball(q,"Murmur",(-.093,-.221,-.142),(.056,.024,.041),"pitch")
    for i in range(3):
        ball(q,"Grab",(.2+.064*i,-.156,-.166),(.044,.065,.074),"pool",.152,14)
    return root
