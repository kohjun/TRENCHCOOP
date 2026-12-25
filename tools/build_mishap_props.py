"""Blender --background --factory-startup --python tools/build_mishap_props.py

One editable vertex-colour mesh per event. The modelling coordinates below
are in metres, Y up, facing +Z. Only editable meshes are exported.
"""
from math import cos, sin, atan2, pi, tau
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector, Matrix

BASE = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.preferences.filepaths.file_preview_type = "NONE"
INK, BLACK, IVORY, WHITE, BLUE = "2b2450", "190c2a", "fff3ce", "fcffff", "327bc9"
CORAL, RED, ORANGE, GOLD, PINK = "ff6469", "e4324d", "ff702f", "ffcb25", "ff9495"
ICE, SKY, DEEP = "75f3fd", "30c7eb", "23407d"
mat = bpy.data.materials.new("Satin paint")
if not mat.node_tree:
    mat.use_nodes = True
paint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
paint.layer_name = "Color"
surf = mat.node_tree.nodes.get("Principled BSDF")
mat.node_tree.links.new(paint.outputs[0], surf.inputs["Base Color"])
surf.inputs["Roughness"].default_value = .32

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def facing(normal):
    return Z.rotation_difference(Vector(normal).normalized()).to_matrix()


def start():
    global vertices, faces, inks
    vertices, faces, inks = [], [], []


def add(mesh, pos, color, rot=None):
    # New independent parts share one surface. Per-corner paint provides
    # hard stripe boundaries without changing the normals at a seam.
    mat3 = rot if rot is not None else Matrix.Identity(3)
    bmesh.ops.recalc_face_normals(mesh, faces=list(mesh.faces))
    assert all(e.is_manifold for e in mesh.edges)
    i = len(vertices)
    mesh.verts.index_update()
    vertices.extend(mat3 @ v.co + Vector(pos) for v in mesh.verts)
    for f in mesh.faces:
        faces.append(tuple(i + v.index for v in f.verts))
        inks.append(color(f) if callable(color) else color)
    mesh.free()


def oval(p, scale, hue, rot=None, n=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=n, v_segments=n // 2, radius=1)
    bmesh.ops.scale(bm, vec=scale, verts=list(bm.verts))
    add(bm, p, hue, rot)


def box(p, dims, r, color, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=dims, verts=list(bm.verts))
    bmesh.ops.bevel(bm, geom=list(bm.edges), affect="EDGES", offset=r, segments=3)
    add(bm, p, color, rot)


def disk(p, radius, depth, color, normal=Z, top=None, bevel=.004, n=24):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=n,
                          radius1=radius, radius2=radius if top is None else top, depth=depth)
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if abs(e.verts[0].co.z-e.verts[1].co.z) < 1e-5],
                    affect="EDGES", offset=bevel, segments=2)
    add(bm, p, color, facing(normal))


def pipe(a, b, radius, color):
    a, b = Vector(a), Vector(b)
    disk(a.lerp(b, .5), radius, (b-a).length, color, b-a, bevel=radius*.36, n=10)


def ring(p, r, tube, color, normal=Z, n=32):
    bm = bmesh.new()
    rows = []
    for i in range(n):
        along = tau*i/n
        radial = X*cos(along) + Y*sin(along)
        rows.append([bm.verts.new(radial*(r+tube*cos(tau*j/8))+Z*tube*sin(tau*j/8)) for j in range(8)])
    for i in range(n):
        for j in range(8):
            bm.faces.new([rows[i-1][j-1], rows[i][j-1], rows[i][j], rows[i-1][j]])
    add(bm, p, color, facing(normal))


def finish(name):
    low = Vector(min(p[i] for p in vertices) for i in range(3))
    high = Vector(max(p[i] for p in vertices) for i in range(3))
    mid = low.lerp(high, .5)
    centered = [(v-mid)/max(high-low) for v in vertices]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(x, -z, y) for x, y, z in centered], [], faces)
    assert not mesh.validate(verbose=True)
    color = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    palette = {h: tuple(c/255 for c in bytes.fromhex(h)) + (1.,) for h in set(inks)}
    for face, hue in zip(mesh.polygons, inks):
        face.use_smooth = len(face.vertices) <= 4
        for i in face.loop_indices:
            color.data[i].color_srgb = palette[hue]
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location.x = 1.32*(len(bpy.data.objects)-2)
    print("PROP", name, len(vertices), "vertices", len(faces), "faces", len(palette), "colors. Manifold components")


def melon():
    start()
    # The flat cut face, pith and rind meet along the same closed loop.
    axis = Vector((.49, .51, .89)).normalized()
    turn = facing(axis)
    radius, cut = .465, .71
    top, rim = radius*cos(cut), radius*sin(cut)
    bm = bmesh.new()
    rings = []
    for ratio in (0.82, 0.94):
        rings.append((rim*ratio, top))
    for j in range(29):
        t = cut + (pi-cut)*j/29
        rings.append((radius*sin(t), radius*cos(t)))
    rows = [[bm.verts.new((r*cos(tau*i/72), r*sin(tau*i/72), z)) for i in range(72)] for r, z in rings]
    bm.faces.new(rows[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(72):
            bm.faces.new([a[i-1], b[i-1], b[i], a[i]])
    pole = bm.verts.new(-Z*radius)
    for i in range(72):
        bm.faces.new([rows[-1][i-1], rows[-1][i], pole])

    def rind(face):
        p = face.calc_center_median()
        if abs(p.z-top) < .00001:
            if p.length < .39:
                return CORAL
            return IVORY if p.length < .45 else "adf37c"
        x, y, z = turn @ p
        stripe = cos(atan2(z, x)*10 + sin(y*27)*.66)
        return "145945" if stripe < -.28 else ("37a964" if stripe < .36 else "8dd33a")

    add(bm, (0, 0, 0), rind, turn)
    for i in range(8):
        a = tau*i/8 + .08
        p = axis*(top+.004) + turn @ Vector((.191*cos(a), .191*sin(a), 0))
        oval(p, (.016, .035, .011), BLACK, turn @ Matrix.Rotation(a-pi/2, 3, "Z"), 12)
    for s in (-1, 1):
        p = axis*(top+.004) + turn @ Vector((s*.064, .019, 0))
        oval(p, (.026, .037, .011), INK, turn)
        oval(p + turn @ Vector((-.006, .012, .012)), (.008, .009, .005), WHITE, turn, 10)
        oval(axis*(top+.005)+turn @ Vector((s*.094, -.023, 0)), (.023, .009, .004), PINK, turn, 12)
        pipe(axis*(top+.008)+turn @ Vector((0, -.056, 0)),
             axis*(top+.008)+turn @ Vector((s*.028, -.039, 0)), .009, INK)
    # Small grocer stamp on the uncut skin with three raised price bars.
    label = Vector((-.45, -.21, .88)).normalized()
    disk(label*.459, .104, .022, IVORY, label)
    ring(label*.471, .089, .007, RED, label)
    for i in (-1, 0, 1):
        box(label*.473 + facing(label) @ (X*i*.031), (.021 if i else .013, .083, .009), .004, INK, facing(label))
    pipe((0,.421,0),(-.038,.523,.009),.032, "456633")
    oval((.056,.495,.016),(.105,.028,.053),"77b934", Matrix.Rotation(.33, 3, "Z"))
    finish("Melon")


def cooler():
    start()
    box((0,.03,0),(.89,.61,.68),.085,DEEP)
    box((0,.05,0),(.91,.55,.69),.067,BLUE)
    box((0,.346,0),(.986,.148,.738),.046,IVORY)
    box((0,.418,0),(.90,.056,.65),.026,ICE)
    box((0,-.245,0),(.96,.096,.714),.027,INK)
    for s in (-1,1):
        for q in (-1,1):
            p = Vector((s*.32,-.38,q*.24))
            box((s*.32,-.30,q*.24),(.154,.132,.129),.021,DEEP)
            disk(p,.107,.103,INK,Z,bevel=.014)
            disk(p+Z*q*.054,.052,.018,ICE)
            disk(p+Z*q*.066,.021,.015,IVORY)
            box((s*.344,.042,q*.343),(.069,.45,.04),.014,SKY)
            box((s*.299,.287,q*.371),(.126,.151,.056),.019,INK)
            box((s*.299,.287,q*.403),(.097,.12,.023),.011,GOLD)
            box((s*.299,.307,q*.414),(.065,.018,.015),.007,ORANGE)
        box((s*.458,.13,0),(.074,.11,.37),.032,INK)
        box((s*.484,.11,0),(.056,.074,.32),.025,GOLD)
        for j in range(3):
            box((s*.456,-.05-.05*j,0),(.015,.022,.39),.006,DEEP)
        center = Vector((0,.032,s*.356))
        disk(center,.209,.036,DEEP)
        disk(center+s*.018*Z,.185,.03,SKY)
        for j in range(6):
            direction = Matrix.Rotation(tau*j/6, 3, "Z")
            c = center+s*.038*Z
            pipe(c, c+direction @ (Y*.153), .014, WHITE)
            for wing in (-1,1):
                pipe(c+direction @ (Y*.077), c+direction @ (Y*.12+X*wing*.043), .011, WHITE)
    box((0,.445,0),(.411,.034,.135),.014,DEEP)
    box((0,.467,0),(.31,.036,.095),.016,GOLD)
    finish("Cooler")


def duck():
    start()
    oval((0,-.19,-.035),(.376,.27,.416),GOLD,n=32)
    oval((0,-.153,-.364),(.147,.158,.138),GOLD)
    oval((0,.18,.063),(.337,.312,.32),GOLD,n=36)
    oval((0,.127,.371),(.184,.056,.135),ORANGE,n=24)
    oval((0,.149,.373),(.186,.023,.14),RED,n=24)
    oval((0,.183,.373),(.191,.058,.146),"ff8928",n=24)
    ring((0,.011,.033),.344,.063,IVORY,Y,48)
    ring((0,-.013,.033),.382,.023,SKY,Y,48)
    # An open hard helmet leaves the expression unobstructed.
    ring((0,.196,.069),.356,.035,IVORY,Z,48)
    ring((0,.196,.089),.336,.018,ICE,Z,48)
    oval((0,.235,-.046),(.365,.319,.258),IVORY,n=32)
    for s in (-1,1):
        oval((s*.155,.251,.339),(.042,.061,.029), BLACK, n=20)
        oval((s*.155-.012,.267,.364),(.013,.016,.01), WHITE, n=12)
        oval((s*.213,.172,.313),(.042,.017,.016),PINK)
        oval((s*.298,-.205,.08),(.159,.101,.22), ORANGE, Matrix.Rotation(s*.42,3,"Z"),20)
        oval((s*.308,-.187,.11),(.157,.096,.19),GOLD, Matrix.Rotation(s*.42,3,"Z"),20)
        disk((s*.355,.20,.052),.113,.105,INK,X)
        disk((s*.408,.20,.052),.092,.03,SKY,X)
        disk((s*.423,.20,.052),.053,.029,ICE,X)
        # Two independent exhaust bells with inset blue nozzles.
        p = Vector((s*.23,-.107,-.336))
        disk(p,.124,.38,IVORY,Y,bevel=.018)
        ring(p+.092*Y,.12,.018,SKY,Y)
        disk(p-.207*Y,.119,.095,DEEP,Y,top=.09)
        disk(p-.256*Y,.091,.014,ICE,Y)
        disk(p-.264*Y,.062,.012,BLUE,Y)
    pipe((-.355,.275,.035),(-.418,.477,.035),.017, INK)
    oval((-.418,.477,.035),(.051,.051,.051),CORAL)
    oval((-.166,.476,.185),(.039,.014,.021),IVORY)
    finish("Duck")


melon()
cooler()
duck()
bpy.ops.wm.save_as_mainfile(filepath=str(BASE / "art_source/mishap_props.blend"), compress=True)
for ob in bpy.context.scene.objects:
    ob.location = (0, 0, 0)
bpy.ops.export_scene.gltf(filepath=str(BASE / "assets/models/mishap_props.glb"), export_format="GLB",
                         export_vertex_color="ACTIVE", export_texcoords=False, export_animations=False,
                         export_yup=True)
