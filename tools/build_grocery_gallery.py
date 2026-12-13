"""Build the fully textured, standalone display from the game catalog.
Run Blender in background factory mode. The base meshes and Godot assets
are only read. Pass --render after '--' for a review frame.
"""
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art_source"
OUT = SRC / "earth_mart_72.blend"
text = (ROOT / "scripts/GroceryCatalog.gd").read_text(encoding="utf-8")
products = [json.loads(line.strip().rstrip(",")) for line in text.splitlines()
            if line.strip().startswith('{"shape":')]
assert len(products) == 72
bpy.ops.wm.open_mainfile(filepath=str(SRC / "shelf_packs.blend"))
bpy.context.preferences.filepaths.save_version = 0
bpy.context.preferences.filepaths.file_preview_type = "NONE"
scene = bpy.context.scene
scene.name = "Earth Mart   /   72 groceries"
source = {o.name: o for o in scene.objects}
assert len(source) == 18
fixture = bpy.data.collections.new("Display and lighting")
scene.collection.children.link(fixture)
font = bpy.data.fonts.load(str(ROOT / "assets/fonts/Jua-Regular.ttf"))
font.pack()
embedded = {}


def prints(sku):
    # One complete set of four permutations for each brand. The in-game
    # assortment shuffles these two bits independently of the front artwork.
    brand, edition = divmod(sku,4)
    return {
        "PRINT": f"labels/sku_{sku:02d}.png",
        "SIDE_PRINT": f"wraps/side_{brand:02d}_{edition//2}.png",
        "BACK_PRINT": f"wraps/back_{brand:02d}_{edition%2}.png",
    }


def embedded_art(path):
    if path not in embedded:
        image = bpy.data.images.load(str(ROOT / "assets" / path))
        image.pack()
        image.filepath_raw = f"//prints/{path}"
        image.name = Path(path).name
        embedded[path] = image
    return embedded[path]


def color(value):
    return [pow(int(value[n:n+2], 16)/255., 2.2) for n in (0, 2, 4)] + [1.]


def paint(name, shade, label=None):
    mat = bpy.data.materials.new(name)
    if not mat.node_tree:
        mat.use_nodes = True
    mat.diffuse_color = color(shade)
    tree = mat.node_tree
    bsdf = tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color(shade)
    bsdf.inputs["Roughness"].default_value = .46
    bsdf.inputs["Specular IOR Level"].default_value = .2
    if label is not None:
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = embedded_art(label)
        node.extension = 'EXTEND'
        node.location = (-450, 260)
        tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
        tree.links.new(node.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = .12
        tree.nodes.active = node
    return mat


def cube(name, pos, dims, material, radius=.02):
    bpy.ops.mesh.primitive_cube_add(location=pos)
    obj = bpy.context.object
    for group in list(obj.users_collection):
        group.objects.unlink(obj)
    fixture.objects.link(obj)
    obj.name = name
    obj.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    bevel = obj.modifiers.new("Rounded edge","BEVEL")
    bevel.width = radius
    bevel.segments = 4
    obj.modifiers.new("Planar faces","WEIGHTED_NORMAL")
    return obj


def title(txt, pos, material):
    curve = bpy.data.curves.new(txt, "FONT")
    curve.body = txt
    curve.align_x, curve.align_y = 'CENTER', 'CENTER'
    curve.size = .235
    curve.font = font
    curve.extrude = .005
    curve.materials.append(material)
    obj = bpy.data.objects.new(txt, curve)
    fixture.objects.link(obj)
    obj.location = pos
    obj.rotation_euler.x = math.pi/2


paper = paint("Porcelain", "FFF1D9")
dark = paint("Blackberry", "241935")
accent = [paint("Pool", "71D9E5"), paint("Marigold","FFB642"), paint("Sorbet","F888A4")]
headings = ["01    CHILLED", "02    SNACKS", "03    DRINKS"]
for aisle in range(3):
    x = (aisle-1)*2.055
    hue = accent[aisle]
    cube("Inner wall",(x,.23,1.87),(2.04,.07,3.92),paper)
    cube("Aisle strip",(x,-.02,3.735),(2.035,.54,.32),hue,.055)
    title(headings[aisle],(x,-.302,3.745),dark)
    for r in range(6):
        z = r*.595
        cube("Shelf",(x,-.023,z-.047),(2.04,.48,.089),paper,.012)
        cube("Lip",(x,-.264,z-.052),(2.04,.018,.055),hue,.006)
    for edge in [-1,1]:
        cube("Trim",(x+edge*1.008,-.02,1.746),(.042,.49,3.665),hue,.011)

for idx, sku in enumerate(products):
    aisle, index = divmod(idx,24)
    row, column = divmod(index,4)
    base = source["grocery_"+sku["shape"]]
    obj = base.copy()
    obj.data = base.data.copy()
    obj.name = f"{idx+1:02d}  {sku['brand']}  /  {sku['en']}"
    obj.data.name = obj.name
    base.users_collection[0].objects.link(obj)
    obj["SKU"] = idx
    obj["한국어"] = sku["name"]
    obj.location = ((aisle-1)*2.055 + (column-1.5)*.492, -.012, (5-row)*.595)
    obj.rotation_euler.z = math.radians((1.5-column)*2.6)
    artwork = prints(idx)
    for slot in obj.material_slots:
        key = slot.material.name
        if key in ("BODY","TRIM") or key in artwork:
            shade = sku["trim" if key == "TRIM" else "body"]
            slot.material = paint(f"{idx+1:02d} {sku['en']} • {key}", shade, artwork.get(key))

for obj in source.values():
    bpy.data.objects.remove(obj,do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
scene.world = bpy.data.worlds.new("Softbox")
scene.world.color = (.56,.58,.72)
for name, loc, power, size in [
        ("Key",(-3.8,-5,7),400,5.5),("Fill",(4,-4,3),205,5.),
        ("Front",(0,-6,1.7),135,4.)]:
    light = bpy.data.lights.new(name,"AREA")
    light.energy, light.shape, light.size = power,"DISK",size
    lamp = bpy.data.objects.new(name,light)
    fixture.objects.link(lamp)
    lamp.location = loc
    lamp.rotation_euler = (Vector((0,0,1.7))-lamp.location).to_track_quat('-Z','Y').to_euler()

camera = bpy.data.cameras.new("Front elevation")
camera.type = 'ORTHO'
camera.ortho_scale = 6.52
cam = bpy.data.objects.new("Front elevation",camera)
fixture.objects.link(cam)
cam.location = (0,-13,3.07)
cam.rotation_euler = (Vector((0,0,1.9))-cam.location).to_track_quat('-Z','Y').to_euler()
scene.camera = cam
scene.view_settings.view_transform = 'Standard'
scene.render.engine = 'CYCLES'
scene.cycles.samples = 8
scene.cycles.max_bounces = 3
scene.cycles.use_denoising = True
scene.render.resolution_x = 2160
scene.render.resolution_y = 1440
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = "//earth_mart.png"
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            space = area.spaces.active
            space.shading.type = "SOLID"
            space.shading.color_type = "TEXTURE"
            space.shading.light = 'STUDIO'
            space.overlay.show_overlays = False
            space.region_3d.view_location = (0,0,1.9)
            space.region_3d.view_distance = 6.55
            space.region_3d.view_perspective = "ORTHO"
            space.region_3d.view_rotation = Euler((1.48,0,0)).to_quaternion()

bpy.ops.wm.save_as_mainfile(filepath=str(OUT),compress=True)
bpy.ops.wm.open_mainfile(filepath=str(OUT))
packs = [o for o in bpy.context.scene.objects if "SKU" in o]
assert len(packs) == 72 and {o["SKU"] for o in packs} == set(range(72))
assert any(f.packed_file for f in bpy.data.fonts)
embedded_paths = {Path(path).name: path for path in embedded}
assert len(embedded_paths) == 144
for image in bpy.data.images:
    if image.packed_file:
        source_path = embedded_paths.pop(image.name)
        assert image.packed_file.data == (ROOT / "assets" / source_path).read_bytes(), source_path
assert not embedded_paths
for obj in packs:
    expected = prints(obj["SKU"])
    for slot in obj.material_slots:
        key = slot.material.name.split(" • ")[-1]
        if key in expected:
            image = slot.material.node_tree.nodes.active.image
            assert image.packed_file and image.name == Path(expected.pop(key)).name
    assert not expected, (obj.name, expected)
print("Verified 72 packages, 144 embedded prints, 216 material bindings")
if "--render" in sys.argv:
    path = ROOT/"builds/preview/market/earth_mart.png"
    path.parent.mkdir(parents=True,exist_ok=True)
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
