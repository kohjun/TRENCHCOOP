"""Build Trenchcoop's articulated neighbourhood shopkeepers and featured goods.

Run Blender --background --factory-startup --python tools/build_mart_crew.py
Each mesh origin is a pivot for the in-game animation in GuardNPC.gd. The
Blender scene keeps the characters side by side. Exports stand at the origin.
"""
from math import sin, cos, pi, tau, copysign
from pathlib import Path

import bpy
from mathutils import Euler, Vector

ROOT = Path(__file__).resolve().parents[1]
MODEL_DIR = ROOT / "assets" / "models"
SOURCE_DIR = ROOT / "art_source"
SOURCE_DIR.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

INK = "311D36"
WHITE = "FFF9E9"
GOLD = "FFC53A"
LEAF = "42B36E"
PINK = "FF8D88"
TROUSER = "304269"
palette = {}


def paint(hex_code):
    if hex_code not in palette:
        m = bpy.data.materials.new("Candy " + hex_code)
        if not m.use_nodes:
            m.use_nodes = True
        shader = m.node_tree.nodes.get("Principled BSDF")
        color = [pow(int(hex_code[i:i + 2], 16) / 255, 2.2) for i in (0, 2, 4)] + [1.]
        m.diffuse_color = color
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Roughness"].default_value = .49
        palette[hex_code] = m
    return palette[hex_code]


def signed_power(x, k):
    return copysign(abs(x) ** k, x)


class Part:
    """Combine contiguous coloured details into one mesh per moving body part."""

    def __init__(self, name, pivot=(0, 0, 0), parent=None):
        self.name = name
        self.pivot = Vector(pivot)
        self.parent = parent
        self.verts, self.faces, self.indices, self.materials = [], [], [], []

    def face(self, indices, color):
        if color not in self.materials:
            self.materials.append(color)
        self.faces.append(indices)
        self.indices.append(self.materials.index(color))

    def bulb(self, pos, radius, color, k=1., rot=(0, 0, 0), n=16, squash=0.):
        # Soft superellipsoid, with an optional teardrop taper.
        rx, ry, rz = radius
        offset, orient = Vector(pos) - self.pivot, Euler(rot).to_matrix()
        rings = n // 2
        start = len(self.verts)
        self.verts.append(offset + orient @ Vector((0, 0, -rz)))
        for j in range(1, rings):
            t = pi * j / rings - pi / 2
            z = signed_power(sin(t), k)
            r = signed_power(cos(t), k) * (1. - z * squash)
            for i in range(n):
                a = tau * i / n
                p = (rx * r * signed_power(cos(a), k), ry * r * signed_power(sin(a), k), rz * z)
                self.verts.append(offset + orient @ Vector(p))
        top = len(self.verts)
        self.verts.append(offset + orient @ Vector((0, 0, rz)))
        for i in range(n):
            a, b = start + 1 + i, start + 1 + (i + 1) % n
            self.face((start, b, a), color)
            for j in range(rings - 2):
                self.face((a, b, b + n, a + n), color)
                a, b = a + n, b + n
            self.face((a, b, top), color)

    def pipe(self, path, r, color):
        # Swept round tube. Paths used here run mostly parallel to the face.
        p = [Vector(v) - self.pivot for v in path]
        n = 8
        for i, center in enumerate(p):
            t = (p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]).normalized()
            right = t.cross(Vector((0, 1, 0))).normalized()
            up = t.cross(right)
            start = len(self.verts)
            for j in range(n):
                a = tau * j / n
                self.verts.append(center + r * (cos(a) * right + sin(a) * up))
            if i:
                for j in range(n):
                    a, b = start + j, start + (j + 1) % n
                    self.face((a - n, b - n, b, a), color)
        for point in [path[0], path[-1]]:
            self.bulb(point, (r, r, r), color, n=8)

    def make(self, collection):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        for color in self.materials:
            mesh.materials.append(paint(color))
        for poly, idx in zip(mesh.polygons, self.indices):
            poly.material_index, poly.use_smooth = idx, True
        mesh.update()
        self.obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(self.obj)
        self.obj.location = self.pivot
        if self.parent:
            self.obj.parent = self.parent.obj
            self.obj.location -= self.parent.pivot


def crew(kind, shirt, apron, hair, skin, accent):
    prefix = kind + "_"
    clerk, glasses = kind == "clerk", kind == "berry"
    badge = "FE605B" if clerk else "8461E1" if glasses else "FF8E2D"
    blush = "E28169" if glasses else PINK
    body = Part(prefix + "Body")
    body.bulb((0, 0, .91), (.373, .299, .402), shirt, .83, n=24, squash=.13)
    body.bulb((0, .005, 1.27), (.148, .136, .15), skin)
    body.bulb((0, .036, 1.235), (.222, .203, .056), WHITE)
    # Fabric overalls with a stitched pocket and a tiny name tag.
    body.bulb((0, .209, .89), (.315, .13, .33), apron, .58, n=24, squash=.18)
    body.bulb((0, .341, .78), (.176, .025, .094), accent, .49)
    body.bulb((0, .362, .852), (.174, .013, .014), WHITE, .46, n=12)
    for i in range(6):
        body.bulb(((i - 2.5) * .05, .362, .707), (.012, .004, .004), WHITE, .6, n=8)
    body.bulb((-.112, .344, 1.018), (.091, .019, .051), WHITE, .42)
    body.bulb((-.162, .365, 1.018), (.022, .008, .025), badge, n=10)
    body.bulb((-.078, .365, 1.018), (.038, .007, .009), INK, .45, n=8)
    for s in (-1, 1):
        body.bulb((.167*s, .18, 1.194), (.055, .060, .167), apron, .46, (.98, -.08*s, 0))
        body.bulb((.174*s, .327, 1.14), (.029, .015, .029), GOLD)
    head = Part(prefix + "Head", (0, 0, 1.325), body)
    eyes = Part(prefix + "Eyes", (0, .35, 1.66), head)
    brows = Part(prefix + "Brows", (0, .36, 1.794), head)
    smile = Part(prefix + "Smile", (0, .36, 1.493), head)
    gasp = Part(prefix + "Gasp", (0, .36, 1.493), head)
    head.bulb((0, .01, 1.652), (.427, .37, .363), skin, .90, n=32)
    head.bulb((0, -.109, 1.722), (.452, .342, .356), hair, .9, n=24)
    # Button nose, open and closed mouth poses.
    head.bulb((0, .395, 1.579), (.055, .045, .039), blush)
    smile.pipe([(.016 * i, .359 - .001*i*i, 1.475 + .0016*i*i) for i in range(-4, 5)], .012, INK)
    gasp.bulb((0, .351, 1.48), (.043, .019, .064), INK)
    gasp.bulb((0, .367, 1.455), (.027, .009, .017), PINK)
    parts = [body, head, eyes, brows, smile, gasp]
    for side, s in [("Left", -1), ("Right", 1)]:
        leg = Part(prefix + "Leg" + side, (.166*s, 0, .58), body)
        leg.bulb((.166*s, 0, .374), (.134, .128, .267), TROUSER, .61)
        leg.bulb((.166*s, 0, .22), (.141, .134, .046), "475888", .58)
        leg.bulb((.166*s, .052, .112), (.145, .217, .097), WHITE, .67)
        leg.bulb((.166*s, .052, .049), (.154, .223, .037), accent, .44)
        leg.bulb((.166*s, .054, .024), (.154, .225, .023), INK, .52)
        for j in range(2):
            leg.bulb((.166*s, .118 + .044*j, .198 - j*.01), (.083, .013, .013), shirt, n=10)
        arm = Part(prefix + "Arm" + side, (.347*s, 0, 1.152), body)
        arm.bulb((.411*s, 0, .999), (.125, .123, .266), shirt, .87, (.18, -.34*s, 0))
        arm.bulb((.474*s, .038, .803), (.112, .112, .048), accent, .64, (.18, -.34*s, 0))
        arm.bulb((.506*s, .094, .709), (.116, .105, .119), skin)
        arm.bulb((.448*s, .16, .756), (.049, .052, .076), skin, rot=(.49, -.38*s, 0))
        parts += [leg, arm]
        head.bulb((.412*s, -.008, 1.597), (.079, .068, .103), skin)
        head.bulb((.436*s, .041, 1.596), (.037, .031, .053), blush)
        head.bulb((.388*s, .11, 1.756), (.073, .092, .158), hair, rot=(0, .03*s, 0))
        if clerk:
            head.bulb((.435*s, -.191, 1.507), (.171, .16, .20), hair, .88, (.04, -.31*s, 0))
            head.bulb((.4*s, -.139, 1.594), (.11, .16, .053), GOLD)
            head.bulb((.433*s, .04, 1.52), (.026, .032, .035), GOLD)
        head.bulb((.264*s, .308, 1.566), (.071, .033, .042), blush, rot=(0, 0, -.48*s))
        for j in range(3):
            head.bulb((s*(.227 + .031*j), .343 - .011*j, 1.57 + .014*(j % 2)), (.007, .007, .007), "B65048", n=8)
        eyes.bulb((.149*s, .365, 1.666), (.053, .028, .078), INK, .88, n=20)
        eyes.bulb((.149*s - .014, .39, 1.693), (.019, .01, .021), WHITE, n=12)
        eyes.bulb((.149*s + .016, .39, 1.633), (.008, .007, .010), WHITE, n=10)
        brows.pipe([(s * (.1 + .02*i), .356 - .006*i, 1.789 + .012*sin(pi*i/5)) for i in range(6)], .015, hair)
        if glasses:
            head.pipe([(.16*s + .127*cos(tau*i/24), .410, 1.658 + .117*sin(tau*i/24)) for i in range(25)], .015, "443052")
        for j in range(2):
            head.bulb((s*(.29 + j*.046), .254-j*.053, 1.807), (.078, .084, .082), hair)
    if glasses:
        head.pipe([(-.04, .409, 1.68), (0, .419, 1.69), (.04, .409, 1.68)], .014, INK)
    # Puffy market cap, piping, badge and double leaf.
    head.bulb((0, -.004, 1.944), (.464, .43, .245), shirt, .88, n=32)
    head.bulb((0, .34, 1.882), (.39, .219, .044), accent, .75, (-.06, 0, 0), 24)
    head.bulb((0, .34, 1.895), (.39, .218, .041), shirt, .75, (-.06, 0, 0), 24)
    head.bulb((0, 0, 2.19), (.057, .053, .037), accent)
    head.bulb((0, .407, 2.026), (.108, .039, .104), WHITE)
    head.bulb((0, .438, 2.013), (.071, .024, .065), badge, squash=-.19 if clerk else .12)
    head.bulb((-.025, .46, 2.039), (.015, .009, .014), WHITE, n=10)
    head.bulb((.032, .44, 2.084), (.045, .017, .021), LEAF, rot=(0, -.43, 0))
    head.bulb((-.018, .44, 2.081), (.032, .014, .016), "84D456", rot=(0, .42, 0))
    collection = bpy.data.collections.new("Crew " + kind.title())
    bpy.context.scene.collection.children.link(collection)
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.make(collection)
        part.obj.select_set(True)
    bpy.context.view_layer.objects.active = body.obj
    bpy.context.view_layer.update()
    # The cashier in this old ensemble is for reference. Rebuilding patrols
    # must leave the new animated proprietor at the till.
    dest = MODEL_DIR / ("crew_" + kind + ".glb")
    if clerk:
        dest = SOURCE_DIR / "cast_variants" / "original" / "clerk.glb"
        dest.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(dest),
                              export_format="GLB", use_selection=True, export_animations=False,
                              export_texcoords=False, export_tangents=False)
    gasp.obj.hide_set(True)
    return body.obj


def package(kind):
    # White is the only material recoloured at runtime. Ornament, foil,
    # chocolate features, the sticker and paper seams retain their colours.
    stock = "FFFFFF"
    foil = "BED4E5"
    m = Part("Pack_" + kind)
    if kind == "flatbox":
        m.bulb((0, 0, .057), (.219, .215, .057), stock, .24, n=24)
        m.bulb((0, 0, .089), (.224, .22, .013), WHITE, .26, n=24)
        m.bulb((0, 0, .112), (.23, .227, .023), stock, .24, n=24)
        # A baked cookie with chocolate chips stamped onto the lid.
        m.bulb((0, 0, .134), (.16, .16, .008), WHITE, n=24)
        m.bulb((0, 0, .14), (.137, .137, .01), GOLD, n=24)
        for j in range(8):
            a = j*tau/8
            m.bulb((.1*cos(a), .1*sin(a), .149), (.018, .018, .004), "7A432A", n=10)
        for dx in [-.16, .16]:
            for s in [-1, 1]:
                m.bulb((dx, s*.216, .078), (.024, .014, .049), GOLD, .36, n=12)
        y, h, scale = -.225, .064, .76
    elif kind == "carton":
        m.bulb((0,0,.138), (.134,.131,.138), stock, .19, n=24)
        # Creased gable roof with a sealed top and drinking cap.
        for s in [-1, 1]:
            m.bulb((0, .065*s, .309), (.136,.085,.019), stock, .22, (-s*.57,0,0), 16)
            m.bulb((s*.13, 0, .295), (.009,.088,.043), WHITE, .41, n=12)
        m.bulb((0,0,.362), (.135,.011,.02), WHITE, .25, n=16)
        m.bulb((.052,-.063,.324), (.039,.037,.018), WHITE, .82, (.59,0,0))
        m.bulb((0,0,.038), (.135,.132,.011), WHITE, .19)
        for s in [-1, 1]:
            m.bulb((.055*s,-.137,.225), (.024,.016,.036), WHITE, .81, (0,s*.7,0))
        y, h, scale = -.144, .15, 1.1
    else:
        # Lathed cans with recessed metal lids and a gold pull tab.
        profile = [(0,.09), (.016,.103), (.03,.107), (.051,.121), (.28,.121), (.3,.105), (.328,.099)]
        n = 32
        for j, (z, radius) in enumerate(profile):
            for i in range(n):
                a = tau*i/n
                m.verts.append(Vector((cos(a)*radius, sin(a)*radius, z)))
            if j:
                for i in range(n):
                    a, b = (j-1)*n+i, (j-1)*n+(i+1)%n
                    m.face((a,b,b+n,a+n), foil if j in [1,2,6] else stock)
        m.face(tuple(reversed(range(n))), foil)
        m.face(tuple(range(n*6,n*7)), foil)
        for z, r in [(.015,.10),(.328,.105),(.065,.122),(.26,.122)]:
            m.pipe([(r*cos(tau*i/n),r*sin(tau*i/n),z+.001*sin(tau*i/n)) for i in range(n+1)], .006, WHITE)
        m.bulb((0,0,.338), (.03,.059,.009), GOLD, .54)
        m.bulb((0,.019,.347), (.015,.022,.002), INK)
        y, h, scale = -.135, .162, 1.08
    # Enamel smile, blush and foil sparkle make the mystery goods stand out.
    k = scale
    m.bulb((0,y+.007,h), (.092*k, .016, .053*k), WHITE, .84)
    for s in [-1, 1]:
        m.bulb((.042*s*k,y-.012,h+.006*k), (.009*k,.006,.016*k), INK, n=10)
        m.bulb((.061*s*k,y-.008,h-.009*k), (.011*k,.006,.006*k), PINK, n=10)
    m.pipe([(.006*i*k,y-.011,h+k*(.0015*i*i-.01)) for i in range(-3,4)], .004, INK)
    collection = bpy.data.collections.new("Merch " + kind.title())
    bpy.context.scene.collection.children.link(collection)
    bpy.ops.object.select_all(action="DESELECT")
    m.make(collection)
    m.obj.select_set(True)
    bpy.context.view_layer.objects.active = m.obj
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=str(MODEL_DIR / ("snack_" + kind + ".glb")),
                              export_format="GLB", use_selection=True, export_animations=False,
                              export_texcoords=False, export_tangents=False)
    return m.obj


for i, product in enumerate(("carton", "flatbox", "can")):
    package(product).location = ((i-1)*.65, 0, 2.66)
crew("citrus", "13AC8A", "FFA436", "6E3529", "FFCE98", "E46426").location.x = -1.5
crew("berry", "5580E9", "AABBFF", "37253E", "C98361", "5351A0").location.x = 1.5
crew("clerk", "F75266", "FFD16B", "763248", "FFCCA7", "D43949")
bpy.ops.object.select_all(action="DESELECT")
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE_DIR / "mart_crew.blend"), compress=True)
