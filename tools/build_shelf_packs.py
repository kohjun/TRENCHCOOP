"""Build the 18 editable shell meshes in shelf_packs.blend and their Godot GLBs.

blender --background --factory-startup --python-exit-code 1 --python tools/build_shelf_packs.py

All measurements below are millimetres. The front faces Blender -Y (Godot +Z).
The four panels are faces of the actual hull, sharing vertices and normals.
Each side reads upright from outside and has its own full 0..1 UV island.
Godot selects the printed artwork and BODY/TRIM colors when stocking a shelf.
"""
from math import sin, cos, tau, copysign
from pathlib import Path

import bpy
from mathutils import Euler, Vector

ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / "assets" / "models"
SOURCE = ROOT / "art_source"
MODELS.mkdir(exist_ok=True, parents=True)
SOURCE.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.context.preferences.filepaths.file_preview_type = 'NONE'

B, T, P, E, F, D = "BODY", "TRIM", "PRINT", "Enamel", "Foil", "Graphite"
SIDE, BACK = "SIDE_PRINT", "BACK_PRINT"
# Preserve the stocked width and depth on shells where the old raised
# stripes and barcodes contributed to the footprint. The wrapper now
# follows the surface itself and the floor pivot is still at z=0.
PRINTED_MM = {
    "carton": (296,232), "cheese": (350,240), "butter": (382,238),
    "bag": (368,217.249), "cereal": (314,150), "pouch": (342,214),
    "bar": (284,98), "soda": (278,278), "jar": (328,328),
    "jug": (388,238), "glass": (242,243), "tea": (276,194),
}
paints = {}
for name, hex_code in [(B, "45B6AD"), (T, "FA7648"), (P, "FFE37D"),
                       (SIDE, "F5C18A"), (BACK, "FDF1BE"),
                       (E, "FFF6D9"), (F, "C4D7EF"), (D, "403755")]:
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    color = [pow(int(hex_code[i:i+2], 16)/255, 2.2) for i in (0, 2, 4)] + [1.]
    mat.diffuse_color = color
    surf = mat.node_tree.nodes.get("Principled BSDF")
    surf.inputs["Base Color"].default_value = color
    surf.inputs["Roughness"].default_value = .24 if name == F else .45
    surf.inputs["Metallic"].default_value = .65 if name == F else .04
    paints[name] = mat


def signed(x, k):
    return 0. if abs(x) < 1e-7 else copysign(abs(x)**k, x)


def print_panels(n, half, k):
    """One material and two horizontal UVs for each edge around the hull.

    The cylindrical packs have a wider front than the boxes. Keep that front
    and give the opposite direction an identical span. Project horizontally
    in each face's own frame so that its text reads correctly around corners.
    """
    assert n % 4 == 0 and 0 < half < n//4
    panels = []
    for material in (P, SIDE, BACK, SIDE):
        radius = n//4 - half if material == SIDE else half
        edge = signed(sin(tau * radius / n), k)
        u = [.5 + .5 * signed(sin(tau * i / n), k) / edge
             for i in range(-radius, radius + 1)]
        panels.extend((material, left, right) for left, right in zip(u, u[1:]))
    assert len(panels) == n
    return panels


class Pack:
    def __init__(self, key):
        self.key = key
        self.vertices = []
        self.faces = []
        self.channels = []
        self.uvs = []
        self.smooth = []

    def polygon(self, vertices, color, uv=None, smooth=True):
        self.faces.append(tuple(vertices))
        self.channels.append(color)
        self.uvs.extend(uv if uv else [(0., 0.)]*len(vertices))
        self.smooth.append(smooth)

    def hull(self, rows, k=1., n=24, at=(0, 0, 0), rot=(0., 0., 0.), rib=0.):
        """Rows are (height, x radius, y radius, material of previous band[, x center]).
        Rounded square profiles and lathed profiles share the same band topology.
        """
        p = Vector(at)
        axis = Euler(rot).to_matrix()
        half = n//6 if k > .65 else n//8
        bands = [i for i, row in enumerate(rows) if row[3] == P]
        if bands:
            lo, hi = rows[bands[0]-1][0], rows[bands[-1]][0]
            assert hi > lo and bands == list(range(bands[0], bands[-1] + 1))
            panels = print_panels(n, half, k)
        for j, row in enumerate(rows):
            z, rx, ry, color = row[:4]
            cx = row[4] if len(row) > 4 else 0.
            top = len(self.vertices)
            for i in range(n):
                angle = tau*(i-half)/n
                fluting = 1. - (rib if i % 2 else 0.)
                point = Vector((cx+rx*signed(sin(angle), k)*fluting,
                                -ry*signed(cos(angle), k)*fluting, z))
                self.vertices.append(p+axis @ point)
            if not j:
                self.polygon(reversed_tuple(top, n), color, smooth=False)
                continue
            if color == P:
                v0, v1 = (rows[j-1][0]-lo)/(hi-lo), (z-lo)/(hi-lo)
            for i in range(n):
                a, b = top+i, top+(i+1)%n
                ids = (a-n, b-n, b, a)
                if color == P:
                    material, u0, u1 = panels[i]
                    self.polygon(ids, material, [(u0,v0),(u1,v0),(u1,v1),(u0,v1)])
                else:
                    self.polygon(ids, color)
        self.polygon(range(top, top+n), rows[-1][3], smooth=False)

    def disc(self, z, radius, depth, height, color, x=0, y=0, k=1., n=20):
        self.hull([(z, radius*.92, depth*.92, color),
                   (z+height*.25, radius, depth, color),
                   (z+height*.8, radius, depth, color),
                   (z+height, radius*.93, depth*.93, color)],
                  k=k, n=n, at=(x, y, 0))

    def closure(self, base, r, h, at=(0, 0, 0), rot=(0, 0, 0), ridged=True):
        # Snap ring, coloured grip, inset screw cap.
        self.hull([(base, r*.86, r*.86, E), (base+4, r*1.04, r*1.04, E),
                   (base+9, r*1.04, r*1.04, E), (base+11, r*.94, r*.94, B)],
                  n=20, at=at, rot=rot)
        self.hull([(base+10, r*.93, r*.93, T),
                   (base+14, r, r, T), (base+h-4, r, r, T),
                   (base+h, r*.94, r*.94, T)],
                  n=40 if ridged else 20, at=at, rot=rot, rib=.049 if ridged else 0.)

    def tube(self, path, width, color, n=10):
        path = [Vector(p) for p in path]
        start = len(self.vertices)
        for j, pos in enumerate(path):
            tangent = (path[min(j+1, len(path)-1)]-path[max(j-1, 0)]).normalized()
            right = tangent.cross(Vector((0., 1., 0.))).normalized()
            up = tangent.cross(right)
            idx = len(self.vertices)
            for i in range(n):
                a = tau*i/n
                self.vertices.append(pos + width*(cos(a)*right+sin(a)*up))
            if j:
                for i in range(n):
                    a, b = idx+i, idx+(i+1)%n
                    self.polygon((a-n, b-n, b, a), color)
        self.polygon(reversed_tuple(start, n), color, smooth=False)
        self.polygon(range(idx,idx+n), color, smooth=False)

    def edge_seal(self, width, low, high, flip=False, teeth=16):
        # Saw-cut foil edge with a second narrow heat-seal line.
        start = len(self.vertices)
        for i in range(teeth*2+1):
            x = -width + width*i/teeth
            inset = (i % 2)*5
            z1, z2 = (low+inset, high) if flip else (low, high-inset)
            self.vertices.extend([Vector((x,y,z)) for y,z in [(-7,z1),(-7,z2),(7,z2),(7,z1)]])
            base = start+4*i
            if not i:
                self.polygon(range(base,base+4), T, smooth=False)
            else:
                for side in range(4):
                    a, b = base+side, base+(side+1)%4
                    self.polygon((a-4,a,b,b-4), T, smooth=False)
        self.polygon(reversed_tuple(base,4), T, smooth=False)
        h = high-10 if flip else low+6
        self.hull([(h,width*.98,8,E),(h+4,width*.98,8,E)], k=.14, n=12)

    def finish(self, number, group):
        # Center asymmetric handles too. Keep the floor pivot exact on every pack.
        lower = [min(p[i] for p in self.vertices) for i in range(3)]
        upper = [max(p[i] for p in self.vertices) for i in range(3)]
        span = [upper[i]-lower[i] for i in range(3)]
        if self.key in PRINTED_MM:
            for i, target in enumerate(PRINTED_MM[self.key]):
                assert abs(target-span[i]) <= 2.01
                factor = target/span[i]
                for point in self.vertices:
                    point[i] *= factor
                lower[i] *= factor
                upper[i] *= factor
                span[i] = target
        print(f"{self.key} dimensions mm: {span}")
        assert max(span) <= 470 and span[1] <= 350 and span[0] <= 400
        pivot = Vector(((lower[0]+upper[0])*.5, (lower[1]+upper[1])*.5, lower[2]))
        self.vertices = [(v-pivot)*.001 for v in self.vertices]
        name = "grocery_" + self.key
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        channels = [ch for ch in paints if ch in self.channels]
        assert all(ch in channels for ch in (P, BACK, SIDE, B, T))
        for channel in channels:
            mesh.materials.append(paints[channel])
        for poly, ch, smooth in zip(mesh.polygons, self.channels, self.smooth):
            poly.material_index = channels.index(ch)
            poly.use_smooth = smooth
        layer = mesh.uv_layers.new(name="Label")
        assert len(layer.data) == len(self.uvs)
        for loop, uv in zip(layer.data, self.uvs):
            loop.uv = uv
        mesh.update()
        assert not mesh.validate()
        assert all(f.area > 1.e-10 for f in mesh.polygons)
        obj = bpy.data.objects.new(name, mesh)
        group.objects.link(obj)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.context.view_layer.update()
        bpy.ops.export_scene.gltf(filepath=str(MODELS / (name + ".glb")),
                                  export_format="GLB", use_selection=True, export_animations=False,
                                  export_texcoords=True, export_tangents=False)
        obj.select_set(False)
        obj.location = ((number%6-2.5)*.57, 0., (2-number//6)*.63)


def reversed_tuple(start, n):
    return tuple(range(start+n-1, start-1, -1))


def build(key):
    p = Pack(key)
    if key == "carton":
        p.hull([(0,136,103,B),(8,147,115,T),(28,147,115,T),
                (36,147,115,E),(303,147,115,P),(318,147,115,B),
                (407,144,10,T),(415,144,9,E),(438,144,9,E),
                (443,141,7,E)], k=.145)
        p.closure(-15,41,40,at=(56,-65,359),rot=(.88,0,0))
    elif key == "cup":
        p.hull([(0,102,102,B),(7,111,111,T),(23,111,111,T),(31,114,114,E),
                (240,149,149,P),(252,150,150,B),(262,145,145,E),
                (273,162,162,T),(277,170,170,T),(283,170,170,T),
                (286,168,168,F),(292,162,162,E)], n=32)
        p.disc(292,136,136,4,B,n=28)
        p.disc(289,38,28,8,F,x=108,y=-108,k=.34,n=12)
        p.disc(296,18,10,4,E,x=112,y=-107,k=.5,n=12)
    elif key == "tub":
        p.hull([(0,145,108,T),(7,158,120,T),(27,160,122,B),(35,161,123,E),
                (247,181,144,P),(253,182,145,B),(265,184,147,E),
                (270,193,155,T),(277,195,157,T),(302,195,157,T),
                (309,189,151,T),(311,178,140,T),(304,170,132,E),
                (303,166,128,B)], k=.55)
        p.disc(303,98,84,6,T,k=.9)
        p.disc(309,66,58,3,E)
    elif key == "cheese":
        p.hull([(0,146,87,T),(15,162,106,T),(34,170,115,E),
                (60,174,119,B),(228,174,119,P),(246,172,118,B),
                (270,160,109,E),(293,138,91,T),(308,95,65,T),
                (311,65,47,B)], k=.34)
        for x,y,r in [(-55,17,21),(29,-12,18),(6,38,12)]:
            p.disc(307,r,r,7,E,x=x,y=y,n=12)
    elif key == "pudding":
        p.hull([(0,121,121,B),(7,132,132,T),(30,136,136,T),
                (39,140,140,E),(219,150,150,P),(226,150,150,B),
                (233,162,162,E),(242,171,171,T),(256,171,171,T),
                (261,163,163,E),(270,157,157,F),(284,151,151,T),
                (302,147,147,B),(316,135,135,B),(325,121,121,T),
                (331,109,109,T)], n=40, rib=.045)
        p.disc(331,71,71,5,E)
        p.disc(336,45,45,4,T)
    elif key == "butter":
        p.hull([(0,162,94,F),(12,181,112,F),(31,190,118,T),
                (43,190,118,E),(213,190,118,P),(221,190,118,E),
                (246,190,118,T),(256,187,115,F),(268,172,100,F)], k=.21)
        p.disc(266,155,85,7,B,k=.24)
        p.disc(273,95,53,6,E,k=.35)
    elif key == "bag":
        p.edge_seal(180,0,39,True)
        p.hull([(36,180,6,T),(51,176,36,B),(80,182,83,B),
                (104,183,94,B),(208,176,108,P),(315,179,103,P),
                (370,184,83,P),(392,184,69,B),(424,177,21,B),
                (432,180,6,T)], k=.5)
        p.edge_seal(180,430,467)
    elif key == "cereal":
        p.hull([(0,151,69,B),(5,156,74,T),(19,156,74,T),
                (26,156,74,E),(410,156,74,P),(420,156,74,E),
                (441,156,74,T),(446,152,70,B)], k=.108)
        p.disc(446,128,13,3,T,k=.2,n=16)
        p.disc(449,40,8,3,E,k=.35,n=12)
    elif key == "tin":
        p.hull([(0,167,104,F),(7,180,118,F),(15,186,121,T),
                (23,186,121,T),(29,181,116,E),(226,181,116,P),
                (234,181,116,E),(237,187,123,F),(249,190,126,T),
                (280,190,126,T),(285,186,122,F),(287,180,116,F),
                (283,174,110,T)], k=.38)
        p.disc(283,112,87,7,E,k=.68)
        p.disc(290,92,73,4,B,k=.66)
    elif key == "pouch":
        p.hull([(0,155,92,T),(9,166,103,T),(34,169,107,B),
                (54,170,107,E),(230,169,81,P),(314,169,60,P),
                (331,169,51,B),(363,169,18,B),(371,171,14,T),
                (379,171,14,T),(383,169,9,E),(390,169,14,T),
                (397,169,14,T),(407,169,8,B),(413,160,8,B),
                (419,169,8,B),(441,169,8,T)], k=.25)
        p.disc(441,144,7,3,E,k=.12,n=12)
    elif key == "noodles":
        p.hull([(0,101,101,E),(10,113,113,E),(36,118,118,T),
                (45,120,120,E),(279,152,152,P),(289,154,154,T),
                (318,158,158,T),(326,158,158,E),(332,170,170,E),
                (344,170,170,B),(349,165,165,B),(347,156,156,E)], n=32)
        p.disc(347,145,145,3,B,n=28)
        p.disc(348,48,40,5,T,x=112,y=-100,k=.44,n=16)
        for offset in (-1,1):
            p.tube([(-120,offset*12,356),(120,offset*12,356)],7,E,n=8)
    elif key == "bar":
        p.edge_seal(142,0,45,True,13)
        p.hull([(43,137,7,T),(65,139,43,F),(75,139,48,T),(87,139,48,E),
                (349,139,48,P),(355,139,48,B),(360,139,48,E),(366,139,48,T),
                (376,139,42,F),(396,137,7,T)], k=.27)
        p.edge_seal(142,394,439,teeth=13)
    elif key == "soda":
        p.hull([(0,104,104,F),(7,116,116,F),(21,119,119,F),
                (35,134,134,B),(48,138,138,T),(58,138,138,E),
                (328,138,138,P),(337,138,138,E),(349,137,137,T),
                (371,118,118,B),(378,116,116,F),(383,122,122,F),
                (392,122,122,F),(396,116,116,F),(395,107,107,E),
                (388,102,102,D),(386,96,96,F)], n=32)
        p.disc(386,34,34,3,D,y=-49)
        p.disc(389,32,55,9,T,y=14,k=.63)
        p.disc(398,15,21,3,D,y=34,k=.63)
        p.disc(398,9,9,3,F,y=-18,n=12)
    elif key == "bottle":
        p.hull([(0,97,97,B),(12,124,124,T),(38,135,135,B),
                (61,135,135,B),(71,128,128,E),(82,132,132,B),
                (93,132,132,T),(273,132,132,P),(283,131,131,T),
                (293,124,124,E),(304,128,128,B),(320,128,128,B),
                (335,123,123,B),(360,95,95,B),(378,60,60,B),
                (388,56,56,B),(392,70,70,E),(399,70,70,E),
                (403,54,54,B),(410,54,54,B)],n=32)
        p.closure(408,61,51)
    elif key == "jar":
        p.hull([(0,121,121,F),(9,149,149,F),(27,160,160,E),(46,163,163,B),
                (56,163,163,T),(224,163,163,P),(235,163,163,T),
                (249,159,159,B),(268,147,147,B),(278,127,127,B),
                (292,127,127,E),(298,139,139,F)],n=32)
        p.closure(293,148,47)
        p.disc(340,115,115,5,E,n=28)
        p.disc(345,90,90,3,B)
    elif key == "jug":
        p.hull([(0,115,92,B),(13,136,112,T),(31,142,118,T),
                (41,142,118,E),(275,142,118,P),(288,139,115,T),
                (315,128,109,B,-8),(344,104,96,B,-18),(379,70,71,B,-39),
                (393,61,61,E,-42),(407,61,61,E,-42)],k=.47)
        p.closure(405,71,53,at=(-42,0,0))
        p.tube([(97,0,132),(188,0,140),(212,0,160),(218,0,190),
                (218,0,281),(209,0,309),(184,0,329),(31,0,354)],24,B,n=12)
        p.hull([(183,24,24,T),(191,27,27,T),(264,27,27,T),(272,24,24,T)],
               at=(218,0,0),n=16)
    elif key == "glass":
        p.hull([(0,93,93,F),(9,116,116,F),(29,121,121,B),
                (51,121,121,B),(62,120,120,E),(240,120,120,P),
                (251,119,119,E),(265,115,115,T),(284,102,102,B),
                (308,66,66,B),(329,52,52,B),(381,47,47,B),
                (387,54,54,E),(396,54,54,E),(403,47,47,B),
                (424,47,47,B),(435,53,53,F)], n=32)
        p.hull([(424,61,61,T),(433,62,62,T),(444,57,57,T),(452,55,55,T)],
               n=40,rib=.093)
        p.disc(452,43,43,3,E)
    elif key == "tea":
        p.hull([(0,120,79,T),(7,133,92,T),(23,137,96,T),
                (34,137,96,E),(316,137,96,P),(327,137,96,E),
                (358,137,96,T),(379,131,90,B),(393,117,76,B)], k=.23)
        p.closure(390,55,48,at=(-51,0,0))
        p.disc(392,35,62,5,E,x=72,k=.36,n=16)
    else:
        raise ValueError(key)
    return p


groups = (("01 Chilled", "carton cup tub cheese pudding butter"),
          ("02 Snacks", "bag cereal tin pouch noodles bar"),
          ("03 Drinks", "soda bottle jar jug glass tea"))
for index, (department, keys) in enumerate(groups):
    collection = bpy.data.collections.new(department)
    bpy.context.scene.collection.children.link(collection)
    for col, key in enumerate(keys.split()):
        build(key).finish(index*6+col,collection)

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == 'VIEW_3D':
            space = area.spaces.active
            space.shading.color_type = 'MATERIAL'
            space.overlay.show_floor = False
            space.overlay.show_axis_x = False
            space.overlay.show_axis_y = False
            space.region_3d.view_perspective = 'ORTHO'
            space.region_3d.view_location = (0, 0, .88)
            space.region_3d.view_rotation = Euler((1.32,0.,.045)).to_quaternion()
            space.region_3d.view_distance = 3.
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/"shelf_packs.blend"), compress=True)
