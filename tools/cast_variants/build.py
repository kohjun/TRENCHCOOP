"""Blender 5.3. Export editable studies, optionally install the production cast."""
import bpy
from mathutils import Matrix
import sys, importlib, math, shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
args = sys.argv[sys.argv.index('--')+1:]
style = args[0]
assert style in ('peach','midnight','forest','stakeout','superette','patchwork','haunted','mochi')
assert set(args[1:]) <= {'--trio-only','--install'}
target = HERE.parents[1] / 'art_source' / 'cast_variants' / style
target.mkdir(parents=True, exist_ok=True)


def rebase_joint(joint, z):
    # These offsets are absolute in GuardNPC and TrioDisplay.
    dz = z - joint.location.z
    if abs(dz) < .00001:
        return
    joint.location.z += dz
    for child in joint.children:
        child.location -= joint.matrix_basis.to_3x3().inverted() @ Matrix.Translation((0,0,dz)).translation


def prepare_staff(scene):
    # Both studies face the viewer in Blender. The shopkeeper looks down +Y
    # in game space, so rotate both the geometry and the joint axes.
    rotation = Matrix.Rotation(math.pi, 4, 'Z')
    for ob in list(scene.objects):
        if ob.type == 'EMPTY':
            ob.matrix_basis = rotation @ ob.matrix_basis @ rotation.inverted()
        else:
            ob.matrix_basis = rotation @ ob.matrix_basis
    for joint in ['Arm','Leg']:
        a,b = (scene.objects['clerk_' + joint + s] for s in ('Left','Right'))
        if a.location.x > b.location.x:
            left,right = a.name,b.name
            a.name = 'swap'
            b.name = left
            a.name = right
    rebase_joint(scene.objects['clerk_Brows'],1.794-1.325)


def build(role):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.context.preferences.filepaths.file_preview_type = 'NONE'
    for module in ('parts','superette','patchwork','market_owner','tower','tailor','face_mesh','surface_pbr',style):
        sys.modules.pop(module,None)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    model = importlib.import_module(style)
    getattr(model,'build_'+role)()
    bpy.context.view_layer.update()
    textured=role=='trio' and style=='mochi'
    if textured:
        from surface_pbr import dress
        dress(scene,target)
    if role == 'clerk':
        # Keep the expression available for gameplay but hide it in the working file.
        for obj in scene.objects['clerk_Gasp'].children_recursive:
            obj.hide_set(True)
            obj.hide_render = True
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.wm.save_as_mainfile(filepath=str(target/(role+'.blend')),compress=True)
    for obj in scene.objects:
        obj.hide_set(False)
        obj.hide_render = False
    if role == 'clerk':
        prepare_staff(scene)
    else:
        rebase_joint(scene.objects['Fedora'],.292)
        if textured:
            from tower import runtime_supports
            runtime_supports(scene)
    bpy.context.view_layer.update()
    from runtime_opt import decimate_subpart, batch_joint_materials
    batch_cache = {}
    joints = [o for o in scene.objects if o.type=='EMPTY']
    for joint in joints:
        children = [o for o in joint.children if o.type in ('MESH','CURVE','FONT')]
        if not children:
            continue
        bpy.ops.object.select_all(action='DESELECT')
        for ob in children:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = children[0]
        bpy.ops.object.convert(target='MESH')
        for ob in children:
            decimate_subpart(ob, 160 if role == 'clerk' else 180)
        bpy.ops.object.select_all(action='DESELECT')
        for ob in children:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = children[0]
        if len(children)>1:
            bpy.ops.object.join()
        ob = bpy.context.object
        ob.name = joint.name + '_mesh'
        # Freeze mesh-local transforms to avoid negative scales and preserve pivots.
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        batch_joint_materials(ob, joint.name, batch_cache, textured=textured)
        if textured:
            tri=ob.modifiers.new('Runtime triangles','TRIANGULATE')
            tri.min_vertices=5
    result = bpy.ops.export_scene.gltf(filepath=str(target/(role+'.glb')),export_format='GLB',
                 export_yup=True,export_animations=False,export_tangents=textured,
                 export_vertex_color='ACTIVE',export_apply=True)
    assert result == {'FINISHED'},result
    print('EXPORTED',style,role,len(joints),'joints',sum(len(o.data.polygons) for o in scene.objects if o.type=='MESH'),'faces')


roles=('trio',) if '--trio-only' in args else ('clerk','trio')
for role in roles:
    build(role)

if '--install' in args:
    models = HERE.parents[1] / 'assets' / 'models'
    for role, name in [('clerk','crew_clerk.glb'),('trio','trench_trio.glb')]:
        if role in roles:
            shutil.copyfile(target / (role+'.glb'), models / name)
