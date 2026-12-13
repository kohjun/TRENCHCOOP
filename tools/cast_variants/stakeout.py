"""Stakeout • a sleepless clerk and three detectives trying to look ordinary."""
from math import cos, sin, tau, copysign
import bpy
from parts import pivot, ball, block, pill, finish, palette

palette(dict(
    nib='201731', dusk='382448', blueblack='273055', comb='525382', slate='415589',
    wool='fff5d6', fold='b4ced8', bone='fffce6', tan='f59262', melon='ffb776',
    terracotta='bb5344', mauve='8d4d60', bruise='be6364', lipshade='722949',
    red='ea213c', flame='ff512b', coal='241732', land='ffb932',
    cloth='344576', lapel='577cbc', belt='20203a', hem='26284d', honey='ffbd37',
    lime='c3f23e', leaf='579735', sour='fff446', violet='723390', pool='22e1dc',
    aquifer='145383', salmon='ff5148', mustard='ffb628', ice='9bf5ff',
))


def mesh(p, label, verts, faces, mat, smooth=True):
    data = bpy.data.meshes.new(label)
    data.from_pydata(verts, [], faces)
    ob = bpy.data.objects.new(label, data)
    bpy.context.scene.collection.objects.link(ob)
    return finish(ob,label,mat,p,smooth)


def form(p,label,mat,rows,exp=.69,n=24):
    """Stack shaped sections (height, centre x, centre y, half width, half depth)."""
    v,f=[],[]
    sp=lambda a: copysign(abs(a)**exp,a)
    for z,x,y,rx,ry in rows:
        start=len(v)
        for i in range(n):
            t=tau*i/n
            v.append((x+rx*sp(sin(t)),y-ry*sp(cos(t)),z))
            if start:
                a,b=start+i,start+(i+1)%n
                f.append((a-n,b-n,b,a))
    f.extend([tuple(reversed(range(n))),tuple(range(len(v)-n,len(v)))])
    return mesh(p,label,v,f,mat)


def cut(p,label,mat,y,coords,d=.02,r=.004):
    pts=list(coords)
    if sum(x*v-z*u for (x,z),(u,v) in zip(pts,pts[1:]+pts[:1]))<0:
        pts.reverse()
    n=len(pts)
    v=[(x,t,z) for t in (y,y+d) for x,z in pts]
    f=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    for i in range(n):
        j=(i+1)%n
        f.append((i,i+n,j+n,j))
    ob=mesh(p,label,v,f,mat,False)
    if r:
        mod=ob.modifiers.new('Rolled edge','BEVEL')
        mod.width,mod.segments,mod.harden_normals=r,3,True
        ob.modifiers.new('Hard shadows','WEIGHTED_NORMAL')
    return ob


def build_clerk():
    p=pivot('clerk_Body',(0,0,0))
    # Dropped shoulders, balloon shirt, trousers with a pressed crease.
    form(p,'Shirt','wool',[(.685,.042,0,.145,.121),(.72,.038,0,.206,.151),(.765,.018,.008,.202,.156),
        (.795,.031,0,.193,.15),(1.02,-.028,.015,.184,.141),(1.17,-.043,.021,.252,.165),
        (1.235,-.048,.027,.222,.14),(1.285,-.074,.011,.081,.081)])
    form(p,'Neck','tan',[(1.18,-.066,0,.076,.071),(1.27,-.068,0,.071,.075),(1.53,-.025,-.056,.092,.088)])
    form(p,'Trousers','blueblack',[(.56,.02,.025,.164,.12),(.61,.024,0,.185,.142),(.735,.04,0,.177,.13)])
    block(p,'Belt',(.039,0,.686),(.389,.316,.064),'nib',.03)
    block(p,'Buckle',(.03,-.164,.685),(.119,.031,.063),'land',.008)
    block(p,'Buckle hole',(.03,-.184,.685),(.08,.012,.032),'nib',.003)
    for s,side in [(-1,'Left'),(1,'Right')]:
        leg=pivot('clerk_Leg'+side,(.032+s*.095,.003,.65),p)
        a=.074*s
        form(leg,'Twill','blueblack',[(-.562,a,0,.081,.091),(-.537,a,0,.085,.088),
            (-.509,a+.017*s,.02,.072,.079),(-.496,a,0,.081,.083),(-.292,.018*s,-.018,.057,.075),
            (-.087,0,0,.089,.115),(.026,0,0,.093,.128)])
        cut(leg,'Crease','slate',-.102,[(a,-.49),(.016*s,-.205),(.031*s,-.255)],.016,.001)
        shoe=pivot('Loafer',(a,0,-.65),leg)
        shoe.rotation_euler.z=s*.42
        block(shoe,'Leather sole',(0,-.056,.018),(.194,.357,.035),'nib',.015)
        form(shoe,'Work shoe','dusk',[(.026,0,-.056,.098,.176),(.066,0,-.059,.098,.173),
            (.079,0,-.072,.094,.158),(.109,0,-.009,.076,.089),(.138,0,0,.068,.075)])
        block(shoe,'Band',(0,-.104,.092),(.171,.029,.014),'comb',.006)
        cut(p,'Collar','fold',-.163,[(-.067,1.192),(-.103+s*.099,1.111),(-.059+s*.135,1.218),
            (-.07+s*.088,1.298)],.12,.007)
        arm=pivot('clerk_Arm'+side,(-.044+.245*s,0,1.17),p)
        form(arm,'Shirtsleeve','wool',[(-.268,.081*s,0,.073,.079),(-.189,.08*s,.01,.079,.081),
            (-.093,.048*s,.017,.067,.076),(.019,0,0,.071,.088),(.067,-.033*s,.014,.039,.041)])
        block(arm,'Turn-up',(.078*s,-.012,-.248),(.169,.193,.077),'fold',.018,-s*.13)
        pill(arm,'Arm',(.077*s,0,-.257),(.104*s,-.035,-.501),.049,'melon')
        if s<0:
            block(arm,'Watch',(.104*s,-.032,-.46),(.107,.116,.047),'nib',.018)
            block(arm,'LCD',(.104*s,-.095,-.46),(.066,.019,.037),'ice',.006)
        block(arm,'Palm',(.1*s,-.044,-.54),(.111,.105,.129),'melon',.038,.13*s)
        pill(arm,'Thumb',(.077*s,-.069,-.501),(.042*s,-.089,-.56),.023,'tan')
        for j in range(3):
            x=s*(.069+.032*j)
            pill(arm,'Finger',(x,-.056,-.565),(x-.006*s,-.071,-.63+.013*abs(j-1)),.019,'melon')
    cut(p,'Loose necktie','red',-.188,[(-.065,1.128),(-.118,.863),(-.08,.782),(-.022,.838),(-.035,1.118)],.036,.005)
    cut(p,'Bent knot','flame',-.202,[(-.113,1.194),(-.013,1.169),(-.039,1.09),(-.085,1.099)],.049,.008)
    cut(p,'Diagonal','wool',-.194,[(-.097,.967),(-.031,.935),(-.029,.906),(-.103,.937)],.012,.001)
    badge=pivot('Badge',(.092,-.162,1.049),p)
    badge.rotation_euler.y=-.11
    block(badge,'ID',(0,0,0),(.147,.03,.076),'blueblack',.009)
    block(badge,'Photo',(-.043,-.018,0),(.042,.01,.052),'land',.004)
    for i in range(2):
        block(badge,'Text',(.021,-.018,.009-i*.019),(.071-i*.019,.012,.008),'bone',.002)
    head=pivot('clerk_Head',(-.06,-.052,1.325),p)
    # Chiselled lantern jaw, wide brow and asymmetrical brushed-back hair.
    form(head,'Jaw','melon',[(.025,.062,-.098,.078,.113),(.062,.051,-.102,.139,.143),
        (.173,.006,-.036,.172,.2),(.284,.001,-.012,.247,.231),(.405,0,0,.263,.235),
        (.575,-.018,0,.254,.216),(.675,-.017,.02,.202,.181),(.719,-.026,.03,.14,.144)])
    form(head,'Hair','nib',[(.226,0,.143,.195,.104),(.448,-.006,.134,.282,.19),
        (.618,-.031,.069,.296,.226),(.733,-.04,.053,.245,.216),(.766,-.067,.015,.184,.113)])
    brows=pivot('clerk_Brows',(0,-.248,.469),head)
    eyes=pivot('clerk_Eyes',(0,-.246,.363),head)
    for s in [-1,1]:
        x=.119*s
        ball(head,'Ear',(s*.253,.008,.311),(.076,.055,.103),'tan',s*.42)
        ball(head,'Inner ear',(s*.274,-.045,.314),(.032,.009,.061),'bruise',s*.43)
        cut(head,'Sideburn','nib',-.119,[(s*.188,.533),(s*.239,.298),(s*.268,.404),
            (s*.337,.365),(s*.298,.456),(s*.405,.482),(s*.26,.599)],.213,.008)
        ball(head,'Insomnia',(x,-.202,.333),(.107,.045,.077),'bruise',-.09*s)
        cut(head,'Crease','lipshade',-.239,[(s*.089,.252),(s*.167,.265),(s*.19,.293),(s*.171,.276)],.016,.001)
        lid=pivot('Lid',(x,0,.006*s),eyes)
        lid.rotation_euler.y=-.084
        ball(lid,'Liner',(0,.009,-.003),(.103,.037,.068),'nib')
        ball(lid,'Tired',(0,0,0),(.097,.033,.061),'bone')
        ball(lid,'Suspicion',(.023,-.034,-.006),(.023,.013,.031),'nib')
        cut(lid,'Eyelid','tan',-.055,[(-.106,.005),(.105,.005),(.084,.052),(.025,.077),(-.062,.067)],.062,.006)
        cut(lid,'Lash','nib',-.063,[(-.115,.014),(.119,.01),(.078,-.007),(-.09,-.004)],.014,.002)
        rise=.029 if s>0 else 0
        cut(brows,'Brow','nib',-.052,[(s*.025,-.017),(s*.031,.023),(s*.155,.005+rise),
            (s*.235,-.033+rise),(s*.132,-.024+rise)],.072,.005)
    form(head,'Long nose','tan',[(.216,.03,-.27,.045,.035),(.24,.041,-.323,.066,.112),
         (.263,.021,-.315,.061,.093),(.416,0,-.241,.029,.037)],.71,14)
    ball(head,'Nostril',(.008,-.351,.229),(.022,.03,.009),'lipshade')
    cut(head,'Quiff','nib',-.246,[(-.316,.495),(-.419,.583),(-.266,.606),(-.425,.746),
        (-.222,.728),(-.329,.89),(.042,.786),(.246,.703),(.338,.624),(.283,.537),
        (.197,.583),(.046,.534),(.065,.618),(-.108,.526),(-.094,.61),(-.239,.514)],.384,.016)
    cut(head,'Pomade','comb',-.254,[(-.274,.759),(.047,.723),(.18,.664),(-.094,.702),
        (-.062,.68),(-.222,.715),(-.15,.715)],.016,.003)
    smile=pivot('clerk_Smile',(0,-.248,.143),head)
    cut(smile,'Scoff','nib',-.017,[(-.107,.021),(-.037,.006),(.108,.014),(.124,-.015),(.086,-.006),(-.04,-.013)],.032,.003)
    cut(smile,'Lower lip','terracotta',-.009,[(-.01,-.041),(.076,-.046),(.013,-.059)],.019,.002)
    gasp=pivot('clerk_Gasp',(0,-.246,.14),head)
    ball(gasp,'Gasp',(.016,-.019,0),(.065,.031,.068),'nib')
    ball(gasp,'Tongue',(.012,-.045,-.032),(.038,.011,.015),'red')
    for j in range(4):
        pill(head,'Stubble',(.055+.026*j,-.235,.058),(.062+.024*j,-.245,.082),.005,'mauve')
    return p


def build_trio():
    root=pivot('Trio',(0,0,0))
    coat=pivot('Coat',(0,0,0),root)
    # The whole disguise lists to port. High shoulders and sharply pinched waist.
    form(coat,'Sleuth','cloth',[(.315,.078,.03,.556,.372),(.37,.072,.026,.547,.371),
        (1.16,.005,0,.318,.269),(1.362,-.048,0,.314,.28),(1.768,-.124,0,.501,.352),
        (1.998,-.146,0,.559,.343),(2.084,-.127,0,.473,.33),(2.16,-.107,0,.193,.206)])
    for s in [-1,1]:
        shoe=pivot('BootL' if s<0 else 'BootR',(.08+s*.261,0,0),root)
        shoe.rotation_euler.z=s*.631
        pill(shoe,'Trouser',(0,0,.109),(0,0,.493),.103,'belt')
        block(shoe,'Sole',(0,-.118,.037),(.266,.604,.061),'belt',.024)
        form(shoe,'Brogue','blueblack',[(.054,0,-.12,.135,.291),(.107,0,-.129,.136,.316),
             (.142,0,-.102,.121,.209),(.219,0,.011,.11,.139)])
        block(shoe,'Spat',(0,-.076,.191),(.229,.147,.067),'wool',.03)
        cut(coat,'Collar','lapel',-.286,[(-.097,1.891),(-.12+s*.656,2.328),(-.104+s*.524,1.971)],
            .47,.023)
        cut(coat,'Lapel','lapel',-.407,[(-.127,1.262),(-.141+s*.483,1.94),(-.14+s*.31,1.967),
            (-.14+s*.46,2.129),(-.112+s*.209,2.116)],.106,.015)
    cut(coat,'Shirtfront','wool',-.381,[(-.301,2.119),(.061,2.127),(-.101,1.528)],.158,.022)
    cut(coat,'Tie','red',-.445,[(-.198,2.014),(-.103,2.012),(-.052,1.633),
        (-.138,1.465),(-.222,1.613)],.07,.012)
    cut(coat,'Knot','flame',-.46,[(-.25,2.092),(-.036,2.085),(-.108,1.955),(-.179,1.973)],.083,.015)
    cut(coat,'Front vent','hem',-.375,[(-.073,1.26),(.316,.318),(.038,.318)],.11,.009)
    block(coat,'Belt',(-.012,0,1.206),(.72,.615,.161),'belt',.055,-.053)
    block(coat,'Frame',(-.053,-.327,1.207),(.245,.084,.158),'honey',.022,-.053)
    block(coat,'Leather',(-.054,-.373,1.207),(.173,.017,.098),'belt',.008,-.053)
    block(coat,'Tongue',(.022,-.391,1.222),(.086,.023,.026),'honey',.007)
    for i in [0,1]:
        ball(coat,'Stud',(.119+i*.035,-.362,1.456+i*.218),(.035,.02,.035),'honey')
    arm=pivot('Wave',(.319,0,1.973),coat)
    form(arm,'Long sleeve','hem',[(-1.063,.059,0,.142,.153),(-.72,.21,.04,.13,.151),
        (-.566,.242,.033,.146,.166),(-.49,.202,.016,.143,.141),(-.035,.092,0,.135,.15),
        (.027,.013,0,.109,.156)])
    block(arm,'Cuff',(.08,-.034,-.986),(.279,.298,.128),'lapel',.029,.41)
    block(coat,'Pocket',(.348,-.141,.821),(.408,.212,.125),'belt',.027,.45)
    carry=pivot('Carry',(-.619,0,1.936),coat)
    pill(carry,'Elbow',(-.009,0,.005),(-.336,-.027,-.569),.129,'hem')
    pill(carry,'Sleeve',(-.346,-.041,-.532),(-.21,-.318,-.21),.15,'cloth')
    block(carry,'Cuff',(-.193,-.321,-.189),(.295,.284,.124),'lapel',.027,.56)
    # Held upside down. The spy is peering around it, not reading.
    paper=pivot('Paper',(-.138,-.476,.024),carry)
    paper.rotation_euler.y=-.281
    block(paper,'Gazette',(0,0,0),(.53,.086,.766),'wool',.022)
    block(paper,'Fold',(0,-.038,0),(.014,.022,.745),'fold',.006)
    for j in range(4):
        block(paper,'Column',(-.126,-.047,.24-j*.055),(.19-.054*(j%2),.018,.019),'blueblack',.006)
    block(paper,'Photo',(.125,-.04,.147),(.173,.031,.244),'slate',.01)
    ball(paper,'Moon',(.132,-.067,.143),(.064,.019,.064),'land')
    block(paper,'Headline',(0,-.042,-.142),(.437,.021,.057),'nib',.006)
    block(paper,'Banner',(0,-.044,-.24),(.443,.024,.042),'flame',.006)
    for j in range(3):
        pill(paper,'Finger',(-.278,-.042,-.115+j*.071),(-.149,-.083,-.101+j*.071),.036,'pool')

    c=pivot('Captain',(-.119,-.08,2.534),coat)
    form(c,'Green bean','lime',[(-.447,.007,0,.112,.136),(-.306,-.043,-.066,.168,.167),
        (-.237,-.045,-.059,.238,.208),(.065,.011,0,.327,.27),(.279,.043,.035,.354,.252),
        (.336,.043,.027,.245,.202)])
    eyes=pivot('CaptainEyes',(0,-.369,.043),c)
    for s in [-1,1]:
        cut(c,'Point','leaf',-.039,[(s*.203,-.116),(s*.551,.14),(s*.341,-.1)],.14,.021)
        x=.163*s
        block(c,'Frame',(x,-.299,.041),(.337,.116,.248),'nib',.053,-s*.17)
        block(c,'Lens',(x,-.348,.043),(.277,.032,.179),'ice',.015,-s*.17)
        ball(eyes,'Sclera',(x,0,0),(.101,.016,.067),'bone')
        ball(eyes,'Iris',(x-.031,-.016,0),(.031,.009,.055),'nib')
        cut(c,'Eyebrow','nib',-.39,[(s*.034,.135),(s*.065,.197),(s*.31,.216),(s*.264,.18)],.073,.005)
        cut(c,'False moustache','nib',-.411,[(0,-.066),(s*.127,-.093),(s*.251,-.189),
             (s*.28,-.217),(s*.162,-.187),(s*.18,-.222),(s*.043,-.18),(0,-.137)],.142,.009)
    form(c,'Rubber nose','flame',[(-.139,.028,-.43,.063,.094),(-.097,.036,-.432,.094,.149),
         (-.066,.022,-.431,.083,.117),(.096,0,-.322,.042,.074)],.77)
    fed=pivot('Fedora',(0,.018,.292),c)
    fed.rotation_euler.y=.114
    ball(fed,'Brim',(0,-.045,0),(.632,.469,.062),'cloth',seg=44)
    form(fed,'Crown','cloth',[(.021,0,0,.391,.33),(.317,.071,-.01,.339,.287),(.413,.085,0,.29,.234),
         (.427,.086,0,.214,.192),(.37,.071,0,.081,.084)])
    form(fed,'Ribbon','red',[(.061,.011,0,.404,.343),(.143,.026,0,.386,.33)])
    cut(fed,'Feather','honey',-.123,[(.299,.093),(.455,.431),(.653,.563),(.608,.385),(.532,.331),
        (.586,.334),(.505,.24)],.055,.012)

    # Two stowaways in diagonal seams, looking in opposite directions.
    pick=pivot('Picker',(.452,-.33,1.549),coat)
    pick.rotation_euler.y=.35
    ball(pick,'Hole',(-.046,.044,0),(.329,.138,.245),'belt')
    ball(pick,'Sea slug',(0,0,.013),(.287,.193,.185),'pool')
    pe=pivot('PickerEyes',(0,-.184,.143),pick)
    for j in [-1,1]:
        pill(pick,'Stalk',(.102*j,-.061,.039),(.143*j,-.13,.143),.072,'pool')
        ball(pe,'White',(.139*j,0,0),(.109,.084,.124),'bone')
        ball(pe,'Watch',(.139*j+.036,-.082,0),(.039,.021,.072),'nib')
        ball(pick,'Knuckle',(.16*j,-.164,-.106),(.075,.067,.073),'pool')
    ball(pick,'Gulp',(.046,-.196,-.037),(.04,.023,.04),'aquifer')
    scout=pivot('Scout',(-.336,-.355,.712),coat)
    scout.rotation_euler.y=-.38
    ball(scout,'Opening',(.055,.032,-.04),(.352,.152,.234),'belt')
    form(scout,'Wedge','mustard',[(-.204,0,0,.155,.115),(-.124,0,0,.282,.179),
         (.063,-.042,0,.254,.178),(.246,0,0,.072,.064)])
    se=pivot('ScoutEyes',(-.041,-.171,.034),scout)
    ball(se,'Eye',(0,0,0),(.141,.044,.113),'bone')
    ball(se,'Pupil',(-.057,-.038,0),(.05,.024,.088),'violet')
    cut(scout,'Smirk','nib',-.202,[(-.107,-.087),(.104,-.091),(.16,-.061),(.089,-.139),(-.012,-.137)],.042,.005)
    for j in [-1,1]:
        pill(scout,'Shell',(.111*j,0,.109),(.191*j,0,.247),.035,'red')
        ball(scout,'Tip',(.192*j,0,.262),(.041,.048,.041),'sour')
    return root
