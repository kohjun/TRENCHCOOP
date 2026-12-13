"""Blender 5.x: blender -b -t 4 -P tools/build_picker_hand.py

Right hand of the middle alien, in metres. +Y points forward, +Z is dorsal.
The mirrored runtime instance uses the same Grip shape key.
"""

import bpy
from math import cos, sin, tau
from mathutils import Vector
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.preferences.filepaths.file_preview_type = 'NONE'


def color(code):
    values = [int(code[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return Vector([v / 12.92 if v < .04045 else ((v + .055) / 1.055) ** 2.4 for v in values])


def clamp(x):
    return max(0, min(1, x))


def fade(x):
    t = clamp(x)
    return t * t * (3 - 2 * t)


def project_uv(mesh):
    """Box-project custom geometry for Godot's tangent generation.

    The hand is vertex-painted. UVs may overlap, but each face must span
    a nonzero area. Preserve the built-in UVs on all sphere details.
    """
    uv = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        u, v = (axis + 1) % 3, (axis + 2) % 3
        sign = 1 if face.normal[axis] >= 0 else -1
        for loop in face.loop_indices:
            point = mesh.vertices[mesh.loops[loop].vertex_index].co
            uv.data[loop].uv = (.5 + sign * point[u], .5 + point[v])


def finish(ob, name, paint):
    ob.name = name
    mesh = ob.data
    attr = mesh.color_attributes.new(name='Color', type='BYTE_COLOR', domain='POINT')
    for v in mesh.vertices:
        rgb = paint(v.co) if callable(paint) else color(paint)
        attr.data[v.index].color = (*rgb, 1)
    for f in mesh.polygons:
        f.use_smooth = True
    return ob


def tube(rows, n=32, start=0, arc=tau):
    """Rows of (axial distance, half-width, half-height, optional X, optional Z)."""
    verts, faces = [], []
    for j, row in enumerate(rows):
        y, rx, rz, dx, dz = (*row, 0, 0)[:5]
        for i in range(n + (arc != tau)):
            t = start + arc * i / n
            verts.append((dx + rx*sin(t), y, dz + rz*cos(t)))
        if j:
            stride = n + (arc != tau)
            for i in range(n):
                a = stride * (j-1) + i
                b = stride * (j-1) + (i+1) % stride
                faces.append((a, b, b + stride, a + stride))
    if arc == tau:
        base = len(verts) - n
        faces.extend([tuple(reversed(range(n))), tuple(range(base, base + n))])
    mesh = bpy.data.meshes.new("Loft")
    mesh.from_pydata(verts, [], faces)
    ob = bpy.data.objects.new("Loft", mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def ball(pos, scale, n=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=n, ring_count=n//2, location=pos)
    ob = bpy.context.object
    ob.scale = scale
    return ob


def cord(a, b, radius, paint):
    a, b = Vector(a), Vector(b)
    ob = ball((a+b)/2, (radius, radius, (b-a).length/2 + radius*.6), 10)
    ob.rotation_mode = 'QUATERNION'
    ob.rotation_quaternion = (b-a).to_track_quat('Z', 'Y')
    return finish(ob, 'Thread', paint)


def join(parts):
    bpy.ops.object.select_all(action='DESELECT')
    for ob in parts:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    return bpy.context.object


# Combine the fingers, fingertips, palm and wrist as one continuous sculpt.
skin = [tube([(-.050, .054, .042), (.024, .052, .041), (.068, .077, .045),
              (.109, .081, .048), (.147, .071, .037), (.171, .050, .021),
              (.180, .023, .006)])]
tips = []
for x, dx, length, rise in [(-.055,-.097,.267,.031),(-.017,-.028,.290,.042),
                            (.021,.042,.266,.037),(.055,.109,.225,.02)]:
    skin.append(tube([(.107, .032, .034, x),
                       (.155, .030, .032, x*1.12, .013),
                       ((length+.16)*.5, .019, .024, x*.42+dx*.58, rise+.019),
                       (length-.019, .020, .023, dx*.94, rise+.010),
                       (length, .019, .022, dx, rise)]))
    tips.append(Vector((dx, length, rise)))
    skin.append(ball(tips[-1], (.023, .026, .026), 24))
tips.append(Vector((-.157, .137, .019)))
skin.append(ball(tips[-1], (.034, .036, .034), 24))
skin.append(ball((-.063, .082, -.009), (.048, .037, .039)))
thumb = ball((-.109, .107, .001), (.031, .033, .076))
thumb.rotation_mode = 'QUATERNION'
thumb.rotation_quaternion = (tips[-1]-Vector((-.063, .082, -.009))).to_track_quat('Z','Y')
skin.append(thumb)
hand = join(skin)
hand.data.remesh_voxel_size = .0034
bpy.ops.object.voxel_remesh()
smooth = hand.modifiers.new("Webbing", 'SMOOTH')
smooth.factor, smooth.iterations = .78, 14
bpy.ops.object.modifier_apply(modifier=smooth.name)
dec = hand.modifiers.new("Retopology", 'DECIMATE')
dec.ratio = .29
bpy.ops.object.modifier_apply(modifier=dec.name)
cotton, thread, shade = map(color, ('ffefd0', 'fff9ea', 'ceab94'))


def paint_glove(p):
    d = min((t - p).length for t in tips)
    base = shade.lerp(cotton, fade((p.z+.052)/.083))
    return base.lerp(thread, .92*fade((.057-d)/.026))


project_uv(hand.data)
finish(hand, 'Picker', paint_glove)
decals = []
for x, y, r, col in [(0,.1,.009,'a9442c'),(.031,.089,.007,'a9442c'),(-.031,.089,.007,'a9442c')]:
    _, pos, normal, _ = hand.ray_cast(Vector((x, y, 1)), Vector((0, 0, -1)))
    ob = ball(pos, (r, r*.93, .0015))
    ob.rotation_mode = 'QUATERNION'
    ob.rotation_quaternion = normal.to_track_quat('Z','Y')
    decals.append(finish(ob, "Freckle", col))
for tip in tips:
    # Small, painted glints follow the closing fingertips.
    for x, y, r in [(-.008, -.014, .006), (.003, -.020, .0027)]:
        _, pos, normal, _ = hand.ray_cast(Vector((tip.x+x, tip.y+y, 1)), Vector((0, 0, -1)))
        ob = ball(pos, (r, r*1.35, .0015), 12)
        ob.rotation_mode = 'QUATERNION'
        ob.rotation_quaternion = normal.to_track_quat('Z','Y')
        decals.append(finish(ob, "Shine", 'fffde7'))
hand = join([hand, *decals])
hand.shape_key_add(name="Basis")
grip = hand.shape_key_add(name="Grip")
grip.value = 0.0
for v in grip.data:
    x, y, z = v.co
    # Opposable thumb moves toward the front of the grip. The other
    # digits curl at the knuckles and then at the distal joints.
    thumb = fade((-x-.063)/.049) * (1-fade((y-.147)/.061))
    bend = max(0, y-.137)
    angle = min(1.3, bend*7.8)
    tip = Vector((x * (1-.40*fade(bend/.15)),
                  .137 + sin(angle)*.128 + z*sin(angle) + max(0, bend-.166)*cos(angle),
                  z*cos(angle) - .128*(1-cos(angle)) - max(0, bend-.166)*sin(angle)))
    v.co = Vector((x,y,z)).lerp(tip, fade(bend/.04)*(1-thumb))
    v.co += Vector((.072, -.070, -.089))*thumb

# Bell sleeve, rolled edges and a sewn leather strap with a brass four-hole button.
coat, lapel, belt, gold, thread = 'c46b31', 'ffb653', '712934', 'ffcc2c', 'ffebb2'
cuff = []
for label, rows, col in [
    ('Sleeve', [(-.400,.116,.104),(-.252,.106,.098),(-.163,.091,.084),
                (-.132,.097,.088),(-.107,.107,.090),(-.081,.091,.077),(-.030,.081,.066)], coat),
    ('Facing', [(-.098,.085,.074),(-.092,.100,.086),(-.084,.103,.089),
                (.013,.090,.078),(.022,.082,.072),(.023,.056,.047)], lapel),
    ('Piping', [(.005,.090,.078),(.009,.094,.081),(.015,.093,.080),(.020,.086,.076)], '9f4826'),
    ('Backing', [(-.081,.101,.089),(-.073,.104,.092),(-.013,.096,.083),(-.008,.090,.076)], belt),
    ('Strap', [(-.072,.104,.091),(-.068,.107,.094),(-.022,.101,.087),(-.015,.095,.082)], 'cd5b26'),
]:
    part = tube(rows, 40)
    project_uv(part.data)
    cuff.append(finish(part, label, col))
for i in range(-9, 10):
    phi = i*.151
    for y, rx, rz in [(-.061,.107,.094),(-.025,.102,.088)]:
        p, q = [(rx*sin(t), y, rz*cos(t)) for t in [phi-.043, phi+.043]]
        cuff.append(cord(p, q, .0015, thread))
for z, r, h, col in [(.090,.035,.010,belt),(.098,.029,.009,gold),(.102,.022,.007,'c76a16')]:
    cuff.append(finish(ball((0,-.043,z),(r,r,h),28),'Button',col))
for sx in (-1,1):
    for sy in (-1,1):
        cuff.append(finish(ball((sx*.009,-.043+sy*.009,.108),(.005,.005,.002)), 'Hole','4c1d2e'))
    cuff.append(cord((-.009,-.043+.009*sx,.110),(.009,-.043-.009*sx,.110),.0022,thread))

for ob in [hand, *cuff]:
    mat = bpy.data.materials.get("Hand paint") or bpy.data.materials.new("Hand paint")
    ob.data.materials.append(mat)
attr = mat.node_tree.nodes.new('ShaderNodeVertexColor')
attr.layer_name = "Color"
mat.node_tree.links.new(attr.outputs[0],mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / 'art_source/picker_hand.blend'), compress=True)
join(cuff).name = 'TrenchSleeve'
bpy.ops.export_scene.gltf(filepath=str(ROOT / 'assets/models/picker_hand.glb'), export_format='GLB',
                          export_yup=True, export_vertex_color='ACTIVE', export_texcoords=True,
                          export_animations=False, export_morph=True)
