"""The night shift's dressing room.

Run in Blender background mode. The editable set keeps its separate props.
At export all static geometry is batched into one mesh with a shared palette.
Lengths in metres. Front camera looks along +Y toward the back wall.
"""
from pathlib import Path
from math import sin, cos, pi, tau, radians
import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT/'art_source'/'cast_variants'/'mochi'/'DressingRoom.blend'
GAME = ROOT/'assets'/'models'/'dressing_room.glb'
COLORS = dict(
    ink='302034', shade='4a2a42', claret='733749', wood='af5849',
    maple='dc824e', honey='f6ad60', brass='ffc951', halo='ffea96', bulb='fff4cb',
    mural='715473', recess='563f60', dusk='83617c', rose='ef7481',
    ruby='c73f53', blush='fcab93', spruce='255062', lagoon='317184',
    cyan='60c9c2', ivory='f9dcb0', tile='cb705f', sky='476895', lime='a5ce64',
)
MATS = {}


def paint():
    def srgb(x):
        c=int(x,16)/255
        return c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4

    for name,color in COLORS.items():
        mat=bpy.data.materials.new('Backstage '+name)
        mat.diffuse_color=(*(srgb(color[i:i+2]) for i in (0,2,4)),1)
        mat.roughness=.76
        if not mat.use_nodes:
            mat.use_nodes=True
        bsdf=mat.node_tree.nodes['Principled BSDF']
        bsdf.inputs['Base Color'].default_value=mat.diffuse_color
        bsdf.inputs['Roughness'].default_value=mat.roughness
        MATS[name]=mat


def prop(name):
    global collection
    collection=bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)


def shape(name,mat,center,verts,faces,bevel=0,angle=0,tilt=0):
    geo=bpy.data.meshes.new(name)
    geo.from_pydata(verts,[],faces)
    if bevel:
        bm=bmesh.new()
        bm.from_mesh(geo)
        bmesh.ops.bevel(bm,geom=list(bm.edges),offset=bevel,segments=2,
                         clamp_overlap=True,affect='EDGES')
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(geo)
        bm.free()
    geo.update()
    geo.materials.append(MATS[mat])
    ob=bpy.data.objects.new(name,geo)
    collection.objects.link(ob)
    ob.location=center
    ob.rotation_euler=Euler((tilt,angle,0))
    return ob


def box(name,mat,x,y,z,w,d,h,b=0,angle=0):
    verts=[(.5*i*w,.5*j*d,.5*k*h) for k in (-1,1)
           for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))]
    faces=[(0,3,2,1),(4,5,6,7)]+[(i,(i+1)%4,(i+1)%4+4,i+4) for i in range(4)]
    return shape(name,mat,(x,y,z),verts,faces,b,angle)


def roundel(name,mat,x,y,z,w,d,h,n=24,wall=False):
    # Dimensions describe the centreline axes before rotation into the wall.
    v=[(w*cos(tau*i/n)/2,d*sin(tau*i/n)/2,s*h/2)
       for s in (-1,1) for i in range(n)]
    f=[tuple(reversed(range(n))),tuple(range(n,2*n))]
    f.extend((i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n))
    return shape(name,mat,(x,y,z),v,f,tilt=pi/2 if wall else 0)


def dot(mat,x,y,z,d,thickness=.025,n=18):
    return roundel("Stud",mat,x,y,z,d,d,thickness,n,True)


def board(name,color,x,y,z,w,d,h,r):
    """Panel with tangent rounded corners. Keep the face completely planar."""
    outline=[]
    for i,(a,c) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        for k in range(6):
            t=pi*.5*(i+k/5)
            outline.append((a*(w*.5-r)+r*cos(t),c*(h*.5-r)+r*sin(t)))
    n=len(outline)
    v=[(a,d*s*.5,c) for s in (-1,1) for a,c in outline]
    f=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
    f.extend((i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n))
    return shape(name,color,(x,y,z),v,f)


def rod(mat,a,b,r=.018):
    a,b=Vector(a),Vector(b)
    o=roundel("Tube",mat,*((a+b)*.5),r*2,r*2,(a-b).length,9)
    o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()


def sparkle(mat,x,y,z,r):
    # Four-pointed glints with pinched sides.
    v=[]
    for i in range(8):
        a=i*pi/4
        q=r if i%2==0 else r*.31
        v.append((.74*q*cos(a),0,q*sin(a)))
    shape("Starlight",mat,(x,y,z),v,[tuple(range(8))])


def floor():
    prop("01   Vinyl & rug")
    box("Grout","wood",0,-1.7,-.103,10.6,8.7,.1)
    for row in range(9):
        for col in range(-5,6):
            mat="maple" if (row+col)%2 else "tile"
            if row==0: mat="wood" if col%2 else "claret"
            box("Linoleum",mat,col,1.8-row,-.059,.982,.982,.04)
            if row in (2,3,4) and abs(col)>=3:
                box("Gloss","honey",col-.21,2.20-row,-.037,.39,.023,.003)
    for i,(w,d,mat) in enumerate([(6.08,3.89,"shade"),(6,3.8,"spruce"),(5.85,3.61,"cyan"),
             (5.76,3.52,"spruce"),(5.58,3.34,"lagoon")]):
        roundel("Mat",mat,0,-.406,-.033+i*.007,w,d,.007,72)
    # Printed tufts trace the oval with the same displacement as the piping.
    for k in range(56):
        a=tau*k/56
        b=a+.057
        shape("Stitches","spruce",(0,-.406,.001),[(w*cos(t),d*sin(t),0)
              for w,d,t in [(2.66,1.53,a),(2.696,1.566,a),
                            (2.696,1.566,b),(2.66,1.53,b)]],[(0,1,2,3)])


def wall():
    prop("02   Panelling")
    box("Back wall","wood",0,2.58,2.41,10.2,.18,5.1)
    for j in range(-13,14):
        box("Vertical timber","maple",.39*j,2.465,2.49,.364,.054,5)
        box("Groove","honey",.39*j-.165,2.433,2.49,.022,.013,5)
    for z,h,d,mat in [(3.81,.29,.17,"claret"),(3.72,.081,.21,"honey"),
                      (.17,.39,.16,"claret"),(.345,.095,.22,"wood"),
                      (.398,.035,.22,"honey")]:
        box("Cornice",mat,0,2.38,z,10.2,d,h,.015)
    # Dark edges frame the cyan and rosy heads in front.
    for i,(w,h,r,mat) in enumerate([(5.68,3.96,.82,"claret"),(5.57,3.87,.79,"honey"),
                 (5.5,3.80,.76,"shade"),(5.33,3.66,.69,"recess"),(5.03,3.37,.76,"mural")]):
        board("Stage inset",mat,0,2.255-i*.05,1.94,w,.057,h,r)
    # A low-contrast sunburst stays behind the cast.
    for i in range(12):
        a=.4+i*(pi-.8)/11
        r=2.09 if i<3 or i>8 else 2.36
        shape("Ray","dusk",(0,2.02,.69),[(q*cos(t),0,q*sin(t)) for q,t in
           ((.53,a-.06),(r-.25,a-.065),(r,a),(r-.25,a+.065),(.53,a+.06))],[(0,1,2,3,4)])
    for x,z,r in [(-2.02,1.83,.103),(-1.12,2.52,.065),(-.86,2.96,.136),
                  (1.06,2.71,.083),(1.89,1.85,.083),(2.29,1.33,.105),(.75,2.23,.049)]:
        sparkle("honey",x,1.98,z,r)
        dot("blush",x+.16,1.98,z+.13,.038,.014,8)
    box("Baseboard","shade",0,2.02,.146,5.47,.205,.363,.02)
    box("Baseboard","wood",0,1.963,.303,5.41,.124,.069,.025)
    box("Light catch","honey",0,1.895,.331,5.375,.02,.017)


def lamp(x):
    # Two painted UFO pendants. Warm rings read as light in the unlit game shader.
    y=-.085
    rod("ink",(x,y,3.38),(x,y,4.7),.025)
    for w,h,z,mat in [(.175,.15,3.496,"claret"),(.445,.105,3.399,"spruce"),
          (.651,.116,3.305,"lagoon"),(.89,.091,3.207,"spruce"),
          (.927,.053,3.15,"honey"),(.811,.036,3.113,"halo"),
          (.382,.066,3.064,"bulb"),(.253,.046,3.019,"halo")]:
        roundel("Lampshade",mat,x,y,z,w,w,h,24)
    for a in [-1.12,-.56,0,.56,1.12]:
        dot("brass",x+.444*sin(a),y-.444*cos(a),3.218,.047,.039,9)


def poster(x,z,ang,fruit=False):
    # The artwork turns with the card. Gold tape stays straight on the wall.
    y=1.928
    def local(u,v):
        return x+u*cos(ang)+v*sin(ang), z-u*sin(ang)+v*cos(ang)
    for k,(w,h,mat) in enumerate([(.706,.899,"shade"),(.664,.888,"ivory"),
                                  (.59,.713,"ruby" if fruit else "sky")]):
        xx,zz=local(0,(k-1)*.04)
        box("Print",mat,xx,y-k*.019,zz,w,.02,h,angle=ang)
    box("Tape","honey",x+.42*sin(ang),y-.059,z+.426,.233,.023,.101,.009,-.05)
    if fruit:
        dot("honey",x,y-.069,z+.014,.365,.021)
        box("Leaf","spruce",x+.087,y-.093,z+.218,.165,.029,.099,.014,-.53)
        dot("halo",x-.053,y-.101,z+.083,.061,.018,10)
    else:
        dot("blush",x,y-.063,z+.021,.354,.024)
        box("Orbit","brass",x,y-.098,z,.523,.031,.049,.015,-.52)
    sparkle("bulb",x-.187,y-.094,z+.212,.066)
    sparkle("bulb",x+.157,y-.094,z-.18,.051)


def hanger(x,color):
    y=1.04
    p=[(x,y,2.22),(x-.052,y,2.286),(x-.037,y,2.362),
       (x+.041,y,2.368),(x+.066,y,2.31)]
    for a,b in zip(p,p[1:]):
        rod("honey",a,b,.018)
    for s in (-1,1):
        rod("maple",(x,y,2.22),(x+s*.254,y,2.095),.034)
        box("Sleeve",color,x+s*.218,y,1.809,.158,.227,.626,.041,s*.183)
        box("Cuff","shade",x+s*.263,y,1.551,.166,.246,.061,.016,s*.183)
    board("Jacket",color,x,y,1.661,.42,.272,1.003,.077)
    box("Button band","shade",x,y-.14,1.657,.027,.016,.987)
    for s in (-1,1):
        box("Fold","ivory",x+s*.088,y-.145,2.033,.103,.048,.262,.022,s*.485)
        box("Pocket","shade",x+s*.128,y-.147,1.476,.113,.029,.028,.009,-s*.342)
    for z in (1.406,1.58,1.749):
        dot("brass",x,y-.168,z,.046,.035,10)


def wardrobe():
    prop("03   Costume department")
    x=-3.567
    roundel("Cast shadow","claret",x,1.256,-.032,2.383,1.846,.008,30)
    board("Alcove","shade",x,2.175,1.515,2.191,.261,3.165,.18)
    board("Inside","claret",x,2.024,1.523,1.822,.089,2.824,.134)
    for j in range(7):
        box("Backing","wood",x-.767+.255*j,1.96,1.394,.222,.04,2.184)
    box("Shelf shadow","claret",x,1.913,2.363,1.825,.06,.256)
    for s in (-1,1):
        box("Upright","wood",x+s*.925,1.486,1.402,.161,1.451,2.855,.038)
        box("Gilt edge","honey",x+s*.895,.744,1.419,.057,.056,2.731,.018)
    for z in (.157,.806,2.573,2.897):
        box("Shelf","claret",x,1.448,z,2.095,1.491,.125,.035)
        box("Shelf trim","maple",x,.698,z,2.061,.107,.111,.025)
        box("Shelf stripe","honey",x,.639,z+.028,2.013,.017,.02)
    box("Rail","shade",x,1.064,2.314,1.812,.085,.08,.03)
    box("Rail shine","brass",x,1.013,2.329,1.825,.035,.033)
    hanger(x-.455,"ruby")
    hanger(x+.236,"lagoon")
    # Folded knitwear, a spare sun hat and cardboard hatboxes.
    for i,c in enumerate(("dusk","blush","rose")):
        board("Folded jersey",c,x+.38-.03*i,1.226,2.657+.082*i,.714,.708,.101,.045)
    box("Hatbox","maple",x-.449,1.224,2.717,.754,.814,.203,.027)
    box("Label","ivory",x-.449,.805,2.722,.22,.027,.094,.011)
    for s in (-1,1):
        xx=x+s*.438
        box("Drawer","wood",xx,1.137,.479,.827,.667,.49,.039)
        board("Drawer face","maple",xx,.774,.485,.731,.058,.371,.055)
        box("Label","claret",xx,.731,.529,.359,.044,.146,.019)
        box("Index card","ivory",xx,.705,.529,.27,.027,.082,.009)
        dot("shade",xx,.708,.353,.107,.04)
        dot("brass",xx,.666,.36,.085,.06)
    for w,h,z,mat in [(.66,.049,.888,"honey"),(.438,.108,.966,"wood"),
                      (.388,.13,1.047,"maple")]:
        roundel("Fedora",mat,x+.263,1.166,z,w,w*.85,h)
    for s,h,mat in [(-.471,.306,"lagoon"),(.363,.225,"ruby")]:
        xx=x+s
        box("Box",mat,xx,1.36,2.973+h*.5,.718,.769,h,.031)
        box("Lid","ivory",xx,1.356,2.998+h,.761,.797,.066,.026)
        box("Packing tape","honey",xx+.015,.961,2.977+h*.5,.141,.037,h+.04,.009)


def doors():
    prop("04   Swing doors")
    x=3.589
    board("Casing","claret",x,2.19,1.497,2.219,.433,3.209,.236)
    board("Door frame","maple",x,1.92,1.452,2.114,.187,3.118,.181)
    board("Gasket","ink",x,1.799,1.418,1.99,.105,2.953,.182)
    for s in (-1,1):
        xx=x+.477*s
        board("Swing door","ruby",xx,1.637,1.393,.909,.22,2.816,.09)
        board("Padded leather","rose",xx,1.519,1.361,.812,.024,2.668,.063)
        board("Kick plate","claret",xx,1.484,.317,.777,.062,.389,.04)
        for r,mat in [(.704,"claret"),(.619,"honey"),(.546,"shade"),(.491,"spruce"),(.424,"lagoon")]:
            dot(mat,xx,1.472+r*.132,2.056,r,.141,28)
        for j in range(2):
            box("Reflection","cyan",xx-.092+.133*j,1.453,2.063+.062*j,
                .04+j*.03,.014,.22+.062*j,.006,.396)
        hx=x+.119*s
        box("Push plate","claret",hx,1.444,1.199,.143,.104,.61,.024)
        box("Brass grip","honey",hx,1.386,1.192,.075,.109,.457,.026)
        for z in (.75,2.419):
            box("Hinge","shade",xx+s*.461,1.453,z,.133,.182,.256,.037)
            box("Brass pin","honey",xx+s*.468,1.369,z,.069,.081,.208,.029)
    roundel("Door shadow","claret",x,1.633,-.024,2.257,.702,.011,30)
    # Backlit price-tag style planet marque above the door.
    board("Header","shade",x,1.787,3.128,1.614,.237,.425,.175)
    board("Header","lagoon",x,1.646,3.138,1.519,.082,.334,.141)
    dot("brass",x,1.546,3.126,.32,.128,22)
    box("Orbit","bulb",x,1.459,3.121,.561,.061,.046,.016,-.27)
    for s in (-1,1):
        sparkle("ivory",x+s*.495,1.556,3.132,.09)


def produce():
    prop("05   The last oranges")
    x,y=3.072,.147
    roundel("Crate shadow","claret",x,y,-.026,1.445,1.133,.015,30)
    box("Wooden crate","claret",x,y,.235,1.077,.764,.502,.046)
    for s in (-1,1):
        box("Crate side","wood",x+s*.489,y,.286,.12,.823,.587,.025)
    for i in range(3):
        box("Slat","maple",x,y-.414,.094+i*.179,1.132,.073,.142,.019)
        for s in (-1,1):
            dot("claret",x+s*.486,y-.461,.099+i*.179,.033,.016,8)
    # Citrus and leaves are deliberately punchy against the shaded recess.
    for j,(u,v,h) in enumerate([(-.304,.17,.579),(.019,.154,.595),(.312,.098,.573),
                                  (-.296,-.162,.557),(.014,-.143,.559),(.297,-.214,.544),
                                  (-.156,.056,.792),(.145,.038,.748)]):
        xx,yy=x+u,y+v
        fruit="honey" if j%3 else "brass"
        n=12
        verts=[(.163*cos(tau*k/n)*r,.163*sin(tau*k/n)*r,.151*z)
               for z,r in [(-.96,.32),(-.65,.82),(0,1),(.65,.825),(.946,.43)] for k in range(n)]
        faces=[(q*n+k,q*n+(k+1)%n,(q+1)*n+(k+1)%n,(q+1)*n+k)
               for q in range(4) for k in range(n)]
        faces.extend((tuple(reversed(range(n))),tuple(range(n*4,n*5))))
        shape("Tangerine",fruit,(xx,yy,h),verts,faces)
        box("Leaf","spruce" if j%2 else "lime",xx-.055,yy,h+.14,.143,.08,.059,.024,.38)
    box("Crate label","ivory",x,y-.474,.294,.39,.033,.262,.014,-.08)
    dot("ruby",x,y-.499,.294,.164,.025)
    box("Leaf","lagoon",x+.047,y-.522,.382,.091,.027,.047,.011,-.35)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.name="Lunar Grocers | Dressing room"
    scene.world=bpy.data.worlds.new("Dusk")
    scene.world.color=(.044,.021,.057)
    scene.render.engine='BLENDER_WORKBENCH'
    scene.render.resolution_x,scene.render.resolution_y=1440,810
    scene.render.resolution_percentage=100
    scene.display.shading.color_type='MATERIAL'
    scene.display.shading.studio_light='paint.sl'
    scene.view_settings.view_transform='Standard'
    paint()
    floor()
    wall()
    prop("06   Souvenirs")
    for s in (-1,1):
        lamp(1.347*s)
        poster(2.034*s,2.528,.117*s,s>0)
    wardrobe()
    doors()
    produce()
    cam=bpy.data.objects.new('Assembly',bpy.data.cameras.new('Stage camera'))
    scene.collection.objects.link(cam)
    scene.camera=cam
    cam.location=(0,-12,4)
    cam.rotation_euler=(Vector((0,0,1.6))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type='ORTHO'
    cam.data.ortho_scale=5.35*16/9
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                space=area.spaces.active
                space.shading.type='SOLID'
                space.shading.light='STUDIO'
                space.shading.color_type='MATERIAL'
                space.shading.studio_light='paint.sl'
                space.overlay.show_overlays=False
                space.region_3d.view_perspective='CAMERA'
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    SOURCE.parent.mkdir(parents=True,exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE))
    for ob in scene.objects:
        ob.select_set(ob.type=='MESH')
    bpy.context.view_layer.objects.active=next(ob for ob in scene.objects if ob.type=='MESH')
    bpy.ops.object.join()
    ob=bpy.context.object
    ob.name='DressingRoom'
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    print('Room',len(ob.data.polygons),'polygons',len(ob.data.materials),'swatches')
    GAME.parent.mkdir(parents=True,exist_ok=True)
    assert 'FINISHED' in bpy.ops.export_scene.gltf(filepath=str(GAME),export_format='GLB',
            use_selection=True,export_yup=True,export_animations=False,export_cameras=False)


if __name__=='__main__':
    build()
