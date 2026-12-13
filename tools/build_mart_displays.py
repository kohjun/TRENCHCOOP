"""Original characters for Earth Mart's aisle signs and checkout.
Blender 5.3: blender --background --python tools/build_mart_displays.py
"""
from math import pi
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
ink, cream, gold, honey, coral, rose = '301734','fff4d7','ffcc39','db7021','ff6651','b43b52'
lime, teal, sky, deep, plum, violet = 'afff9b','22c5a2','64ddff','335cae','5e3e99','be81ff'
white='fffcf1'
mat=bpy.data.materials.new('Sugar glaze')
paint=mat.node_tree.nodes.new('ShaderNodeVertexColor')
paint.layer_name='Color'
mat.node_tree.links.new(paint.outputs[0], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
pieces=[]


def coat(name,pigment):
    ob=bpy.context.object
    ob.name=name
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.data.materials.append(mat)
    values=[((int(pigment[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4)] + [1.]
    colors=ob.data.color_attributes.new(name='Color',type='BYTE_COLOR',domain='POINT')
    for p in colors.data:
        p.color=values
    for p in ob.data.polygons:
        p.use_smooth=True
    pieces.append(ob)
    return ob


def ball(pos,rgb,scale,name='Bead',n=20):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=n, ring_count=n//2, location=pos)
    bpy.context.object.scale=scale
    return coat(name,rgb)


def box(pos,rgb,dims,radius,name='Panel'):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    ob=bpy.context.object
    ob.scale=dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=ob.modifiers.new('Bevel','BEVEL')
    mod.width=radius
    mod.segments=4
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mod=ob.modifiers.new('Soft flats','WEIGHTED_NORMAL')
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return coat(name,rgb)


def cylinder(pos,rgb,r,h,r2=None,name='Rim'):
    bpy.ops.mesh.primitive_cone_add(vertices=32,radius1=r, radius2=r if r2 is None else r2,
                                   depth=h,location=pos)
    ob=coat(name,rgb)
    for face in ob.data.polygons:
        if len(face.vertices)>4:
            face.use_smooth=False
    return ob


def eyes(y,z,d=.136,wide=.042):
    for s in [-1,1]:
        ball((s*d,y,z),ink,(wide,.029,wide*1.45),'Eye')
        ball((s*d-.011,y-.023,z+.014),white,(.012,.009,.013),'Shine',12)
        ball((s*d*1.47,y+.012,z-.068),coral,(wide*1.32,.018,.03),'Blush')


def feet(d=.18):
    for s in [-1,1]:
        ball((s*d,-.086,.064),honey,(.129,.188,.065),'Boot')
        ball((s*d,-.099,.085),gold,(.127,.182,.06),'Boot top')


def export(key):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in pieces:
        ob.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0]
    bpy.ops.object.duplicate()
    bpy.ops.object.join()
    bpy.context.object.name=key.title()
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    bpy.ops.export_scene.gltf(filepath=str(ROOT / ('assets/models/mart_'+key+'.glb')),
        export_format='GLB',use_selection=True,export_animations=False,export_yup=True,
        export_vertex_color='ACTIVE',export_texcoords=False)
    bpy.ops.object.delete()
    for ob in pieces:
        ob.location.x+=1.48*['penguin','toast','soda','scanner'].index(key)
    pieces.clear()


# 01. A chilled penguin under a fluted scoop of ice cream.
feet()
ball((0,0,.459),deep,(.405,.304,.412),'Penguin',32)
ball((0,-.131,.415),cream,(.345,.227,.321),'Belly',32)
for s in [-1,1]:
    ball((.381*s,.02,.39),deep,(.099,.096,.204),'Flipper').rotation_euler.y=-s*.51
    ball((s*.125,-.183,.558),white,(.202,.171,.18),'Cheek')
eyes(-.348,.563,.126)
ball((0,-.356,.461),honey,(.087,.07,.048),'Beak')
ball((0,-.363,.477),gold,(.093,.071,.037),'Beak')
ball((0,0,.782),sky,(.297,.26,.133),'Frost')
for x in [-2,-1,0,1,2]:
    ball((x*.103,-.155+.019*x*x,.771),sky,(.104,.098,.082),'Scoop')
ball((.064,0,.898),coral,(.112,.108,.111),'Cherry')
ball((.11,-.031,.993),teal,(.13,.045,.043),'Leaf').rotation_euler.y=-.66
export('penguin')

# 02. Buttered toast with a bow tie.
feet(.212)
for dye,depth,sz in [(honey,0,1),(gold,-.041,.93),('fff1b0',-.075,.855)]:
    box((0,depth,.454),dye,(.744*sz,.245,.723*sz),.112,'Toast')
    for s in [-1,1]:
        ball((.187*s*sz,depth,.743),dye,(.26*sz,.118,.184*sz),'Crown')
eyes(-.202,.525)
ball((0,-.202,.455),ink,(.064,.016,.057),'Mouth')
ball((0,-.211,.431),coral,(.045,.012,.026),'Tongue')
for s in [-1,1]:
    ball((s*.093,-.196,.248),teal,(.112,.05,.073),'Bow').rotation_euler.y=-.28*s
    ball((s*.412,.02,.474),honey,(.077,.077,.167),'Glove').rotation_euler.y=s*.62
ball((0,-.218,.25),lime,(.061,.061,.061),'Knot')
box((.132,-.196,.739),gold,(.226,.064,.138),.03,'Butter').rotation_euler.y=-.19
export('toast')

# 03. A striped cup of sparkling violet soda.
feet(.145)
cylinder((0,0,.422),plum,.251,.659,.348,'Soda')
cylinder((0,0,.455),violet,.266,.535,.347,'Wrap')
cylinder((0,0,.425),cream,.273,.348,.341,'Paper')
eyes(-.294,.445,.122,.038)
ball((0,-.323,.387),plum,(.029,.018,.037),'Whistle')
for s in [-1,1]:
    ball((s*.341,0,.37),plum,(.078,.109,.157),'Wing').rotation_euler.y=-s*.63
cylinder((0,0,.724),rose,.378,.065)
cylinder((0,0,.762),cream,.387,.058)
cylinder((0,0,.812),gold,.345,.062,.309)
for x,z,r in [(-.18,.872,.133),(-.02,.91,.139),(.146,.869,.106),(-.29,1.017,.042)]:
    ball((x,.019,z),violet,(r,r,r),'Fizz')
    ball((x-.026,-r*.83,z+.018),white,(r*.225,.01,r*.18),'Shine')
cylinder((.214,-.07,.928),coral,.035,.345).rotation_euler.y=.24
cylinder((.304,-.07,1.094),coral,.035,.141).rotation_euler.y=1.34
export('soda')

# The checker sits just behind the laser, facing the person at the belt.
cylinder((0,0,.038),ink,.21,.071)
cylinder((0,0,.079),teal,.186,.021)
cylinder((0,0,.146),plum,.071,.137)
box((0,0,.36),gold,(.574,.38,.364),.119,'Scanner hood')
box((0,-.116,.36),cream,(.534,.211,.322),.093,'Face trim')
box((0,-.181,.36),ink,(.479,.136,.265),.067,'Display')
for s in [-1,1]:
    box((s*.103,-.249,.38),lime,(.042,.011,.083),.005,'Pixel eyes')
    box((s*.158,-.251,.331),coral,(.048,.012,.021),.005,'Blush')
    ball((s*.286,.011,.359),rose,(.056,.126,.129),'Speaker')
    ball((s*.311,.011,.359),coral,(.044,.101,.10),'Speaker ring')
    cylinder((s*.152,.054,.564),ink,.019,.17).rotation_euler.y=s*.22
    ball((s*.176,.054,.65),teal,(.048,.048,.048),'Antenna')
for i in range(-2,3):
    box((i*.018,-.251,.314+.005*i*i),lime,(.019,.011,.014),.003,'Pixel smile')
for i in range(5):
    box(((i-2)*.049,-.03,.539),rose,(.019,.106,.01),.004,'Louver')
export('scanner')
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art_source/mart_displays.blend'),compress=True)
