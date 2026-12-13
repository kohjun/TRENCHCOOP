"""Run Blender --background --factory-startup --python tools/build_cast_trim.py.

The kit is edited as one object per attachment. Each mesh origin coincides
with its existing animated socket in the game. Object translations arrange
the source as a contact sheet and are deliberately ignored by VisualAssets.
"""

from math import cos, pi, sin, tau
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
INK, MINT, ICE, CREAM = "302241", "28dfbf", "80ecff", "ffefb0"
GOLD, PEACH, PINK, PLUM = "ffad30", "ff7248", "ff99c5", "6d377d"
mat = bpy.data.materials.new("Enamel")
mat.use_nodes = True
attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
bsdf = mat.node_tree.nodes.get("Principled BSDF")
mat.node_tree.links.new(attr.outputs[0], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = .31


class Socket:
    def __init__(self):
        self.verts, self.faces, self.colors = [], [], []

    def point(self, p, hue):
        self.verts.append((p[0], -p[2], p[1]))  # Y up to Z up
        self.colors.append(tuple(v / 255 for v in bytes.fromhex(hue)) + (1.,))
        return len(self.verts) - 1

    def bridge(self, a, b):
        for i in range(len(a)):
            self.faces.append((a[i - 1], a[i], b[i], b[i - 1]))

    def oval(self, pos, scale, hue, tilt=0., n=12):
        previous = []
        for j in range(1, n // 2):
            t = pi * (2 * j / n - .5)
            ring = []
            for i in range(n):
                u = tau * i / n
                x, y, z = scale[0]*cos(u)*cos(t), scale[1]*sin(t), scale[2]*sin(u)*cos(t)
                ring.append(self.point((pos[0] + x*cos(tilt) - y*sin(tilt),
                                        pos[1] + x*sin(tilt) + y*cos(tilt), pos[2] + z), hue))
            if previous:
                self.bridge(previous, ring)
            else:
                self.pole(pos, scale, hue, tilt, -1, ring)
            previous = ring
        self.pole(pos, scale, hue, tilt, 1, previous)

    def pole(self, p, size, hue, tilt, sign, ring):
        r = size[1] * sign
        end = self.point((p[0] - r*sin(tilt), p[1] + r*cos(tilt), p[2]), hue)
        for i in range(len(ring)):
            self.faces.append((ring[i - 1], ring[i], end))

    def cord(self, path, radius, hue, closed=False, n=8):
        pts = list(map(Vector, path))
        normal = Vector((0, 0, 1))
        rings = []
        for j, pos in enumerate(pts):
            prev = pts[j-1] if j or closed else pos
            after = pts[(j + 1) % len(pts)] if j+1 < len(pts) or closed else pos
            line = (after - prev).normalized()
            if abs(line.dot(normal)) > .97:
                normal = line.orthogonal()
            binormal = line.cross(normal).normalized()
            normal = binormal.cross(line)
            rings.append([self.point(pos + radius * (normal*cos(tau*i/n) + binormal*sin(tau*i/n)), hue)
                          for i in range(n)])
            if j:
                self.bridge(rings[-2], rings[-1])
        if closed:
            self.bridge(rings[-1], rings[0])
        else:
            self.faces += [tuple(rings[0]), tuple(rings[-1])]

    def orbit(self, pos, a, b, tilt, radius, hue, n=32):
        self.cord([(pos[0] + a*cos(t)*cos(tilt) - b*sin(t)*sin(tilt),
                    pos[1] + a*cos(t)*sin(tilt) + b*sin(t)*cos(tilt),
                    pos[2] + a*.55*sin(t))
                   for t in (tau*i/n for i in range(n))], radius, hue, True)

    def finish(self, name):
        name = "Trim" + name
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        assert not me.validate(verbose=True), name
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        assert all(e.is_manifold for e in bm.edges), name
        bm.to_mesh(me)
        bm.free()
        for face in me.polygons:
            face.use_smooth = True
        color = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for point, rgba in zip(color.data, self.colors):
            point.color_srgb = rgba
        me.materials.append(mat)
        item = bpy.data.objects.new(name, me)
        index = len(bpy.data.objects)
        item.location = (index % 4 * 1.9, 0., -(index // 4)*1.6)
        bpy.context.collection.objects.link(item)
        print("CAST_SOCKET", name, "vertices", len(me.vertices), "faces", len(me.polygons), "manifold")


# Nuri carries a miniature planetary system on the two antennae.
kit = Socket()
for s in (-1, 1):
    kit.orbit((.655*s, .62, -.012), .133, .035, s*.48, .009, GOLD)
    kit.oval((.77*s, .683, -.012), (.024,)*3, CREAM)
    for j in range(3):
        kit.oval((s*(.5 - j*.021), .025 - j*.033, .191 + j*.023), (.013,)*3, MINT, n=8)
kit.finish("Captain")

# Moa has a pair of fluted translucent-looking shell fins.
kit = Socket()
for s in (-1, 1):
    for j, shade in enumerate((PLUM, PEACH, PINK)):
        kit.oval((s*(.356 + j*.004), j*.047-.02, .002), (.081+j*.015, .036, .05), shade, s*(.065+j*.245))
    kit.oval((s*.365, .039, .048), (.026, .032, .017), CREAM)
    kit.oval((s*.364, .04, .062), (.015, .02, .01), GOLD, n=8)
kit.finish("Picker")

# Duri's twin receivers carry little level-meter bars.
kit = Socket()
for s in (-1, 1):
    kit.oval((s*.342, .006, 0), (.078, .104, .102), INK)
    kit.oval((s*.37, .006, .015), (.072, .088, .093), ICE)
    kit.oval((s*.39, .007, .052), (.052, .07, .062), PLUM)
    for j in range(-1, 2):
        kit.oval((s*(.393 + j*.023), .007, .109 - .006*abs(j)), (.007, .044 - abs(j)*.021, .008), MINT, n=8)
kit.finish("Scout")

# Deco pin wraps around the existing star, leaving the etched centre visible.
kit = Socket()
for j in range(3):
    kit.oval((.123 + j*.013, .234 - .028*j, .448), (.092-j*.013, .012, .012), CREAM if j == 0 else GOLD, -.16)
kit.orbit((.22, .191, .411), .091, .074, -.27, .008, GOLD)
kit.oval((.303, .164, .411), (.022,)*3, MINT)
kit.finish("Hat")

kit = Socket()
for z, rx, ry, shade in ((.092, .102, .089, INK), (.099, .102, .088, CREAM)):
    kit.cord([(rx*cos(tau*i/40), ry*sin(tau*i/40), z) for i in range(40)], .0037, shade, True)
for s in (-1, 1):
    kit.oval((s*.101, 0, .041), (.01, .016, .016), GOLD)
    kit.oval((s*.109, 0, .041), (.005, .01, .01), MINT)
kit.finish("Sleeve")

kit = Socket()
for s in (-1, 1):
    kit.cord([(s*.104, .091, .075), (s*.069, .095, .118), (s*.035, .113, .125),
              (0, .124, .125)], .01, CREAM)
kit.cord([(0, .116, .115), (0, .186, .154), (0, .222, .145), (0, .213, .105)], .018, INK)
kit.cord([(0, .152, .137), (0, .176, .15)], .019, MINT)
kit.finish("Heel")

# A daisy clip opposite the fruit in the clerk's hair.
kit = Socket()
for i in (-1, 1):
    kit.oval((-.345, .618+i*.028, -.298), (.117, .013, .026), GOLD, -.4)
for j in range(6):
    t = tau * j / 6
    kit.oval((-.426+.05*cos(t), .665+.05*sin(t), -.309), (.047, .027, .024), CREAM, t)
kit.oval((-.426, .665, -.336), (.041, .041, .028), PEACH)
kit.oval((-.431, .674, -.359), (.016,)*3, GOLD, n=8)
kit.finish("Clerk")

# Enamel trims on the crowns. The smaller insignia on both visors stays readable.
for style in ("Citrus", "Berry"):
    kit = Socket()
    kit.cord([(.468*cos(tau*i/48), .644, .004+.432*sin(tau*i/48))
              for i in range(48)], .012, GOLD if style == "Citrus" else PINK, True)
    if style == "Citrus":
        kit.oval((.272, .793, -.164), (.123, .123, .043), GOLD, n=20)
        kit.oval((.272, .793, -.191), (.102, .102, .021), CREAM, n=20)
        for j in range(7):
            t = tau*j/7
            kit.oval((.272+.053*cos(t), .793+.053*sin(t), -.208), (.034, .02, .012), PEACH, t)
    else:
        for x, y in ((.236, .797), (.327, .763), (.307, .857)):
            kit.oval((x, y, -.168), (.069,)*3, PLUM)
            kit.oval((x-.016, y+.026, -.226), (.017, .012, .009), PINK, .4)
    kit.oval((.185, .879, -.159), (.091, .036, .042), MINT, -.5)
    kit.finish(style)

# Thin louvers on the side speakers leave the original robot face untouched.
kit = Socket()
for s in (-1, 1):
    for j in range(-2, 3):
        kit.oval((s*(.355 - .002*j*j), .36 + .026*j, -.011), (.006, .006, .062 - .008*j*j), INK, n=10)
kit.finish("Scanner")

kit = Socket()
for j in range(3):
    t = .04+j*.064
    kit.oval((.214 + t*sin(.24), .928 + t*cos(.24), .07), (.038, .015, .038), CREAM, -.24)
for x, y, z, size in ((-.238, .96, .087, .051), (-.33, 1.094, .007, .029), (.085, 1.071, .033, .042)):
    kit.oval((x, y, z), (size,)*3, PINK)
    kit.oval((x-size*.3, y+size*.3, z+size*.85), (size*.26,)*3, CREAM, n=8)
kit.finish("Soda")

kit = Socket()
for s in (-1, 1):
    kit.oval((s*.476, .373, -.022), (.089, .101, .087), CREAM, s*.54)
    kit.oval((s*.429, .399, .038), (.046, .054, .053), CREAM, s*.56)
    kit.oval((s*.438, .446, -.02), (.104, .035, .099), MINT, s*.54)
for x, y, ang in ((-.187, .754, .6), (-.27, .693, -.3), (-.154, .683, -.75)):
    kit.oval((x, y, .19), (.031, .014, .012), GOLD, ang)
kit.finish("Toast")

kit = Socket()
kit.cord([(.398*cos(tau*i/40), .32 + .021*cos(tau*i/40), .032+.328*sin(tau*i/40))
          for i in range(40)], .041, PEACH, True)
kit.oval((.284, .258, .289), (.058, .155, .048), PEACH, .36)
kit.oval((.312, .181, .289), (.059, .025, .049), GOLD, .36)
kit.oval((.243, .335, .312), (.079, .07, .056), PEACH)
kit.finish("Penguin")

bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / 'art_source/cast_trim.blend'), compress=True)
bpy.ops.export_scene.gltf(filepath=str(ROOT / 'assets/models/cast_trim.glb'),
                         export_format='GLB', export_animations=False, export_yup=True,
                         export_vertex_color='ACTIVE', export_texcoords=False)
