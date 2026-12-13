"""Read-only Blender regression for the editable trio.

blender -b art_source/cast_variants/mochi/TrioRig.blend --python-exit-code 1 --python tools/cast_variants/check_rig.py
"""
import bpy
import numpy as np


def _coordinates(ob, graph):
    evaluated = ob.evaluated_get(graph)
    vertices = evaluated.data.vertices
    coords = np.empty(3*len(vertices), dtype=np.float32)
    vertices.foreach_get('co', coords)
    matrix = np.array(evaluated.matrix_world, dtype=np.float32)
    return coords.reshape(-1,3) @ matrix[:3,:3].T + matrix[:3,3]


def _skin(parts, arm):
    vertices = mixed = 0
    used = set()
    for ob in parts:
        mods = [m for m in ob.modifiers if m.type=='ARMATURE']
        assert len(mods)==1 and mods[0].object==arm, (ob.name, 'armature')
        assert mods[0].show_viewport and mods[0].show_render, (ob.name, 'disabled skin')
        groups = {g.index:g.name for g in ob.vertex_groups if g.name in arm.data.bones}
        assert groups and ob.data.vertices, (ob.name, 'unbound')
        if ob.name.startswith(('Moon.', 'Beacon', 'Satellite', 'Orbit ring', 'Signal glint')) or ob.name=='Moon':
            assert all('.antenna' in name for name in groups.values()), (ob.name, 'antenna accessory')
        for v in ob.data.vertices:
            weights = [g.weight for g in v.groups if g.group in groups]
            assert 1<=len(weights)<=2 and min(weights)>0 and abs(sum(weights)-1)<1e-5, (ob.name,v.index,weights)
            vertices += 1
            mixed += len(weights)>1
        used.update(groups.values())
    unused = [bone.name for bone in arm.data.bones if bone.use_deform and bone.name not in used]
    assert not unused, ('unused bones',unused)
    assert mixed>0, 'No smooth weight transitions'
    print(f'SKIN  {len(arm.data.bones)} bones, {len(parts)} meshes, {vertices} vertices, {mixed} blended')


def _contacts(scene):
    def pair(parent, name):
        found = [o for o in scene.objects[parent].children if o.name.startswith(name)]
        assert len(found)==2, (parent,name)
        return sorted(found,key=lambda o:o.matrix_world.translation.x)
    for lower,upper in [('ScoutBody','PickerBody'), ('PickerBody','CaptainBody')]:
        yield from zip(pair(lower,'Shoulder pad'),pair(upper,'Contact sole'))


def check(scene):
    arm = scene.objects.get('Trio | Pose')
    assert arm and arm.type=='ARMATURE', 'Open the editable TrioRig.blend'
    assert arm.data.pose_position=='POSE' and arm.animation_data and arm.animation_data.action
    assert scene.frame_start==1 and scene.frame_end==97, 'Missing demo frames'
    parts = [o for o in scene.objects['Trio'].children_recursive if o.type=='MESH']
    _skin(parts,arm)
    contacts = list(_contacts(scene))
    bones = arm.pose.bones
    original = scene.frame_current
    max_contact = max_ankle = max_drift = 0.
    try:
        scene.frame_set(1)
        arm.data.pose_position='REST'
        graph = bpy.context.evaluated_depsgraph_get()
        rest = {o:_coordinates(o,graph) for o in parts}
        arm.data.pose_position='POSE'
        for frame in range(1,98):
            scene.frame_set(frame)
            graph = bpy.context.evaluated_depsgraph_get()
            if frame in (1,97):
                for ob,vertices in rest.items():
                    drift = np.linalg.norm(_coordinates(ob,graph)-vertices,axis=1).max()
                    assert drift<2e-5, (frame,ob.name,'rest pose drift',drift)
                    max_drift = max(max_drift,drift)
            for pad,sole in contacts:
                a,b = (_coordinates(o,graph) for o in (pad,sole))
                gap = abs(a[:,2].max()-b[:,2].min())
                assert gap<5e-5 and abs(a[:,0].mean()-b[:,0].mean())<.02, (frame,sole.name,'contact',gap)
                max_contact = max(max_contact,gap)
            for actor in ('Duri','Moa','Nuri'):
                for side in ('.R','.L'):
                    shin = bones[actor+'.shin'+side]
                    gap = (shin.tail-bones[actor+'.foot'+side].head).length
                    assert gap<.001, (frame,actor,side,'ankle',gap)
                    max_ankle = max(max_ankle,gap)
            if frame in (8,16,24):
                actor = {8:'Duri',16:'Moa',24:'Nuri'}[frame]
                assert bones[actor+'.blink'].scale.y<.12, (frame,actor,'blink')
            if frame==21:
                assert bones['Coat.hand.L'].rotation_quaternion.angle>.24, 'Missing wave'
            if frame==42:
                assert bones['Nuri.hips'].head.z < bones['Nuri.hips'].bone.head_local.z-.10, 'Missing crouch'
            if frame==55:
                assert bones['Stack'].head.z>.18, 'Missing jump'
    finally:
        arm.data.pose_position='POSE'
        scene.frame_set(original)
    print(f'PASS  97 frames, max drift {max_drift:.6g} m, contacts {max_contact:.6g} m, ankles {max_ankle:.6g} m')


if __name__=='__main__':
    check(bpy.context.scene)
