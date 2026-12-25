extends Node3D

## One addressable pack with separate visual and tactile representations.
## Layer 16 carries the actual package. Layer 4 carries a neutral proxy cloud
## whose appearance never depends on the product.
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

# The packing sound is independent of the shelf address.
var bay_id := -1
var echo_id := -1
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
var _mist_parts: Array[Node]
var _clarity := -1.
var _beacon: MeshInstance3D
var _time: float = 0.0
var _highlighted: bool = false
var _focus := 0.
var _landing := 0.
var _ring: ShaderMaterial
var _contacts: MultiMesh
var _contact_id := -1
var _footprint := Vector3.ONE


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
	echo_id = int(d.get("echo_id",-1))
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
		"echo_id": echo_id,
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


func _shell_roughness() -> float:
	# Shared by every edition of a mould, independent of sensory clues.
	match shape_key:
		"glass", "jar": return .18
		"tin", "soda": return .26
		"bag", "bar", "pouch", "butter": return .35
		"carton", "cereal", "tea", "noodles": return .74
		_: return .48


func _ink(path: String, roughness: float) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = VisualAssets.get_shader("res://shaders/grocery_print.gdshader")
	ink.set_shader_parameter("artwork",VisualAssets.get_texture(path))
	ink.set_shader_parameter("roughness",roughness)
	return ink


func _build_pack() -> Node3D:
	var root := Node3D.new()
	root.name = "Pack_%02d" % sku
	root.scale = PACK_SCALE
	var pack := VisualAssets.instantiate_glb("res://assets/models/grocery_%s.glb" % shape_key)
	assert(pack != null,"Missing grocery mesh for "+shape_key)
	root.add_child(pack)
	var design: Dictionary = Stock.CATALOG[sku]
	var roughness := _shell_roughness()
	var finishes := {
		"BODY":VisualAssets.cartoon_paint(Color(design.body),false,roughness),
		"TRIM":VisualAssets.cartoon_paint(Color(design.trim),false,roughness),
		"PRINT":_ink("res://assets/labels/sku_%02d.png" % sku,roughness),
		"SIDE_PRINT":_ink(Stock.print_path(print_run,"side"),roughness),
		"BACK_PRINT":_ink(Stock.print_path(print_run,"back"),roughness)
	}
	for part: MeshInstance3D in pack.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var original := part.mesh.surface_get_material(i) as BaseMaterial3D
			if not finishes.has(original.resource_name):
				finishes[original.resource_name] = VisualAssets.cartoon_paint(original.albedo_color,false,original.roughness)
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
	_mist_parts = _cloud.find_children("*","MeshInstance3D",true,false)
	_set_clarity(0.)
	_set_rest_pose()

	_beacon = MeshInstance3D.new()
	var coaster := PlaneMesh.new()
	coaster.size = Vector2(.61,.61)
	_beacon.mesh = coaster
	_beacon.position.y = .012
	_beacon.layers = 16
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring = ShaderMaterial.new()
	_ring.shader = VisualAssets.get_shader("res://shaders/shelf_signal.gdshader")
	_ring.set_shader_parameter("offset",home_pos.x+home_pos.z)
	_beacon.material_override = _ring
	_beacon.visible = false
	add_child(_beacon)
	_add_contact(cache)
	set_process(false)


func _add_contact(cache: Dictionary) -> void:
	# One transparent draw for the whole bay set, below the brighter focus rings.
	if not cache.has("contacts"):
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		var paint := ShaderMaterial.new()
		paint.shader = VisualAssets.get_shader("res://shaders/grocery_contact.gdshader")
		paint.render_priority = -1
		plane.material = paint
		var batch := MultiMeshInstance3D.new()
		batch.name = "PackContacts"
		batch.layers = 16
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		batch.multimesh.mesh = plane
		batch.multimesh.instance_count = Stock.NUM_BAYS * Stock.PER_BAY
		batch.multimesh.visible_instance_count = 0
		get_parent().add_child(batch)
		cache.contacts = batch.multimesh
	_contacts = cache.contacts
	# Rehearsal fills just two bays.
	_contact_id = _contacts.visible_instance_count
	_contacts.visible_instance_count += 1
	var shell: MeshInstance3D = _mesh_root.find_children("*","MeshInstance3D",true,false)[0]
	var bounds := shell.get_aabb().size * PACK_SCALE
	_footprint = Vector3(bounds.x+.155,1.,bounds.z+.155)
	# Inspecting temporarily reparents the actual mesh away from this socket.
	_mesh_root.child_order_changed.connect(_update_contact)
	visibility_changed.connect(_update_contact)
	_update_contact()


func _update_contact() -> void:
	var pose := Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO)
	if is_visible_in_tree() and _mesh_root.get_child_count() > 0:
		var facing := Basis(Vector3.UP,_mesh_root.rotation.y)
		var height := -.009 if on_belt else .001
		pose = transform * Transform3D(facing.scaled_local(_footprint),Vector3.UP*height)
	_contacts.set_instance_transform(_contact_id,pose)


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and _contacts:
		_update_contact()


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


func cloud_center() -> Vector3:
	return _cloud.global_position


func _set_clarity(amount: float) -> void:
	if _clarity == amount:
		return
	_clarity = amount
	for mist: MeshInstance3D in _mist_parts:
		mist.set_instance_shader_parameter(&"reach",amount)


func set_highlighted(val: bool, clarity := 0.) -> void:
	val = val and in_world and not on_belt
	_set_clarity(clarity if val else 0.)
	if _highlighted == val:
		return
	_highlighted = val
	set_process(true)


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
	set_notify_local_transform(on_belt)
	_landing = 0. if on_belt else 1.
	visible = true
	if _beacon != null:
		_beacon.visible = not placed_on_belt
	_set_rest_pose()
	_update_contact()
	set_process(not on_belt)
	# Juicy squash-and-stretch landing pop!
	if _mesh_root != null:
		_mesh_root.scale = PACK_SCALE * Vector3(1.08, .8, 1.08)
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK)
		tw.set_ease(Tween.EASE_OUT)
		tw.tween_property(_mesh_root, "scale", PACK_SCALE, 0.32)
