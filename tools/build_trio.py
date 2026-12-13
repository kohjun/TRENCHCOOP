"""Archive the first lobby model. The live cast is built by cast_variants/build.py."""
import bpy
import math
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
mats = {}
for key, code in dict(
    mint="7be667", pear="b1ef55", teal="42dfac", flush="ff807a", spots="449960",
    ink="241637", lip="912451", snow="fffbed", glint="a1eefa", honey="ffa12b",
    cloth="cc763e", hem="91422c", belt="662d36", inner="3a1e30", lapel="ffbb60",
    ribbon="b32e3c", gold="ffda3d", socks="fc6e49", blue="2774e6", jade="0c9696",
).items():
    mat = bpy.data.materials.new(key)
    def channel(i):
        x = int(code[i:i+2], 16) / 255
        return x / 12.92 if x < .04045 else ((x + .055) / 1.055) ** 2.4
    mat.diffuse_color = (*(channel(i) for i in [0,2,4]), 1)
    mat.roughness = .19 if key == 'ink' else .67
    if not mat.use_nodes:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = mat.diffuse_color
    bsdf.inputs["Roughness"].default_value = mat.roughness
    mats[key] = mat

def pivot(name, pos, parent=None):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.empty_display_size = .09
    ob.location = pos
    ob.parent = parent
    return ob

def finish(ob, name, mat, parent, smooth=True):
    ob.name = name
    ob.parent = parent
    ob.data.materials.append(mats[mat])
    for p in ob.data.polygons:
        p.use_smooth = smooth
    return ob

def ball(par, name, pos, scale, col, roll=0, seg=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=16, location=pos)
    ob = bpy.context.object
    ob.scale = scale
    ob.rotation_euler[1] = roll
    return finish(ob, name, col, par)

def pill(par, name, a, b, width, col, fat=1):
    a, b = Vector(a), Vector(b)
    ob = ball(par,name,(a+b)*.5,(width,width*fat,(b-a).length*.5 + width*.62),col)
    ob.rotation_mode = 'QUATERNION'
    ob.rotation_quaternion = (b-a).to_track_quat('Z','Y')
    return ob

def block(par, name, pos, dims, col, bevel=.04, roll=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    ob = bpy.context.object
    for v in ob.data.vertices:
        v.co.x *= dims[0]
        v.co.y *= dims[1]
        v.co.z *= dims[2]
    ob.rotation_euler[1] = roll
    mod = ob.modifiers.new('Piping', 'BEVEL')
    mod.width, mod.segments = bevel, 4
    mod.harden_normals = True
    ob.modifiers.new('Norms','WEIGHTED_NORMAL')
    return finish(ob, name, col, par, False)

def shell(par, name, profile, col, start=0, arc=math.tau, steps=48):
    # Elliptical, tapered garment sections. Angle zero is at the front seam.
    verts, faces = [], []
    for z, rx, ry in profile:
        for i in range(steps+1):
            a = start + i*arc/steps
            verts.append((math.sin(a)*rx, -math.cos(a)*ry, z))
    for j in range(len(profile)-1):
        for i in range(steps):
            n = j*(steps+1)+i
            faces.append((n,n+1,n+steps+2,n+steps+1))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    ob = bpy.data.objects.new(name,mesh)
    bpy.context.scene.collection.objects.link(ob)
    if arc < math.tau:
        mod = ob.modifiers.new('Folded lining','SOLIDIFY')
        mod.thickness = .045
        mod = ob.modifiers.new('Edge','BEVEL')
        mod.width, mod.segments = .02, 3
    return finish(ob,name,col,par)

def face(par, name, pos, hue, mood, size, tilt):
    head = pivot(name, pos, par)
    head.scale = (size,)*3
    head.rotation_euler[1] = tilt
    ball(head,'Face',(0,0,0),(.585,.47,.484),hue,seg=40)
    eyes = pivot(name+'Eyes',(0,-.411,.032),head)
    for s in (-1,1):
        ball(eyes,'Ink',(s*.223,0,0),(.145,.078,.174 if mood!=2 else .14),'ink',s*.16)
        ball(eyes,'Reflection',(s*.223-.038,-.073,.061),(.047,.018,.049),'snow')
        ball(eyes,'Reflection',(s*.223+.052,-.074,-.054),(.018,.009,.019),'glint')
        ball(head,'Blush',(s*.366,-.346,-.099),(.085,.025,.044),'flush',s*.24)
        for x,z in [(.43,.138),(.47,.07)]:
            ball(head,'Freckle',(s*x,-.286,z),(.029,.022,.031),'spots')
        if mood:
            pill(head,'Brow',(s*.18,-.406,.25),(s*.3,-.354,.222 if mood==2 else .265),.023,'ink')
    if mood==1:
        ball(head,'Smile',(0,-.429,-.15),(.119,.042,.118),'ink')
        ball(head,'Tongue',(0,-.457,-.194),(.085,.021,.056),'flush')
    if mood==2:
        ball(head,'Whistle',(0,-.445,-.148),(.065,.035,.061),'ink')
    return head

root = pivot('Trio',(0,0,0))
coat = pivot('Coat',(0,0,.29),root)
shell(coat,'Outer coat',[(.12,.675,.536),(.17,.702,.561),(.34,.686,.56),(.98,.545,.45),
                        (1.52,.584,.465),(1.77,.605,.486),(1.9,.53,.393),(1.98,.25,.18)],'cloth',.52,math.tau-1.04)
ball(coat,'Lining',(0,0,.94),(.547,.419,.95),'inner')
for s in (-1,1):
    shoe = pivot('Boot'+('L' if s<0 else 'R'),(s*.281,-.083,.139),root)
    shoe.rotation_euler[2] = s*.36
    block(shoe,'Gumsole',(0,-.036,-.067),(.445,.67,.109),'belt',.052)
    ball(shoe,'Shoe',(0,-.02,.012),(.234,.348,.155),'hem')
    ball(shoe,'Toe',(0,-.203,.005),(.226,.205,.127),'honey')
    block(shoe,'Strap',(0,-.061,.136),(.368,.064,.062),'lapel',.027)
    pill(shoe,'Leg',(0,0,.102),(0,0,.46),.145,'teal')
    pill(coat,'Fold',(s*.359,-.49,.158),(s*.27,-.401,.902),.038,'hem')
    pill(coat,'Fold',(s*.275,-.401,1.14),(s*.332,-.422,1.862),.035,'lapel')
    block(coat,'Pocket',(s*.536,-.348,.66),(.22,.139,.266),'honey',.05,s*.26)
    block(coat,'Flap',(s*.504,-.399,.757),(.261,.12,.093),'lapel',.036,s*.27)
    ball(coat,'Stud',(s*.495,-.467,.756),(.03,.016,.031),'belt')
    block(coat,'Lapel',(s*.346,-.458,1.756),(.22,.155,.533),'lapel',.061,s*.544)
    block(coat,'Collar',(s*.441,-.363,1.943),(.29,.3,.246),'honey',.057,-s*.36)
    for z in (.42,1.235,1.504):
        x = .409 if z < 1 else .368
        y = -.495 if z < 1 else -.41
        ball(coat,'Button',(s*x,y,z),(.063,.034,.063),'belt')
        ball(coat,'Brass',(s*x,y-.026,z),(.036,.016,.036),'gold')

shell(coat,'Belt',[(.865,.54,.465),(.88,.591,.49),(1.035,.588,.487),(1.049,.54,.461)],'belt')
block(coat,'Buckle',(0,-.497,.967),(.309,.067,.211),'gold',.03)
block(coat,'Buckle inset',(0,-.539,.962),(.213,.032,.114),'hem',.014)
block(coat,'Pin',(.102,-.571,.96),(.14,.031,.027),'gold',.013)
face(coat,'Scout',(-.036,-.333,.521),'teal',2,.672,-.115)
face(coat,'Picker',(.017,-.355,1.425),'pear',1,.716,.075)
head=face(coat,'Captain',(-.038,-.04,2.306),'mint',0,1.0,-.09)
for s in (-1,1):
    pill(head,'Moustache',(s*.025,-.509,-.132),(s*.235,-.485,-.186),.087,'ink',.71)
    pill(head,'Curl',(s*.21,-.473,-.189),(s*.33,-.425,-.13),.041,'ink')
ball(head,'Nose',(0,-.493,-.078),(.082,.067,.063),'honey')
hat = pivot('Fedora',(0,0,.292),head)
hat.rotation_euler[1]=-.085
ball(hat,'Brim',(0,-.03,0),(.762,.641,.072),'hem',seg=48)
shell(hat,'Crown',[(0,.54,.472),(.29,.46,.388),(.348,.425,.345),(.364,.337,.257),(.314,.28,.214),(.303,.001,.001)],'cloth')
shell(hat,'Band',[(.055,.536,.467),(.188,.501,.431)],'belt')
block(hat,'Badge',(.232,-.411,.127),(.163,.061,.112),'gold',.023,-.15)
for s in (-1,1):
    pill(hat,'Antenna',(s*.46,0,.058),(s*.567,-.011,.372),.035,'mint')
    ball(hat,'Bulb',(s*.571,-.011,.391),(.078,.078,.078),'pear')
    ball(hat,'Bulb glint',(s*.571-.022,-.067,.429),(.019,.012,.018),'snow')

for s in (-1,1):
    arm = pivot('Wave' if s==1 else 'Carry',(s*.506,-.047,1.753),coat)
    pill(arm,'Sleeve',(0,0,0),(s*.292,-.181,-.511),.202,'cloth')
    pill(arm,'Elbow',(s*.291,-.179,-.453),(s*.486,-.405,-.103),.19,'cloth')
    pill(arm,'Cuff',(s*.453,-.383,-.186),(s*.514,-.441,-.079),.213,'lapel')
    ball(arm,'Cuff button',(s*.547,-.593,-.199),(.048,.031,.049),'hem')
    hand = pivot('Hand',(s*.553,-.497,.055),arm)
    ball(hand,'Palm',(0,0,0),(.186,.131,.186),'mint')
    if s>0:
        for x,z in [(-.12,.292),(.104,.32),(.222,.204)]:
            pill(hand,'Finger',(x*.48,0,.06),(x,-.042,z),.057,'mint')
            ball(hand,'Pad',(x,-.042,z),(.07,.072,.076),'pear')
        pill(hand,'Thumb',(-.067,0,.0),(-.218,-.101,.13),.074,'mint')
    else:
        box=pivot('Milk',(0,-.11,.159),hand)
        box.rotation_euler=(0,-.26,-.32)
        block(box,'Carton',(0,0,0),(.369,.348,.52),'blue',.023)
        block(box,'Label',(0,0,.001),(.375,.354,.305),'snow',.024)
        for sign in (-1,1):
            block(box,'Folded top',(sign*.091,0,.318),(.244,.351,.041),'glint',.012,.63*sign)
        block(box,'Seal',(0,0,.422),(.057,.358,.082),'blue',.013)
        ball(box,'Planet',(0,-.18,.01),(.102,.019,.098),'honey')
        pill(box,'Orbit',(-.138,-.202,-.045),(.131,-.203,.065),.025,'socks')
        for i in range(3):
            pill(hand,'Finger',(-.189,-.057,.042-i*.081),(-.099,-.304,.068-i*.081),.054,'mint')
        pill(hand,'Thumb',(.157,-.037,-.046),(.242,-.137,.121),.07,'mint')

# Keep the editable shapes in the .blend, export a lighter joined mesh per movable pivot.
bpy.context.scene.unit_settings.system = 'METRIC'
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art_source'/'trench_trio.blend'),compress=True)
for p in [o for o in bpy.context.scene.objects if o.type=='EMPTY']:
    children = [o for o in p.children if o.type=='MESH']
    if not children: continue
    bpy.ops.object.select_all(action='DESELECT')
    for o in children: o.select_set(True)
    bpy.context.view_layer.objects.active = children[0]
    bpy.ops.object.convert(target='MESH')
    if len(children)>1: bpy.ops.object.join()
    bpy.context.object.name = p.name + '_mesh'
archive = ROOT / 'art_source' / 'cast_variants' / 'original'
archive.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(archive / 'trio.glb'),export_format='GLB',
                          export_yup=True,export_animations=False,export_apply=True)
