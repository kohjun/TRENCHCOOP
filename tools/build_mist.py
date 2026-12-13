"""Blender source for a size-neutral cloud used by the tactile camera."""
from pathlib import Path
import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
volume = bpy.data.metaballs.new('Foam')
volume.resolution = .036
volume.render_resolution = .032
cloud = bpy.data.objects.new('Nimbus', volume)
bpy.context.collection.objects.link(cloud)
for x,y,z,r in [
    (0,0,0,.61),(-.1,0,.317,.453),(.09,.27,.22,.36),(-.31,.12,-.11,.437),
    (.40,.02,-.12,.43),(-.482,-.02,.033,.34),(.376,-.195,.12,.322),(-.34,-.26,-.11,.332),
    (.14,-.37,-.135,.38),(.02,-.315,.203,.357),(-.232,-.322,.078,.291),(.305,.347,-.064,.36),
    (-.05,.421,-.13,.36),(-.35,.282,.084,.35),(.186,.048,-.277,.342),(-.115,-.19,-.25,.343),
    (.24,.024,.246,.37),(-.393,.072,.21,.285),(-.15,.277,.215,.33),(.03,-.485,.04,.211),
]:
    e = volume.elements.new()
    e.co = x,y,z
    e.radius = r * .82
    e.stiffness = 2.3
bpy.context.view_layer.objects.active = cloud
cloud.select_set(True)
bpy.ops.wm.save_as_mainfile(filepath=str(root/'art_source'/'mystery_cloud.blend'),compress=True)
bpy.ops.object.convert(target='MESH')
obj=bpy.context.object
mid = sum((Vector(v) for v in obj.bound_box),Vector())/8
scale = .39/obj.dimensions.x
for v in obj.data.vertices:
    v.co = (v.co-mid)*scale
for f in obj.data.polygons:
    f.use_smooth=True
bpy.ops.export_scene.gltf(filepath=str(root/'assets'/'models'/'mystery_cloud.glb'),export_format='GLB',
                         export_yup=True,export_animations=False,export_apply=True)
