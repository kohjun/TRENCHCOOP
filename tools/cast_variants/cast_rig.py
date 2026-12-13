"""Build a poseable, non-destructive Blender armature on the unjoined trio.

Open the editable trio.blend, call rig_trio(list(scene.objects), scene), then
save a separate copy. Lengths are metres. +X is the characters' own left.
"""
from collections import defaultdict
from math import radians
import re
import bpy
from mathutils import Vector, Euler, Quaternion


ACTORS = (("Scout", "Duri", .71), ("Picker", "Moa", .79), ("Captain", "Nuri", .738))
SIDES = ((-1, ".R"), (1, ".L"))
UP = Vector((0, 0, 1))
BASE = 'Stack'


def _tag(ob):
    return re.sub(r'(?:\.\d+)+$', '', ob.name)


def _ancestors(ob):
    while ob:
        yield _tag(ob)
        ob = ob.parent


def _create_rig(scene, pivots):
    data = bpy.data.armatures.new('Trenchcoat FK + IK')
    arm = bpy.data.objects.new('Trio | Pose', data)
    scene.collection.objects.link(arm)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    arm.show_in_front = True
    data.display_type = 'STICK'
    bpy.ops.object.mode_set(mode='EDIT')
    groups = {}

    def bone(name, a, b, parent, group, deform=True):
        eb = data.edit_bones.new(name)
        eb.head, eb.tail = a, b
        eb.use_deform = deform
        if parent:
            eb.parent = data.edit_bones[parent]
        groups[name] = group
        return name

    def pivot(key):
        return pivots[key].matrix_world.translation.copy()

    bone(BASE, (0, .025, 0), (0, .025, .26), None, 'Stack & costume', False)
    support = BASE
    for role, actor, height in ACTORS:
        floor = pivot(role + 'Body')
        top = floor.z + height
        base = floor + UP * .375
        chest = Vector((0, .024, top-.17))
        hip = bone(actor+'.hips', base, chest, support, actor)
        torso = bone(actor+'.chest', chest, (0, .024, top), hip, actor)
        head = pivot(role)
        skull = bone(actor+'.head', head, head+UP*(.39 if role=='Captain' else .235), torso, actor)
        eye = pivot(role+'Eyes')
        eye.y -= .40 if role=='Captain' else .24
        bone(actor+'.blink', eye, eye+UP*.102, skull, actor)
        if role == 'Picker':
            bone('Moa.antenna', head+UP*.275, head+Vector((.147,-.021,.448)), skull, actor)
        for sign, suffix in SIDES:
            if role != 'Picker':
                a, b = ((.372,.26),(.658,.62)) if role=='Captain' else ((.251,.146),(.477,.249))
                bone(actor+'.antenna'+suffix, head+Vector((a[0]*sign,0,a[1])),
                     head+Vector((b[0]*sign,0,b[1])), skull, actor)
            # The foot is both an ankle control and an IK target. It belongs
            # to the shoulder carrier, not the hip it constrains.
            bottom = role=='Scout'
            joint = floor+Vector((sign*.145,.047,.399))
            knee = floor+Vector((sign*.334,.033,.355 if bottom else .255))
            ankle = floor+Vector((sign*.355,-.022,.265) if bottom else (sign*.385,.035,.102))
            thigh = bone(actor+'.thigh'+suffix, joint, knee, hip, actor)
            shin = bone(actor+'.shin'+suffix, knee, ankle, thigh, actor)
            data.edit_bones[shin].use_connect = True
            bone(actor+'.foot'+suffix, ankle, ankle+Vector((0,-.21,0)), support, actor)

            if role == 'Scout':
                a,b,c = (.347,.036,-.118), (.55,0,-.12), (.544,-.083,.034)
            elif role=='Picker' and sign<0:
                a,b,c = (.327,.014,-.119), (.455,0,-.17), (.48,-.09,-.307)
            elif role=='Picker':
                a,b,c = (.327,.014,-.119), (.54,-.06,-.058), (.54,-.102,.086)
            else:
                a,b,c = (.225,0,-.093), (.423,-.05,-.28), (.393,-.147,-.344)
            a,b,c = [Vector((sign*x,y,top+z)) for x,y,z in (a,b,c)]
            upper = bone(actor+'.arm'+suffix, a,b,torso,actor)
            lower = bone(actor+'.forearm'+suffix, b,c,upper,actor)
            data.edit_bones[lower].use_connect = True
            bone(actor+'.hand'+suffix,c,c+(c-b).normalized()*.135,lower,actor)
        support = torso

    costume = 'Stack & costume'
    bone('Hat', pivot('Fedora'), pivot('Fedora')+UP*.165, 'Nuri.head', costume)
    for sign, suffix in SIDES:
        a = pivot('Wave' if sign>0 else 'Carry')
        b = a+Vector((.344,-.255,-.31) if sign>0 else (-.261,-.095,-.279))
        c = a+Vector((.537,-.446,-.146) if sign>0 else (-.373,-.323,-.526))
        upper = bone('Coat.arm'+suffix,a,b,'Nuri.chest',costume)
        lower = bone('Coat.forearm'+suffix,b,c,upper,costume)
        bone('Coat.hand'+suffix,c,c+UP*.21*sign,lower,costume)
    bpy.ops.object.mode_set(mode='POSE')
    palettes = {'Duri':'THEME04','Moa':'THEME03','Nuri':'THEME06',costume:'THEME09'}
    for name,palette in palettes.items():
        group = data.collections.new(name)
        for key,g in groups.items():
            if g == name:
                group.assign(data.bones[key])
                data.bones[key].color.palette = palette
    for _, actor, _ in ACTORS:
        for _, suffix in SIDES:
            leg = arm.pose.bones[actor+'.shin'+suffix]
            ik = leg.constraints.new('IK')
            ik.name = 'Plant on '+('ground' if actor=='Duri' else 'shoulder')
            ik.target = arm
            ik.subtarget = actor+'.foot'+suffix
            ik.chain_count = 2
            ik.use_stretch = False
            ik.iterations = 128
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def _ramp(x):
    t = min(1.,max(0.,x))
    return t*t*(3.-2.*t)


def _blend(a,b,t):
    # Quantize the second weight to 8 bits so rings with the same weight
    # can be assigned to their vertex group in one operation.
    return a,b,round(255*_ramp(t))


def _chain(bones, links, width):
    # Project along the bisector at each joint. This keeps the weight bands
    # perpendicular to the bend and limits the falloff to the two neighbours.
    def joint(a,b):
        first,second = bones[a],bones[b]
        axis = (first.vector.normalized()+second.vector.normalized()).normalized()
        return second.head_local, axis
    p0,ax0 = joint(*links[:2])
    p1,ax1 = joint(*links[1:])

    def weights(p):
        t = (p-p0).dot(ax0)
        if t<width:
            return _blend(links[0],links[1],.5+.5*t/width)
        return _blend(links[1],links[2],.5+.5*(p-p1).dot(ax1)/(.72*width))
    return weights


def _coat(p):
    if p.z < 1.20:
        return _blend('Duri.chest','Moa.chest',(p.z-.54)/.66)
    return _blend('Moa.chest','Nuri.chest',(p.z-1.20)/.78)


def _binding(ob,bones):
    names = set(_ancestors(ob.parent))
    label = _tag(ob)
    origin = ob.matrix_world @ (sum((Vector(v) for v in ob.bound_box),Vector())/8)
    if 'Fedora' in names:
        return 'Hat'
    if 'Wave' in names or 'Carry' in names:
        side = '.L' if 'Wave' in names else '.R'
        if 'sleeve' in label.lower():
            return _chain(bones,['Coat.'+p+side for p in ('arm','forearm','hand')],.139)
        return 'Coat.hand'+side
    if 'Overcoat' in names:
        # Keep buttons, trim and buckles rigid relative to their panel.
        if ob.dimensions.z<.18:
            weights = _coat(origin)
            return lambda p: weights
        return _coat
    if 'BootL' in names or 'BootR' in names:
        return 'Duri.foot'+('.L' if 'BootR' in names else '.R')
    for role,actor,h in reversed(ACTORS):
        if role+'Eyes' in names:
            return actor+'.blink'
        if role in names:
            if label=='Moon' or any(k in label.lower() for k in ('antenna','beacon','signal glint','satellite','orbit ring','feeler')):
                side = '' if role=='Picker' else ('.L' if origin.x>bones[actor+'.head'].head_local.x else '.R')
                return actor+'.antenna'+side
            return actor+'.head'
        if role+'Body' not in names:
            continue
        side = '.L' if origin.x>0 else '.R'
        bind = ob.get('bind','')
        if bind=='leg' or label in ('Thigh','Knee','Shin'):
            return _chain(bones,[actor+'.'+p+side for p in ('thigh','shin','foot')],.057)
        if bind=='foot' or label in ('Moon boot','Gaiter','Toe','Contact sole'):
            return actor+'.foot'+side
        if label=='Deltoid':
            # The shoulder is a platform for the next character. Raising
            # the arm must not peel this muscle away from its load pad.
            return actor+'.chest'
        if bind=='arm' or label in ('Steadying arm','Reaching arm','Balancing arm'):
            return _chain(bones,[actor+'.'+p+side for p in ('arm','forearm','hand')],.068)
        if bind=='hand' or label in ('Finger','Palm','Thumb'):
            return actor+'.hand'+side
        if bind=='neck' or label=='Neck':
            start = bones[actor+'.chest'].tail_local-UP*.057
            line = bones[actor+'.head'].head_local-start
            return lambda p: _blend(actor+'.chest',actor+'.head',(p-start).dot(line)/line.length_squared*1.24)
        if label in ('Pressure suit','Piping','Zip','Insignia'):
            hips,chest=actor+'.hips',actor+'.chest'
            waist=bones[hips].head_local.z+.015
            span=bones[chest].head_local.z-waist
            return lambda p: _blend(hips,chest,(p.z-waist)/span)
        return actor+'.chest'
    raise ValueError('Unrecognised mesh parent for '+ob.name)


def _skin(ob,arm):
    control = _binding(ob,arm.data.bones)
    if ob.data.users>1:
        ob.data = ob.data.copy()
    if isinstance(control,str):
        ob.vertex_groups.new(name=control).add(list(range(len(ob.data.vertices))),1.,'REPLACE')
    else:
        groups = defaultdict(list)
        matrix = ob.matrix_world
        for v in ob.data.vertices:
            a,b,w = control(matrix @ v.co)
            if w<255:
                groups[a,255-w].append(v.index)
            if w:
                groups[b,w].append(v.index)
        for (name,w),ids in groups.items():
            slot = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            slot.add(ids,w/255.,'REPLACE')
    mod = ob.modifiers.new('Trio skin','ARMATURE')
    mod.object=arm
    mod.use_bone_envelopes=False
    mod.use_vertex_groups=True
    mod.use_deform_preserve_volume=not (isinstance(control,str) and control.endswith('.blink'))


def _demo(scene,arm):
    scene.frame_start,scene.frame_end = 1,97
    scene.render.fps=24
    poses=arm.pose.bones

    def curve(name,keys,channel='rotation_quaternion'):
        pose=poses[name]
        orient=pose.bone.matrix_local.to_quaternion()
        for f,v in keys:
            if channel=='rotation_quaternion':
                angles=Euler(tuple(radians(x) for x in v),'XYZ')
                pose.rotation_quaternion=orient.inverted() @ angles.to_quaternion() @ orient
            elif channel=='location':
                pose.location=orient.inverted() @ Vector(v)
            else:
                pose.scale=v
            pose.keyframe_insert(data_path=channel,frame=f,group=name)

    rest=(0,0,0)
    curve(BASE,[(1,rest),(45,rest),(50,(0,0,.147)),(55,(0,0,.196)),(60,(0,0,.147)),(65,rest),(97,rest)],'location')
    for i,(_,actor,_) in enumerate(ACTORS):
        def lift(f,z):
            return f,(0,0,z)
        curve(actor+'.hips',[lift(1,0),lift(19,.006),lift(35,0),lift(42,-.039),
              lift(47,.011),lift(55,.006),lift(63,-.006),lift(67,-.033),lift(75,.006),lift(97,0)],'location')
        s=-1 if i==1 else 1
        curve(actor+'.head',[(1,rest),(16+i*2,(2,4*s,-9*s)),(30+i*2,(0,-3*s,6*s)),
              (42,(4,2*s,0)),(55,(-4,-4*s,4*s)),(67,(4,0,0)),(83,(0,2*s,-3*s)),(97,rest)])
        keys=[(1,(1,1,1)),(97,(1,1,1))]
        for t in (8+8*i,74+6*i):
            keys.extend([(t-2,(1,1,1)),(t,(1,.09,1)),(t+2,(1,1,1))])
        curve(actor+'.blink',sorted(keys),'scale')
        for direction,side in ([(1,'')] if actor=='Moa' else SIDES):
            curve(actor+'.antenna'+side,[(1,rest),(41,(0,7*direction,0)),(50,(0,-12*direction,0)),
                  (58,(0,6*direction,0)),(67,(0,10*direction,0)),(74,(0,-7*direction,0)),(83,rest),(97,rest)])
    for name,amount in [('Moa.hand.L',17),('Coat.hand.L',18),('Coat.forearm.L',7)]:
        curve(name,[(1,rest),(9,rest),(15,(0,-amount,0)),(21,(0,amount,0)),
              (27,(0,-amount,0)),(34,rest),(97,rest)])
    curve('Hat',[(1,rest),(47,rest),(57,(0,0,.057)),(68,rest),(97,rest)],'location')
    arm.animation_data.action.name='Trio | Look, wave and jump'
    for label,f in [('Rest',1),('Wave',21),('Crouch',42),('Air',55),('Land',67),('Loop',97)]:
        scene.timeline_markers.new(label,frame=f)
    scene.frame_set(1)


def _edit_view():
    # The source files have no camera and use the factory perspective.
    # Open facing the controls, with the tower and its jump arc in frame.
    if not bpy.context.screen:
        return
    for area in bpy.context.screen.areas:
        if area.type!='VIEW_3D':
            continue
        space=area.spaces.active
        space.overlay.show_relationship_lines=False
        space.overlay.show_cursor=False
        space.overlay.show_ortho_grid=False
        space.shading.type='SOLID'
        space.shading.color_type='MATERIAL'
        space.shading.studio_light='paint.sl'
        space.shading.show_specular_highlight=False
        region=space.region_3d
        region.view_perspective='ORTHO'
        region.view_rotation=Quaternion((.70710678,.70710678,0,0))
        region.view_location=(0,0,1.74)
        region.view_distance=5.4


def rig_trio(objects,scene):
    """Bind an unjoined production trio, then return its pose armature."""
    parts = list(objects)
    pivots = {_tag(ob):ob for ob in parts if ob.type=='EMPTY'}
    if not all(name in pivots for name in ('Trio','Overcoat','Captain','Scout','Picker')):
        raise ValueError('Expected the standalone, unjoined trio.blend')
    if any(ob.type=='ARMATURE' for ob in parts):
        raise ValueError('This file already has a rig')
    bpy.context.view_layer.update()
    arm=_create_rig(scene,pivots)
    # Retain the rest hierarchy for accessory editing. An empty is never
    # driven by a pose bone, so no part can inherit the animation twice.
    pivots['Trio'].parent=arm
    for ob in parts:
        if ob.type=='MESH':
            _skin(ob,arm)
        elif ob.type=='EMPTY':
            ob.hide_set(True)
    _demo(scene,arm)
    _edit_view()
    bpy.context.view_layer.update()
    return arm
