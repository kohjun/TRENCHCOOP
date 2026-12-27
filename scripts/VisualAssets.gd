extends Node

## Runtime Asset, Shader & GLB Loader for Totally Earthling!
## - Loads PNG, JPG, SVG (2x scale), GLSL .gdshader, and sculpted Blender .glb models directly from bytes!
## - ZERO Godot Editor `--import` required after `git pull`.
## - Uses separate cel palettes for the cast and environment, with camera-specific ink.

var _tex_cache: Dictionary = {}
var _shader_cache: Dictionary = {}
var _glb_cache: Dictionary = {}

const MeshKitScript = preload("res://scripts/MeshKit.gd")

# Blender socket names. Mascots use a wildcard for Blender's .001 suffix.
const CAST_TRIM := {
	"trench_trio": {"Captain_mesh": "TrimCaptain", "Picker_mesh": "TrimPicker", "Scout_mesh": "TrimScout"},
	"disguise": {"Fedora_mesh": "TrimHat"},
	"picker_hand": {"TrenchSleeve": "TrimSleeve"},
	"orbit_sneaker": {"OrbitSneaker": "TrimHeel"},
	"crew_clerk": {"clerk_Head_mesh": "TrimClerk"},
	"crew_citrus": {"citrus_Head": "TrimCitrus"},
	"crew_berry": {"berry_Head": "TrimBerry"},
	"mart_scanner": {"Scanner": "TrimScanner"},
	"mart_soda": {"Soda*": "TrimSoda"},
	"mart_toast": {"Toast*": "TrimToast"},
	"mart_penguin": {"Penguin*": "TrimPenguin"},
}


func _exit_tree() -> void:
	# static mesh/texture caches must be released before the RenderingServer shuts down
	MeshKitScript._cache.clear()
	for k in _glb_cache.keys():
		var proto: Node = _glb_cache[k]
		if is_instance_valid(proto):
			proto.free()
	_glb_cache.clear()
	_tex_cache.clear()
	_shader_cache.clear()


func stage_pixels(portrait := false) -> Vector2i:
	# The menu and film are composited as textures. Their source must
	# follow the physical window independently of the 1366 x 768 UI.
	var pixels := get_window().size
	var unit := clampi(ceili(minf(pixels.x / 16., pixels.y / 9.)), 120, 160)
	return Vector2i(8 if portrait else 16, 9) * unit


func get_texture(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]

	if FileAccess.file_exists(res_path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
		if bytes.size() > 0:
			var img := Image.new()
			var err: Error = ERR_FILE_UNRECOGNIZED
			if res_path.ends_with(".png"):
				err = img.load_png_from_buffer(bytes)
			elif res_path.ends_with(".jpg") or res_path.ends_with(".jpeg"):
				err = img.load_jpg_from_buffer(bytes)
			elif res_path.ends_with(".svg"):
				err = img.load_svg_from_buffer(bytes, 4.0)
			if err == OK and not img.is_empty():
				img.generate_mipmaps()
				var tex := ImageTexture.create_from_image(img)
				_tex_cache[res_path] = tex
				return tex

	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path) as Texture2D
		if loaded != null:
			_tex_cache[res_path] = loaded
			return loaded
	return null


func get_shader(res_path: String) -> Shader:
	if _shader_cache.has(res_path):
		return _shader_cache[res_path]

	if FileAccess.file_exists(res_path):
		var code: String = FileAccess.get_file_as_string(res_path)
		if code != "":
			var sh := Shader.new()
			sh.code = code
			_shader_cache[res_path] = sh
			return sh

	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path) as Shader
		if loaded != null:
			_shader_cache[res_path] = loaded
			return loaded
	return null


func instantiate_glb(res_path: String) -> Node3D:
	if _glb_cache.has(res_path):
		var proto: Node3D = _glb_cache[res_path]
		if is_instance_valid(proto):
			return proto.duplicate() as Node3D

	if not FileAccess.file_exists(res_path):
		if ResourceLoader.exists(res_path):
			var packed := load(res_path) as PackedScene
			if packed:
				return _cache_model(res_path, packed.instantiate() as Node3D)
		return null

	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
	if bytes.size() < 64:
		return null

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err: Error = doc.append_from_buffer(bytes, "", state)
	if err != OK:
		return null

	var scene_root: Node = doc.generate_scene(state)
	if scene_root == null:
		return null

	var holder := Node3D.new()
	holder.add_child(scene_root)
	return _cache_model(res_path, holder)


func _cache_model(res_path: String, holder: Node3D) -> Node3D:
	var sockets: Dictionary = CAST_TRIM.get(res_path.get_file().get_basename(), {})
	if not sockets.is_empty():
		_attach_cast_trim(holder, sockets)
	_glb_cache[res_path] = holder
	return holder.duplicate() as Node3D


func _attach_cast_trim(holder: Node3D, sockets: Dictionary) -> void:
	# Keep the mesh in the animated part's local space, ignoring the layout
	# transforms used for editing the contact sheet in Blender.
	var kit := instantiate_glb("res://assets/models/cast_trim.glb")
	if not kit:
		push_error("Could not load cast_trim.glb")
		return
	var paint := cartoon_paint(Color.WHITE, true, .31)
	for pattern in sockets:
		var anchors := holder.find_children(pattern, "MeshInstance3D", true, false)
		var part := kit.find_child(sockets[pattern], true, false) as MeshInstance3D
		if anchors.size() != 1 or not part:
			push_error("Missing or ambiguous cast socket %s" % pattern)
			continue
		var anchor := anchors[0] as MeshInstance3D
		var detail := MeshInstance3D.new()
		detail.name = part.name
		detail.mesh = part.mesh
		detail.layers = anchor.layers
		detail.material_override = paint
		anchor.add_child(detail)
	kit.free()


func make_toon_mat(
	color: Color,
	roughness: float = 0.46,
	_outline_width: float = 0.0,
	emission_strength: float = 0.0,
	tex_path: String = "",
	uv_scale: Vector3 = Vector3.ONE
) -> Material:
	var opts: Dictionary = {}
	if emission_strength > 0.0:
		opts["emit"] = emission_strength
	if tex_path != "":
		opts["tex"] = tex_path
		opts["uv"] = Vector2(uv_scale.x, uv_scale.y)
	return toon(color, roughness, opts)


## Main material factory. opts: tex, uv(Vector2), triplanar(bool), emit(float), emit_col(Color),
## vcol(bool), band([lo, hi, Color]), grad([strength, height]), sway(float), shadow(float), rim(float)
func toon(color: Color, roughness: float = 0.5, opts: Dictionary = {}) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = get_shader("res://shaders/toon_cel.gdshader")
	sm.set_shader_parameter("albedo_color", color)
	sm.set_shader_parameter("roughness_val", roughness)
	sm.set_shader_parameter("rim_strength", float(opts.get("rim", 0.26 if roughness < 0.6 else 0.12)))
	if opts.has("shadow"):
		sm.set_shader_parameter("shadow_strength", float(opts["shadow"]))
	if opts.has("emit"):
		sm.set_shader_parameter("emission_col", opts.get("emit_col", color))
		sm.set_shader_parameter("emission_str", float(opts["emit"]))
	if opts.has("tex"):
		var tex: Texture2D = get_texture(str(opts["tex"]))
		if tex != null:
			sm.set_shader_parameter("albedo_tex", tex)
			sm.set_shader_parameter("use_tex", 1.0)
			sm.set_shader_parameter("uv_scale", opts.get("uv", Vector2.ONE))
			if bool(opts.get("triplanar", false)):
				sm.set_shader_parameter("triplanar", 1.0)
	if bool(opts.get("vcol", false)):
		sm.set_shader_parameter("use_vcol", 1.0)
	if opts.has("band"):
		var bd: Array = opts["band"]
		sm.set_shader_parameter("band_lo", float(bd[0]))
		sm.set_shader_parameter("band_hi", float(bd[1]))
		if bd.size() > 2:
			sm.set_shader_parameter("band_color", bd[2])
	if opts.has("grad"):
		var gd: Array = opts["grad"]
		sm.set_shader_parameter("grad_strength", float(gd[0]))
		sm.set_shader_parameter("grad_height", float(gd[1]))
	if opts.has("sway"):
		sm.set_shader_parameter("sway", float(opts["sway"]))
		if not opts.has("grad"):
			sm.set_shader_parameter("grad_height", 1.0)
	return sm


func glass(color: Color, alpha: float = 0.22, rough: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = rough
	m.metallic_specular = 0.6
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.10
	return m


func glow(color: Color, energy: float = 1.6, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, alpha)
	if alpha < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func icon_mat(tex_path: String, unshaded: bool = true, alpha_cut: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = get_texture(tex_path)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if alpha_cut else BaseMaterial3D.TRANSPARENCY_ALPHA
	m.alpha_scissor_threshold = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func stylize_glb_tree(node: Node, layer_mask: int = 1, tint_override: Color = Color(0, 0, 0, 0), tex_path: String = "", uv_scale: Vector2 = Vector2.ONE) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.layers = layer_mask
		var mesh: Mesh = mi.mesh
		if mesh != null:
			var scount: int = mesh.get_surface_count()
			for si in range(scount):
				var base_col: Color = Color.WHITE
				var rough: float = 0.45
				var orig_mat: Material = mi.get_active_material(si)
				if orig_mat is BaseMaterial3D:
					var bm := orig_mat as BaseMaterial3D
					base_col = bm.albedo_color
					rough = bm.roughness
				if tint_override.a > 0.5:
					base_col = base_col * tint_override
				var mat: Material = make_toon_mat(base_col, rough, 0.0, 0.0, tex_path, Vector3(uv_scale.x, uv_scale.y, 1.0))
				mi.set_surface_override_material(si, mat)
	for child in node.get_children():
		stylize_glb_tree(child, layer_mask, tint_override, tex_path, uv_scale)


func cartoon_paint(color: Color, vertex_colors := false, roughness := -1.) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = get_shader("res://shaders/cartoon_paint.gdshader")
	paint.set_shader_parameter("pigment", color)
	paint.set_shader_parameter("use_vertex", vertex_colors)
	paint.set_shader_parameter("paint_roughness", .48 if vertex_colors and roughness < 0. else roughness)
	return paint


func _cast_finish(source: BaseMaterial3D, vertex_colors := false) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = get_shader("res://shaders/alien_finish.gdshader")
	paint.set_shader_parameter("pigment",source.albedo_color)
	paint.set_shader_parameter("use_vertex",vertex_colors or source.vertex_color_use_as_albedo)
	paint.set_shader_parameter("color_map",source.albedo_texture)
	paint.set_shader_parameter("material_map",source.roughness_texture)
	paint.set_shader_parameter("finish",Vector2(source.roughness,source.metallic))
	paint.set_shader_parameter("bump",source.normal_texture)
	paint.set_shader_parameter("relief",source.normal_scale*.66 if source.normal_enabled else 0.)
	return paint


func cartoon_cast(root: Node3D) -> void:
	var palette := {}
	var vcol_palette := {}
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.material_override:
			continue
		var array_mesh := part.mesh as ArrayMesh
		for i in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(i) as BaseMaterial3D
			if original == null:
				continue
			var has_vcol: bool = original.vertex_color_use_as_albedo or (
				array_mesh != null and (array_mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) != 0
			)
			var bank: Dictionary = vcol_palette if has_vcol else palette
			if not bank.has(original):
				if original.roughness_texture != null:
					bank[original] = _cast_finish(original, has_vcol)
				else:
					bank[original] = cartoon_paint(original.albedo_color, has_vcol, original.roughness)
			part.set_surface_override_material(i, bank[original])


func attach_outline_postprocess(cam: Camera3D, layer: int, portrait := false) -> MeshInstance3D:
	var sh: Shader = get_shader("res://shaders/portrait_ink.gdshader" if portrait else "res://shaders/stylized_outline.gdshader")
	if sh == null:
		return null
	var quad_inst := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	quad_inst.mesh = qm
	quad_inst.extra_cull_margin = 16384.0
	# Camera3D.current does not change child visibility. Only its own lens
	# should draw, even when head and torso look in opposite directions.
	quad_inst.layers = layer
	quad_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.render_priority = -100
	quad_inst.material_override = sm
	cam.add_child(quad_inst)
	cam.set_meta("lens", sm)
	return quad_inst


func make_poster_mat(tex_path: String, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.roughness = 0.42
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	var tex: Texture2D = get_texture(tex_path)
	if tex != null:
		m.albedo_texture = tex
	return m


func make_sonar_mat(color: Color, alpha: float = 0.85, emission_energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = emission_energy
	return m
