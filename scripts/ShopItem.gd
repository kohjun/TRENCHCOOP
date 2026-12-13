extends Node3D

## One addressable pack with separate visual and tactile representations.
## Layer 16 carries the actual package. Layer 4 carries a neutral proxy cloud
## and a temperature effect on the focused product.
const Stock = preload("res://scripts/StockPlan.gd")
const PACK_SCALE := Vector3.ONE * 1.08

var item_id: String = "item_0"
var display_name: String = "지구 상품"
var is_overlord_target: bool = false
var trap_kind: String = "extra"

# Appearance (HEAD)
var sku := 0
var print_run := 0
var recipe := ""
var shape_key := "carton"

# Tactile (TORSO)
var temp_key: String = "cold"
var temp_label: String = "차가움"
var texture_key: String = "stiff"
var texture_label: String = "빳빳함"
var weight_key: String = "heavy"
var weight_label: String = "묵직함"

# Address and vibration plate (LEGS)
var bay_id := -1
var pattern_id := -1
var row_idx := -1
var column_idx := -1
var height_tier: String = "high"
var zone_key: String = "fridge"
var zone_label: String = "파란 냉장고 진동 구역"

var in_world: bool = true
var on_belt: bool = false
var home_pos: Vector3 = Vector3.ZERO
var home_tier: String = "mid"

var _mesh_root: Node3D
var _cloud: Node3D
var _beacon: MeshInstance3D
var _tactile_vfx: Array = []
var _time: float = 0.0
var _highlighted: bool = false
var _focus := 0.
var _landing := 0.
var _ring: ShaderMaterial


func setup_from_dict(d: Dictionary, cache: Dictionary = {}) -> void:
	item_id = str(d.get("id", "item_0"))
	display_name = str(d.get("name", "지구 상품"))
	is_overlord_target = bool(d.get("is_target", false))
	trap_kind = str(d.get("trap_kind", "extra"))

	sku = d.sku
	print_run = d.print_run
	recipe = d.recipe
	shape_key = d.shape_key

	temp_key = str(d.get("temp_key", "cold"))
	temp_label = "차가움" if temp_key == "cold" else "따뜻함"
	texture_key = str(d.get("texture_key", "stiff"))
	texture_label = "빳빳함" if texture_key == "stiff" else "매끄러움"
	weight_key = str(d.get("weight_key", "heavy"))
	weight_label = "묵직함" if weight_key == "heavy" else "가벼움"

	bay_id = int(d.get("bay_id",-1))
	pattern_id = int(d.get("pattern_id",-1))
	row_idx = int(d.get("row_idx",-1))
	column_idx = int(d.get("column_idx",-1))
	height_tier = str(d.get("height_tier", "mid"))
	zone_key = str(d.get("zone_key", "center"))
	zone_label = str(d.get("zone_label", "청록 중앙 진열대 진동 구역"))

	home_pos = global_position
	home_tier = height_tier
	in_world = true
	on_belt = false
	visible = true
	_build_visual(cache)


func is_accessible_from(player_pos: Vector3) -> bool:
	return in_world and not on_belt and bay_id >= 0 and Stock.on_plate(player_pos,bay_id)


func get_spec_dict() -> Dictionary:
	return {
		"id": item_id,
		"name": display_name,
		"is_target": is_overlord_target,
		"trap_kind": trap_kind,
		"bay_id": bay_id,
		"pattern_id": pattern_id,
		"row_idx": row_idx,
		"column_idx": column_idx,
		"sku": sku,
		"print_run": print_run,
		"recipe": recipe,
		"shape_key": shape_key,
		"temp_key": temp_key,
		"temp_label": temp_label,
		"texture_key": texture_key,
		"texture_label": texture_label,
		"weight_key": weight_key,
		"weight_label": weight_label,
		"height_tier": height_tier,
		"zone_key": zone_key,
		"zone_label": zone_label,
	}


func _ink(path: String) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = VisualAssets.get_shader("res://shaders/grocery_print.gdshader")
	ink.set_shader_parameter("artwork",VisualAssets.get_texture(path))
	return ink


func _build_pack() -> Node3D:
	var root := Node3D.new()
	root.name = "Pack_%02d" % sku
	root.scale = PACK_SCALE
	var pack := VisualAssets.instantiate_glb("res://assets/models/grocery_%s.glb" % shape_key)
	assert(pack != null,"Missing grocery mesh for "+shape_key)
	root.add_child(pack)
	var design: Dictionary = Stock.CATALOG[sku]
	var finishes := {
		"BODY":VisualAssets.cartoon_paint(Color(design.body)),
		"TRIM":VisualAssets.cartoon_paint(Color(design.trim)),
		"PRINT":_ink("res://assets/labels/sku_%02d.png" % sku),
		"SIDE_PRINT":_ink(Stock.print_path(print_run,"side")),
		"BACK_PRINT":_ink(Stock.print_path(print_run,"back"))
	}
	for part: MeshInstance3D in pack.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(i) as BaseMaterial3D
			if not finishes.has(original.resource_name):
				finishes[original.resource_name] = VisualAssets.cartoon_paint(original.albedo_color)
			part.set_surface_override_material(i,finishes[original.resource_name])
	return root


func _build_visual(cache: Dictionary) -> void:
	# GLB geometry is shared per line. Only the print and colors belong to an SKU.
	_mesh_root = _build_pack()
	add_child(_mesh_root)

	# Both the package and its shadow are private to the head, even at arm's length.
	for part in find_children("*","GeometryInstance3D",true,false):
		part.layers = 16
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cache.has("cloud"):
		_cloud = cache.cloud.duplicate()
	else:
		_cloud = preload("res://scripts/MysteryCloud.gd").make_held(true)
		cache.cloud = _cloud
	add_child(_cloud)
	_set_rest_pose()

	_beacon = MeshInstance3D.new()
	var coaster := PlaneMesh.new()
	coaster.size = Vector2(.61,.61)
	_beacon.mesh = coaster
	_beacon.position.y = .012
	_beacon.layers = 1
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring = ShaderMaterial.new()
	_ring.shader = VisualAssets.get_shader("res://shaders/shelf_signal.gdshader")
	_ring.set_shader_parameter("offset",home_pos.x+home_pos.z)
	_beacon.material_override = _ring
	_beacon.visible = false
	add_child(_beacon)
	set_process(false)


func _set_rest_pose() -> void:
	_cloud.scale = Vector3.ONE*(1. if on_belt else .77)
	_cloud.position.y = .206 if on_belt else .174
	_cloud.rotation.y = 0.
	_mesh_root.rotation = Vector3(0,0. if zone_key == "fridge" and not on_belt else -PI/2,0)
	_mesh_root.position.y = 0.


func _process(delta: float) -> void:
	_time += delta
	_focus = lerpf(_focus,1. if _highlighted else 0.,1.-exp(-delta*12.))
	_landing = maxf(0.,_landing-delta*2.45)
	if not _highlighted and _focus < .004 and _landing <= 0.:
		_set_rest_pose()
		_beacon.visible = false
		set_process(false)
		return
	var lift := (.061+.009*sin(_time*3.25))*_focus
	_cloud.position.y = .174 + lift
	_cloud.rotation.y = sin(_time*1.4)*.4
	_mesh_root.position.y = lift
	_beacon.visible = true
	_ring.set_shader_parameter("focus",_focus)
	_ring.set_shader_parameter("landing",_landing)


func set_highlighted(val: bool) -> void:
	val = val and in_world and not on_belt
	if _highlighted == val:
		return
	_highlighted = val
	set_process(true)
	# Avoid 144 permanent particle systems and revealing the temperature
	# of all adjacent candidates before the torso has investigated them.
	if _highlighted:
		_tactile_vfx = VfxManager.attach_item_tactile_vfx(self,temp_key)
	else:
		for v in _tactile_vfx:
			v.queue_free()
		_tactile_vfx.clear()


func pick_up() -> void:
	set_highlighted(false)
	_focus = 0.
	in_world = false
	on_belt = false
	visible = false
	set_process(false)


func place_at(world_pos: Vector3, new_tier: String, placed_on_belt: bool = false) -> void:
	set_highlighted(false)
	_focus = 0.
	global_position = world_pos
	height_tier = new_tier
	in_world = true
	on_belt = placed_on_belt
	_landing = 0. if on_belt else 1.
	visible = true
	if _beacon != null:
		_beacon.visible = not placed_on_belt
	_set_rest_pose()
	set_process(not on_belt)
	# Juicy squash-and-stretch landing pop!
	if _mesh_root != null:
		_mesh_root.scale = PACK_SCALE * Vector3(1.08, .8, 1.08)
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK)
		tw.set_ease(Tween.EASE_OUT)
		tw.tween_property(_mesh_root, "scale", PACK_SCALE, 0.32)
