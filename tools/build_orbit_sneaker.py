"""Blender 5.x. One right sneaker and its articulated shin, +Y toward the toes.
Run blender --background --python tools/build_orbit_sneaker.py
"""
from math import cos, sin, tau, copysign
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.preferences.filepaths.file_preview_type = 'NONE'
INK, PLUM, RUBBER = '271631', '64304a', 'ffefce'
CORAL, ROSE, HONEY, LEMON = 'f65046', 'ae303b', 'ffad24', 'ffe476'
INDIGO, PERIWINKLE, ICE, SKY = '5267df', '82adff', 'c1f4ff', '5ee7ec'
white = 'fffce9'


def rgb(code):
    return [((int(code[i:i+2], 16)/255 + .055) / 1.055)**2.4 for i in (0,2,4)] + [1.]


mat = bpy.data.materials.new("Orbit enamel")
attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
mat.node_tree.links.new(attr.outputs[0],mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
parts = []


def finish(ob, label, color):
    ob.name = label
    ob.data.materials.append(mat)
    paint = ob.data.color_attributes.new(name='Color', type='BYTE_COLOR', domain='POINT')
    values = rgb(color)
    for p in paint.data:
        p.color = values
    for face in ob.data.polygons:
        face.use_smooth = True
    parts.append(ob)
    return ob


def ball(p, scale, paint, label='Bead', count=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=count,ring_count=count//2, location=p)
    ob = bpy.context.object
    ob.scale = scale
    return finish(ob,label,paint)


def seam(a,b,r,paint):
    a,b = Vector(a),Vector(b)
    ob = ball((a+b)/2, (r,r,(b-a).length/2 + r*.48), paint, 'Cord', 12)
    ob.rotation_mode='QUATERNION'
    ob.rotation_quaternion = (b-a).to_track_quat('Z','Y')
    return ob


def loft(label,rows,paint,e=.7,upright=False,n=32):
    """Variable-width superellipse sections make the curved last and layered outsole."""
    verts,faces = [],[]
    def soften(x):
        return copysign(abs(x)**e, x)
    for j,(y,rx,rz,z) in enumerate(rows):
        for i in range(n):
            t = tau*i/n
            u,v = rx*soften(sin(t)),rz*soften(cos(t))
            verts.append((u,z+v,y) if upright else (u,y,z+v))
            if j:
                a = (j-1)*n+i
                b = (j-1)*n+(i+1)%n
                faces.append((a,b,b+n,a+n))
    faces.extend((tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))))
    mesh = bpy.data.meshes.new(label)
    mesh.from_pydata(verts,[],faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(label,mesh)
    bpy.context.scene.collection.objects.link(ob)
    return finish(ob,label,paint)


def tread(label,extend,z,h,paint):
    profile = [(-.139,.031),(-.128,.076),(-.101,.108),(-.048,.124),(.04,.121),
               (.098,.123),(.168,.148),(.24,.157),(.303,.149),(.349,.128),(.386,.089),
               (.405,.045),(.411,.016)]
    loft(label,[(y,rx+extend,h*(.66 if rx<.05 else 1),z+max(0,y-.28)*.21)
                for y,rx in profile],paint,.48)


# Contrasting welt and two-tone gum sole.
tread("Heel rubber",-.005,.021,.022,INK)
tread("Milk outsole",.002,.045,.024,RUBBER)
tread("Candy piping",.003,.064,.009,CORAL)
tread("Welt",.001,.075,.009,INK)
loft("Outers", [(-.135,.025,.032,.121),(-.114,.079,.057,.131),(-.081,.111,.079,.139),
      (-.035,.119,.088,.145),(.043,.119,.087,.142),(.095,.116,.068,.124),
      (.164,.134,.051,.116),(.24,.136,.04,.112),(.317,.121,.032,.115),(.366,.070,.022,.116)], CORAL)
loft("Honey toe",[ (.114,.097,.048,.119),(.138,.118,.061,.118),(.170,.141,.061,.119),
      (.214,.150,.059,.118),(.266,.151,.055,.118),(.310,.139,.054,.119),
      (.35,.116,.047,.123),(.382,.076,.036,.13),(.397,.036,.021,.13),(.399,.008,.012,.13)],HONEY)
loft("Toe bumper",[(.317,.140,.026,.099),(.359,.116,.031,.108),
     (.39,.08,.022,.116),(.411,.034,.017,.116),(.412,.01,.009,.116)],RUBBER)

# The padded rim wraps around a separately pivoted calf.
ball((0,-.002,.202),(.127,.126,.044),INK,"Cuff seam",32)
ball((0,-.004,.214),(.124,.121,.041),HONEY,"Cuff",32)
ball((0,-.003,.232),(.106,.107,.030),PLUM,"Interior",32)
loft("Tongue",[(.032,.048,.019,.228),(.052,.074,.026,.236),(.076,.082,.028,.229),
              (.104,.079,.028,.206),(.16,.069,.026,.18),(.193,.052,.026,.163)],ROSE)
for side in (-1,1):
    seam((.088*side,.068,.217),(.076*side,.19,.169),.025,CORAL)
    for i in range(3):
        x = side*(.081-.006*i)
        y = .085+.043*i
        z = .231-.018*i
        ball((x,y,z),(.020,.020,.012),INK,"Eyelet")
        ball((x,y,z+.006),(.017,.017,.012),LEMON,"Brass")
        ball((x,y,z+.012),(.011,.011,.009),PLUM,"Punch")
        if i<2:
            # Cross the cords at alternating heights so the braid reads from above.
            bump = (.010 if side>0 else 0)+.015
            seam((x,y,z+bump),(-x+side*.006,y+.043,z-.018+bump),.012,white)
    for i in range(6):
        y=.205+.023*i
        x=(.125-max(0,y-.27)*.36)*side
        seam((x,y,.157), (x-side*max(0,y-.26)*.04,y+.012,.157),.0035,white)
    for i in range(5):
        y = -.084+i*.035
        seam((side*.111,y,.183),(side*.111,y+.019,.181),.0034,white)
    ball((side*.116,.019,.129),(.019,.045,.045),PLUM,"Counter",20)
    ball((side*.124,.019,.129),(.014,.036,.036),HONEY,"Heel patch",20)
    ball((side*.132,.019,.129),(.011,.018,.018),CORAL,"Heel patch",20)
# A dimensional planet and orbit sit in a stitched toe badge.
ball((0,.272,.164),(.082,.079,.021),INK,"Badge",32)
ball((0,.272,.171),(.072,.071,.017),PLUM,"Badge",32)
ball((0,.272,.185),(.044,.045,.023),SKY,"Planet",24)
ball((-.012,.290,.202),(.011,.009,.004),white,"Glint")
bpy.ops.mesh.primitive_torus_add(major_segments=44,minor_segments=8,major_radius=.064,
    minor_radius=.0075, location=(0,.272,.194),rotation=(-.29,0,.39))
bpy.context.object.scale.y=.47
finish(bpy.context.object,"Orbit",LEMON)
ball((.105,.274,.168),(.008,.022,.004),LEMON,"Paint glint")
ball((.103,.24,.171),(.005,.007,.004),white,"Paint glint")
# Two antenna-like loops on the knot.
for side in (-1,1):
    bpy.ops.mesh.primitive_torus_add(major_segments=24,minor_segments=8,major_radius=.038,
        minor_radius=.009, location=(side*.042,.084,.26),rotation=(.13,.12*side,-side*.23))
    bpy.context.object.scale.y=.62
    finish(bpy.context.object,"Loop",white)
ball((0,.086,.26),(.023,.024,.023),LEMON,"Knot")
boot = parts[:]
parts.clear()

# A full-length ivory sock. Its origin is the ankle.
loft("Shin",[(.002,.063,.063,0),(.079,.068,.068,0),(.16,.074,.071,0),
              (.25,.085,.082,0),(.35,.082,.082,0),(.54,.071,.074,0),
              (.76,.075,.079,0),(.91,.080,.082,0)],white,1,True)
for z,r,h,col in [(0,.082,.107,RUBBER),(.072,.085,.016,CORAL),(.108,.09,.026,INK),
                  (.114,.092,.018,LEMON),(.131,.088,.012,CORAL)]:
    loft("Rib",[(z,r*.86,r*.86,0),(z+.002,r,r,0),
                (z+h-.002,r,r,0),(z+h,r*.9,r*.9,0)],col,1,True)
for z,paint in [(.173,INDIGO),(.201,CORAL)]:
    loft("Sock stripe",[(z,.079,.079,0),(z+.017,.081,.081,0)],paint,1,True)
shin = parts[:]
parts.clear()


def merge(group,name):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in group:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = group[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name
    return ob


# Keep separate details editable in the source; bake two low-draw-call pieces for runtime.
for ob in shin:
    ob.location.z += .2
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art_source/orbit_sneaker.blend'), compress=True)
merge(boot,"OrbitSneaker")
# TrenchcoatRig uses the original node name to attach the ankle animation.
merge(shin,"MintShin")
bpy.ops.export_scene.gltf(filepath=str(ROOT/'assets/models/orbit_sneaker.glb'),export_format='GLB',
                          export_yup=True,export_vertex_color='ACTIVE',export_texcoords=False,
                          export_animations=False)
