"""Runtime-only GLB mesh simplification and material surface batching.

Applied strictly after editable .blend sources are saved so authoring meshes,
armature rigs, pivot origins, coat dyes (CoatStyle.gd) and UV face/iris maps
remain untouched while cutting runtime draw calls and triangle counts.
"""
import bpy

DYE_JOINTS = {"Coat", "Overcoat", "Fedora", "Wave", "Carry"}
DYE_MATS = {"cloth", "lapel", "hem", "belt", "honey"}
SHOE_JOINTS = {"BootL", "BootR"}
SHOE_MATS = {"cherry", "melon"}


def _has_albedo_texture(mat):
    if not mat or not mat.use_nodes:
        return False
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if not bsdf:
        return False
    return bsdf.inputs["Base Color"].is_linked


def _base_linear_rgba(mat):
    if mat and mat.use_nodes:
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            c = bsdf.inputs["Base Color"].default_value
            return (float(c[0]), float(c[1]), float(c[2]), 1.0)
    if mat:
        c = mat.diffuse_color
        return (float(c[0]), float(c[1]), float(c[2]), 1.0)
    return (1.0, 1.0, 1.0, 1.0)


def _keep_separate(joint_name, mat):
    if mat is None:
        return True
    if _has_albedo_texture(mat):
        return True
    base_name = mat.name.split(".")[0]
    if joint_name in DYE_JOINTS and base_name in DYE_MATS:
        return True
    if joint_name in SHOE_JOINTS and base_name in SHOE_MATS:
        return True
    return False


def _find_pbr_maps(mat):
    mr_img = norm_img = None
    if not mat or not mat.use_nodes:
        return None, None
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image:
            nm = node.image.name
            if "metalrough" in nm:
                mr_img = node.image
            elif "normal" in nm:
                norm_img = node.image
    return mr_img, norm_img


def _pbr_scalars(mat):
    if mat and mat.use_nodes:
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            return (
                float(bsdf.inputs["Roughness"].default_value),
                float(bsdf.inputs["Metallic"].default_value),
            )
    if mat:
        return (float(mat.roughness), float(mat.metallic))
    return (0.5, 0.0)


def _make_batch_material(cache, key, template, textured):
    if key in cache:
        return cache[key]
    rough, metal = _pbr_scalars(template)
    mat = bpy.data.materials.new(key)
    mat.use_nodes = True
    mat.diffuse_color = (1.0, 1.0, 1.0, 1.0)
    mat.roughness = rough
    mat.metallic = metal
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    vcol = nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Color"
    vcol.location = (-520, 320)
    link(vcol.outputs["Color"], bsdf.inputs["Base Color"])
    if textured:
        mr_img, norm_img = _find_pbr_maps(template)
        if mr_img is not None:
            tex_mr = nodes.new("ShaderNodeTexImage")
            tex_mr.image = mr_img
            tex_mr.location = (-840, 120)
            sep = nodes.new("ShaderNodeSeparateColor")
            sep.location = (-440, 120)
            link(tex_mr.outputs["Color"], sep.inputs[0])
            link(sep.outputs[1], bsdf.inputs["Roughness"])
            link(sep.outputs[2], bsdf.inputs["Metallic"])
        if norm_img is not None:
            tex_nm = nodes.new("ShaderNodeTexImage")
            tex_nm.image = norm_img
            tex_nm.location = (-840, -200)
            nmap = nodes.new("ShaderNodeNormalMap")
            nmap.location = (-420, -200)
            link(tex_nm.outputs["Color"], nmap.inputs["Color"])
            link(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    cache[key] = mat
    return mat


def decimate_subpart(ob, min_polys=120):
    """Simplify dense curved sub-pieces before joining while preserving UV seams."""
    me = ob.data
    n = len(me.polygons)
    if n < min_polys:
        return
    has_tex = any(_has_albedo_texture(m) for m in me.materials if m)
    ratio = 0.42 if has_tex else (0.42 if n > 500 else 0.52)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    dec = ob.modifiers.new("RuntimeDecimate", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = ratio
    dec.use_collapse_triangulate = False
    bpy.ops.object.modifier_apply(modifier=dec.name)


def batch_joint_materials(ob, joint_name, cache, textured=False):
    """Bake solid material albedos into face-corner COLOR_0 and merge slots."""
    me = ob.data
    if len(me.materials) <= 1 and not any(m and not _keep_separate(joint_name, m) for m in me.materials):
        return
    mats = list(me.materials)
    if not mats:
        return
    slot_colors = [_base_linear_rgba(m) for m in mats]
    slot_keep = [_keep_separate(joint_name, m) for m in mats]
    if all(slot_keep):
        return
    new_mats = []
    new_index_for_old = {}
    for idx, m in enumerate(mats):
        if m is None:
            continue
        if slot_keep[idx]:
            target_mat = m
        else:
            if textured:
                kind = str(m.get("finish", "enamel"))
                bkey = f"batch_{kind}"
            else:
                rough, _ = _pbr_scalars(m)
                r_tag = int(round(rough * 100))
                bkey = f"batch_paint_{r_tag}"
            target_mat = _make_batch_material(cache, bkey, m, textured)
        if target_mat not in new_mats:
            new_mats.append(target_mat)
        new_index_for_old[idx] = new_mats.index(target_mat)

    # Ensure only our target Color attribute exists as active render color.
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    col_attr = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    white = (1.0, 1.0, 1.0, 1.0)
    loop_rgba = [1.0] * (len(me.loops) * 4)
    final_poly_mat = [0] * len(me.polygons)
    for p_idx, poly in enumerate(me.polygons):
        old_i = poly.material_index
        rgba = white if (old_i >= len(slot_keep) or slot_keep[old_i]) else slot_colors[old_i]
        r, g, b, a = rgba
        for li in poly.loop_indices:
            base = li * 4
            loop_rgba[base] = r
            loop_rgba[base + 1] = g
            loop_rgba[base + 2] = b
            loop_rgba[base + 3] = a
        final_poly_mat[p_idx] = new_index_for_old.get(old_i, 0)
    col_attr.data.foreach_set("color", loop_rgba)
    me.color_attributes.active_color = col_attr
    me.color_attributes.render_color_index = 0
    # Clear and repopulate material slots BEFORE assigning polygon material_index
    # because Blender resets material_index to 0 during materials.clear().
    me.materials.clear()
    for m in new_mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", final_poly_mat)
    me.update()
