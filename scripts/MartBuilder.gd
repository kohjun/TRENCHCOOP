extends Node3D

## Builds the mart, its seeded assortment, patrols and checkout.
## The diagnostic sonar floor is available only in the editor with --sonar-debug.

const ShopItemScript = preload("res://scripts/ShopItem.gd")
const GuardNPCScript = preload("res://scripts/GuardNPC.gd")
const MartDecorScript = preload("res://scripts/MartDecor.gd")
const PracticeDecor = preload("res://scripts/PracticeDecor.gd")
const PRACTICE_OBSTACLES := PracticeDecor.OBSTACLES
const SonarStage = preload("res://scripts/SonarStage.gd")
const CrewRelay = preload("res://scripts/CrewRelay.gd")

# The order cards are grouped by rack, independently of the current focus.
var recipe_lists: Array = []
var practice_paths: Array[Node3D] = []
var location := 1
var hall

const Stock = preload("res://scripts/StockPlan.gd")
const ZONE_SLOTS := {
	"fridge": {"zone_label":"냉장고", "sonar_pos":Vector3(-4.5, 0.06, -7.90)},
	"center": {"zone_label":"중앙", "sonar_pos":Vector3(-2.5, 0.06, -4.1)},
	"drinks": {"zone_label":"음료", "sonar_pos":Vector3(3.3, 0.06, -4.1)},
}
var _plate_patterns: Array = []
var _stock_meshes: Dictionary = {}

const CATALOG = Stock.CATALOG

const MAX_SONAR_PULSES: int = 16
const MAX_SONAR_PRINTS: int = 24
const BELT_SCAN_Z: float = 5.98
const BELT_END_Z: float = 6.34
const SCAN_GOLD := Color("ffce59")
const SCAN_PASS := Color("5af09d")
const SCAN_RETRY := Color("ff455c")

# Floor-plan footprints (centre x, centre z, half x, half z) outlined by LEGS' sonar wake.
const SONAR_OBSTACLES := [
	Vector4(-5.8, -4.1, 0.78, 2.75),
	Vector4(0.0, -4.1, 0.78, 2.75),
	Vector4(5.8, -4.1, 0.78, 2.75),
	Vector4(-4.5, -10.25, 3.45, 1.25),
	Vector4(-9.72, -5.1, 0.78, 3.8),
	Vector4(10.12, -4.6, 0.40, 5.0),
	Vector4(7.4, 5.2, 0.75, 2.3),
	Vector4(10.2, 5.4, 0.25, 1.7),
	Vector4(-8.3, 3.2, 0.5, 0.5),
	Vector4(4.6, 1.0, 0.5, 0.5),
	Vector4(-9.55, 6.3, 0.35, 1.2),
	Vector4(-5.8, -0.86, 0.6, 0.47),
	Vector4(0.0, -0.86, 0.6, 0.47),
	Vector4(5.8, -0.86, 0.6, 0.47),
]

signal item_scanned

var shop_items: Array = []
var _focused_pack: Node3D
var staff_npcs: Array = []
var target_spec: Dictionary = {}

var checkout_pos: Vector3 = Vector3(5.8, 0.0, 5.0)
var belt_drop_pos: Vector3 = Vector3(7.15, 1.20, 4.35)
var exit_pos: Vector3 = Vector3(0.0, 0.0, 10.6)

var exit_door_left: Node3D
var exit_door_right: Node3D
var exit_barrier: StaticBody3D
var checkout_beacon: MeshInstance3D
var exit_beacon: MeshInstance3D
var drop_pad: MeshInstance3D
var scan_beam: MeshInstance3D
var scan_light: OmniLight3D
var lane_light: OmniLight3D
var exit_light: OmniLight3D
var register_node: Node3D
var scan_robot: Node3D
var review_ring: MeshInstance3D
var robot_display: Node3D
var robot_dots: Array[MeshInstance3D] = []
var robot_error: Node3D
var lane_arrows: Array[StandardMaterial3D] = []
var exit_arrows: Array[StandardMaterial3D] = []
var exit_sign_mat: StandardMaterial3D
var lane_lamp_mat: StandardMaterial3D
var belt_mat: ShaderMaterial
var clerk_npc: Node3D = null
var _door_t: float = 0.0

var _doors_open: bool = false
var _time: float = 0.0
var _clouds: Array = []
var _sonar_mat: ShaderMaterial
var _pulses: Array = [] # Array of Dictionaries {pos, age, dur, col, max_r}
var _pulse_cursor: int = 0
var _prints: Array = []
var _print_cursor: int = 0
var _sonar_stage: SonarStage
var _stomp_origin := Vector2.ZERO
var _stomp_time := 4.0
var _heard_staff: Array = []
var _belt_item: Node3D = null
var _belt_scanned: bool = false
var _belt_paid: bool = false
var _scan_timer: float = 0.0
var _pay_flash: float = 0.0
var _reviewing := false
var _review_age := 0.0
var _reject_flash := 0.0
var _guide_checkout: bool = false
var _guide_pay: bool = false
var _guide_exit: bool = false


func build_mart(preset_seed: int = -1, p_location: int = 1) -> Dictionary:
	location = p_location
	_clear_children()
	hall = null
	_plate_patterns.clear()
	recipe_lists.clear()
	exit_barrier = null
	scan_robot = null
	register_node = null
	practice_paths.clear()
	_sonar_mat = null
	_sonar_stage = null
	_stomp_time = 4.0
	_heard_staff.clear()
	_stock_meshes.clear()
	_focused_pack = null
	shop_items.clear()
	staff_npcs.clear()
	_clouds.clear()
	lane_arrows.clear()
	exit_arrows.clear()
	robot_dots.clear()
	robot_display = null
	robot_error = null
	_pulses.clear()
	_pulse_cursor = 0
	_prints.clear()
	_print_cursor = 0
	_belt_item = null
	_belt_scanned = false
	_belt_paid = false
	_scan_timer = 0.0
	_pay_flash = 0.0
	_reviewing = false
	_review_age = 0.0
	_reject_flash = 0.0
	_guide_checkout = false
	_guide_pay = false
	_guide_exit = false
	clerk_npc = null
	_doors_open = false
	_door_t = 0.0

	var venue: String = {-1:"practice",1:"mart",2:"depot",3:"orbit"}.get(location,"mart")
	preload("res://scripts/LocationDetails.gd").new().install(self,venue)
	if location in [2,3]:
		var frost := location == 2
		hall = (preload("res://scripts/FrostHall.gd") if frost else preload("res://scripts/OrbitDock.gd")).new()
		add_child(hall)
		hall.build(MartDecorScript.new(self))
		target_spec = {"layout":preset_seed,"name":"극저온 운송" if frost else "궤도 도킹","zone_key":"depot" if frost else "orbit"}
		return target_spec
	if location == -1:
		PracticeDecor.new(self).build_room()
	else:
		MartDecorScript.new(self).build()
		if location == 1:
			VfxManager.spawn_ambient_sun_dust(self)
	# The sealed hem has no line of sight. Keep the floor visualization
	# available for level authoring, out of normal gameplay.
	if location != -1 and OS.has_feature("editor") and OS.get_cmdline_user_args().has("--sonar-debug"):
		_build_gpu_sonar_floor()
	target_spec = _spawn_mystery_items(preset_seed)
	_spawn_npcs()
	return target_spec


func _clear_children() -> void:
	for c in get_children():
		c.queue_free()
		# Detach the previous layout immediately. Godot otherwise retains
		# its collision bodies and bay names until the deferred deletion.
		remove_child(c)


func _build_gpu_sonar_floor() -> void:
	# Exclusive Visual Layer 2 full-floor GPU acoustic sonar (LEGS only)
	var sh: Shader = VisualAssets.get_shader("res://shaders/sonar_floor.gdshader")
	if sh == null:
		return
	# Only this diagnostic renderer consumes ripple and footprint histories.
	for _i in range(MAX_SONAR_PULSES):
		_pulses.append({"pos": Vector3.ZERO, "age": -1.0, "dur": 1.0, "col": Color.WHITE, "max_r": 2.0})
	for _j in range(MAX_SONAR_PRINTS):
		_prints.append({"pos": Vector3.ZERO, "yaw": 0.0, "age": -1.0, "dur": 1.0, "col": Color.WHITE, "boot": false})
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(21.1, 23.1)
	floor_mesh.mesh = pm
	floor_mesh.position = Vector3(0.0, 0.04, 0.0)
	floor_mesh.layers = 2
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mesh.extra_cull_margin = 100.0

	_sonar_mat = ShaderMaterial.new()
	_sonar_mat.shader = sh
	floor_mesh.material_override = _sonar_mat
	add_child(floor_mesh)

	_sonar_stage = SonarStage.new()
	add_child(_sonar_stage)
	_sonar_stage.build(SONAR_OBSTACLES, [ZONE_SLOTS.fridge.sonar_pos, ZONE_SLOTS.center.sonar_pos, ZONE_SLOTS.drinks.sonar_pos, checkout_pos, exit_pos])
	_upload_sonar_uniforms(Vector3.ZERO, Vector2(0.0, -1.0), 0.0)


func stomp(origin: Vector3) -> void:
	_stomp_origin = Vector2(origin.x, origin.z)
	_stomp_time = 0.0
	_heard_staff.clear()


func spawn_vibration_ripple(world_pos: Vector3, color: Color, max_radius: float = 2.6, duration: float = 1.15) -> void:
	if _pulses.size() < MAX_SONAR_PULSES:
		return
	_pulses[_pulse_cursor] = {
		"pos": world_pos,
		"age": 0.0,
		"dur": maxf(0.25, duration),
		"col": color,
		"max_r": max_radius,
	}
	_pulse_cursor = (_pulse_cursor + 1) % MAX_SONAR_PULSES


func add_footprint(world_pos: Vector3, yaw: float, color: Color, is_boot: bool, life: float = 5.0) -> void:
	if _prints.size() < MAX_SONAR_PRINTS:
		return
	_prints[_print_cursor] = {"pos": world_pos, "yaw": yaw, "age": 0.0, "dur": life, "col": color, "boot": is_boot}
	_print_cursor = (_print_cursor + 1) % MAX_SONAR_PRINTS


func update_sonar_player(player_pos: Vector3, fwd: Vector2, stance: float) -> void:
	_upload_sonar_uniforms(player_pos, fwd, stance)


func _upload_sonar_uniforms(player_pos: Vector3, fwd: Vector2, stance: float) -> void:
	if _sonar_mat == null:
		return
	_sonar_mat.set_shader_parameter("player_pos", player_pos)
	_sonar_mat.set_shader_parameter("player_fwd", fwd)
	_sonar_mat.set_shader_parameter("stance", stance)
	_sonar_mat.set_shader_parameter("doors_open", _door_t)
	var wave := Vector4(_stomp_origin.x, _stomp_origin.y, minf(8.0, _stomp_time * 6.4), 1.0 - smoothstep(1.25, 2.6, _stomp_time))
	var guide := 4 if _guide_exit else (3 if _guide_checkout or _guide_pay else -1)
	_sonar_mat.set_shader_parameter("echo", wave)
	_sonar_mat.set_shader_parameter("guide", guide)
	_sonar_stage.update(player_pos, wave, guide, _door_t)
	var pa: Array[Vector4] = []
	var cr: Array[Vector4] = []
	for i in range(MAX_SONAR_PULSES):
		var p: Dictionary = _pulses[i]
		var wp: Vector3 = p["pos"]
		var age: float = float(p["age"])
		var dur: float = float(p["dur"])
		var norm_age: float = -1.0 if age < 0.0 else (age / dur)
		var c: Color = p["col"]
		pa.append(Vector4(wp.x, wp.y, wp.z, norm_age))
		cr.append(Vector4(c.r, c.g, c.b, float(p["max_r"])))
	_sonar_mat.set_shader_parameter("pulse_pos_age", pa)
	_sonar_mat.set_shader_parameter("pulse_col_rad", cr)
	var fp: Array[Vector4] = []
	var fc: Array[Vector4] = []
	for i in range(MAX_SONAR_PRINTS):
		var f: Dictionary = _prints[i]
		var fpos: Vector3 = f["pos"]
		var fage: float = float(f["age"])
		var fcol: Color = f["col"]
		fp.append(Vector4(fpos.x, fpos.z, float(f["yaw"]), -1.0 if fage < 0.0 else fage / float(f["dur"])))
		fc.append(Vector4(fcol.r, fcol.g, fcol.b, 1.0 if bool(f["boot"]) else 0.0))
	_sonar_mat.set_shader_parameter("print_pos", fp)
	_sonar_mat.set_shader_parameter("print_col", fc)


# ------------------------------------------------------------------ checkout / exit staging

func set_exit_doors_open(open_now: bool) -> void:
	_doors_open = open_now
	if is_instance_valid(exit_barrier):
		exit_barrier.collision_layer = 0 if open_now else 1


## All products have the same arrival, scan and review until the host announces a result.
func start_belt_ride(item: Node3D) -> void:
	_belt_item = item
	_belt_scanned = false
	_belt_paid = false
	_scan_timer = 0.0
	_reject_flash = 0.0
	_pay_flash = 0.0
	_reviewing = false
	_review_age = 0.0


func begin_review() -> void:
	if _reviewing or _belt_paid:
		return
	_reviewing = true
	_review_age = 0.0
	_scan_timer = 0.0
	_reject_flash = 0.0


func end_review(accepted: bool) -> void:
	_reviewing = false
	_review_age = 0.0
	_scan_timer = 0.0
	if is_instance_valid(review_ring):
		review_ring.hide()
	if accepted:
		_pay_flash = 1.0
		return
	# Main owns the item's return to its shelf. Release it before the next
	# conveyor tick, or the belt would pull the returned product back in.
	_belt_item = null
	_belt_scanned = false
	_belt_paid = false
	_guide_pay = false
	_pay_flash = 0.0
	_reject_flash = 1.0
	VfxManager.ring_pop(self, Vector3(7.15, 1.21, BELT_SCAN_Z), SCAN_RETRY, 0.58, 0.36, 1, false)


func celebrate_payment() -> void:
	_belt_paid = true
	_pay_flash = 1.0
	if is_instance_valid(clerk_npc):
		clerk_npc.celebrate()
	if register_node != null and is_instance_valid(register_node):
		var base: Vector3 = register_node.scale
		register_node.scale = base * Vector3(1.25, 0.78, 1.25)
		var tw: Tween = register_node.create_tween()
		tw.tween_property(register_node, "scale", base, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	VfxManager.spawn_checkout_celebration(self, Vector3(7.45, 1.75, 6.9))


func set_guides(holding_item: bool, on_belt: bool, paid: bool) -> void:
	_guide_checkout = holding_item and not on_belt
	_guide_pay = on_belt and not paid
	_guide_exit = paid
	if location == -1:
		practice_paths[0].visible = not (holding_item or on_belt or paid)
		practice_paths[1].visible = _guide_checkout
		practice_paths[2].visible = paid


func _process(delta: float) -> void:
	if hall != null:
		return
	_time += delta

	# sliding doors ease open with a little overshoot
	_door_t = move_toward(_door_t, 1.0 if _doors_open else 0.0, delta * 1.5)
	var door_e: float = ease(_door_t, -1.8)
	if exit_door_left != null and is_instance_valid(exit_door_left) and exit_door_right != null and is_instance_valid(exit_door_right):
		exit_door_left.position.x = -lerpf(1.0, 2.92, door_e)
		exit_door_right.position.x = lerpf(1.0, 2.92, door_e)
	if exit_sign_mat != null:
		exit_sign_mat.albedo_color = Color("228067").lerp(Color("65ff9d"),_door_t)
	if exit_light != null and is_instance_valid(exit_light):
		exit_light.light_energy = _door_t * (1.5 + sin(_time * 6.0) * 0.3)
	if _reviewing:
		_review_age += delta
	_reject_flash = maxf(0.0, _reject_flash - delta * 0.68)
	_animate_signals()

	for ci in range(_clouds.size()):
		var cnode: Node3D = _clouds[ci]
		if is_instance_valid(cnode):
			cnode.position.x += delta * (0.35 + float(ci % 3) * 0.16)
			if cnode.position.x > 46.0:
				cnode.position.x = -46.0

	# floor guide pads: only the next objective glows
	_fade_pad(checkout_beacon, _guide_checkout or _guide_pay, Color(1.0, 0.84, 0.26), delta)
	_fade_pad(drop_pad, _guide_checkout, Color(1.0, 0.84, 0.24), delta)
	_fade_pad(exit_beacon, _guide_exit, Color(0.26, 0.96, 0.62), delta)

	# item riding the conveyor to the scanner
	_scan_timer = maxf(0.0, _scan_timer - delta)
	_pay_flash = maxf(0.0, _pay_flash - delta * 0.8)
	if _belt_item != null and is_instance_valid(_belt_item):
		var target_z: float = BELT_END_Z if _belt_paid else BELT_SCAN_Z
		var pos: Vector3 = _belt_item.global_position
		if pos.z < target_z:
			pos.z = minf(target_z, pos.z + delta * 0.95)
			_belt_item.global_position = pos
		if not _belt_scanned and pos.z >= BELT_SCAN_Z - 0.02:
			_belt_scanned = true
			_scan_timer = 0.75
			SoundFX.play_scan()
			VfxManager.ring_pop(self, Vector3(7.15, 1.24, BELT_SCAN_Z), SCAN_GOLD, 0.5, 0.25, 1, false)
			item_scanned.emit()
	if belt_mat != null:
		belt_mat.set_shader_parameter("scroll_speed", 0.55 if (_belt_item != null and not _belt_scanned) else 0.18)

	if scan_beam != null and is_instance_valid(scan_beam):
		var hot: float = clampf(_scan_timer / 0.75, 0.0, 1.0)
		if _reviewing:
			hot = 0.32 + 0.18 * sin(_review_age * 9.0)
		var sweep: float = sin(_time * (26.0 if hot > 0.0 else 2.2)) * 0.19
		scan_beam.position.z = BELT_SCAN_Z + sweep
		scan_beam.scale = Vector3(1.0, 1.0 + hot * 2.0, 1.0 + hot * 1.5)
		var tint := _scanner_color()
		(scan_beam.material_override as StandardMaterial3D).albedo_color = tint
		if scan_light != null:
			scan_light.light_color = tint
			scan_light.light_energy = 0.25 + hot * 3.2 + _reject_flash * 1.8
	if lane_lamp_mat != null:
		var lamp_col := _scanner_color()
		var le: float = 1.2 + sin(_time * 2.0) * 0.15
		if _guide_pay:
			le = 1.6 + sin(_time * 9.0) * 0.8
		if _belt_paid:
			le = 1.6 + _pay_flash * 2.5
		elif _reject_flash > 0.0:
			le = 1.2 + _reject_flash * (0.7 + 0.6 * cos(_reject_flash * 16.0))
		lane_lamp_mat.albedo_color = Color(lamp_col.r * le, lamp_col.g * le, lamp_col.b * le, 1.0)
		if lane_light != null:
			lane_light.light_color = lamp_col
			lane_light.light_energy = 0.5 * le

	if _sonar_mat == null:
		return
	if _stomp_time < 2.6:
		_stomp_time += delta
		for staff in staff_npcs:
			if staff.is_clerk or _heard_staff.has(staff):
				continue
			var pos: Vector3 = staff.global_position
			if Vector2(pos.x, pos.z).distance_to(_stomp_origin) <= minf(8.0, _stomp_time * 6.4):
				_heard_staff.append(staff)
				spawn_vibration_ripple(pos, Color(1.0, 0.06, 0.1), 2.6, 1.2)
				add_footprint(pos, staff.rotation.y, Color(1.0, 0.06, 0.1), true, 3.5)

	# advance sonar ripples + footprints
	for i in range(_pulses.size()):
		var age: float = float(_pulses[i]["age"])
		if age >= 0.0:
			age += delta
			_pulses[i]["age"] = -1.0 if age >= float(_pulses[i]["dur"]) else age
	for i in range(_prints.size()):
		var fage: float = float(_prints[i]["age"])
		if fage >= 0.0:
			fage += delta
			_prints[i]["age"] = -1.0 if fage >= float(_prints[i]["dur"]) else fage


func _scanner_color() -> Color:
	if _belt_paid or _pay_flash > 0.0:
		return SCAN_PASS
	return SCAN_GOLD.lerp(SCAN_RETRY, smoothstep(0.0, 0.3, _reject_flash))


func _animate_signals() -> void:
	for i in exit_arrows.size():
		var pulse := .58 + .42 * sin(_time*6.5 - (i%3)*1.55)
		exit_arrows[i].albedo_color = Color("20776d").lerp(Color("c3ff90"),pulse*_door_t)
	# Delay the verdict indefinitely if the host is late. Animation never
	# consults a product property or authorizes moving the item off the plate.
	var phase: float = _review_age / CrewRelay.REVIEW_SECONDS
	var reach := smoothstep(0.0, 0.16, phase) * (1.0 - smoothstep(0.80, 1.0, phase))
	var tint := _scanner_color()
	for i in lane_arrows.size():
		var pulse := .5 + .5 * sin(_time * 7.2 - i * 1.27)
		var level := pulse if _guide_checkout or _guide_pay else 0.17
		if _reviewing:
			level = 0.25 + 0.75 * smoothstep(i, i + 0.8, phase * lane_arrows.size())
		elif _belt_paid or _pay_flash > 0.0 or _reject_flash > 0.0:
			level = 1.0 if _reject_flash <= 0.0 else smoothstep(0.0, 0.3, _reject_flash)
		lane_arrows[i].albedo_color = Color("695677").lerp(tint, level)
	if is_instance_valid(clerk_npc):
		clerk_npc.set_review_pose(reach, _reject_flash, _belt_item != null and not _belt_paid)
	if is_instance_valid(review_ring):
		review_ring.visible = _reviewing
		review_ring.position.y = 1.215 + 0.48 * (0.5 - 0.5 * cos(phase * TAU * 2.0))
	if is_instance_valid(robot_display):
		robot_display.visible = (_belt_item != null and not _belt_paid and _pay_flash <= 0.0) or _reject_flash > 0.0
		robot_error.visible = _reject_flash > 0.0
		for i in robot_dots.size():
			var dot := robot_dots[i]
			dot.visible = _reject_flash <= 0.0
			var wave := _time * (10.0 if _reviewing else 5.0) - i * 1.45
			dot.position.y = 0.36 + 0.017 * sin(wave)
			dot.scale.y = 1.0 + 0.35 * cos(wave)
	if is_instance_valid(scan_robot):
		var shake := _reject_flash * sin((1.0 - _reject_flash) * TAU * 3.0)
		scan_robot.position.y = 1.13 + absf(sin((1.0 - _pay_flash) * TAU * 1.5)) * _pay_flash * 0.22
		scan_robot.position.z = BELT_SCAN_Z + shake * 0.064
		scan_robot.rotation.x = reach * (0.23 + 0.10 * sin(phase * TAU * 2.0)) + _scan_timer * 0.17
		scan_robot.rotation.z = sin(_time * 2.0) * 0.048 + shake * 0.17 + sin(_pay_flash * TAU * 2.0) * _pay_flash * 0.22
		scan_robot.rotation.y = -PI * 0.5 + lerpf(0.10 * sin(_time * 1.8), 0.0, reach)


func _fade_pad(pad: MeshInstance3D, on: bool, col: Color, delta: float) -> void:
	if pad == null or not is_instance_valid(pad):
		return
	var m := pad.material_override as StandardMaterial3D
	if m == null:
		return
	var target: float = (0.30 + 0.16 * sin(_time * 4.5)) if on else 0.0
	m.albedo_color = Color(col.r, col.g, col.b, lerpf(m.albedo_color.a, target, minf(1.0, delta * 6.0)))
	pad.visible = m.albedo_color.a > 0.01


func highlight(item: Node3D) -> void:
	# Pickup/return can clear the pack itself between two selection ticks.
	if item != _focused_pack:
		if is_instance_valid(_focused_pack):
			_focused_pack.set_highlighted(false)
		_focused_pack = item
	if item != null:
		item.set_highlighted(true)


func plate_at(pos: Vector3) -> int:
	if hall != null:
		return -1
	for bay in _plate_patterns.size():
		if Stock.on_plate(pos,bay):
			return bay
	return -1


func plate_center(bay: int) -> Vector3:
	return Stock.plate_center(bay)


func pattern_for_bay(bay: int) -> int:
	return _plate_patterns[bay] if bay >= 0 and bay < _plate_patterns.size() else -1


func stand_for(item: Node3D) -> Vector3:
	return Stock.stand(item.bay_id,item.column_idx)


func _spawn_mystery_items(preset_seed: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if preset_seed >= 0:
		rng.seed = preset_seed
	else:
		rng.randomize()
	var plan := Stock.rehearsal(rng) if location == -1 else Stock.roll(rng)
	_plate_patterns = plan.patterns
	recipe_lists = plan.lists
	var order := {}
	for index in plan.items.size():
		var product: Dictionary = plan.items[index]
		var pack: Dictionary = CATALOG[product.sku]
		var bay := floori(index/12.)
		var zone: String = Stock.ZONES[floori(bay/2.)]
		var row := floori(index/4.)%3
		var column: int = index%4

		var spec := {
			"id":"slot_%02d" % index, "name":pack.name, "is_target":product.kind==Stock.Kind.TARGET,
			"trap_kind":Stock.KINDS[product.kind],"sku":product.sku,
			"print_run":product.print_run,"recipe":Stock.recipe(product.print_run),"shape_key":pack.shape,
			"temp_key":"warm" if product.feel & 1 else "cold",
			"texture_key":"smooth" if product.feel & 2 else "stiff",
			"weight_key":"heavy" if product.feel & 4 else "light",
			"height_tier":Stock.TIERS[row], "zone_key":zone, "zone_label":ZONE_SLOTS[zone].zone_label,
			"bay_id":bay, "pattern_id":_plate_patterns[bay], "row_idx":row, "column_idx":column,
		}
		if spec.is_target:
			order = spec.duplicate()
		_spawn_one_item(spec,Stock.slot(bay,row,column))
	order.recipes = []
	for sheet in recipe_lists:
		for run in sheet:
			order.recipes.append(Stock.recipe(run))
	return order


func _spawn_one_item(spec: Dictionary, pos: Vector3) -> void:
	var item := ShopItemScript.new()
	item.position = pos
	add_child(item)
	item.setup_from_dict(spec,_stock_meshes)
	shop_items.append(item)


func _spawn_npcs() -> void:
	var clerk := GuardNPCScript.new()
	add_child(clerk)
	clerk.setup("계산대 직원", true, [Vector3(8.7, 0.0, 5.4)], "clerk")
	clerk.rotation_degrees.y = 90.0
	clerk.footstep_vibration.connect(_on_npc_footstep)
	clerk_npc = clerk
	staff_npcs.append(clerk)
	if location == -1:
		return

	var staff_a := GuardNPCScript.new()
	add_child(staff_a)
	staff_a.setup(
		"마트 직원 A", false,
		[Vector3(-2.9, 0.0, -7.8), Vector3(-2.9, 0.0, 1.8), Vector3(2.9, 0.0, 1.8), Vector3(2.9, 0.0, -7.8)],
		"citrus"
	)
	staff_a.footstep_vibration.connect(_on_npc_footstep)
	staff_npcs.append(staff_a)

	var staff_b := GuardNPCScript.new()
	add_child(staff_b)
	staff_b.setup(
		"마트 직원 B", false,
		[Vector3(-6.8, 0.0, 5.0), Vector3(2.6, 0.0, 5.0), Vector3(2.6, 0.0, 9.0), Vector3(-6.8, 0.0, 9.0)],
		"berry"
	)
	staff_b.footstep_vibration.connect(_on_npc_footstep)
	staff_npcs.append(staff_b)

	# Share the shelving footprints used by the sonar. At eye level the
	# three tall aisles occlude staff sight, the waist-high till does not.
	for i in range(3):
		var o: Vector4 = SONAR_OBSTACLES[i]
		var obstacle := AABB(Vector3(o.x - o.z, 0.0, o.y - o.w), Vector3(o.z * 2.0, 2.1, o.w * 2.0))
		for staff in staff_npcs:
			staff.sight_blockers.append(obstacle)


func _on_npc_footstep(world_pos: Vector3, is_clerk_npc: bool, yaw: float, side: float) -> void:
	if _sonar_mat == null:
		return
	if is_clerk_npc:
		spawn_vibration_ripple(world_pos, Color(1.0, 0.70, 0.24), 1.6, 1.3)
	else:
		spawn_vibration_ripple(world_pos, Color(1.0, 0.26, 0.22), 3.4, 1.5)
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		add_footprint(world_pos + right * side * 0.16, yaw, Color(1.0, 0.30, 0.24), true, 6.0)
