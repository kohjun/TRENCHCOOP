extends RefCounted

## Visual set-builder for the sunlit neighbourhood mart.
## StockPlan supplies shelf and plate coordinates to both this scene and MartBuilder.
## MultiMesh batches the hundreds of decorative products outside the six interactive bays.

const MeshKit = preload("res://scripts/MeshKit.gd")
const Stock = preload("res://scripts/StockPlan.gd")
const Team = preload("res://scripts/AisleTeam.gd")

const SUN_ROT_DEG := Vector3(-46.0, 24.0, 0.0)
const CEIL_Y: float = 4.7

# Pale reserve stock keeps the playable cartons, boxes and cans distinct.
const PAL_WARM := [Color(0.98, 0.78, 0.30), Color(0.97, 0.60, 0.28), Color(0.93, 0.84, 0.66), Color(0.80, 0.52, 0.34), Color(0.98, 0.90, 0.62)]
const PAL_SWEET := [Color(0.98, 0.66, 0.74), Color(0.80, 0.68, 0.96), Color(0.99, 0.86, 0.50), Color(0.98, 0.95, 0.88), Color(0.96, 0.56, 0.52)]
const PAL_FRESH := [Color(0.98, 0.97, 0.92), Color(0.99, 0.88, 0.66), Color(0.98, 0.76, 0.80), Color(0.90, 0.94, 0.80), Color(0.99, 0.93, 0.74)]
const PAL_FRUIT := [Color(0.98, 0.62, 0.20), Color(0.98, 0.84, 0.28), Color(0.70, 0.36, 0.62), Color(0.96, 0.46, 0.34), Color(0.72, 0.84, 0.32)]
const PAL_EARTH := [Color(0.70, 0.50, 0.34), Color(0.86, 0.70, 0.46), Color(0.94, 0.86, 0.70), Color(0.60, 0.44, 0.52), Color(0.90, 0.60, 0.36)]

var b: Node3D            # MartBuilder (owner of gameplay handles)
var rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _stock: Dictionary = {}
var _fixtures: Array[MeshInstance3D] = []
var sun_dir: Vector3


func _init(builder: Node3D) -> void:
	b = builder
	rng.seed = 20240917
	var basis := Basis.from_euler(Vector3(deg_to_rad(SUN_ROT_DEG.x), deg_to_rad(SUN_ROT_DEG.y), 0.0))
	sun_dir = -basis.z


func build() -> void:
	_shell()
	_ceiling()
	_storefront()
	_outdoors()
	_gondolas()
	_cooler()
	_produce_wall()
	_pantry_wall()
	_checkout()
	_front_of_house()
	_hanging_decor()
	_store_identity()
	_flush_stock()
	_batch_fixtures()


# Reuse a single draw for identical opaque shelf rails, ceiling trims and
# storefront pieces. Keep the per-instance transform so the object-space
# gradient, normal matrix, sway and contact shadows remain unchanged.
func _batch_fixtures() -> void:
	var groups := {}
	for part in _fixtures:
		if not part.visible or part.get_child_count() or part.layers != 1:
			continue
		if part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var paint := part.material_override as ShaderMaterial
		if not paint or paint.shader != VisualAssets.get_shader("res://shaders/toon_cel.gdshader"):
			continue
		var key := [part.mesh, paint]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	_fixtures.clear()
	for parts in groups.values():
		if parts.size() < 3:
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = parts[0].mesh
		instances.instance_count = parts.size()
		var holder := MultiMeshInstance3D.new()
		holder.multimesh = instances
		holder.material_override = parts[0].material_override
		for i in parts.size():
			instances.set_instance_transform(i,parts[i].transform)
			parts[i].free()
		b.add_child(holder)


# ============================================================== helpers

func M(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m: Material
	match name:
		"cream": m = VisualAssets.toon(Color(0.98, 0.95, 0.86), 0.62)
		"cream_dark": m = VisualAssets.toon(Color(0.90, 0.84, 0.72), 0.62)
		"white": m = VisualAssets.toon(Color(0.97, 0.97, 0.95), 0.40)
		"mint": m = VisualAssets.toon(Color(0.44, 0.82, 0.69), 0.50)
		"mint_deep": m = VisualAssets.toon(Color(0.20, 0.62, 0.52), 0.50)
		"coral": m = VisualAssets.toon(Color(0.95, 0.43, 0.37), 0.46)
		"mustard": m = VisualAssets.toon(Color(0.97, 0.76, 0.24), 0.42)
		"sky": m = VisualAssets.toon(Color("40b3f2"), 0.44)
		"lav": m = VisualAssets.toon(Color("9c72f1"), 0.46)
		"teal": m = VisualAssets.toon(Color("20b693"), 0.46)
		"pine": m = VisualAssets.toon(Color("127060"), 0.55)
		"navy": m = VisualAssets.toon(Color("37355f"), 0.6)
		"plum": m = VisualAssets.toon(Color("58398e"), 0.58)
		"marine": m = VisualAssets.toon(Color("225382"), 0.56)
		"orange": m = VisualAssets.toon(Color(0.96, 0.56, 0.30), 0.46)
		"ink": m = VisualAssets.toon(Color(0.21, 0.17, 0.16), 0.55)
		"steel": m = VisualAssets.toon(Color(0.76, 0.81, 0.86), 0.28)
		"steel_dark": m = VisualAssets.toon(Color(0.42, 0.46, 0.54), 0.40)
		"rubber": m = VisualAssets.toon(Color(0.24, 0.25, 0.30), 0.70)
		"terracotta": m = VisualAssets.toon(Color(0.86, 0.50, 0.36), 0.60)
		"leaf": m = VisualAssets.toon(Color(0.36, 0.74, 0.40), 0.55, {"sway": 0.03, "grad": [0.5, 0.5]})
		"leaf2": m = VisualAssets.toon(Color(0.24, 0.62, 0.40), 0.55, {"sway": 0.03, "grad": [0.5, 0.5]})
		"bush": m = VisualAssets.toon(Color(0.38, 0.76, 0.42), 0.6, {"grad": [0.6, 1.0]})
		"grass": m = VisualAssets.toon(Color(0.56, 0.84, 0.44), 0.7)
		"hill": m = VisualAssets.toon(Color(0.46, 0.80, 0.50), 0.7, {"grad": [0.5, 6.0]})
		"hill_far": m = VisualAssets.toon(Color(0.58, 0.84, 0.74), 0.7)
		"asphalt": m = VisualAssets.toon(Color(0.50, 0.52, 0.60), 0.75)
		"sidewalk": m = VisualAssets.toon(Color(0.92, 0.88, 0.80), 0.72)
		"cloud": m = VisualAssets.toon(Color(1.0, 1.0, 1.0), 0.5, {"emit": 0.25, "shadow": 0.85})
		"wood": m = VisualAssets.toon(Color(1.0, 0.96, 0.90), 0.5, {"tex": "res://assets/textures/wood_shelf.png", "uv": Vector2(0.55, 0.55), "triplanar": true})
		"wood_dark": m = VisualAssets.toon(Color(0.74, 0.64, 0.58), 0.5, {"tex": "res://assets/textures/wood_shelf.png", "uv": Vector2(0.55, 0.55), "triplanar": true})
		"floor":
			m = VisualAssets.toon(Color("ede6d7"), 0.57, {"tex": "res://assets/textures/mart_floor.png", "uv": Vector2(0.5, 0.5), "triplanar": true, "rim": 0.0})
			m.set_shader_parameter("finish", 1)
		"wall": m = VisualAssets.toon(Color("ffd08c"), 0.7, {"tex": "res://assets/textures/mart_wallpaper.png", "uv": Vector2(5.0, 1.0), "rim": 0.0})
		"ceiling": m = VisualAssets.toon(Color("f0e3ce"), 0.8, {"rim": 0.0, "shadow": 0.70})
		"bulb": m = VisualAssets.glow(Color(1.0, 0.93, 0.72), 1.55)
		"cool_glow": m = VisualAssets.glow(Color(0.54, 0.89, 1.0), 1.04)
		"cool_panel": m = VisualAssets.toon(Color("6098bd"), 0.45, {"emit": 0.15})
		"glass": m = VisualAssets.glass(Color(0.78, 0.95, 1.0), 0.16)
		"glass_door": m = VisualAssets.glass(Color(0.66, 0.92, 1.0), 0.26)
		"tire": m = VisualAssets.toon(Color(0.20, 0.20, 0.24), 0.8)
		"window_warm": m = VisualAssets.toon(Color(0.74, 0.90, 1.0), 0.2, {"emit": 0.25})
		_: m = VisualAssets.toon(Color.MAGENTA, 0.5)
	_mats[name] = m
	return m


func prim(mesh: Mesh, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = sc
	# Transparent geometry is drawn after the ink lens, so glass and glows
	# must not put their full-colour edges back over the closed lining.
	mi.layers = 16 if m is StandardMaterial3D and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 1
	mi.material_override = m
	(parent if parent != null else b).add_child(mi)
	if parent == null:
		_fixtures.append(mi)
	return mi


func box(pos: Vector3, size: Vector3, m: Material, r: float = 0.03, rot_deg: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	return prim(MeshKit.rounded_box(size, r, 2 if r < 0.05 else 3), pos, m, rot_deg, Vector3.ONE, parent)


func cyl(pos: Vector3, radius: float, height: float, m: Material, rot_deg: Vector3 = Vector3.ZERO, top_radius: float = -1.0, parent: Node3D = null) -> MeshInstance3D:
	var sides := 32 if maxf(radius, top_radius) >= .18 else 14
	return prim(MeshKit.cyl(radius, height, sides, top_radius), pos, m, rot_deg, Vector3.ONE, parent)


func ball(pos: Vector3, radius: float, m: Material, sc: Vector3 = Vector3.ONE, parent: Node3D = null) -> MeshInstance3D:
	return prim(MeshKit.sphere(radius, 24 if radius >= .16 else 14), pos, m, Vector3.ZERO, sc, parent)


func collide(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	b.add_child(body)
	return body


func glb(path: String, pos: Vector3, yaw: float = 0.0, sc: float = 1.0, rot_extra: Vector3 = Vector3.ZERO) -> Node3D:
	var inst: Node3D = VisualAssets.instantiate_glb(path)
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees = Vector3(rot_extra.x, yaw, rot_extra.z)
	inst.scale = Vector3(sc, sc, sc)
	b.add_child(inst)
	VisualAssets.stylize_glb_tree(inst, 1)
	return inst


func icon_quad(tex_path: String, pos: Vector3, size: float, yaw: float = 0.0, parent: Node3D = null, double_sided: bool = true) -> MeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var mi: MeshInstance3D = prim(qm, pos, VisualAssets.icon_mat(tex_path), Vector3(0.0, yaw, 0.0), Vector3.ONE, parent)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 16
	if not double_sided:
		(mi.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK
	return mi


class SignLabel extends Label3D:
	var cap_height := .25

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED:
			fit_text()

	func fit_text() -> void:
		# Keep long English translations within the same physical sign.
		var face := font if font != null else ThemeDB.fallback_font
		var width := face.get_string_size(tr(text),HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		var max_width := maxf(2.96,float(text.length())*1.15) * cap_height
		pixel_size = minf(cap_height/(font_size*.9),max_width/maxf(width,1.))


func _lettering(parent: Node3D, pos: Vector3, caption: String, cap_height: float, ink: Color = Color("362033")) -> Label3D:
	# Typeset directly on the physical sign. Depth tests remain on and all
	# lettering follows the board's orientation, even from behind the aisle.
	var label := SignLabel.new()
	# Transparent letters draw after the lens. Keep the store's signage
	# and aisle clues in the same view as the printed packaging.
	label.layers = 16
	label.text = caption
	label.position = pos
	if GameProfile.font:
		label.font = GameProfile.font
	label.font_size = 200
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.cap_height = cap_height
	label.fit_text()
	label.outline_size = 4
	label.modulate = ink
	label.outline_modulate = ink
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
	return label


func _planet_badge(parent: Node3D, pos: Vector3, scale_factor: float) -> void:
	# The grinning blue planet is the shop's mascot, repeated on the
	# storefront and the produce department's marquee.
	var holder := Node3D.new()
	holder.position = pos
	holder.scale = Vector3.ONE * scale_factor
	parent.add_child(holder)
	ball(Vector3.ZERO, 0.5, M("sky"), Vector3.ONE, holder)
	for land in [[-0.26, 0.29, 0.13], [-0.17, 0.35, 0.12], [0.28, 0.20, 0.17], [0.37, 0.10, 0.10], [-0.38, -0.05, 0.14]]:
		var x: float = land[0]
		var y: float = land[1]
		var z: float = sqrt(0.25 - x*x - y*y)
		ball(Vector3(x, y, z) * 0.93, land[2], M("leaf"), Vector3(1, 0.85, 0.68), holder)
	var orbit := TorusMesh.new()
	orbit.inner_radius = 0.66
	orbit.outer_radius = 0.735
	orbit.rings = 48
	orbit.ring_segments = 8
	prim(orbit, Vector3(0, -0.09, 0), M("mustard"), Vector3(17, 0, -13), Vector3.ONE, holder)
	for s in [-1, 1]:
		ball(Vector3(0.14*s, 0.022, 0.48), 0.047, M("ink"), Vector3(1, 1.48, 0.68), holder)
		ball(Vector3(0.14*s-0.016, 0.054, 0.51), 0.014, M("cream"), Vector3.ONE, holder)
		ball(Vector3(0.228*s, -0.057, 0.44), 0.046, M("coral"), Vector3(1.3, 0.67, 0.47), holder)
	ball(Vector3(0, -0.087, 0.49), 0.057, M("ink"), Vector3(1, 0.70, 0.42), holder)
	ball(Vector3(0, -0.108, 0.505), 0.036, M("coral"), Vector3(1, 0.42, 0.28), holder)


func _marquee(pos: Vector3, yaw: float, caption: String, sc: float = 1.0) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw
	holder.scale = Vector3.ONE * sc
	b.add_child(holder)
	box(Vector3.ZERO, Vector3(3.86, 1.03, 0.30), M("navy"), 0.14, Vector3.ZERO, holder)
	box(Vector3(0, 0, 0.11), Vector3(3.79, 0.96, 0.19), M("mustard"), 0.09, Vector3.ZERO, holder)
	box(Vector3(0, 0, 0.17), Vector3(3.53, 0.78, 0.12), M("pine"), 0.05, Vector3.ZERO, holder)
	_planet_badge(holder, Vector3(-1.54, 0, 0.28), 1.00)
	var lettering := _lettering(holder, Vector3(0.47, 0.012, 0.24), caption, 0.49, Color("fff4c9"))
	lettering.outline_modulate = Color("153c39")
	lettering.outline_size = 8
	for i in range(8):
		for side in [-1, 1]:
			ball(Vector3(-0.71 + 0.35*i, side * 0.426, 0.214), 0.032, M("bulb"), Vector3.ONE, holder)


func _store_identity() -> void:
	_marquee(Vector3(-6.6, 3.97, 11.28), 180, "지구마트", 0.90)
	_marquee(Vector3(6.6, 3.97, 11.28), 180, "또 만나요", 0.90)
	_marquee(Vector3(-9.40, 2.12, -1.58), 44.0, "제철 과일", 0.76)
	_marquee(Vector3(10.06, 3.43, -4.55), -90, "지구마트", 0.86)
	for side in [-1, 1]:
		box(Vector3(10.43 * side, 3.36, 0.0), Vector3(0.08, 0.17, 22.98), M("pine"), 0.024)
		box(Vector3(10.43 * side, 3.21, 0.0), Vector3(0.08, 0.08, 22.98), M("coral"), 0.023)
	# Floor inlay with inlaid destination arrows around the front aisle.
	for x in [-4.05, 3.06]:
		for dx in [-0.6, 0.6]:
			box(Vector3(x + dx, 0.004, 4.08), Vector3(.073, .008, 6.96), M("sky") if x < 0 else M("lav"), .003)
		for z in [0.77, 1.18, 6.33, 6.74]:
			_chevron(Vector3(x, .009, z), 0.0, M("marine") if x < 0 else M("plum"))
	for x in [-2.07, -1.58, 1.70, 2.17, 4.52]:
		_chevron(Vector3(x, .009, 4.69), -90, M("mustard"))
	for z in [7.72, 8.14, 8.56]:
		_chevron(Vector3(0, .009, z), 180, M("pine"))
	var runner := _lettering(b, Vector3(0.0, 0.040, 9.9), "지구마트", .57, Color("fff4cb"))
	runner.rotation_degrees = Vector3(-90, 180, 0)


func _chevron(pos: Vector3, yaw: float, mat: Material) -> void:
	var heading := Basis(Vector3.UP, deg_to_rad(yaw))
	for sx in [-1, 1]:
		box(pos + heading * Vector3(.126*sx, 0, 0), Vector3(.36, .009, .086), mat, .003, Vector3(0, yaw - sx * 32.0, 0))


func _aisle_sign(center: Vector3, color: String, number: String, title: String, icon: String) -> void:
	for dx in [-0.68, 0.68]:
		var height: float = CEIL_Y - center.y - 0.32
		cyl(center + Vector3(dx, 0.32 + height / 2.0, 0.0), 0.016, height, M("ink"))
		cyl(center + Vector3(dx, 0.38, 0.0), 0.048, 0.14, M("mustard"))
	box(center, Vector3(2.25, 0.78, 0.2), M("ink"), 0.10)
	for side in [-1, 1]:
		var face := Node3D.new()
		face.position = center
		face.rotation_degrees.y = 0 if side == 1 else 180
		b.add_child(face)
		box(Vector3(0, 0, 0.084), Vector3(2.18, 0.71, 0.12), M(color), 0.055, Vector3.ZERO, face)
		box(Vector3(0.26, 0, 0.147), Vector3(1.54, 0.53, 0.04), M("cream"), 0.018, Vector3.ZERO, face)
		_lettering(face, Vector3(-0.80, 0.01, 0.16), number, 0.385)
		_lettering(face, Vector3(0.07, 0.018, 0.18), title, 0.324)
		icon_quad("res://assets/icons/" + icon + ".svg", Vector3(0.78, 0, 0.18), 0.46, 0, face, false).layers = 16


func omni(pos: Vector3, col: Color, energy: float, rng_m: float, shadows: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadows
	l.light_specular = 0.3
	b.add_child(l)
	return l


# -------------------------------------------------------------- stock (MultiMesh)

func put(kind: String, pos: Vector3, col: Color, yaw_deg: float = 0.0, sc: float = 1.0) -> void:
	if not _stock.has(kind):
		_stock[kind] = {"xf": [], "col": []}
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3(sc, sc, sc))
	_stock[kind]["xf"].append(Transform3D(basis, pos))
	_stock[kind]["col"].append(col.srgb_to_linear())


## Fills a shelf run with "facings": repeated runs of one product in one colour, like a real store.
func stock_line(start: Vector3, dir: Vector3, length: float, depth_dir: Vector3, rows: int, kinds: Array, pal: Array, fill: float = 0.94) -> void:
	var t: float = 0.02
	var yaw: float = rad_to_deg(atan2(-dir.z, dir.x))
	while t < length - 0.08:
		var kind: String = str(kinds[rng.randi_range(0, kinds.size() - 1)])
		var fp: Vector2 = MeshKit.product_footprint(kind)
		var col: Color = pal[rng.randi_range(0, pal.size() - 1)]
		var facings: int = rng.randi_range(2, 5)
		for _f in range(facings):
			if t + fp.x > length:
				break
			for r in range(rows):
				if rng.randf() > fill and r == 0:
					continue
				var p: Vector3 = start + dir * (t + fp.x * 0.5) + depth_dir * (float(r) * (fp.y + 0.012))
				var jit := Vector3(rng.randf_range(-0.006, 0.006), 0.0, rng.randf_range(-0.006, 0.006))
				var c: Color = col.lightened(rng.randf_range(-0.03, 0.05))
				put(kind, p + jit, c, yaw + rng.randf_range(-5.0, 5.0))
			t += fp.x + 0.008
		t += 0.035


func pile(center: Vector3, radius: float, count: int, kind: String, pal: Array, layers: int = 2) -> void:
	for ly in range(layers):
		var rr: float = radius * (1.0 - float(ly) * 0.38)
		var n: int = maxi(1, int(float(count) * (1.0 - float(ly) * 0.45)))
		for i in range(n):
			var ang: float = float(i) / float(n) * TAU + float(ly) * 0.7
			var rad: float = rr * (0.35 + 0.65 * rng.randf())
			var p := center + Vector3(cos(ang) * rad, float(ly) * 0.085, sin(ang) * rad * 0.8)
			put(kind, p, pal[rng.randi_range(0, pal.size() - 1)], rng.randf_range(0.0, 360.0))


func _flush_stock() -> void:
	var bands := {
		"bottle": [0.055, 0.135], "jar": [0.04, 0.10], "bag": [0.07, 0.15], "tub": [0.03, 0.065],
		"pouch": [0.045, 0.105], "tall": [0.08, 0.19], "loaf": [.017, .084],
	}
	for kind in _stock.keys():
		var xfs: Array = _stock[kind]["xf"]
		var cols: Array = _stock[kind]["col"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = MeshKit.product_mesh(str(kind))
		mm.instance_count = xfs.size()
		for i in range(xfs.size()):
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_color(i, cols[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.layers = 16
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var opts: Dictionary = {"vcol": true}
		if bands.has(kind):
			opts["band"] = [bands[kind][0], bands[kind][1], Color("fce9bc")]
		mmi.material_override = VisualAssets.toon(Color("efe9df"), 0.68, opts)
		b.add_child(mmi)
		# The lining diffuses distant stock into a soft, anonymous mass.
		# Reserve bright clouds for the 72 interactive items in front.
		var bank := MultiMesh.new()
		bank.transform_format = MultiMesh.TRANSFORM_3D
		bank.mesh = MeshKit.sphere(.112, 8)
		bank.instance_count = xfs.size()
		for i in range(xfs.size()):
			var origin: Vector3 = xfs[i].origin + Vector3.UP * (.074 + .029 * sin(i * 3.76))
			bank.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin))
		var fog := MultiMeshInstance3D.new()
		fog.multimesh = bank
		fog.layers = 4
		fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fog.material_override = VisualAssets.toon(Color("#8882ac"),.95,{"rim":.04})
		b.add_child(fog)
	_stock.clear()


# ============================================================== architecture

func _shell() -> void:
	_perimeter()
	prim(MeshKit.rounded_box(Vector3(21.5, 0.5, 23.5), 0.01, 1), Vector3(0.0, -0.25, 0.0), M("floor"))

	# walls
	box(Vector3(0.0, 2.35, -11.75), Vector3(22.0, 4.7, 0.5), M("wall"), 0.01)
	box(Vector3(-10.75, 2.35, 0.0), Vector3(0.5, 4.7, 24.0), M("wall"), 0.01)
	box(Vector3(10.75, 2.35, 0.0), Vector3(0.5, 4.7, 24.0), M("wall"), 0.01)

	# baseboards, chair rail caps, crown moulding
	for side in [-1.0, 1.0]:
		box(Vector3(side * 10.46, 0.11, 0.0), Vector3(0.10, 0.22, 23.0), M("wood_dark"), 0.03)
		box(Vector3(side * 10.44, 4.52, 0.0), Vector3(0.16, 0.22, 23.0), M("cream"), 0.05)
		for pz in [-7.6, -1.2, 5.2]:
			box(Vector3(side * 10.42, 2.35, pz), Vector3(0.20, 4.7, 0.34), M("wood"), 0.04)
	box(Vector3(0.0, 0.11, -11.46), Vector3(21.0, 0.22, 0.10), M("wood_dark"), 0.03)
	box(Vector3(0.0, 4.52, -11.44), Vector3(21.0, 0.22, 0.16), M("cream"), 0.05)


func _perimeter() -> void:
	collide(Vector3(0.0, -0.25, 0.0), Vector3(40.0, 0.5, 60.0))
	collide(Vector3(0.0, 2.35, -11.75), Vector3(22.0, 4.7, 0.5))
	collide(Vector3(-10.75, 2.35, 0.0), Vector3(0.5, 4.7, 24.0))
	collide(Vector3(10.75, 2.35, 0.0), Vector3(0.5, 4.7, 24.0))


func _ceiling() -> void:
	# Ceiling slabs leave six skylights; the sun pours real light pools onto the floor through them.
	var sky_z := [[-6.4, -4.4], [1.0, 3.0]]
	var sky_x := [[-7.6, -4.2], [-1.7, 1.7], [4.2, 7.6]]
	var solid_z := [[-11.5, -6.4], [-4.4, 1.0], [3.0, 11.5]]
	for sz in solid_z:
		var zc: float = (float(sz[0]) + float(sz[1])) * 0.5
		box(Vector3(0.0, CEIL_Y + 0.15, zc), Vector3(21.5, 0.3, float(sz[1]) - float(sz[0])), M("ceiling"), 0.01)
	var fill_x := [[-10.75, -7.6], [-4.2, -1.7], [1.7, 4.2], [7.6, 10.75]]
	for kz in sky_z:
		var zc: float = (float(kz[0]) + float(kz[1])) * 0.5
		for fx in fill_x:
			var xc: float = (float(fx[0]) + float(fx[1])) * 0.5
			box(Vector3(xc, CEIL_Y + 0.15, zc), Vector3(float(fx[1]) - float(fx[0]), 0.3, float(kz[1]) - float(kz[0])), M("ceiling"), 0.01)
		for kx in sky_x:
			var xc: float = (float(kx[0]) + float(kx[1])) * 0.5
			var w: float = float(kx[1]) - float(kx[0])
			var d: float = float(kz[1]) - float(kz[0])
			# timber frame + cross bar
			box(Vector3(xc, CEIL_Y - 0.03, float(kz[0]) + 0.04), Vector3(w + 0.2, 0.16, 0.14), M("wood"), 0.03)
			box(Vector3(xc, CEIL_Y - 0.03, float(kz[1]) - 0.04), Vector3(w + 0.2, 0.16, 0.14), M("wood"), 0.03)
			box(Vector3(float(kx[0]) + 0.04, CEIL_Y - 0.03, zc), Vector3(0.14, 0.16, d), M("wood"), 0.03)
			box(Vector3(float(kx[1]) - 0.04, CEIL_Y - 0.03, zc), Vector3(0.14, 0.16, d), M("wood"), 0.03)
			box(Vector3(xc, CEIL_Y + 0.10, zc), Vector3(0.07, 0.07, d), M("wood"), 0.02)
			_sun_shaft(Vector3(xc, CEIL_Y, zc), minf(w, d) * 0.46, 0.085)

	# timber beams + pendant lamps
	var shade_mesh: ArrayMesh = MeshKit.lathe(PackedVector2Array([
		Vector2(0.05, 0.30), Vector2(0.10, 0.27), Vector2(0.30, 0.10), Vector2(0.46, 0.0), Vector2(0.48, -0.02), Vector2(0.44, -0.01),
		Vector2(0.28, 0.08), Vector2(0.09, 0.24), Vector2(0.0, 0.26),
	]), 32)
	for rz in [-7.6, -1.2, 5.2]:
		box(Vector3(0.0, 4.50, rz), Vector3(21.2, 0.26, 0.32), M("wood"), 0.05)
		var lift := .30 if rz == -1.2 else 0.
		for lx in [-5.8, 0.0, 5.8]:
			cyl(Vector3(lx, 4.04 + lift*.5, rz), 0.018, 0.70-lift, M("ink"))
			prim(shade_mesh, Vector3(lx, 3.46+lift, rz), M("pine"))
			ball(Vector3(lx, 3.50+lift, rz), 0.13, M("bulb"))
			omni(Vector3(lx, 3.20, rz), Color(1.0, 0.88, 0.68), 0.69, 7.6)
	for rz in [-10.0, 8.6]:
		box(Vector3(0.0, 4.50, rz), Vector3(21.2, 0.26, 0.32), M("wood"), 0.05)

	# ventilation duct runs with flanges and louvre vents
	for dx in [-8.9, 8.9]:
		cyl(Vector3(dx, 4.12, -0.5), 0.26, 21.0, M("steel"), Vector3(90.0, 0.0, 0.0))
		for fz in [-9.0, -5.6, -2.2, 1.2, 4.6, 8.0]:
			cyl(Vector3(dx, 4.12, fz), 0.30, 0.10, M("steel_dark"), Vector3(90.0, 0.0, 0.0))
			cyl(Vector3(dx, 4.47, fz), 0.018, 0.46, M("ink"))
		for vz in [-7.2, -0.6, 6.4]:
			box(Vector3(dx, 3.86, vz), Vector3(0.36, 0.08, 0.6), M("steel_dark"), 0.02)


func _sun_shaft(top_center: Vector3, radius: float, intensity: float) -> void:
	var sh: Shader = VisualAssets.get_shader("res://shaders/sunbeam.gdshader")
	if sh == null:
		return
	var length: float = top_center.y / maxf(0.2, -sun_dir.y)
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("intensity", intensity)
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 1.25
	cm.height = length
	cm.radial_segments = 20
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var y_axis: Vector3 = -sun_dir
	var x_axis: Vector3 = y_axis.cross(Vector3.FORWARD).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	mi.transform = Transform3D(Basis(x_axis, y_axis, z_axis), top_center + sun_dir * (length * 0.5))
	mi.layers = 16
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = mat
	b.add_child(mi)


func _storefront() -> void:
	# knee walls, header, sills
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 6.35, 0.45, 11.75), Vector3(8.3, 0.90, 0.5), M("mint"), 0.04)
		box(Vector3(sx * 6.35, 0.93, 11.62), Vector3(8.5, 0.09, 0.78), M("wood"), 0.04)
		collide(Vector3(sx * 6.35, 1.7, 11.75), Vector3(8.3, 3.4, 0.5))
		box(Vector3(sx * 6.35, 2.18, 11.78), Vector3(8.1, 2.44, 0.05), M("glass"), 0.01).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mx in [2.3, 4.35, 6.35, 8.35, 10.4]:
			box(Vector3(sx * mx, 2.18, 11.75), Vector3(0.16 if mx != 2.3 else 0.26, 2.6, 0.30), M("wood"), 0.04)
		box(Vector3(sx * 6.35, 2.55, 11.75), Vector3(8.2, 0.10, 0.22), M("wood"), 0.03)
		_sun_shaft(Vector3(sx * 6.35, 3.3, 11.4), 1.5, 0.055)
	box(Vector3(0.0, 4.05, 11.75), Vector3(21.5, 1.30, 0.5), M("mint"), 0.04)
	box(Vector3(0.0, 3.43, 11.70), Vector3(21.3, 0.12, 0.62), M("wood"), 0.04)

	# sliding glass doors (animated by MartBuilder)
	b.exit_barrier = collide(Vector3(0.0, 1.6, 11.61), Vector3(4.4, 3.2, 0.20))
	for side in [-1, 1]:
		var door := Node3D.new()
		door.position = Vector3(float(side) * 1.0, 0.0, 11.62)
		b.add_child(door)
		var g: MeshInstance3D = box(Vector3(0.0, 1.62, 0.0), Vector3(1.86, 3.0, 0.05), M("glass_door"), 0.01, Vector3.ZERO, door)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		box(Vector3(0.0, 3.14, 0.0), Vector3(1.98, 0.14, 0.10), M("steel"), 0.03, Vector3.ZERO, door)
		box(Vector3(0.0, 0.10, 0.0), Vector3(1.98, 0.20, 0.10), M("steel"), 0.03, Vector3.ZERO, door)
		box(Vector3(-0.93, 1.62, 0.0), Vector3(0.10, 3.1, 0.10), M("steel"), 0.03, Vector3.ZERO, door)
		box(Vector3(0.93, 1.62, 0.0), Vector3(0.10, 3.1, 0.10), M("steel"), 0.03, Vector3.ZERO, door)
		box(Vector3(float(-side) * 0.74, 1.5, 0.07), Vector3(0.06, 0.7, 0.05), M("mustard"), 0.02, Vector3.ZERO, door)
		box(Vector3(float(-side) * 0.74, 1.5, -0.07), Vector3(0.06, 0.7, 0.05), M("mustard"), 0.02, Vector3.ZERO, door)
		if side < 0:
			b.exit_door_left = door
		else:
			b.exit_door_right = door
	# lit EXIT sign box above the door
	box(Vector3(0.0, 3.62, 11.42), Vector3(1.9, 0.72, 0.22), M("ink"), 0.08)
	var sign_mat: StandardMaterial3D = VisualAssets.glow(Color(0.30, 0.95, 0.62), 0.55)
	b.exit_sign_mat = sign_mat
	for side in [-1.,1.]:
		box(Vector3(side*2.14,1.65,11.39),Vector3(.24,3.30,.32),M("pine"),.08)
		box(Vector3(side*2.14,1.65,11.219),Vector3(.075,2.98,.046),sign_mat,.023)
		for j in 3:
			# Inlaid green arrowheads illuminate in sequence on payment.
			var strip := VisualAssets.glow(Color("195a51"),.75)
			b.exit_arrows.append(strip)
			for edge in [-1.,1.]:
				box(Vector3(side*1.262+edge*.078,.055,9.42+j*.435),Vector3(.215,.008,.056),strip,.003,Vector3(0,edge*32.,0))
	box(Vector3(0.0, 3.62, 11.33), Vector3(1.74, 0.58, 0.08), sign_mat, 0.05)
	icon_quad("res://assets/icons/mission_exit.svg", Vector3(0.55, 3.62, 11.28), 0.52, 180.0)
	var exit_text := _lettering(b, Vector3(-0.20, 3.64, 11.27), "출구", 0.43, Color.WHITE)
	exit_text.rotation_degrees.y = 180
	exit_text.outline_size = 12
	exit_text.outline_modulate = Color("14412f")
	b.exit_light = omni(Vector3(0.0, 2.9, 10.6), Color(0.40, 1.0, 0.66), 0.0, 6.0)

	# exit floor glow pad
	var eb := MeshInstance3D.new()
	var em := BoxMesh.new()
	em.size = Vector3(3.4, 0.02, 1.7)
	eb.mesh = em
	eb.position = b.exit_pos + Vector3(0.0, 0.03, 0.0)
	eb.layers = 16
	eb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eb.material_override = VisualAssets.make_sonar_mat(Color(0.26, 0.96, 0.62), 0.0, 0.4)
	b.add_child(eb)
	b.exit_beacon = eb


func _outdoors() -> void:
	box(Vector3(0.0, -0.26, 14.6), Vector3(60.0, 0.5, 5.2), M("sidewalk"), 0.02)
	box(Vector3(0.0, -0.30, 17.35), Vector3(60.0, 0.5, 0.3), M("cream_dark"), 0.04)
	box(Vector3(0.0, -0.36, 21.0), Vector3(60.0, 0.5, 7.2), M("asphalt"), 0.02)
	for lx in range(-9, 10):
		box(Vector3(float(lx) * 3.0, -0.10, 21.0), Vector3(1.4, 0.02, 0.16), M("cream"), 0.005)
	box(Vector3(0.0, -0.28, 26.2), Vector3(60.0, 0.5, 3.2), M("sidewalk"), 0.02)
	box(Vector3(0.0, -0.34, 48.0), Vector3(120.0, 0.5, 40.0), M("grass"), 0.02)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 28.0, -0.34, 5.0), Vector3(34.0, 0.5, 60.0), M("grass"), 0.02)

	# striped storefront awning with scalloped valance
	for si in range(-10, 11):
		var ax: float = float(si) * 1.04
		var stripe: Material = M("coral") if absi(si) % 2 == 0 else M("cream")
		box(Vector3(ax, 3.52, 12.72), Vector3(1.04, 0.10, 1.7), stripe, 0.03, Vector3(18.0, 0.0, 0.0))
		box(Vector3(ax, 3.12, 13.52), Vector3(1.0, 0.34, 0.05), stripe, 0.16)

	# pastel row houses across the street
	var houses := [
		{"x": -17.0, "w": 5.2, "h": 4.2, "wall": Color(0.99, 0.82, 0.62), "roof": Color(0.90, 0.44, 0.36)},
		{"x": -11.0, "w": 4.6, "h": 5.4, "wall": Color(0.72, 0.88, 0.96), "roof": Color(0.36, 0.52, 0.76)},
		{"x": -5.6, "w": 5.0, "h": 3.8, "wall": Color(0.99, 0.92, 0.70), "roof": Color(0.52, 0.72, 0.54)},
		{"x": 0.2, "w": 4.8, "h": 5.0, "wall": Color(0.98, 0.76, 0.78), "roof": Color(0.70, 0.42, 0.52)},
		{"x": 5.8, "w": 5.2, "h": 4.0, "wall": Color(0.80, 0.94, 0.80), "roof": Color(0.92, 0.62, 0.32)},
		{"x": 11.6, "w": 4.8, "h": 5.2, "wall": Color(0.92, 0.84, 0.98), "roof": Color(0.50, 0.46, 0.78)},
		{"x": 17.4, "w": 5.4, "h": 4.4, "wall": Color(0.99, 0.88, 0.74), "roof": Color(0.86, 0.40, 0.40)},
	]
	for hd in houses:
		_house(float(hd["x"]), 30.6, float(hd["w"]), float(hd["h"]), hd["wall"], hd["roof"])

	# rolling hills
	for hdata in [
		{"pos": Vector3(-24.0, -1.0, 46.0), "r": 16.0, "h": 15.0, "m": "hill"},
		{"pos": Vector3(20.0, -1.0, 50.0), "r": 19.0, "h": 19.0, "m": "hill"},
		{"pos": Vector3(-2.0, -1.0, 58.0), "r": 22.0, "h": 13.0, "m": "hill_far"},
		{"pos": Vector3(-44.0, -1.0, 60.0), "r": 20.0, "h": 22.0, "m": "hill_far"},
		{"pos": Vector3(44.0, -1.0, 62.0), "r": 22.0, "h": 24.0, "m": "hill_far"},
	]:
		var sm := SphereMesh.new()
		sm.radius = float(hdata["r"])
		sm.height = float(hdata["h"])
		sm.radial_segments = 28
		sm.rings = 12
		prim(sm, hdata["pos"], M(str(hdata["m"])))

	# street trees, hedges, lamps
	for tp in [
		{"pos": Vector3(-9.2, 0.0, 15.9), "rot": 20.0, "sc": 0.95},
		{"pos": Vector3(-3.6, 0.0, 16.1), "rot": 110.0, "sc": 0.88},
		{"pos": Vector3(4.0, 0.0, 16.0), "rot": 170.0, "sc": 0.92},
		{"pos": Vector3(9.6, 0.0, 15.8), "rot": 240.0, "sc": 0.98},
		{"pos": Vector3(-14.5, 0.0, 26.4), "rot": 300.0, "sc": 1.10},
		{"pos": Vector3(-8.2, 0.0, 26.6), "rot": 65.0, "sc": 1.02},
		{"pos": Vector3(-2.6, 0.0, 26.3), "rot": 10.0, "sc": 0.96},
		{"pos": Vector3(3.0, 0.0, 26.6), "rot": 200.0, "sc": 1.06},
		{"pos": Vector3(8.8, 0.0, 26.4), "rot": 140.0, "sc": 1.0},
		{"pos": Vector3(14.6, 0.0, 26.5), "rot": 80.0, "sc": 1.08},
	]:
		glb("res://assets/models/prop_tree.glb", tp["pos"], float(tp["rot"]), float(tp["sc"]))
	for hx in [-9.4, -7.9, -6.4, -4.9, 4.9, 6.4, 7.9, 9.4]:
		ball(Vector3(hx, 0.32, 12.75), 0.62, M("bush"), Vector3(1.0, 0.78, 0.72))
	for lxp in [-6.6, 6.6]:
		cyl(Vector3(lxp, 1.9, 16.9), 0.07, 3.8, M("mint_deep"))
		cyl(Vector3(lxp, 0.12, 16.9), 0.16, 0.24, M("mint_deep"))
		box(Vector3(lxp, 3.76, 16.55), Vector3(0.10, 0.10, 0.8), M("mint_deep"), 0.03)
		ball(Vector3(lxp, 3.60, 16.22), 0.20, M("bulb"))

	# a parked little car and a bench
	_car(Vector3(-2.2, 0.0, 19.3), Color(0.98, 0.80, 0.30))
	_car(Vector3(7.4, 0.0, 22.8), Color(0.54, 0.80, 0.94), 180.0)
	box(Vector3(6.6, 0.46, 13.3), Vector3(1.9, 0.09, 0.5), M("wood"), 0.03)
	box(Vector3(6.6, 0.86, 13.08), Vector3(1.9, 0.5, 0.08), M("wood"), 0.03, Vector3(-8.0, 0.0, 0.0))
	for bx in [5.8, 7.4]:
		box(Vector3(bx, 0.22, 13.3), Vector3(0.09, 0.45, 0.46), M("mint_deep"), 0.03)

	# drifting clouds
	for ci in range(7):
		var croot := Node3D.new()
		croot.position = Vector3(-34.0 + float(ci) * 11.0, 12.0 + float(ci % 3) * 2.6, 44.0 + float(ci % 2) * 12.0)
		b.add_child(croot)
		var sc: float = 1.5 + float(ci % 3) * 0.5
		for pf in [[-1.4, 0.0, 1.05], [0.0, 0.42, 1.5], [1.35, 0.05, 1.15], [0.4, -0.1, 1.2], [-0.5, -0.12, 1.1]]:
			ball(Vector3(float(pf[0]) * sc, float(pf[1]) * sc, 0.0), float(pf[2]) * sc, M("cloud"), Vector3(1.0, 0.72, 0.8), croot).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b._clouds.append(croot)


func _house(x: float, z: float, w: float, h: float, wall_col: Color, roof_col: Color) -> void:
	var wall: Material = VisualAssets.toon(wall_col, 0.7, {"grad": [0.25, h]})
	var roof: Material = VisualAssets.toon(roof_col, 0.6)
	var root := Node3D.new()
	root.position = Vector3(x, 0.0, z)
	b.add_child(root)
	box(Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, 4.6), wall, 0.12, Vector3.ZERO, root)
	var pm := PrismMesh.new()
	pm.size = Vector3(w + 0.6, 1.9, 5.2)
	prim(pm, Vector3(0.0, h + 0.92, 0.0), roof, Vector3.ZERO, Vector3.ONE, root)
	box(Vector3(w * 0.26, h + 1.5, 0.6), Vector3(0.5, 1.3, 0.5), M("cream_dark"), 0.06, Vector3.ZERO, root)
	box(Vector3(-w * 0.22, 0.95, -2.32), Vector3(0.9, 1.9, 0.10), VisualAssets.toon(roof_col.darkened(0.15), 0.5), 0.08, Vector3.ZERO, root)
	var rows: int = 2 if h > 4.6 else 1
	for ry in range(rows):
		for wx in [-0.28, 0.24]:
			var wy: float = 2.0 + float(ry) * 1.7 if rows == 2 else 2.3
			if ry == 0 and wx < 0.0:
				wy = maxf(wy, 2.9) if rows == 1 else wy
			box(Vector3(w * wx, wy, -2.32), Vector3(1.0, 1.0, 0.10), M("cream"), 0.06, Vector3.ZERO, root)
			box(Vector3(w * wx, wy, -2.36), Vector3(0.78, 0.78, 0.06), M("window_warm"), 0.04, Vector3.ZERO, root)
	box(Vector3(0.0, 0.3, -2.9), Vector3(w * 0.9, 0.6, 0.5), M("bush"), 0.25, Vector3.ZERO, root)


func _car(pos: Vector3, col: Color, yaw: float = 0.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	b.add_child(root)
	var paint: Material = VisualAssets.toon(col, 0.3)
	box(Vector3(0.0, 0.52, 0.0), Vector3(3.0, 0.62, 1.4), paint, 0.26, Vector3.ZERO, root)
	box(Vector3(-0.15, 1.04, 0.0), Vector3(1.7, 0.62, 1.24), paint, 0.26, Vector3.ZERO, root)
	box(Vector3(-0.15, 1.06, 0.0), Vector3(1.4, 0.40, 1.28), M("window_warm"), 0.12, Vector3.ZERO, root)
	for wx in [-0.95, 0.95]:
		for wz in [-0.66, 0.66]:
			cyl(Vector3(wx, 0.30, wz), 0.30, 0.22, M("tire"), Vector3(90.0, 0.0, 0.0), -1.0, root)
			cyl(Vector3(wx, 0.30, wz + signf(wz) * 0.10), 0.14, 0.04, M("cream"), Vector3(90.0, 0.0, 0.0), -1.0, root)
	ball(Vector3(1.48, 0.58, 0.45), 0.11, M("bulb"), Vector3.ONE, root)
	ball(Vector3(1.48, 0.58, -0.45), 0.11, M("bulb"), Vector3.ONE, root)


# ============================================================== fixtures

func _display(key: String, pos: Vector3, yaw: float, size: float) -> Node3D:
	var model := VisualAssets.instantiate_glb("res://assets/models/mart_%s.glb" % key)
	if not model:
		return null
	b.add_child(model)
	model.position = pos
	model.rotation_degrees.y = yaw
	model.scale = Vector3.ONE * size
	for part in model.find_children("*", "MeshInstance3D", true, false):
		part.layers = 1 if key == "scanner" else 16
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override = VisualAssets.cartoon_paint(Color.WHITE,true)
	return model


func _gondolas() -> void:
	var palettes := [
		[Color("9dc9ce"),Color("85adcd"),Color("e1d3b6")],
		[Color("cbaf89"),Color("9cbdb0"),Color("cfbb94")],
		[Color("b199c9"),Color("daa4a3"),Color("98a0c1")],
	]
	for ui in 3:
		var ux: float = (ui-1)*5.8
		var accent := M(["sky","teal","lav"][ui])
		var trim := M(["marine","pine","plum"][ui])
		var backing := trim.duplicate() as ShaderMaterial
		backing.set_shader_parameter("finish", 2)
		var rail := accent.duplicate() as ShaderMaterial
		rail.set_shader_parameter("finish", 3)
		var c := Vector3(ux,0,-4.1)
		collide(c + Vector3(0,.95,0),Vector3(1.56,1.9,5.5))
		box(c + Vector3(0,.11,0),Vector3(1.5,.22,5.44),trim,.06)
		box(c + Vector3(0,1.26,0),Vector3(.1,2.36,5.34),trim,.03)
		for ez in [-2.7,2.7]:
			var face := Node3D.new()
			face.position = c + Vector3(0,0,ez)
			face.rotation.y = 0. if ez>0 else PI
			b.add_child(face)
			box(Vector3(0,1.04,0),Vector3(1.58,2.08,.11),accent,.055,Vector3.ZERO,face)
			box(Vector3(0,1.10,.07),Vector3(1.31,1.64,.075),trim,.036,Vector3.ZERO,face)
			box(Vector3(0,1.42,.113),Vector3(1.19,.84,.06),M("cream"),.03,Vector3.ZERO,face)
			_lettering(face,Vector3(0,1.41,.15),"0%d" % (ui+1),.70)
			var text: String = ["냉장고","중앙","음료"][ui]
			_lettering(face,Vector3(0,.813,.135),text,.256,Color("fff6ce"))
			for side in [-1.,1.]:
				ball(Vector3(.554*side,1.968,.095),.034,M("mustard"),Vector3.ONE,face)
		box(c+Vector3(0,2.47,0),Vector3(.30,.12,5.5),accent,.055)
		# Shallow stepped counters preserve sightlines to the low row. Align
		# the split between bays with the split between vibration plates.
		for ti in 3:
			var y: float = Stock.ROW_Y[ti]-.05
			var depth: float = .88+Stock.ROW_STEP[ti] if ui>0 else .775
			box(c+Vector3((.775-depth)*.5,y,0),Vector3(.775+depth,.092,5.28),M("cream"),.024)
			for sx in [-1.,1.]:
				var front: float = depth if sx<0 else .775
				var edge := c+Vector3(sx*front,y,0)
				box(edge,Vector3(.038,.107,5.28),rail,.016)
				box(edge+Vector3(sx*.006,-.054,0),Vector3(.04,.021,5.28),trim,.009)
				if ui>0 and sx<0:
					# Contrasting inset panels with under-shelf light strips.
					for sz in [-1.,1.]:
						var mid := c + Vector3(-.069,y+.35,sz*1.29)
						box(mid,Vector3(.05,.58,2.48),accent,.022)
						box(mid+Vector3(-.032,0,0),Vector3(.035,.48,2.41),backing,.017)
						box(mid+Vector3(-.058,.199,0),Vector3(.022,.024,2.21),M("bulb"),.01)
					box(c+Vector3(-.26,y+.35,0),Vector3(.405,.60,.045),M("mustard"),.022)
					continue
				# Stepped trays fill the deep, non-interactive side of each aisle.
				box(c+Vector3(sx*.068,y+.35,0),Vector3(.035,.52,5.24),backing,.014)
				box(edge+Vector3(-sx*.424,.109,0),Vector3(.272,.126,5.16),trim,.016)
				box(edge+Vector3(-sx*.305,.145,0),Vector3(.05,.03,5.15),accent,.013)
				for j in 6:
					var z := (j-2.5)*.85
					var kind: String = [["jar","tub","pouch"],["bag","loaf","tub"],["bottle","tub","jar"]][ui][(j+ti)%3]
					var n := 3 if j%2==0 else 4
					var dye: Color = palettes[ui][(j+ti*2)%3]
					var pitch := MeshKit.product_footprint(kind).x + .018
					for k in n:
						var pos := edge + Vector3(-sx*.159,.088,z+(k-(n-1)*.5)*pitch)
						put(kind,pos,dye,sx*90.,.9 + float(j%3)*.078)
						if k < n-1:
							var refill := "tall" if ti == 0 or j%2 else "bottle"
							put(refill,pos+Vector3(-sx*.266,.084,pitch*.5),dye,sx*90.,1.22)
					box(edge+Vector3(-sx*.146,.063,z),Vector3(.245,.048,.74),trim,.018)
					box(edge+Vector3(sx*.023,.001,z),Vector3(.012,.047,.16),M("cream"),.006)
		collide(Vector3(ux,.36,-.86),Vector3(1.2,.72,.94))
		glb("res://assets/models/prop_crate.glb",Vector3(ux,.14,-.86),0. if ui!=1 else 180.,1.22)
		box(Vector3(ux,.07,-.86),Vector3(1.24,.14,.94),M("wood_dark"),.03)
		cyl(Vector3(ux,2.21,-1.59),.16,.28,trim)
		cyl(Vector3(ux,2.41,-1.59),.59,.12,trim)
		cyl(Vector3(ux,2.477,-1.59),.56,.05,M("mustard"))
		cyl(Vector3(ux,2.51,-1.59),.52,.04,M("cream"))
		var promo := _display(["penguin","toast","soda"][ui],Vector3(ux,2.533,-1.59),[10.,0.,-12.][ui],1.14)
		if promo:
			var tw := promo.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			for angle in [-.09,.09]:
				tw.tween_property(promo,"rotation:z",angle,1.18+ui*.17)


func _cooler() -> void:
	var cx := -4.5
	var rail := M("sky").duplicate() as ShaderMaterial
	rail.set_shader_parameter("finish", 3)
	collide(Vector3(cx,1.4,-10.25),Vector3(6.9,2.8,2.5))
	box(Vector3(cx,.16,-10.2),Vector3(6.9,.32,2.42),M("steel_dark"),.06)
	box(Vector3(cx,.10,-8.96),Vector3(6.7,.14,.10),M("mustard"),.03)
	box(Vector3(cx,.98,-11.30),Vector3(6.6,1.64,.2),M("cool_panel"),.03)
	for sign_x in [-1.,1.]:
		var x: float = cx+sign_x*3.36
		box(Vector3(x,1.34,-10.2),Vector3(.20,2.24,2.42),M("white"),.07)
		box(Vector3(x,1.34,-8.991),Vector3(.096,2.11,.07),M("sky"),.035)
		box(Vector3(x,1.34,-8.952),Vector3(.038,1.88,.03),M("cool_glow"),.014)
	box(Vector3(cx,1.34,-9.97),Vector3(.08,2.24,1.58),M("sky"),.036)
	box(Vector3(cx,1.34,-9.17),Vector3(.051,2.07,.052),M("mustard"),.021)
	for row in 3:
		var sy: float = Stock.ROW_Y[row]-.05
		var edge: float = -8.89+Stock.ROW_STEP[row]
		var depth := edge+11.2
		box(Vector3(cx,sy,edge-depth*.5),Vector3(6.54,.092,depth),M("white"),.02)
		box(Vector3(cx,sy,edge),Vector3(6.58,.107,.038),rail,.016)
		box(Vector3(cx,sy-.054,edge+.006),Vector3(6.58,.021,.04),M("marine"),.009)
		box(Vector3(cx,sy-.061,edge-.075),Vector3(6.40,.033,.071),M("cool_glow"),.014)
		# Recessed pale reserve stock, separated from the bright playable row.
		for x in [cx-3.2,cx+.08]:
			stock_line(Vector3(x,sy+.05,-9.85),Vector3.RIGHT,3.12,Vector3.FORWARD,2,["bottle","tall","tub"],PAL_FRESH,.94)
	omni(Vector3(cx,1.15,-9.6),Color(.66,.90,1.),.44,3.)

	# upper back cabinet with lit shelves, striped awning and snowflake sign
	box(Vector3(cx, 2.42, -11.02), Vector3(6.9, 1.24, 0.78), M("white"), 0.08)
	box(Vector3(cx, 2.42, -10.66), Vector3(6.5, 1.0, 0.06), M("cool_panel"), 0.03)
	for j in range(-3,4):
		var mid := Vector3(cx+j*.91,2.36,-10.60)
		box(mid,Vector3(.812,.93,.065),M("marine"),.032)
		for angle in [0,60,120]:
			box(mid+Vector3(0,.016,.044),Vector3(.065,.415,.013),M("cool_panel"),.006,Vector3(0,0,angle))
		box(mid+Vector3(0,.427,.043),Vector3(.62,.027,.02),M("cool_glow"),.01)
	for ai in range(-3, 4):
		box(Vector3(cx + float(ai) * 0.985, 3.18, -10.5), Vector3(0.985, 0.09, 1.5), M("sky") if absi(ai) % 2 == 0 else M("cream"), 0.03, Vector3(16.0, 0.0, 0.0))
		box(Vector3(cx + float(ai) * 0.985, 2.86, -9.79), Vector3(0.95, 0.30, 0.05), M("sky") if absi(ai) % 2 == 0 else M("cream"), 0.14)
	_aisle_sign(Vector3(cx, 3.71, -9.44), "sky", "01", "냉장고", "sonar_wave")
	VfxManager.spawn_cooler_mist(b, Vector3(cx,0.27,-8.86),6.2)


func _produce_wall() -> void:
	# stepped greengrocer stand under a striped awning along the west wall
	var z0: float = -8.9
	var z1: float = -1.3
	var zc: float = (z0 + z1) * 0.5
	var ln: float = z1 - z0
	collide(Vector3(-9.72, 0.7, zc), Vector3(1.56, 1.4, ln))
	box(Vector3(-9.72, 0.30, zc), Vector3(1.50, 0.60, ln), M("wood"), 0.05)
	box(Vector3(-10.05, 0.80, zc), Vector3(0.84, 0.50, ln), M("wood"), 0.05)
	box(Vector3(-8.99, 0.44, zc), Vector3(0.06, 0.30, ln), M("mint_deep"), 0.02)
	var crate_z: float = z0 + 0.62
	var k: int = 0
	while crate_z < z1 - 0.4:
		var front: bool = (k % 2 == 0)
		var pos := Vector3(-9.42 if front else -10.02, 0.60 if front else 1.05, crate_z)
		glb("res://assets/models/prop_crate.glb", pos, 90.0 + rng.randf_range(-4.0, 4.0), 0.92, Vector3(0.0, 0.0, 0.0))
		if not front:
			pile(Vector3(-9.38, 0.62, crate_z), 0.30, 9, "fruit", [PAL_FRUIT[k % PAL_FRUIT.size()], PAL_FRUIT[(k + 2) % PAL_FRUIT.size()]], 2)
		else:
			pile(Vector3(-10.02, 1.07, crate_z), 0.26, 7, "fruit", [PAL_FRUIT[(k + 1) % PAL_FRUIT.size()]], 2)
		crate_z += 0.74
		k += 1
	for ai in range(8):
		var az: float = z0 + 0.48 + float(ai) * 0.95
		box(Vector3(-9.86, 3.05, az), Vector3(1.6, 0.09, 0.95), M("mint_deep") if ai % 2 == 0 else M("cream"), 0.03, Vector3(0.0, 0.0, -16.0))
		box(Vector3(-9.09, 2.70, az), Vector3(0.05, 0.30, 0.92), M("mint_deep") if ai % 2 == 0 else M("cream"), 0.14)
	# chalkboard
	box(Vector3(-10.44, 2.05, 0.6), Vector3(0.08, 1.3, 1.8), M("wood_dark"), 0.04)
	box(Vector3(-10.39, 2.05, 0.6), Vector3(0.04, 1.1, 1.6), VisualAssets.toon(Color(0.22, 0.34, 0.32), 0.8), 0.02)
	for ci in range(3):
		icon_quad(["res://assets/icons/shape_carton.svg", "res://assets/icons/shape_can.svg", "res://assets/icons/shape_flatbox.svg"][ci], Vector3(-10.36, 2.08, 0.1 + float(ci) * 0.5), 0.40, 90.0)


func _pantry_wall() -> void:
	# tall timber pantry shelving along the east wall (bakery + dry goods)
	var z0: float = -9.6
	var z1: float = 0.4
	var zc: float = (z0 + z1) * 0.5
	var ln: float = z1 - z0
	collide(Vector3(10.12, 1.3, zc), Vector3(0.80, 2.6, ln))
	box(Vector3(10.12, 0.12, zc), Vector3(0.78, 0.24, ln), M("wood_dark"), 0.04)
	box(Vector3(10.42, 1.42, zc), Vector3(0.10, 2.6, ln), M("wood_dark"), 0.03)
	box(Vector3(10.12, 2.74, zc), Vector3(0.84, 0.12, ln + 0.1), M("wood"), 0.04)
	var z: float = z0
	while z <= z1 + 0.01:
		box(Vector3(10.12, 1.42, z), Vector3(0.78, 2.6, 0.10), M("wood"), 0.03)
		z += 2.5
	var tiers := [0.30, 0.86, 1.42, 1.98]
	for ti in range(tiers.size()):
		box(Vector3(10.12, float(tiers[ti]), zc), Vector3(0.74, 0.06, ln), M("wood"), 0.02)
		var kinds: Array = [["loaf", "bag"], ["jar", "pouch", "tub"], ["loaf", "jar"], ["bag", "tall", "bottle"]][ti]
		var pal: Array = [PAL_EARTH, PAL_SWEET, PAL_WARM, PAL_EARTH][ti]
		var sz: float = z0 + 0.08
		while sz < z1 - 0.3:
			stock_line(Vector3(9.86, float(tiers[ti]) + 0.032, sz), Vector3(0.0, 0.0, 1.0), 2.34, Vector3(1.0, 0.0, 0.0), 2, kinds, pal)
			sz += 2.5
	# warm bakery lantern row
	for lz in [-7.1, -4.6, -2.1]:
		box(Vector3(9.9, 3.02, lz), Vector3(0.50, 0.05, 0.05), M("ink"), 0.02)
		ball(Vector3(9.66, 2.92, lz), 0.11, M("bulb"))
	omni(Vector3(9.3, 2.4, -4.6), Color(1.0, 0.84, 0.62), 1.1, 6.0)


func _scanner_display() -> void:
	# Fixed dimensions in all views so neither the scan nor the display
	# discloses a product's size to the player looking through the cloud.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.313
	ring.outer_radius = 0.328
	ring.rings = 44
	ring.ring_segments = 6
	b.review_ring = prim(ring, Vector3(7.15, 1.215, 5.98), VisualAssets.glow(Color("ffe388"), 1.25, 0.78))
	b.review_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.review_ring.hide()
	if not is_instance_valid(b.scan_robot):
		return
	var screen := Node3D.new()
	b.scan_robot.add_child(screen)
	b.robot_display = screen
	screen.hide()
	box(Vector3(0, 0.36, 0.26), Vector3(0.431, 0.19, 0.013), VisualAssets.glow(Color("22152e"), 1.0), 0.006, Vector3.ZERO, screen)
	var honey := VisualAssets.glow(Color("ffe377"), 1.2)
	for i in [-1, 0, 1]:
		b.robot_dots.append(ball(Vector3(i * 0.094, 0.36, 0.274), 0.024, honey, Vector3.ONE, screen))
	b.robot_error = Node3D.new()
	screen.add_child(b.robot_error)
	var red := VisualAssets.glow(Color("ff5365"), 1.25)
	for side in [-1, 1]:
		for slope in [-1, 1]:
			box(Vector3(0.099 * side, 0.36, 0.275), Vector3(0.121, 0.028, 0.014), red, 0.006, Vector3(0, 0, 45 * slope), b.robot_error)
	for part in screen.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _checkout() -> void:
	collide(Vector3(7.4, 0.56, 5.2), Vector3(1.5, 1.12, 4.6))

	# counter body, kick plate, mint worktop
	box(Vector3(7.4, 0.56, 5.2), Vector3(1.46, 0.98, 4.56), M("wood"), 0.06)
	box(Vector3(7.4, 0.08, 5.2), Vector3(1.50, 0.16, 4.60), M("steel_dark"), 0.03)
	box(Vector3(7.4, 1.085, 5.2), Vector3(1.60, 0.09, 4.72), M("mint"), 0.04)
	box(Vector3(6.66, 0.62, 5.2), Vector3(0.04, 0.50, 3.9), M("cream"), 0.02)
	for si in range(-4, 5):
		box(Vector3(6.635, 0.62, 5.2 + float(si) * 0.44), Vector3(0.02, 0.50, 0.20), M("coral"), 0.008)

	# conveyor belt with end rollers and side rails
	var belt_mat: Material = M("rubber")
	var belt_sh: Shader = VisualAssets.get_shader("res://shaders/conveyor_belt.gdshader")
	if belt_sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = belt_sh
		belt_mat = sm
		b.belt_mat = sm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.90, 0.05, 2.5)
	prim(bm, Vector3(7.15, 1.150, 4.35), belt_mat)
	for rz in [3.10, 5.60]:
		cyl(Vector3(7.15, 1.145, rz), 0.045, 0.94, M("steel_dark"), Vector3(0.0, 0.0, 90.0))
	for rx in [6.67, 7.63]:
		box(Vector3(rx, 1.165, 4.35), Vector3(0.05, 0.08, 2.62), M("steel"), 0.02)

	# Glass scanner plate and inspection robot
	box(Vector3(7.15, 1.135, 5.98), Vector3(0.86, 0.02, 0.62), M("steel"), 0.008)
	box(Vector3(7.15, 1.150, 5.98), Vector3(0.60, 0.012, 0.44), VisualAssets.toon(Color(0.14, 0.18, 0.24), 0.12), 0.006)
	var beam_mat: StandardMaterial3D = VisualAssets.glow(Color("ffce59"), 1.0)
	var beam := MeshInstance3D.new()
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(0.56, 0.010, 0.022)
	beam.mesh = beam_mesh
	beam.position = Vector3(7.15, 1.162, 5.98)
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.add_child(beam)
	b.scan_beam = beam
	b.scan_robot = _display("scanner",Vector3(7.87,1.13,5.98),-90,1.05)
	b.scan_light = omni(Vector3(7.25, 1.45, 5.98), Color("ffce59"), 0.0, 2.2)
	_scanner_display()

	# register, card reader, bagging shelf
	b.register_node = glb("res://assets/models/prop_register.glb", Vector3(7.50, 1.13, 6.92), -90.0, 1.22)
	cyl(Vector3(6.88, 1.26, 6.72), 0.02, 0.26, M("steel_dark"))
	box(Vector3(6.88, 1.42, 6.72), Vector3(0.16, 0.22, 0.05), M("ink"), 0.03, Vector3(-25.0, -90.0, 0.0))
	box(Vector3(7.15, 1.14, 3.02), Vector3(0.9, 0.03, 0.14), M("coral"), 0.012)

	# lane beacon
	cyl(Vector3(8.02, 1.95, 7.28), 0.035, 1.66, M("steel"))
	var lamp_mat: StandardMaterial3D = VisualAssets.glow(Color(1.0, 0.82, 0.30), 1.2)
	b.lane_lamp_mat = lamp_mat
	box(Vector3(6.586,1.085,4.91),Vector3(.042,.034,3.65),lamp_mat,.015)
	for z in [3.44,3.83,4.22,4.61,5.,5.39]:
		var mat := VisualAssets.glow(Color("ff9e1f"),.86)
		b.lane_arrows.append(mat)
		for x in [-1.,1.]:
			box(Vector3(7.15+x*.088,1.177,z),Vector3(.218,.005,.038),mat,.002,Vector3(0,x*35.,0))
	prim(MeshKit.rounded_box(Vector3(0.36, 0.36, 0.36), 0.12, 3), Vector3(8.02, 2.92, 7.28), lamp_mat)
	icon_quad("res://assets/icons/mission_checkout.svg", Vector3(7.83, 2.92, 7.28), 0.26, -90.0)
	b.lane_light = omni(Vector3(7.6, 2.7, 6.6), Color(1.0, 0.86, 0.5), 0.6, 4.5)

	# impulse-buy rack on the customer side
	for ty in [0.40, 0.70, 1.0]:
		box(Vector3(6.50, ty, 6.9), Vector3(0.26, 0.03, 0.9), M("white"), 0.01, Vector3(0.0, 0.0, 12.0))
		stock_line(Vector3(6.46, ty + 0.03, 6.48), Vector3(0.0, 0.0, 1.0), 0.84, Vector3(1.0, 0.0, 0.0), 1, ["pouch", "tub"], PAL_SWEET)
	box(Vector3(6.60, 0.70, 6.9), Vector3(0.05, 0.9, 0.96), M("coral"), 0.02)

	# striped canopy on slim posts
	for ci in range(-2, 3):
		var fabric := M("mustard") if absi(ci)%2 == 0 else M("cream")
		box(Vector3(7.4, 2.98, 5.2 + float(ci) * 0.94), Vector3(1.9, 0.09, 0.94), fabric, 0.03)
		box(Vector3(6.49,2.877,5.2+ci*.94),Vector3(.118,.284,.934),fabric,.056)
	for ps in [[6.6, 2.95], [6.6, 7.45]]:
		cyl(Vector3(float(ps[0]), 2.02, float(ps[1])), 0.03, 1.86, M("steel"))
	var sign := Node3D.new()
	sign.position = Vector3(6.47, 3.06, 5.2)
	sign.rotation_degrees.y = -90.0
	b.add_child(sign)
	box(Vector3.ZERO, Vector3(2.38, 0.77, 0.21), M("ink"), 0.10, Vector3.ZERO, sign)
	box(Vector3(0, 0, .088), Vector3(2.30, 0.69, 0.12), M("mustard"), 0.056, Vector3.ZERO, sign)
	icon_quad("res://assets/icons/mission_checkout.svg", Vector3(-0.81, 0, 0.17), 0.55, 0, sign, false)
	_lettering(sign, Vector3(0.22, 0.01, 0.165), "계산대", 0.45)

	# candy shelves behind the clerk
	collide(Vector3(10.2, 1.4, 5.4), Vector3(0.5, 2.8, 3.4))
	box(Vector3(10.2, 1.6, 5.4), Vector3(0.5, 2.2, 3.4), M("wood_dark"), 0.05)
	for wy in [0.9, 1.4, 1.9, 2.4]:
		box(Vector3(10.0, wy, 5.4), Vector3(0.36, 0.04, 3.2), M("wood"), 0.015)
		stock_line(Vector3(9.92, wy + 0.022, 3.86), Vector3(0.0, 0.0, 1.0), 3.1, Vector3(1.0, 0.0, 0.0), 1, ["pouch", "jar", "tub"], PAL_SWEET)

	# belt drop pad + floor waiting mat
	var drop_pad := MeshInstance3D.new()
	var dp_m := BoxMesh.new()
	dp_m.size = Vector3(0.74, 0.012, 0.86)
	drop_pad.mesh = dp_m
	drop_pad.position = b.belt_drop_pos + Vector3(0.0, -0.018, 0.0)
	drop_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop_pad.material_override = VisualAssets.make_sonar_mat(Color(1.0, 0.84, 0.24), 0.40, 1.0)
	b.add_child(drop_pad)
	b.drop_pad = drop_pad

	box(Vector3(5.75, 0.012, 5.0), Vector3(1.7, 0.024, 3.0), M("mustard"), 0.01)
	box(Vector3(5.75, 0.016, 5.0), Vector3(1.46, 0.026, 2.76), M("cream"), 0.01)
	icon_quad("res://assets/icons/mission_checkout.svg", Vector3(5.75, 0.034, 5.0), 0.9, 0.0).rotation_degrees = Vector3(-90.0, 90.0, 0.0)
	var cb := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(1.8, 0.012, 3.1)
	cb.mesh = cbm
	cb.layers = 16
	cb.position = b.checkout_pos + Vector3(-0.05, 0.045, 0.0)
	cb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cb.material_override = VisualAssets.make_sonar_mat(Color(1.0, 0.84, 0.26), 0.0, 0.6)
	b.add_child(cb)
	b.checkout_beacon = cb


func _front_of_house() -> void:
	# welcome mat
	box(Vector3(0.0, 0.012, 9.9), Vector3(3.6, 0.024, 1.9), M("coral"), 0.01)
	box(Vector3(0.0, 0.016, 9.9), Vector3(3.3, 0.026, 1.6), M("cream"), 0.01)
	box(Vector3(0.0, 0.020, 9.9), Vector3(3.0, 0.028, 1.3), M("mint"), 0.01)

	# potted plants either side of the door and on the window sills
	_plant(Vector3(-2.9, 0.0, 10.85), 1.25)
	_plant(Vector3(2.9, 0.0, 10.85), 1.25)
	for px in [-9.2, -5.6, 5.4, 9.0]:
		_plant(Vector3(px, 0.975, 11.45), 0.46)
	for px2 in [-7.4, 7.2]:
		cyl(Vector3(px2, 1.06, 11.45), 0.11, 0.17, M("cream"), Vector3.ZERO, 0.14)
		for fi in range(5):
			ball(Vector3(px2 + rng.randf_range(-0.11, 0.11), 1.25 + rng.randf_range(0.0, 0.10), 11.45 + rng.randf_range(-0.08, 0.08)), 0.07, VisualAssets.toon(PAL_SWEET[fi % PAL_SWEET.size()], 0.5))

	# nested shopping carts along the west wall
	collide(Vector3(-9.55, 0.55, 6.3), Vector3(0.72, 1.1, 2.4))
	for ci in range(4):
		_cart(Vector3(-9.55, 0.0, 5.6 + float(ci) * 0.46), 0.0, [M("coral"), M("mustard"), M("sky"), M("mint")][ci])
	box(Vector3(-9.0, 0.5, 6.4), Vector3(0.06, 1.0, 2.9), M("steel"), 0.03)
	box(Vector3(-9.0, 1.0, 6.4), Vector3(0.10, 0.08, 3.0), M("mustard"), 0.03)

	# basket stacks by the door
	for bs in [
		{"pos": Vector3(3.9, 0.0, 10.5), "rot": 8.0}, {"pos": Vector3(3.9, 0.2, 10.5), "rot": 14.0}, {"pos": Vector3(3.9, 0.4, 10.5), "rot": 4.0},
		{"pos": Vector3(4.75, 0.0, 10.5), "rot": -12.0}, {"pos": Vector3(4.75, 0.2, 10.5), "rot": -6.0},
	]:
		glb("res://assets/models/prop_basket.glb", bs["pos"], float(bs["rot"]), 1.1)

	# flower stall + gumball machine in the sunny front corners
	for bi in range(5):
		var bz: float = 9.0 + float(bi % 3) * 0.62
		var bx: float = -9.7 + float(bi / 3) * 0.6
		cyl(Vector3(bx, 0.22, bz), 0.20, 0.44, M(["mint", "sky", "mustard", "coral", "lav"][bi]), Vector3.ZERO, 0.26)
		for fi in range(7):
			var ang: float = float(fi) / 7.0 * TAU
			cyl(Vector3(bx + cos(ang) * 0.10, 0.56, bz + sin(ang) * 0.10), 0.012, 0.36, M("leaf2"))
			ball(Vector3(bx + cos(ang) * 0.14, 0.76 + rng.randf_range(0.0, 0.08), bz + sin(ang) * 0.14), 0.085, VisualAssets.toon(PAL_SWEET[(fi + bi) % PAL_SWEET.size()], 0.5))
	cyl(Vector3(9.7, 0.40, 10.3), 0.10, 0.8, M("coral"))
	cyl(Vector3(9.7, 0.04, 10.3), 0.26, 0.08, M("coral"))
	box(Vector3(9.7, 0.92, 10.3), Vector3(0.36, 0.28, 0.36), M("coral"), 0.07)
	ball(Vector3(9.7, 1.32, 10.3), 0.30, VisualAssets.glass(Color(0.9, 0.97, 1.0), 0.28))
	for gi in range(18):
		ball(Vector3(9.7 + rng.randf_range(-0.17, 0.17), 1.16 + rng.randf_range(0.0, 0.18), 10.3 + rng.randf_range(-0.17, 0.17)), 0.05, VisualAssets.toon(PAL_SWEET[gi % PAL_SWEET.size()].lerp(PAL_FRUIT[gi % PAL_FRUIT.size()], 0.5), 0.3))
	cyl(Vector3(9.7, 1.62, 10.3), 0.12, 0.06, M("coral"))

	# promo pyramids
	_promo_stack(Vector3(-8.3, 0.0, 3.2), PAL_WARM, "jar")
	_promo_stack(Vector3(4.6, 0.0, 1.0), PAL_SWEET, "tub")

	for bay in Stock.NUM_BAYS:
		_vibration_plate(bay)


func _vibration_plate(bay: int) -> void:
	# The housings carry aisle colors but never show the private pulse code.
	var holder := Node3D.new()
	holder.name = "Plate_%02d" % bay
	holder.position = Stock.plate_center(bay)
	holder.position.y = 0.
	holder.rotation.y = 0. if bay < 2 else -PI/2
	b.add_child(holder)
	var edge := M(["marine","pine","plum"][floori(bay/2.)])
	var accent := M(["sky","teal","lav"][floori(bay/2.)])
	var size := Stock.plate_size(bay)
	box(Vector3(0,.011,0),Vector3(size.x,.022,size.y),edge,.011,Vector3.ZERO,holder)
	box(Vector3(0,.021,0),Vector3(size.x-.11,.015,size.y-.11),accent,.007,Vector3.ZERO,holder)
	for side in [-1.,1.]:
		var x: float = side*(size.x*.5-.111)
		box(Vector3(x,.029,0),Vector3(.045,.007,size.y-.29),M("cream"),.003,Vector3.ZERO,holder)
		for z in [-1.,1.]:
			cyl(Vector3(x,.029,z*(size.y*.5-.107)),.042,.014,M("mustard"),Vector3.ZERO,-1.,holder)
		for index in 3:
			var ridge_x: float = side*(.63+index*.127)
			box(Vector3(ridge_x,.03,0),Vector3(.073,.012,size.y*.45),edge,.006,Vector3.ZERO,holder)
	# Repeat the same A–F address used on feedback pins. The concentric
	# rings are identical everywhere and mark safe footing.
	cyl(Vector3(0,.033,0),.438,.016,edge,Vector3.ZERO,-1.,holder)
	cyl(Vector3(0,.042,0),.393,.016,M("cream"),Vector3.ZERO,-1.,holder)
	cyl(Vector3(0,.051,0),.329,.016,edge,Vector3.ZERO,-1.,holder)
	cyl(Vector3(0,.060,0),.279,.016,M("mustard"),Vector3.ZERO,-1.,holder)
	var code: String = Team.RACKS[bay]
	var print_on_plate := _lettering(holder,Vector3(0,.07,0),code,.421)
	print_on_plate.rotation_degrees.x = -90.
	var clip := Node3D.new()
	clip.name = "Bay_" + code
	clip.rotation = Vector3(deg_to_rad(-21.),holder.rotation.y,0.)
	clip.position = Stock.slot(bay,1,1).lerp(Stock.slot(bay,1,2),.5)
	clip.position += holder.basis*Vector3(0,-.067,.326)
	b.add_child(clip)
	cyl(Vector3.ZERO,.12,.053,M("navy"),Vector3(90,0,0),-1.,clip)
	cyl(Vector3(0,0,.023),.097,.028,M("mustard"),Vector3(90,0,0),-1.,clip)
	_lettering(clip,Vector3(0,0,.039),code,.157)


func _plant(pos: Vector3, sc: float) -> void:
	var pot: ArrayMesh = MeshKit.lathe(PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.16, 0.0), Vector2(0.22, 0.30), Vector2(0.245, 0.31), Vector2(0.245, 0.36), Vector2(0.20, 0.36), Vector2(0.0, 0.33),
	]), 14)
	var root := Node3D.new()
	root.position = pos
	root.scale = Vector3(sc, sc, sc)
	b.add_child(root)
	prim(pot, Vector3.ZERO, M("terracotta"), Vector3.ZERO, Vector3.ONE, root)
	for li in range(7):
		var ang: float = float(li) / 7.0 * TAU + rng.randf_range(-0.3, 0.3)
		var tilt: float = rng.randf_range(18.0, 46.0)
		var leaf_len: float = rng.randf_range(0.34, 0.52)
		var holder := Node3D.new()
		holder.position = Vector3(0.0, 0.34, 0.0)
		holder.rotation = Vector3(0.0, ang, deg_to_rad(-tilt))
		root.add_child(holder)
		ball(Vector3(0.0, leaf_len * 0.55, 0.0), 0.11, M("leaf") if li % 2 == 0 else M("leaf2"), Vector3(0.9, leaf_len / 0.22, 0.36), holder)
	ball(Vector3(0.0, 0.52, 0.0), 0.16, M("leaf2"), Vector3(1.0, 1.3, 1.0), root)


func _cart(pos: Vector3, yaw: float, colour: Material) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	b.add_child(root)
	# tapered wire-ish basket built from slats so light passes through
	for sx in [-0.24, 0.24]:
		box(Vector3(sx, 0.74, 0.0), Vector3(0.025, 0.36, 0.80), M("steel"), 0.01, Vector3.ZERO, root)
		for sl in range(4):
			box(Vector3(sx, 0.60 + float(sl) * 0.09, 0.0), Vector3(0.03, 0.02, 0.82), M("steel_dark"), 0.008, Vector3.ZERO, root)
	box(Vector3(0.0, 0.74, 0.40), Vector3(0.50, 0.36, 0.025), M("steel"), 0.01, Vector3.ZERO, root)
	box(Vector3(0.0, 0.74, -0.40), Vector3(0.50, 0.36, 0.025), M("steel"), 0.01, Vector3.ZERO, root)
	box(Vector3(0.0, 0.565, 0.0), Vector3(0.50, 0.03, 0.82), M("steel_dark"), 0.01, Vector3.ZERO, root)
	box(Vector3(0.0, 0.93, 0.0), Vector3(0.54, 0.035, 0.86), colour, 0.015, Vector3.ZERO, root)
	box(Vector3(0.0, 0.925, 0.0), Vector3(0.46, 0.04, 0.78), M("steel_dark"), 0.01, Vector3.ZERO, root)
	# frame, handle, wheels
	box(Vector3(0.0, 0.20, 0.02), Vector3(0.44, 0.04, 0.78), M("steel"), 0.015, Vector3.ZERO, root)
	for sx2 in [-0.2, 0.2]:
		box(Vector3(sx2, 0.38, -0.34), Vector3(0.03, 0.40, 0.03), M("steel"), 0.01, Vector3(14.0, 0.0, 0.0), root)
		box(Vector3(sx2, 1.02, -0.48), Vector3(0.03, 0.22, 0.03), M("steel"), 0.01, Vector3(-30.0, 0.0, 0.0), root)
		for wz in [-0.33, 0.36]:
			cyl(Vector3(sx2, 0.07, wz), 0.07, 0.04, M("tire"), Vector3(0.0, 0.0, 90.0), -1.0, root)
	cyl(Vector3(0.0, 1.10, -0.54), 0.026, 0.52, colour, Vector3(0.0, 0.0, 90.0), -1.0, root)


func _promo_stack(pos: Vector3, pal: Array, kind: String) -> void:
	box(pos + Vector3(0.0, 0.07, 0.0), Vector3(1.10, 0.14, 1.10), M("wood_dark"), 0.03)
	cyl(pos + Vector3(0.0, 0.30, 0.0), 0.50, 0.32, M("cream"), Vector3.ZERO, 0.50)
	cyl(pos + Vector3(0.0, 0.60, 0.0), 0.34, 0.28, M("cream"), Vector3.ZERO, 0.34)
	cyl(pos + Vector3(0.0, 0.86, 0.0), 0.18, 0.24, M("cream"), Vector3.ZERO, 0.18)
	var levels := [[0.46, 0.42, 14], [0.74, 0.26, 9], [0.98, 0.10, 4]]
	for lv in levels:
		var n: int = int(lv[2])
		for i in range(n):
			var ang: float = float(i) / float(n) * TAU
			put(kind, pos + Vector3(cos(ang) * float(lv[1]), float(lv[0]), sin(ang) * float(lv[1])), pal[(i / 2) % pal.size()], rad_to_deg(-ang))
	collide(pos + Vector3(0.0, 0.6, 0.0), Vector3(1.0, 1.2, 1.0))
	cyl(pos + Vector3(0.0, 1.55, 0.0), 0.018, 0.9, M("ink"))
	cyl(pos + Vector3(0.0, 2.08, 0.0), 0.30, 0.05, M("coral"), Vector3(90.0, 0.0, 0.0))
	for side in [-1, 1]:
		var promo := _lettering(b, pos + Vector3(0, 2.08, side * 0.034), "1+1", 0.225, Color("fff8d3"))
		promo.rotation_degrees.y = 0 if side == 1 else 180
		promo.outline_size = 10
		promo.outline_modulate = Color("94263b")


func _hanging_decor() -> void:
	# bunting garlands with a real catenary sag
	var flag_mats: Array = [M("coral"), M("mustard"), M("mint"), M("sky"), M("lav")]
	var pm := PrismMesh.new()
	pm.size = Vector3(0.40, 0.46, 0.02)
	for bz in [-2.9, 3.6, 8.0]:
		for fi in range(-19, 20):
			var fx: float = float(fi) * 0.52
			var sag: float = (1.0 - pow(fx / 10.2, 2.0)) * 0.55
			if absi(fi) % 2 == 0:
				box(Vector3(fx, 4.36 - sag, bz), Vector3(1.06, 0.022, 0.022), M("ink"), 0.008, Vector3(0.0, 0.0, -rad_to_deg(atan(2.0 * fx / 104.0 * 0.55))))
			prim(pm, Vector3(fx, 4.11 - sag, bz), flag_mats[absi(fi) % flag_mats.size()], Vector3(0.0, 0.0, 180.0 + rng.randf_range(-7.0, 7.0)))

	_aisle_sign(Vector3(-1.94, 3.72, -1.54), "teal", "02", "중앙", "sonar_wave")
	_aisle_sign(Vector3(3.78, 3.72, -1.54), "lav", "03", "음료", "sonar_wave")

	# framed posters
	var sale: StandardMaterial3D = VisualAssets.make_poster_mat("res://assets/textures/poster_sale.png")
	var alien: StandardMaterial3D = VisualAssets.make_poster_mat("res://assets/textures/poster_no_aliens.png")
	for pl in [
		{"pos": Vector3(2.6, 2.45, -11.44), "rot": 0.0, "mat": alien, "s": 1.7},
		{"pos": Vector3(5.2, 2.45, -11.44), "rot": 0.0, "mat": sale, "s": 1.7},
		{"pos": Vector3(7.9, 2.45, -11.44), "rot": 0.0, "mat": alien, "s": 1.25},
		{"pos": Vector3(-10.44, 2.35, 5.4), "rot": 90.0, "mat": sale, "s": 1.7},
		{"pos": Vector3(-10.44, 2.35, 8.3), "rot": 90.0, "mat": alien, "s": 1.5},
		{"pos": Vector3(10.44, 2.20, 1.95), "rot": -90.0, "mat": sale, "s": 1.40},
		{"pos": Vector3(10.44, 2.35, 9.4), "rot": -90.0, "mat": alien, "s": 1.5},
	]:
		var holder := Node3D.new()
		holder.position = pl["pos"]
		holder.rotation_degrees.y = float(pl["rot"])
		b.add_child(holder)
		var s: float = float(pl["s"])
		box(Vector3.ZERO, Vector3(s + 0.16, s + 0.16, 0.07), M("wood_dark"), 0.03, Vector3.ZERO, holder)
		var qm := QuadMesh.new()
		qm.size = Vector2(s, s)
		prim(qm, Vector3(0.0, 0.0, 0.04), pl["mat"], Vector3.ZERO, Vector3.ONE, holder)

	# wall clock above the back-right corner
	cyl(Vector3(9.3, 3.4, -11.44), 0.46, 0.08, M("mint_deep"), Vector3(90.0, 0.0, 0.0))
	cyl(Vector3(9.3, 3.4, -11.40), 0.39, 0.03, M("cream"), Vector3(90.0, 0.0, 0.0))
	box(Vector3(9.3, 3.52, -11.37), Vector3(0.04, 0.26, 0.02), M("ink"), 0.01)
	box(Vector3(9.40, 3.40, -11.37), Vector3(0.04, 0.22, 0.02), M("ink"), 0.01, Vector3(0.0, 0.0, -90.0))
