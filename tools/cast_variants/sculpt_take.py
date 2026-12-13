"""Animate an editable, unjoined copy of the market cast in Blender.

Run once on the reproduction after parenting, before adding pose animation.
The original mesh is Basis. The two additive offsets on a head are relative
to each other, so modelling and blocking can be inspected independently.
"""
import re

import bpy
from mathutils import Vector


_HEADS = {
    'Captain': (49, ('Nuri cranium', 'Pudding cheek')),
    'Picker': (97, ('Moa cranium', 'Strawberry bun')),
    'Scout': (145, ('Duri cranium', 'Little thundercloud')),
    'clerk_Head': (193, ('Cheeks',)),
}
_PAINT = {
    'Captain': (241, 255), 'Picker': (248, 262), 'Scout': (255, 269),
    'Coat': (261, 275), 'Uniform': (267, 281), 'clerk_Head': (274, 288),
}
_FEELER = {'Antenna', 'Beacon', 'Signal glint', 'Satellite', 'Orbit ring'}
_MASS = {
    'Twilled cotton', 'Lining', 'Blouse', 'Trousers', 'Slacks', 'Neck',
    'Blouse sleeve', 'Left sleeve', 'Right sleeve', 'Forearm', 'Hand',
    'Palm', 'Ankle', 'Sock', 'High top', 'Trainer', 'Rubber sole', 'Sole',
}


def _name(ob):
    # Duplicated objects acquire numbered suffixes, e.g. Cheeks.001.002.
    return re.sub(r'(?:\.\d+)+$', '', ob.name)


def _family(ob):
    while ob:
        yield ob
        ob = ob.parent


def _bounds(points):
    low = Vector(tuple(min(axis) for axis in zip(*points)))
    high = Vector(tuple(max(axis) for axis in zip(*points)))
    return (low+high)*.5, (high-low)*.5


def _unit_axes(radii):
    return Vector(tuple(1/max(r, .000001) for r in radii))


def _grey_material(original, group, cache):
    """Keep both the reference cast and materials in other shots independent."""
    key = (group, original)
    if key in cache:
        return cache[key]
    mat = original.copy()
    mat.name = f'{original.name} | {group} clay'
    mat.animation_data_clear()
    channels = [(mat, 'diffuse_color')]
    if mat.node_tree:
        mat.node_tree.animation_data_clear()
        for node in mat.node_tree.nodes:
            if node.type == 'BSDF_PRINCIPLED':
                channels.append((node.inputs['Base Color'], 'default_value'))
    start, finish = _PAINT[group]
    for owner, prop in channels:
        rgba = tuple(getattr(owner, prop))
        # Tinted clay with restrained value differences keeps the eye sockets,
        # stitching and raised pencil lines legible in material preview.
        luminance = sum(c*w for c, w in zip(rgba, (.213, .715, .072)))
        value = .086 + .53*max(luminance, 0.)**.53
        setattr(owner, prop, (value*.97, value, value*1.03, rgba[3]))
        owner.keyframe_insert(data_path=prop, frame=start)
        setattr(owner, prop, rgba)
        owner.keyframe_insert(data_path=prop, frame=finish)
    cache[key] = mat
    return mat


def _offset(ob, title, points, start, finish, relative=None):
    if not ob.data.shape_keys:
        ob.shape_key_add(name='Basis', from_mix=False)
    block = ob.shape_key_add(name=title, from_mix=False)
    if relative is not None:
        block.relative_key = relative
    block.data.foreach_set('co', [v for point in points for v in point])
    # Two keys per pass give a continuous ease with flat tangents on either end.
    for frame, value in ((start, 1.), (finish, 0.)):
        block.value = value
        block.keyframe_insert(data_path='value', frame=frame)
    return block


def _timing(ob, start):
    """Pull paired features at once, from the large forms to the fine relief."""
    label = _name(ob).lower()
    path = ' '.join(_name(p).lower() for p in _family(ob))
    if 'fedora' in path:
        lo, hi = (24, 41) if any(k in label for k in ('brim','felt','crown','edge')) else (30, 47)
    elif any(k in label for k in ('curl base','back wave','temples','volume','parting',
                                   'fringe','swoop','bun','plait','elf ear','flipper','gill',
                                   'chin','crest','wing','tuft','horn','fin')) or label == 'ear':
        lo, hi = 0, 20
    elif 'eyes' in path or any(k in label for k in ('sclera','iris','pupil','eye','lid')):
        lo, hi = (18, 34) if any(k in label for k in ('light','bounce','shine','star')) else (7, 28)
    elif any(k in label for k in ('nose','beak','brow','cheek','rouge','lip',
                                   'mouth','smile','grin','tongue','tooth','lash')):
        lo, hi = 14, 35
    elif any(k in label for k in ('glint','gleam','highlight','spot','petal','pollen',
                                   'stud','drop','freckle','spark','leaf','star','pin')):
        lo, hi = 29, 47
    else:
        lo, hi = 19, 42
    return start+lo, start+hi


def _head_parts(root, pieces, group, material_cache):
    start, names = _HEADS[group]
    base = next((ob for ob in pieces if _name(ob) in names), None)
    if base is None:
        raise ValueError(f'Missing {names[0]} under {root.name}')
    # Work in the head's rest coordinates throughout. Stroke meshes contain
    # baked coordinates, whereas the UV spheres have nonuniform object scale.
    # The same map handles both and respects rotated or scaled display roots.
    inverse = root.matrix_world.inverted()
    basis = inverse @ base.matrix_world
    center, radius = _bounds([basis @ v.co for v in base.data.vertices])
    mean = sum(radius)/3
    size = radius.lerp(Vector((mean,)*3), .56)
    to_radius, to_rough = _unit_axes(radius), _unit_axes(size)
    for ob in pieces:
        matrix = inverse @ ob.matrix_world
        local = matrix.inverted()
        points = [matrix @ v.co for v in ob.data.vertices]
        if ob == base:
            # Project the original rings onto an egg. The angular sampling,
            # seams and poles stay in order as the final cheeks are sculpted.
            rough = []
            for p in points:
                normal = (p-center)*to_radius
                rough.append(center + normal.normalized()*size)
            lo, hi = start, start+18
        elif _name(ob) in _FEELER:
            # One scale per antenna assembly. A bulb, reflection and
            # orbit ring remain registered to the end of the growing stalk.
            rough = [center + (p-center)*.42 for p in points]
            lo, hi = start, start+23
        else:
            # Each detail starts just under the clay. Compress it about a
            # single anchor rather than clamping individual vertices, which
            # can flatten small parts or turn triangles inside out.
            mid, extents = _bounds(points)
            axis = ((mid-center)*to_rough).normalized()
            extent = (extents*to_rough).length
            scale = min(.28, .12/max(.01, extent))
            depth = .934 - scale*extent
            anchor = center + size*axis*depth
            rough = [anchor+(p-mid)*scale for p in points]
            lo, hi = _timing(ob, start)
        rough_key = _offset(ob, 'Clay volume', [local @ p for p in rough], lo, hi)
        # The head and everything inside it share this early deformation.
        # At frame 48 the second offset is zero, leaving the clay key alone.
        squash = Vector((.83,.89,.92))
        _offset(ob, 'Block in', [local @ (center+(p-center)*squash) for p in rough],
                1, 38, rough_key)
        _paint(ob, group, material_cache)


def _paint(ob, group, cache):
    for slot in ob.material_slots:
        if slot.material:
            slot.material = _grey_material(slot.material, group, cache)


def _clothes(ob, group, cache):
    """First establish solids, then cuffs and hems, finally small fittings."""
    label = _name(ob)
    parent = _name(ob.parent) if ob.parent else ''
    points = [v.co.copy() for v in ob.data.vertices]
    mid, radii = _bounds(points)
    matrix = ob.matrix_local.copy()
    inverse = matrix.inverted()
    # During blocking the raised hand follows the end of its bent sleeve.
    # Grow the fingers from the same wrist so they stay attached.
    wrist = Vector((-.027,.026,-.096))
    if label in _MASS:
        # Round off superellipsoids. Leave the garment openings and bent sleeve
        # paths intact, so the smaller shapes stay inside their parents.
        shape = []
        unit = _unit_axes(radii)
        origin = mid
        if parent == 'Wave' and label == 'Palm':
            origin = inverse @ (matrix @ mid + wrist)
        for p in points:
            delta = p-mid
            if min(radii) > .00001 and ob.scale.x != 1.0:
                delta = delta.lerp((delta*unit).normalized()*radii, .83)
            shape.append(origin+delta*Vector((.82,.83,.96)))
        lo, hi = 1, 24
    else:
        # Collapse towards the supporting body in its own joint frame. This
        # works for both the centred coat and the offset arm, boot and prop rigs.
        anchor = matrix @ mid
        if parent in {'Coat','clerk_Body','BootL','BootR'}:
            anchor.x *= .58
            anchor.y *= .37
        elif parent == 'Wave' and label in {'Pad','Palm pad','Thumb','Finger'}:
            palm = next((p for p in ob.parent.children if _name(p)=='Palm'), None)
            if palm:
                anchor = palm.matrix_local.translation + wrist
        elif parent in {'Carry','Wave'}:
            anchor.y += .125
        elif parent == 'Shopping list':
            anchor = Vector((-.056,.1,.08))
        else:
            anchor.y += .038
        seed = inverse @ anchor
        shape = [seed+(p-mid)*.037 for p in points]
        if label in {'Tomato apron','Turned hem','Collar','Leather strap','Cuff',
                     'Rolled cuff','Facing','Paper','Mitten','Thumb','Finger','Strap'}:
            lo, hi = 7, 35
        else:
            lo, hi = 18, 48
    _offset(ob, 'Tailor', shape, lo, hi)
    _paint(ob, group, cache)


def animate_sculpt(objects, subjects):
    """Key the right-hand copy. Set the scene to 24 fps and play frames 1–288.

    Pass only the unjoined reproduction and its four named pivots. Call
    scene.frame_set(...) after any further rigging and before the first render.
    The scene, cameras and object transforms are not keyed here.
    """
    bpy.context.view_layer.update()
    roots = {subjects[key]: key for key in _HEADS}
    pieces = {key: [] for key in _HEADS}
    cache = {}
    for ob in dict.fromkeys(objects):
        if ob.type != 'MESH' or not ob.data.vertices:
            continue
        if ob.data.users > 1:
            ob.data = ob.data.copy()
        parents = list(_family(ob))
        head = next((roots[p] for p in parents if p in roots), None)
        if head:
            pieces[head].append(ob)
        else:
            group = 'Uniform' if any(_name(p).startswith('clerk_') for p in parents) else 'Coat'
            _clothes(ob, group, cache)
    for group, parts in pieces.items():
        _head_parts(subjects[group], parts, group, cache)
