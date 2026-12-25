"""The proprietor of the corner market. Distances are in Blender metres."""
from math import sin, cos, tau
from parts import pivot, ball, pill, block, palette
from superette import bean, stroke, mesh


def daisy(p, x, y, z, size, petals, heart):
    for i in range(7):
        a = tau * i/7 + .18
        ball(p, "Petal", (x + size*.55*sin(a), y, z + size*.55*cos(a)),
             (size*.28, size*.24, size*.49), petals, a, 18 if size > .1 else 12)
        if size > .1:
            stroke(p, "Petal fold", "ivory", [
                (x+size*r*sin(a), y-size*d, z+size*r*cos(a), w)
                for r, d, w in [(.465,.235,.002),(.706,.23,.006),(.907,.164,.001)]], 2)
    ball(p, "Pollen", (x, y-size*.19, z), (size*.41, size*.24, size*.41), heart, seg=24)
    ball(p, "Gleam", (x-size*.12, y-size*.41, z+size*.13),
         (size*.081, size*.037, size*.089), "ivory", seg=10)


def hair(p):
    # Deep sweep across the forehead with a tucked end behind the ear.
    ball(p, "Curl base", (0,.112,.455), (.493,.39,.407), "roast", seg=32)
    ball(p, "Volume", (-.071,.045,.64), (.47,.37,.282), "roast", seg=36)
    for s in [-1,1]:
        stroke(p, "Back wave", "roast", [
            (s*.121,.22,.711,.162), (s*.325,.206,.523,.201),
            (s*.391,.187,.31,.145), (s*.338,.194,.167,.123),
            (s*.191,.248,.127,.063)])
        stroke(p, "Temples", "chestnut", [
            (s*.316,.027,.653,.166), (s*.435,-.044,.508,.125),
            (s*.417,-.09,.352,.061), (s*.414,-.094,.272,.006)])
    # The bun and flower sit on the side nearest the checkout camera.
    ball(p, "Cinnamon bun", (-.407,.154,.735), (.255,.218,.227), "roast", seg=32)
    curl = []
    for i in range(20):
        a = .24 + i*.45
        r = .239 - i*.011
        curl.append((-.399+cos(a)*r, .11-i*.008, .735+sin(a)*r, .078-i*.0019))
    stroke(p, "Rolled plait", "chestnut", curl, 3)
    stroke(p, "Swept fringe", "chestnut", [
        (-.455,.066,.553,.102), (-.36,-.133,.644,.197), (-.188,-.207,.708,.174),
        (.038,-.236,.712,.152), (.217,-.203,.658,.115), (.332,-.123,.562,.031)], 6)
    stroke(p, "Parting", "chestnut", [
        (.187,-.162,.662,.099), (.324,-.14,.642,.132),
        (.419,-.108,.543,.128), (.462,-.048,.377,.054)], 6)
    stroke(p, "Swoop", "chestnut", [
        (.187,-.222,.668,.081), (.067,-.247,.652,.097), (-.122,-.282,.637,.094),
        (-.299,-.241,.588,.083), (-.382,-.163,.457,.066), (-.369,-.188,.38,.026),
        (-.334,-.205,.381,.002)], 6)
    stroke(p, "Wave glint", "caramel", [
        (-.345,-.329,.639,.003), (-.261,-.373,.675,.017), (-.131,-.393,.708,.021),
        (-.031,-.392,.735,.003)], 6)
    pill(p, "Wave glint", (.003,-.39,.739), (.06,-.388,.746), .013, "caramel")
    stroke(p, "Wave glint", "caramel", [
        (.302,-.277,.642,.002), (.354,-.272,.606,.015), (.405,-.236,.537,.001)])
    # Trace the roll of the fringe with tapered highlights and a lowlight
    # separating the second lock. These turn with the head during inspection.
    stroke(p, "Part shadow", "roast", [
        (-.35,-.309,.544,.002), (-.285,-.349,.603,.009), (-.19,-.364,.625,.012),
        (-.06,-.369,.637,.009), (.085,-.373,.675,.006), (.174,-.352,.711,.001)], 6)
    stroke(p, "Crown ribbon", "caramel", [
        (-.355,-.36,.717,.002), (-.25,-.345,.787,.011), (-.116,-.341,.825,.014),
        (.018,-.346,.816,.009), (.126,-.349,.768,.002)], 6)
    stroke(p, "Twist ribbon", "caramel", [
        (-.592,-.001,.769,.002), (-.544,.003,.847,.012),
        (-.452,-.001,.89,.009), (-.401,-.014,.878,.001)], 5)
    for x, z, a in [(-.548,.706,-.53),(-.53,.506,.88)]:
        ball(p, "Barrette leaf", (x,-.248,z), (.052,.032,.109), "vine", a, 16)
    daisy(p,-.459,-.316,.598,.138,"sun","orange")


def spectacles(p):
    for s in [-1, 1]:
        rim = []
        for i in range(33):
            a = tau*i/32
            x = .184 + .133*sin(a)
            rim.append((s*x, -.472+.55*x*x, .209+.064*cos(a)+.081*(x-.184),
                        .0145+.003*cos(a)))
        stroke(p, "Half-moon rim", "berry", rim, 2)
        pill(p, "Temple", (s*.309,-.415,.232), (s*.443,-.096,.332), .012,"berry")
        ball(p, "Hinge", (s*.313,-.433,.235), (.019,.011,.02), "sun", seg=12)
        stroke(p, "Enamel glint", "melon", [
            (s*.081,-.482,.243,.002), (s*.109,-.483,.256,.005),
            (s*.164,-.475,.262,.001)])
        # Painted lens reflections follow the curvature of the half-moon
        # frames. Leave the centre clear at both ends of the head turn.
        for x, w, h in ((.227, .009, .037), (.26, .004, .025)):
            stroke(p, "Lens glint", "ivory", [
                (s*x+t*.017, -.474+.55*(s*x+t*.017)**2, .213+t*h,
                 w*(1-.8*abs(t))) for t in (-1.,-.55,.55,1.)], 2)
        stroke(p, "Gilt edge", "sun", [
            (s*x, y-.011, z, .004) for x,y,z in
            [(.081,-.468,.16),(.121,-.464,.148),(.192,-.452,.145),(.247,-.438,.158)]])
    stroke(p, "Bridge", "berry", [
        (-.059,-.468,.224,.012), (0,-.487,.257,.014), (.059,-.468,.224,.012)])


def face(p):
    cheeks = bean(p,"Cheeks",(0,0,.313),(.457,.386,.393),"peach",.89,.097)
    cheeks.modifiers.new("Soft jawline", "SUBSURF").levels = 1
    hair(p)
    eyes = pivot("clerk_Eyes", (0,-.38,.371), p)
    brows = pivot("clerk_Brows", (0,-.38,.469), p)
    for s in [-1,1]:
        ball(p, "Ear", (s*.443,-.055,.25), (.079,.078,.105), "peach")
        ball(p, "Concha", (s*.464,-.118,.253), (.035,.017,.054), "melon", seg=12)
        ball(p, "Gold stud", (s*.453,-.13,.187), (.036,.025,.036), "orange", seg=16)
        ball(p, "Gold drop", (s*.453,-.139,.138), (.032,.029,.043), "sun", seg=16)
        ball(p, "Light", (s*.453-.009,-.165,.148), (.009,.006,.012),"ivory", seg=10)
        blush = ball(p, "Rouge", (s*.311,-.301,.22), (.084,.019,.049),"melon")
        blush.rotation_euler.z = s*.59
        for j in range(2):
            x = .303 + j*.036
            pill(p, "Laugh line", (s*x,-.315+j*.036,.157),
                 (s*(x+.029),-.285+j*.033,.181),.005,"cinnamon")
        rise = .017 if s == 1 else -.002
        stroke(brows, "Brow", "roast", [
            (s*.076,-.003,.005+rise,.008), (s*.152,.015,.031+rise,.022),
            (s*.206,.032,.034+rise,.018), (s*.287,.072,.007+rise,.002)])
        eye = ball(eyes, "Eye white", (s*.17,.025,0), (.108,.041,.074), "ivory", seg=32)
        # The inspection camera looks down over the lid. Tuck its upper
        # hemisphere under the lashes so the sclera ends at the lash line.
        for vertex in eye.data.vertices:
            if vertex.co.z > 0:
                vertex.co.z *= .685-.35*vertex.co.y
        eye.data.update()
        eye.rotation_euler.z = s*.35
        x = s*.162-.012
        ball(eyes, "Iris", (x,-.016,-.001), (.054,.023,.067), "roast", seg=32)
        ball(eyes, "Amber crescent", (x,-.031,-.028), (.042,.009,.03), "caramel", seg=20)
        ball(eyes, "Pupil", (x,-.031,.008), (.043,.014,.049), "lash", seg=28)
        ball(eyes, "Light", (x-.012,-.044,.025), (.017,.007,.017), "ivory", seg=12)
        ball(eyes, "Light", (x+.021,-.042,-.024), (.008,.004,.008), "sun", seg=10)
        stroke(eyes, "Liner", "lash", [
            (s*.063,-.006,.012,.004), (s*.114,-.016,.053,.012),
            (s*.176,-.017,.067,.016), (s*.245,.005,.049,.018),
            (s*.285,.022,.06,.002)])
        pill(eyes, "Lash", (s*.244,.007,.037), (s*.287,.03,.028), .009, "lash")
        stroke(eyes, "Outer lash", "lash", [
            (s*.23,-.002,.055,.008), (s*.251,-.001,.067,.007),
            (s*.267,.001,.084,.001)])
    ball(p,"Nose",(0,-.394,.233),(.076,.084,.065),"melon")
    ball(p,"Nose glint",(-.021,-.475,.237),(.014,.005,.008),"peach",seg=12)
    ball(p,"Beauty mark",(-.204,-.298,.076),(.013,.012,.013),"roast",seg=12)
    spectacles(p)
    smile = pivot("clerk_Smile",(0,-.33,.077),p)
    gasp = pivot("clerk_Gasp",(0,-.347,.093),p)
    ball(smile,"Bottom lip",(0,-.006,-.013),(.064,.015,.023),"lipstick")
    for s in (-1,1):
        ball(smile,"Cupid's bow",(s*.031,-.008,.008),(.042,.021,.019),"lipstick", s*.085)
    stroke(smile,"Smile","lash",[
        (-.107,-.007,.024,.004),(-.075,-.022,.005,.009),
        (0,-.032,-.006,.009),(.075,-.022,.004,.008),(.107,-.004,.024,.003)])
    ball(gasp,"Lipstick",(0,.003,0),(.072,.027,.067),"lipstick")
    ball(gasp,"Surprise",(0,-.017,.005),(.048,.017,.05),"lash")
    ball(gasp,"Tongue",(0,-.031,-.019),(.032,.009,.018),"melon")


def apron(p):
    # Shape the bib and skirt as a single piece following the waist.
    rows = [(.412,.439,.355,1.38),(.465,.437,.361,1.38),(.638,.427,.372,1.34),
            (.803,.401,.363,1.26),(.878,.373,.355,1.18),(.923,.359,.341,.92),
            (1.03,.351,.339,.75),(1.147,.336,.294,.741)]
    vs, fs = [], []
    n = 40
    for j, (z, x, y, spread) in enumerate(rows):
        for i in range(n+1):
            a = (i*2/n - 1)*spread
            vs.append((x*sin(a), -.022-y*cos(a), z))
            if i and j:
                k = j*(n+1)+i
                fs.append((k-n-2, k-n-1, k, k-1))
    obj = mesh(p,"Tomato apron",vs,fs,"tomato")
    obj.modifiers.new('Lining','SOLIDIFY').thickness = .012
    for j in [0,1,4,7]:
        stroke(p,"Piping","ivory" if j != 4 else "berry",
               [(x,y-.005,z,.009 if j != 4 else .024) for x,y,z in vs[j*(n+1):(j+1)*(n+1)]],1)
    for i in [0,n]:
        stroke(p,"Bound seam","ivory",[(x,y,z,.009) for x,y,z in vs[i::n+1]])
    for s in (-1,1):
        stroke(p, "Waist tie", "berry", [
            (s*.341,-.181,.879,.024), (s*.366,.068,.878,.026),
            (s*.258,.281,.875,.026), (s*.041,.369,.871,.026)])
        bean(p,"Loop",(s*.083,.388,.892),(.092,.04,.05),"tomato",.81,0,-s*.32)
        pill(p,"Ribbon",(s*.025,.388,.865),(s*.099,.39,.712),.035,"tomato")
    ball(p,"Knot",(0,.398,.87),(.055,.048,.054),"berry",seg=12)
    block(p,"Pocket",(0,-.383,.645),(.397,.053,.203),"berry",.026)
    block(p,"Edge",(0,-.409,.735),(.401,.019,.019),"ivory",.009)
    daisy(p,0,-.413,.64,.069,"ivory","sun")
    block(p,"Name tag",(-.108,-.369,1.027),(.201,.034,.087),"ivory",.016,-.082)
    ball(p,"Logo",(-.161,-.391,1.023),(.024,.009,.024),"vine",seg=12)
    block(p,"Signature",(-.075,-.389,1.029),(.081,.009,.021),"lash",.004,-.082)


def clothes(p):
    ball(p,"Neck",(0,0,1.238),(.164,.167,.172),"peach")
    bean(p,"Blouse",(0,.036,1.003),(.372,.329,.282),"jadecloth",.8)
    bean(p,"Trousers",(0,.042,.659),(.396,.338,.292),"plum",.74)
    apron(p)
    # A small enamel cherry pin fastens the two halves of the collar.
    for s in (-1,1):
        stroke(p,"Cherry stem","vine",[
            (s*.031,-.307,1.187,.006), (s*.019,-.305,1.211,.006),
            (0,-.304,1.227,.005)])
        ball(p,"Cherry",(s*.03,-.307,1.176),(.031,.022,.031),"tomato",seg=16)
        ball(p,"Glaze",(s*.03-.008,-.327,1.185),(.008,.004,.008),"ivory",seg=10)
    ball(p,"Cherry leaf",(.028,-.306,1.229),(.032,.01,.014),"vine",-.31,seg=14)
    for s, side in [(-1,"Left"),(1,"Right")]:
        bean(p, "Collar", (s*.097,-.205,1.209), (.103,.085,.079),"mintcloth",.72,0,-s*.42)
        stroke(p, "Collar piping", "ivory", [
            (s*.048,-.283,1.175,.005), (s*.088,-.287,1.174,.007),
            (s*.138,-.282,1.18,.007), (s*.16,-.28,1.197,.007),
            (s*.164,-.279,1.221,.004)])
        stroke(p,"Strap","tomato",[
            (s*.205,-.258,1.117,.044),(s*.249,-.184,1.217,.045),
            (s*.245,.029,1.245,.046),(s*.194,.289,1.146,.043),
            (s*.081,.366,.889,.041)])
        ball(p,"Snap",(s*.203,-.303,1.134),(.029,.017,.029),"sun",seg=12)
        arm = pivot("clerk_Arm"+side,(.333*s,0,1.105),p)
        stroke(arm,"Blouse sleeve","jadecloth",[
            (-.091*s,.036,.011,.099),(.029*s,0,.015,.134),
            (.153*s,-.002,-.152,.162),(.181*s,-.035,-.261,.133)])
        bean(arm,"Rolled cuff",(.181*s,-.035,-.268),(.151,.16,.064),"mintcloth",.68,0,s*.077)
        pill(arm,"Forearm",(.176*s,-.036,-.289),(.124*s,-.145,-.504),.097,"peach")
        bean(arm,"Hand",(.121*s,-.152,-.542),(.11,.102,.128),"peach",.81)
        ball(arm,"Thumb",(.059*s,-.23,-.498),(.053,.042,.075),"peach",s*.35)
        leg = pivot("clerk_Leg"+side,(s*.182,0,.506),p)
        bean(leg,"Slacks",(0,0,-.146),(.166,.162,.211),"plum",.69)
        ball(leg,"Sock",(0,-.022,-.317),(.111,.142,.098),"ivory")
        block(leg,"Sole",(0,-.064,-.47),(.299,.466,.069),"ivory",.031)
        bean(leg,"Trainer",(0,-.063,-.393),(.152,.228,.094),"vine",.68)
        for j in range(2):
            block(leg,"Laces",(0,-.159-j*.066,-.301-.01*j),(.13,.031,.022),"ivory",.01)


def build_clerk():
    palette(dict(peach="ffc193", melon="fb816d", cinnamon="c85a41", lipstick="e64459",
                 lash="29152b", roast="512339", chestnut="723339", caramel="bb6051",
                 ivory="fff5dc", sun="ffde4c", orange="f68f21", jadecloth="4dcaac",
                 mintcloth="b6f3cf", vine="238476", tomato="ee3c3e", berry="a31240",
                 plum="312b4a"))
    body = pivot("clerk_Body",(0,0,0))
    clothes(body)
    head = pivot("clerk_Head",(0,0,1.325),body)
    face(head)
    return body
