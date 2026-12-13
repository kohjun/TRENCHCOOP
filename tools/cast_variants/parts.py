"""Blender primitives shared by all three cast studies. Coordinates in metres."""
import bpy
import math
from mathutils import Vector

mats = {}


def palette(colors):
    def channel(x):
        c = int(x,16) / 255.
        return c/12.92 if c < .04045 else ((c+.055)/1.055)**2.4

    for key, hex6 in colors.items():
        col = hex6.lstrip('#')
        mat = mats.get(key) or bpy.data.materials.new(key)
        mat.diffuse_color = (*(channel(col[i:i+2]) for i in (0,2,4)), 1)
        mat.roughness = .22 if key == 'ink' else .63
        if not mat.use_nodes:
            mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = mat.diffuse_color
        bsdf.inputs["Roughness"].default_value = mat.roughness
        mats[key] = mat


palette(dict(
    mint="7be667", pear="b1ef55", teal="42dfac", flush="ff807a", spots="449960",
    ink="241637", lip="912451", snow="fffbed", glint="a1eefa", honey="ffa12b",
    cloth="cc763e", hem="91422c", belt="662d36", inner="3a1e30", lapel="ffbb60",
    ribbon="b32e3c", gold="ffda3d", socks="fc6e49", blue="2774e6", jade="0c9696",
))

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
