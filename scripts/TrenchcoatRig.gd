extends CharacterBody3D

## Stylized Toon 1st-Person 3-Alien Trenchcoat Rig (Visual & VFX Overhaul):
## - [1] HEAD: Clean open sunlit view + screen-space Sobel ink outline + subtle fedora brim + camera juice!
## - [2] TORSO: Gloved hands, tactile frost/steam and a mystery cloud on layer 4.
## - [3] LEGS: Interior boots only. Vibrations are read from the HUD receiver.

signal action_grab_or_pay_requested(grab_world_pos: Vector3, height_stance: String)
signal action_place_requested(place_world_pos: Vector3, height_stance: String)
signal face_glitch_fixed(glitch_kind: String)
signal bump_vibration(world_pos: Vector3)
signal footstep_vibration(world_pos: Vector3, loud: bool, yaw: float, side: float)
signal face_glitch_started(glitch_kind: String)

const MOVE_SPEED: float = 4.35
const SIDESTEP_SPEED := 1.6
const SPRINT_MULT: float = 1.42
const TURN_SPEED: float = 2.35
const Style = preload("res://scripts/CoatStyle.gd")

var load_sway := 0.0
var reduce_motion := false
var _wearables: Array[ShaderMaterial] = []
var _felt: ShaderMaterial
var _band: ShaderMaterial
var _fabric: ShaderMaterial
var _thread: ShaderMaterial

var active: bool = false
var input_blocked: bool = false
var round_id: int = 0

# HEAD facial expression glitch levels (displayed cleanly in the comic HUD mirror!)
var mustache_glitch: float = 0.0
var eye_glitch: float = 0.0
var mouth_glitch: float = 0.0

var height_offset: float = 0.0
var height_stance: String = "mid"

var arm_reach: float = 0.0
var arms_tucked: bool = false
var held_item_spec: Dictionary = {}

var head_yaw_offset: float = 0.0
var head_pitch: float = -0.05
var active_role_view: int = 0
var look_speed := 1.
var invert_y := false

var _tactile_mode: String = "none"
var _nervous_level: float = 0.0
var _staff_watching: bool = false
var _step_accum: float = 0.0
var _bump_cd: float = 0.0
var _glitch_trigger_cd: float = 2.8
var _time: float = 0.0

# Camera Juice (FOV kick + micro screen shake)
var _fov_kick: float = 0.0
var dev_force_stance: int = 0
var dev_force_move: Vector2 = Vector2.ZERO
var _shake_amount: float = 0.0
var _hit_hold := 0.
var _rebound_time := 0.
var _impact_weight := 0.
var _recoil := Vector2.ZERO
var _impact_side := 0.
const REBOUND := .24

# Networked role input buffers (on Host)
var _net_legs_move: Vector2 = Vector2.ZERO
var _net_legs_side := 0
var _net_legs_sprint: bool = false
var _net_legs_stance: int = 0
var _net_arms_tucked: bool = false
var _net_head_yaw: float = 0.0
var _net_legs_timeout: float = 0.0
var _net_arms_timeout: float = 0.0
var _solo_stance: int = 0
var _arms_pitch: float = -0.06

const MeshKit = preload("res://scripts/MeshKit.gd")

const HAND_REST := Vector3(0.338, -0.259, -0.585)
const HAND_SENSE := Vector3(0.301, -0.247, -0.617)
const HAND_HOLD := Vector3(0.279, -0.255, -0.615)
const HAND_TUCK := Vector3(0.36, -0.94, -0.28)
const CLOUD_OFFSET := Vector3(0.0, 0.035, -0.235)
const BRIM_REST := Vector3(0.0, 0.47, -0.16)
const LEGS_CAM_POS := Vector3(0.0, 1.80, 0.30)
const LEGS_CAM_PITCH: float = -22.0

var _walk_phase: float = 0.0
var _prev_yaw: float = 0.0
var _yaw_lag: float = 0.0
var _stance_target: float = 0.0
var _weight_dip: float = 0.0
var _lens_tension: float = 0.0
var _lens_cold: float = 0.0
var _lens_heat: float = 0.0
var _lens_flash: float = 0.0
var _lens_flash_col: Color = Color.WHITE
var _hand_pos: Array = []
var _hand_vel: Array = []
var _palms: Array[MeshInstance3D] = []
var _grip: float = 0.0
var _scan_target: Vector3 = Vector3.ZERO
var _scan_target_valid: bool = false
var choosing := false
var ground
var _shelf_pitch := 0.
var _scan_ring_power: float = 0.0
var _mst_spring: Vector2 = Vector2.ZERO
var _eye_spring: Vector2 = Vector2.ZERO
var _mouth_spring: Vector2 = Vector2.ZERO
var _step_side: float = 1.0
var _client_prev_pos: Vector3 = Vector3.ZERO
var _client_prev_glitch: Vector3 = Vector3.ZERO
var _half_step: bool = false

var _shins: Array[Node3D] = []
var _stride_phase := 0.0
var _client_stride := Vector2.ZERO
var _stomp_side := -1.0
var _stomp_time := 1.0
var _stance_streaks: GPUParticles3D
var _scan_ring: MeshInstance3D
var _brim: Node3D
var _collar: Array = []
var _mustache: Node3D
var _eyes: Array = []
var _pupils: Array = []
var _mouth: Node3D

# Visual nodes
var _body_pivot: Node3D
var _coat_mesh: Node3D
const EXTERIOR_LAYER := 32
const BOOT_LAYER := 64
var _disguise: Node3D
var _outside := {}
var _head_pivot: Node3D
var _arms_view_pivot: Node3D
var _left_arm_pivot: Node3D
var _right_arm_pivot: Node3D
var _held_item_holder: Node3D
var _left_foot: Node3D
var _right_foot: Node3D
var _grab_point: Marker3D

# 3 True 1st-Person Cameras
var cam_head: Camera3D
var cam_arms: Camera3D
var cam_legs: Camera3D
var _review_cam: Camera3D
var _previous_view: Transform3D
var _previous_fov: float


func _ready() -> void:
	_build_collision()
	_build_visuals()
	_build_cameras()
	set_style(Style.selected())
	set_reduce_motion(GameProfile.setting("reduce_motion",false))
	load_look_options()
	set_role_camera(0)


func set_style(index: int) -> void:
	Style.dress_trio(_disguise,index)
	var custom := index != 0
	_felt.set_shader_parameter("pigment",Style.HEM[index] if custom else Color("763139"))
	_band.set_shader_parameter("pigment",Style.BELT[index] if custom else Color("3a1e30"))
	_fabric.set_shader_parameter("pigment",Style.CLOTH[index] if custom else Color("df773c"))
	_thread.set_shader_parameter("pigment",Style.ACCENT[index] if custom else Color("ffda76"))
	for paint in _wearables:
		paint.set_shader_parameter("dress_up",custom)
		paint.set_shader_parameter("cloth",Style.CLOTH[index])
		paint.set_shader_parameter("lapel",Style.ACCENT[index])
		paint.set_shader_parameter("trim",Style.HEM[index])


func set_reduce_motion(enabled: bool) -> void:
	reduce_motion = enabled
	if enabled:
		_clear_impact()
		_shake_amount = 0.0
		_fov_kick = 0.0
		_yaw_lag = 0.0


func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 2.12
	col.shape = cap
	col.position = Vector3(0.0, 1.06, 0.0)
	add_child(col)


func _part(mesh: Mesh, pos: Vector3, mat: Material, parent: Node3D, layer: int = 1, rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = sc
	mi.layers = layer
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_visuals() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)
	_coat_mesh = Node3D.new()
	_body_pivot.add_child(_coat_mesh)

	# The same sealed outfit is seen from the shop floor and in the mirror.
	# Keep its exterior out of the three private first-person lenses.
	_disguise = VisualAssets.instantiate_glb("res://assets/models/disguise.glb")
	_coat_mesh.add_child(_disguise)
	_disguise.rotation.y = PI
	_disguise.scale = Vector3.ONE * .765
	VisualAssets.cartoon_cast(_disguise)
	for part in _disguise.find_children("*","MeshInstance3D",true,false):
		part.layers = EXTERIOR_LAYER
	for joint in ["Captain","BootL","BootR","Wave","Carry","Coat"]:
		_outside[joint] = _disguise.find_child(joint,true,false)

	_arms_view_pivot = Node3D.new()
	_arms_view_pivot.position = Vector3(0.0, 1.32, -0.25)
	_coat_mesh.add_child(_arms_view_pivot)

	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 2.12, 0.0)
	_coat_mesh.add_child(_head_pivot)


func _build_feet() -> void:
	# Keep the view model in front of sonar pulses, including on a stair-high reach.
	# The shoe pivots about its heel and the lower leg hinges at its own ankle.
	var legs := Node3D.new()
	legs.name = "OrbitRunners"
	legs.scale = Vector3.ONE * .21
	cam_legs.add_child(legs)
	var paint := VisualAssets.cartoon_paint(Color.WHITE,true)
	_wearables.append(paint)
	var ink := StandardMaterial3D.new()
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("231330")
	ink.grow = true
	ink.grow_amount = .005
	paint.next_pass = ink
	for i in 2:
		var pivot := Node3D.new()
		legs.add_child(pivot)
		if i == 0:
			_left_foot = pivot
		else:
			_right_foot = pivot
		var runner := VisualAssets.instantiate_glb("res://assets/models/orbit_sneaker.glb")
		var shin: Node3D
		if runner:
			pivot.add_child(runner)
			runner.scale.x = -1.0 if i == 0 else 1.0
			for part in runner.find_children("*","MeshInstance3D",true,false):
				var mesh := part as MeshInstance3D
				mesh.layers = BOOT_LAYER
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mesh.material_override = paint
				if mesh.name.begins_with("MintShin"):
					shin = mesh
					shin.scale.y *= .82
		else:
			_part(MeshKit.rounded_box(Vector3(.29,.15,.47),.07,4),Vector3(0,.08,-.12),VisualAssets.cartoon_paint(Color("ffb32c")),pivot,BOOT_LAYER)
		_shins.append(shin)
	_stance_streaks = VfxManager.make_stance_streaks(_coat_mesh)
	_stance_streaks.layers = BOOT_LAYER


func stomp() -> void:
	_stomp_side = -_stomp_side
	_stomp_time = 0.0


func _animate_steps(delta: float, speed: float, stance: float) -> void:
	var signed_speed := -velocity.dot(global_basis.z)
	var side_speed := velocity.dot(global_basis.x)
	if not NetworkManager.is_host_or_solo():
		signed_speed = _client_stride.y
		side_speed = _client_stride.x
		speed = minf(_client_stride.length(), MOVE_SPEED*SPRINT_MULT)
	var run := clampf((speed/MOVE_SPEED - 1.0)/(SPRINT_MULT - 1.0),0.,1.)
	var turn := clampf(_yaw_lag/TURN_SPEED,-1.,1.)
	var forward := clampf(signed_speed/MOVE_SPEED,-1.,1.)
	var lateral := clampf(side_speed/SIDESTEP_SPEED,-1.,1.)
	var crouch := maxf(0.,-stance)
	var reach := maxf(0.,stance)
	var gait := clampf(maxf(speed/MOVE_SPEED, absf(lateral)*.68),0.,1.)
	var amplitude := minf(1.,gait + absf(turn)*.38)
	_stride_phase += delta * (gait*9.6 + run*3.9 + absf(turn)*3.8)
	_stomp_time = minf(1., _stomp_time + delta)
	var stamp := sin(PI*clampf(_stomp_time/.16,0.,1.))
	var elapsed := maxf(0.,_stomp_time-.16)
	var impact := sin(elapsed*37.)*exp(-elapsed*12.)
	var settle := sin(_time*2.55)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var foot := _left_foot if i == 0 else _right_foot
		var phase := _stride_phase + PI*i
		var lift := maxf(0.,sin(phase))*amplitude
		var stride := cos(phase)*(forward + turn*side*.38)
		var shuffle := lateral*(.023 - .075*cos(phase))
		var stomp_lift := stamp if _stomp_side == side else 0.
		var shoe: Node3D = _outside.BootL if i == 0 else _outside.BootR
		shoe.position.y = .145 + lift*.102 + stomp_lift*.14
		shoe.position.z = .063 - stride*.126
		shoe.rotation.x = lift*.18
		var width := .632 + crouch*.060 - reach*.048 + lift*.02
		foot.position = Vector3(
			side*width + turn*.026 + settle*.008 + shuffle,
			-.616 + lift*(.080 + run*.046) + stomp_lift*.138 - impact*.039 + reach*.078 - crouch*.043,
			-1.00 + side*.016 + stride*(.107 + run*.037) + reach*.032 - crouch*.042)
		foot.rotation_degrees = Vector3(
			37. + 6.*crouch - 12.*reach - lift*(8.+run*5.) + 5.*stride + 9.*stomp_lift - impact*5.,
			-side*(48. + crouch*9. - reach*4. + lift*4.) + turn*9. - lateral*lift*8.,
			side*(settle*1.4 + lift*4. + crouch*4. + stomp_lift*8.) - shuffle*48.)
		if _shins[i]:
			_shins[i].rotation_degrees = Vector3(70. - crouch*3. + reach*16. + lift*13. - stride*8. + impact*9.,18.,-side*turn*6.)


func _build_hands() -> void:
	# Keep the view model inside the player's collision radius, so the counter
	# cannot cut through the wrists. The grab point stays in world units.
	var foreground := Node3D.new()
	foreground.scale = Vector3.ONE * 0.19
	cam_arms.add_child(foreground)
	var paint := VisualAssets.cartoon_paint(Color.WHITE, true)
	var sleeve := VisualAssets.cartoon_paint(Color.WHITE, true)
	_wearables.append(sleeve)
	for arm_idx in range(2):
		var is_right: bool = (arm_idx == 1)
		var apivot := Node3D.new()
		apivot.position = HAND_REST * Vector3(1.0 if is_right else -1.0, 1.0, 1.0)
		foreground.add_child(apivot)
		if is_right:
			_right_arm_pivot = apivot
		else:
			_left_arm_pivot = apivot
		var hand_glb: Node3D = VisualAssets.instantiate_glb("res://assets/models/picker_hand.glb")
		if hand_glb != null:
			hand_glb.scale.x = 1.0 if is_right else -1.0
			apivot.add_child(hand_glb)
			for part in hand_glb.find_children("*", "MeshInstance3D", true, false):
				var mesh := part as MeshInstance3D
				mesh.layers = 4
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mesh.material_override = sleeve if mesh.name.begins_with("TrenchSleeve") else paint
				if mesh.find_blend_shape_by_name("Grip") == 0:
					mesh.set_blend_shape_value(0, 0.0)
					_palms.append(mesh)
		else:
			_part(MeshKit.sphere(0.10, 12), Vector3(0.0, 0.0, -0.2), VisualAssets.toon(Color(0.4, 0.9, 0.6), 0.4), apivot, 4)
	_hand_pos = [_left_arm_pivot.position, _right_arm_pivot.position]
	_hand_vel = [Vector3.ZERO, Vector3.ZERO]

	_held_item_holder = Node3D.new()
	_held_item_holder.position = HAND_HOLD * Vector3(0, 1, 1) + CLOUD_OFFSET
	foreground.add_child(_held_item_holder)

	_grab_point = Marker3D.new()
	_grab_point.position = Vector3(0.0, 0.0, -1.25)
	_arms_view_pivot.add_child(_grab_point)

	_scan_ring = VfxManager.make_scan_ring(self)
	_scan_ring.top_level = true
	_scan_ring.visible = false


func _build_cameras() -> void:
	cam_head = Camera3D.new()
	cam_head.fov = 76.0
	cam_head.near = 0.06
	cam_head.cull_mask = 1 | 8 | 16
	cam_head.position = Vector3(0.0, 0.04, -0.12)
	_head_pivot.add_child(cam_head)
	VisualAssets.attach_outline_postprocess(cam_head, 8)
	_build_disguise()

	# TORSO camera: layer 1 (mart) + layer 4 (cold frost / warm steam tactile sense)
	cam_arms = Camera3D.new()
	cam_arms.fov = 72.0
	cam_arms.near = 0.05
	cam_arms.far = 70.0
	cam_arms.cull_mask = 5
	cam_arms.position = Vector3(0.0, 0.11, 0.03)
	_arms_view_pivot.add_child(cam_arms)
	VisualAssets.attach_outline_postprocess(cam_arms, 4)
	var lens := cam_arms.get_meta("lens") as ShaderMaterial
	lens.set_shader_parameter("tactile_view", true)
	_build_hands()

	# No shop geometry, acoustic floor model, signs or staff. Only the two boots.
	cam_legs = Camera3D.new()
	cam_legs.fov = 74.0
	cam_legs.far = 60.0
	cam_legs.cull_mask = BOOT_LAYER
	cam_legs.position = LEGS_CAM_POS
	cam_legs.rotation_degrees = Vector3(LEGS_CAM_PITCH, 0.0, 0.0)

	var dark_env := Environment.new()
	dark_env.background_mode = Environment.BG_COLOR
	dark_env.background_color = Color("120e24")
	dark_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	dark_env.ambient_light_color = Color(0.0, 0.0, 0.0)
	dark_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	dark_env.glow_enabled = false
	cam_legs.environment = dark_env
	_coat_mesh.add_child(cam_legs)
	_build_feet()


func _build_disguise() -> void:
	# Everything HEAD can see of its own costume, parented to the camera so it frames the view:
	# fedora brim, coat collar, and the three disguise parts that slip into view when they glitch.
	var felt := VisualAssets.cartoon_paint(Color("763139"))
	var band := VisualAssets.cartoon_paint(Color("3a1e30"))
	var fabric := VisualAssets.cartoon_paint(Color("df773c"))
	var thread := VisualAssets.cartoon_paint(Color("ffda76"))
	_felt = felt
	_band = band
	_fabric = fabric
	_thread = thread

	_brim = Node3D.new()
	_brim.position = BRIM_REST
	cam_head.add_child(_brim)
	_part(MeshKit.cyl(0.56, 0.03, 28), Vector3.ZERO, felt, _brim, 8, Vector3(7.0, 0.0, 0.0))
	_part(MeshKit.cyl(0.30, 0.10, 20), Vector3(0.0, 0.05, 0.10), band, _brim, 8, Vector3(7.0, 0.0, 0.0))

	for sx in [-1.0, 1.0]:
		var flap := Node3D.new()
		flap.rotation_degrees = Vector3(-10.0, sx * 20.0, sx * 34.0)
		cam_head.add_child(flap)
		_part(MeshKit.rounded_box(Vector3(0.36, 0.26, 0.04), 0.02, 2), Vector3.ZERO, fabric, flap, 8)
		_part(MeshKit.rounded_box(Vector3(0.36, 0.03, 0.05), 0.014, 2), Vector3(0.0, 0.125, 0.0), felt, flap, 8)
		for i in 9:
			_part(MeshKit.rounded_box(Vector3(.024,.009,.006),.002,1), Vector3((i-4)*.038,.087,.021), thread, flap, 8)
		_collar.append(flap)

	# fake nose + moustache (rests just below the frame)
	var hair := VisualAssets.cartoon_paint(Color("39203c"))
	var nose := VisualAssets.cartoon_paint(Color("ffa12b"))
	_mustache = Node3D.new()
	_mustache.scale = Vector3.ONE * 0.5
	cam_head.add_child(_mustache)
	_part(MeshKit.sphere(0.06, 12), Vector3(0.0, 0.075, 0.0), nose, _mustache, 8, Vector3.ZERO, Vector3(0.9, 1.0, 0.9))
	for sx2 in [-1.0, 1.0]:
		_part(MeshKit.sphere(0.07, 12), Vector3(sx2 * 0.085, 0.0, 0.0), hair, _mustache, 8, Vector3(0.0, 0.0, sx2 * 22.0), Vector3(1.6, 0.62, 0.7))
		_part(MeshKit.sphere(0.04, 10), Vector3(sx2 * 0.20, 0.035, 0.0), hair, _mustache, 8, Vector3(0.0, 0.0, sx2 * 50.0), Vector3(1.5, 0.6, 0.7))

	# googly eye stalks (rest above the frame)
	var white: Material = VisualAssets.toon(Color(0.99, 0.99, 0.96), 0.2, {"shadow": 0.85})
	var pupil: Material = VisualAssets.toon(Color(0.12, 0.10, 0.12), 0.2)
	var stalk: Material = VisualAssets.toon(Color(0.42, 0.86, 0.52), 0.45)
	for sx3 in [-1.0, 1.0]:
		var eye := Node3D.new()
		eye.scale = Vector3.ONE * 0.62
		cam_head.add_child(eye)
		_part(MeshKit.cyl(0.020, 0.6, 8), Vector3(0.0, 0.34, 0.0), stalk, eye, 8)
		_part(MeshKit.sphere(0.085, 14), Vector3.ZERO, white, eye, 8)
		var pup: MeshInstance3D = _part(MeshKit.sphere(0.034, 10), Vector3(0.0, -0.02, 0.074), pupil, eye, 8, Vector3.ZERO, Vector3(1.0, 1.0, 0.45))
		_eyes.append(eye)
		_pupils.append(pup)

	# slipping smile sticker (rests below the frame, right side)
	_mouth = Node3D.new()
	cam_head.add_child(_mouth)
	var mq := QuadMesh.new()
	mq.size = Vector2(0.17, 0.17)
	var mm: StandardMaterial3D = VisualAssets.icon_mat("res://assets/icons/face_mouth.svg", true)
	_part(mq, Vector3(0.0, 0.0, 0.0), mm, _mouth, 8)


func set_role_camera(role_idx: int) -> void:
	active_role_view = clampi(role_idx, 0, 2)
	cam_head.current = (active_role_view == 0)
	cam_arms.current = (active_role_view == 1)
	cam_legs.current = (active_role_view == 2)


## A fixed reverse angle keeps the counter in frame even if the pilot turned
## away. Reuse the player's camera so its visibility layers stay private.
func frame_counter(plate: Vector3) -> void:
	if active_role_view == 2 or _review_cam != null:
		return
	_review_cam = cam_head if active_role_view == 0 else cam_arms
	_previous_view = _review_cam.transform
	_previous_fov = _review_cam.fov
	var eye := plate + Vector3(-1.43, 1.04 if active_role_view == 0 else .49, -1.41)
	_review_cam.look_at_from_position(eye, plate + Vector3(.40,.34,-.39),Vector3.UP)
	_review_cam.fov = 54.


func end_counter_shot() -> void:
	if _review_cam:
		_review_cam.transform = _previous_view
		_review_cam.fov = _previous_fov
		_review_cam = null


func _clear_impact() -> void:
	_hit_hold = 0.
	_rebound_time = 0.
	_impact_weight = 0.
	_recoil = Vector2.ZERO


# Pause just the animated pose, never an input frame, a physics sweep or a peer.
# A spill during a wall hit replaces the impulse instead of adding extra stalls.
func impact(strength: float, side := 0.) -> void:
	if reduce_motion or not active or _review_cam or strength <= _impact_weight:
		return
	_impact_weight = clampf(strength,0.,1.)
	_impact_side = clampf(side,-1.,1.)
	_hit_hold = .05 if strength >= .7 else 1./60.
	_rebound_time = REBOUND
	_recoil = Vector2.ZERO
	_shake_amount = maxf(_shake_amount,.049*_impact_weight)
	punch_fov(-2.8*_impact_weight)


func _present_pose(delta: float) -> void:
	if _hit_hold > .00001:
		_hit_hold = maxf(0.,_hit_hold-delta)
		return
	_time += delta
	if _rebound_time > 0.:
		_rebound_time = maxf(0.,_rebound_time-delta)
		var t := 1. - _rebound_time/REBOUND
		var spring := sin(t*TAU) * (1.-t) * (1.-t)
		_recoil = Vector2(.069,.055*_impact_side) * spring * _impact_weight
		_impact_weight *= exp(-delta*3.)
		if _rebound_time <= 0.:
			_clear_impact()
	_animate_rig(delta)
	_fov_kick = lerpf(_fov_kick, 0.0, minf(1.0, delta * 9.0))
	_shake_amount = maxf(0.0, _shake_amount - delta * 0.42)


func punch_fov(delta_fov: float) -> void:
	if reduce_motion:
		return
	_fov_kick = clampf(_fov_kick + delta_fov, -6.0, 8.0)


func trigger_shake(amount: float) -> void:
	if reduce_motion:
		return
	_shake_amount = minf(0.12, _shake_amount + amount)


func set_tactile_feedback(mode: String) -> void:
	_tactile_mode = mode


func set_held_item_visual(spec: Dictionary) -> void:
	held_item_spec = {} if spec.is_empty() else {"weight_key": spec.get("weight_key", "light")}
	if _held_item_holder == null:
		return
	for c in _held_item_holder.get_children():
		c.queue_free()
	if spec.is_empty():
		return
	# All products share this silhouette. Size, shape and paint belong to HEAD.
	var visual := preload("res://scripts/MysteryCloud.gd").make_held()
	_held_item_holder.add_child(visual)
	# Juicy pop-in scale when grabbing into hands!
	var final_sc: Vector3 = visual.scale
	visual.scale = final_sc * 0.45
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(visual, "scale", final_sc, 0.24)


func set_nervous_and_staff_watch(suspicion_pct: float, watched_now: bool) -> void:
	_nervous_level = clampf(suspicion_pct / 100.0, 0.0, 1.0)
	_staff_watching = watched_now


func get_face_weirdness() -> float:
	var w: float = 0.0
	if mustache_glitch > 0.35:
		w += mustache_glitch * 0.45
	if eye_glitch > 0.35:
		w += eye_glitch * 0.45
	if mouth_glitch > 0.35:
		w += mouth_glitch * 0.45
	return clampf(w, 0.0, 1.0)


func is_suspicious_hands() -> bool:
	return not arms_tucked and (arm_reach > 0.25 or not held_item_spec.is_empty())


func get_grab_world_position() -> Vector3:
	return _grab_point.global_position


func reset_rig(spawn_pos: Vector3) -> void:
	end_counter_shot()
	_clear_impact()
	brace = 0
	at_register = false
	global_position = spawn_pos
	rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	mustache_glitch = 0.0
	eye_glitch = 0.0
	mouth_glitch = 0.0
	height_offset = 0.0
	height_stance = "mid"
	arm_reach = 0.0
	arms_tucked = false
	head_yaw_offset = 0.0
	head_pitch = -0.05
	_fov_kick = 0.0
	_shake_amount = 0.0
	_prev_yaw = 0.0
	_yaw_lag = 0.0
	_glitch_trigger_cd = 4.0
	_staff_watching = false
	_nervous_level = 0.0
	_scan_target_valid = false
	_shelf_pitch = 0.
	_scan_ring_power = 0.0
	_stance_target = 0.0
	_weight_dip = 0.0
	load_sway = 0.0
	_held_item_holder.rotation.z = 0.0
	_lens_tension = 0.0
	_lens_cold = 0.0
	_lens_heat = 0.0
	_lens_flash = 0.0
	_mst_spring = Vector2.ZERO
	_eye_spring = Vector2.ZERO
	_mouth_spring = Vector2.ZERO
	_step_accum = 0.0
	_stride_phase = 0.0
	_client_stride = Vector2.ZERO
	_stomp_time = 1.0
	_bump_cd = 0.0
	_client_prev_pos = spawn_pos
	_client_prev_glitch = Vector3.ZERO
	_net_legs_move = Vector2.ZERO
	_net_legs_side = 0
	_net_legs_sprint = false
	_net_legs_stance = 0
	_net_arms_tucked = false
	_net_head_yaw = 0.0
	_net_legs_timeout = 0.0
	_net_arms_timeout = 0.0
	_solo_stance = 0
	_arms_pitch = -0.06
	_head_pivot.rotation.y = 0.0
	_hand_pos = [HAND_REST * Vector3(-1.0, 1.0, 1.0), HAND_REST]
	_hand_vel = [Vector3.ZERO, Vector3.ZERO]
	_grip = 0.0
	set_held_item_visual({})
	set_tactile_feedback("none")
	_animate_rig(0.0)


func load_look_options() -> void:
	look_speed = clampf(GameProfile.setting("look_speed",1.),.25,2.)
	invert_y = GameProfile.setting("invert_y",false)


func _unhandled_input(event: InputEvent) -> void:
	if active and not input_blocked and event is InputEventMouseMotion:
		var dragging_head: bool = Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if dragging_head and NetworkManager.is_viewing_role(NetworkManager.Role.HEAD):
			var drag: Vector2 = event.relative * look_speed
			head_yaw_offset = clampf(head_yaw_offset - drag.x * 0.0038, -1.35, 1.35)
			head_pitch = clampf(head_pitch - drag.y * (-.0032 if invert_y else .0032), -0.78, 0.52)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_bump_cd = maxf(0.0, _bump_cd - delta)

	var local_move := Vector2.ZERO
	var local_side := 0
	var local_sprint: bool = false
	var local_stance: int = 0
	var owns_legs := NetworkManager.can_control_role(NetworkManager.Role.LEGS)
	var owns_arms := NetworkManager.can_control_role(NetworkManager.Role.ARMS)
	var owns_head := NetworkManager.can_control_role(NetworkManager.Role.HEAD)
	if owns_legs and not input_blocked and not choosing:
		if Input.is_key_pressed(KEY_W):
			local_move.y += 1.0
		if Input.is_key_pressed(KEY_S):
			local_move.y -= 1.0
		if Input.is_key_pressed(KEY_A):
			local_move.x -= 1.0
		if Input.is_key_pressed(KEY_D):
			local_move.x += 1.0
		# Solo shared movement must leave Q/E available to HEAD's expression controls.
		if NetworkManager.is_viewing_role(NetworkManager.Role.LEGS):
			local_sprint = Input.is_key_pressed(KEY_SHIFT)
			local_side = int(Input.is_key_pressed(KEY_E)) - int(Input.is_key_pressed(KEY_Q))
	# Opening the vote strip consumes turns, but must preserve a held row key.
	if owns_legs and not input_blocked:
		if Input.is_key_pressed(KEY_SPACE):
			local_stance = 1
		elif Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL):
			local_stance = -1

	if NetworkManager.is_solo:
		# In strict mode keep the last posture while switching to the torso to
		# pick up a high or low item. Releasing the key restores neutral.
		if owns_legs:
			_solo_stance = local_stance
		elif input_blocked or (_solo_stance > 0 and not Input.is_key_pressed(KEY_SPACE)) or (_solo_stance < 0 and not (Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_CTRL))):
			_solo_stance = 0
		local_stance = _solo_stance

	var local_tucked: bool = false
	if owns_arms and not input_blocked:
		if Input.is_key_pressed(KEY_SHIFT) and NetworkManager.is_viewing_role(NetworkManager.Role.ARMS):
			local_tucked = true

	if owns_head and not input_blocked and NetworkManager.local_role == NetworkManager.Role.HEAD:
		if Input.is_key_pressed(KEY_J):
			head_yaw_offset = clampf(head_yaw_offset + delta * 2.1, -1.35, 1.35)
		if Input.is_key_pressed(KEY_L):
			head_yaw_offset = clampf(head_yaw_offset - delta * 2.1, -1.35, 1.35)

	if NetworkManager.is_host_or_solo():
		_net_legs_timeout -= delta
		_net_arms_timeout -= delta
		if not NetworkManager.is_solo:
			if not owns_legs and _net_legs_timeout > 0.0:
				local_move = _net_legs_move
				local_side = _net_legs_side
				local_sprint = _net_legs_sprint
				local_stance = _net_legs_stance
			if not owns_arms and _net_arms_timeout > 0.0:
				local_tucked = _net_arms_tucked
			if not owns_head:
				head_yaw_offset = _net_head_yaw

		if dev_force_stance != 0:
			local_stance = dev_force_stance
		if dev_force_move != Vector2.ZERO:
			local_move = dev_force_move
		_simulate_host(local_move, local_sprint, local_stance, local_tucked, delta, local_side)
		if not NetworkManager.is_solo and multiplayer.multiplayer_peer != null:
			_rpc_sync_state.rpc(
				round_id, global_position, rotation.y, mustache_glitch, eye_glitch, mouth_glitch,
				height_offset, _stance_target, arm_reach, arms_tucked, head_yaw_offset
			)

	else:
		if owns_legs:
			_rpc_send_legs_input.rpc_id(1, round_id, local_move, local_sprint, local_stance, local_side)
		elif owns_arms:
			_rpc_send_arms_input.rpc_id(1, round_id, local_tucked)
		elif owns_head:
			_rpc_send_head_yaw.rpc_id(1, round_id, head_yaw_offset)
		_client_side_cues()

	_present_pose(delta)


func _client_side_cues() -> void:
	var moved: float = (global_position - _client_prev_pos).length()
	# Measure signed forward and lateral strides from the host's position snapshots.
	var motion := global_position - _client_prev_pos if moved < 1.0 else Vector3.ZERO
	var stride := Vector2(global_basis.x.dot(motion),-global_basis.z.dot(motion))
	var tick := get_physics_process_delta_time()
	_client_stride = _client_stride.lerp(stride/tick,1.-exp(-tick*8.))
	_client_prev_pos = global_position
	if moved > 0.003 and moved < 1.0:
		velocity = velocity.lerp((-global_transform.basis.z) * minf(MOVE_SPEED, moved * 60.0), 0.3)
		_step_accum += moved
		if _step_accum > 0.45:
			_step_accum = 0.0
			_step_side = -_step_side
			_half_step = not _half_step
			if _half_step:
				SoundFX.play_step(_client_stride.length() > MOVE_SPEED*1.15)
			var right: Vector3 = global_transform.basis.x
			var fwd: Vector3 = -global_transform.basis.z
			footstep_vibration.emit(global_position + right * _step_side * 0.19 + fwd * 0.25, false, rotation.y, _step_side)
	else:
		velocity = velocity.lerp(Vector3.ZERO, 0.3)
	if mustache_glitch > 0.3 and _client_prev_glitch.x <= 0.3:
		face_glitch_started.emit("mustache")
	if eye_glitch > 0.3 and _client_prev_glitch.y <= 0.3:
		face_glitch_started.emit("eyes")
	if mouth_glitch > 0.3 and _client_prev_glitch.z <= 0.3:
		face_glitch_started.emit("mouth")
	_client_prev_glitch = Vector3(mustache_glitch, eye_glitch, mouth_glitch)


var briefing := false
var at_register := false
var glitch_scale := 1.0
var brace := 0


func _simulate_host(move_in: Vector2, sprint_in: bool, stance_in: int, tucked: bool, delta: float, side_in: int = 0) -> void:
	if brace != 0 and stance_in == 0:
		stance_in = brace
	arms_tucked = tucked

	var target_h: float = 0.52 if stance_in > 0 else (-0.48 if stance_in < 0 else 0.0)
	_stance_target = target_h
	height_offset = lerpf(height_offset, target_h, minf(1.0, delta * 8.0))
	if height_offset > 0.25:
		height_stance = "high"
	elif height_offset < -0.22:
		height_stance = "low"
	else:
		height_stance = "mid"

	var posture := .58 if stance_in != 0 else 1.0
	var sprint := sprint_in and stance_in == 0 and absf(move_in.y) > .15
	var max_speed := MOVE_SPEED * posture * (SPRINT_MULT if sprint else 1.0)
	var fine: bool = ground != null and ground.on_plate(global_position)
	rotation.y += (-move_in.x * TURN_SPEED) * delta * (.54 if fine else 1.)

	var forward: Vector3 = -global_transform.basis.z
	var sideways := global_basis.x * side_in * SIDESTEP_SPEED * posture * (.48 if fine else 1.)
	var desired_vel := (forward * move_in.y * max_speed + sideways).limit_length(max_speed)
	if ground != null:
		desired_vel = ground.steer(global_position,desired_vel,global_basis.x,side_in,delta)
	velocity.x = lerpf(velocity.x, desired_vel.x, minf(1.0, delta * 9.5))
	velocity.z = lerpf(velocity.z, desired_vel.z, minf(1.0, delta * 9.5))
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta

	var prev_pos: Vector3 = global_position
	move_and_slide()
	var moved_dist: float = (global_position - prev_pos).length()
	if moved_dist > 0.005:
		_step_accum += moved_dist
		if _step_accum > 0.45:
			_step_accum = 0.0
			_step_side = -_step_side
			_half_step = not _half_step
			if _half_step:
				SoundFX.play_step(sprint)
			var right: Vector3 = global_transform.basis.x
			var fwd: Vector3 = -global_transform.basis.z
			footstep_vibration.emit(global_position + right * _step_side * 0.19 + fwd * 0.25, sprint, rotation.y, _step_side)

	if is_on_wall() and _bump_cd <= 0.0 and (absf(move_in.y) > 0.15 or side_in != 0):
		for i in range(get_slide_collision_count()):
			var col_info := get_slide_collision(i)
			if absf(col_info.get_normal().y) < 0.5:
				_bump_cd = 0.45
				_rpc_bump(round_id, col_info.get_position())
				if not NetworkManager.is_solo:
					_rpc_bump.rpc(round_id, col_info.get_position())
				break

	var rate_mult: float = (1.18 if _staff_watching else .64) * glitch_scale
	if briefing or at_register:
		rate_mult = 0.
	_glitch_trigger_cd -= delta * rate_mult
	if _glitch_trigger_cd <= 0.0:
		_glitch_trigger_cd = randf_range(3.2, 5.4)
		var pick: int = randi() % 3
		if pick == 0:
			if mustache_glitch < 0.3:
				face_glitch_started.emit("mustache")
			mustache_glitch = maxf(mustache_glitch, 0.55)
		elif pick == 1:
			if eye_glitch < 0.3:
				face_glitch_started.emit("eyes")
			eye_glitch = maxf(eye_glitch, 0.55)
		else:
			if mouth_glitch < 0.3:
				face_glitch_started.emit("mouth")
			mouth_glitch = maxf(mouth_glitch, 0.55)

	if mustache_glitch > 0.05:
		mustache_glitch = minf(1.0, mustache_glitch + delta * 0.10 * rate_mult)
	if eye_glitch > 0.05:
		eye_glitch = minf(1.0, eye_glitch + delta * 0.10 * rate_mult)
	if mouth_glitch > 0.05:
		mouth_glitch = minf(1.0, mouth_glitch + delta * 0.10 * rate_mult)

	arm_reach = maxf(0.0, arm_reach - delta * 2.8)


func _spring(idx: int, target: Vector3, delta: float, stiffness: float = 150.0, damping: float = 15.0) -> Vector3:
	var p: Vector3 = _hand_pos[idx]
	var v: Vector3 = _hand_vel[idx]
	v += (target - p) * stiffness * delta
	v *= exp(-damping * delta)
	p += v * delta
	_hand_pos[idx] = p
	_hand_vel[idx] = v
	return p


func _animate_rig(delta: float) -> void:
	var speed: float = Vector2(velocity.x, velocity.z).length()
	var walk_amp: float = clampf(speed / MOVE_SPEED, 0.0, 1.0)
	_walk_phase += speed * delta * 3.5
	var motion := 0.0 if reduce_motion else 1.0
	var bob: float = sin(_walk_phase * 2.0) * 0.032 * walk_amp * motion
	var sway_roll: float = cos(_walk_phase) * 0.016 * walk_amp * motion
	var yaw_vel: float = wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.0001)
	_prev_yaw = rotation.y
	_yaw_lag = lerpf(_yaw_lag, clampf(yaw_vel, -3.0, 3.0) * motion, minf(1.0, delta * 8.0))

	var shake_x: float = sin(_time * 68.0) * _shake_amount + _recoil.y * 2.
	var shake_y: float = cos(_time * 54.0) * _shake_amount - _recoil.x * 2.

	# smoothed lens state
	_lens_tension = lerpf(_lens_tension, 1.0 if _staff_watching else 0.0, minf(1.0, delta * (5.0 if _staff_watching else 2.2)))
	_lens_cold = lerpf(_lens_cold, 1.0 if _tactile_mode == "cold" else 0.0, minf(1.0, delta * 4.0))
	_lens_heat = lerpf(_lens_heat, 1.0 if _tactile_mode == "warm" else 0.0, minf(1.0, delta * 4.0))
	_lens_flash = maxf(0.0, _lens_flash - delta * 3.2)
	var danger: float = clampf((_nervous_level - 0.45) / 0.55, 0.0, 1.0)
	for cam in [cam_head, cam_arms]:
		var lens: ShaderMaterial = cam.get_meta("lens", null)
		if lens != null:
			lens.set_shader_parameter("tension", _lens_tension if cam == cam_head else _lens_tension * 0.5)
			lens.set_shader_parameter("danger", danger)
			lens.set_shader_parameter("cold", _lens_cold if cam == cam_arms else 0.0)
			lens.set_shader_parameter("heat", _lens_heat if cam == cam_arms else 0.0)
			lens.set_shader_parameter("flash", _lens_flash * 0.5)
			lens.set_shader_parameter("flash_color", _lens_flash_col)

	_head_pivot.position.y = 2.12 + height_offset + bob
	_arms_view_pivot.position.y = 1.32 + height_offset + bob * 0.7

	# ------------------------------------------------ HEAD
	var tremble: float = _nervous_level * 0.004 * motion
	_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, head_yaw_offset, minf(1.0, delta * 12.0))
	_outside.Captain.rotation = Vector3(-head_pitch*.53,_head_pivot.rotation.y*.6,sway_roll)
	_outside.Wave.rotation.z = .09 + sin(_time*4.)*.14*motion - arm_reach*.25
	_outside.Carry.rotation.x = arm_reach*.35
	_outside.Coat.scale.y = 1.0 + (height_offset + bob)*.47 - _recoil.x
	var aim := 0.
	if _scan_target_valid and absf(head_yaw_offset) < .66:
		var eye_to := _scan_target + Vector3.UP*.15 - cam_head.global_position
		aim = atan2(eye_to.y,Vector2(eye_to.x,eye_to.z).length())
	_shelf_pitch = lerpf(_shelf_pitch,aim,1.-exp(-delta*8.))
	cam_head.rotation.x = clampf(head_pitch + _shelf_pitch,-1.32,1.1) + shake_y * 0.6 + sin(_time * 31.0) * tremble
	cam_head.rotation.z = sway_roll + shake_x * 0.5 - _yaw_lag * 0.012
	cam_head.fov = 76.0 + _fov_kick + (-_lens_tension * 3.5 + walk_amp * 1.2) * motion

	_brim.position = BRIM_REST + Vector3(0.0, -_lens_tension * 0.035 + bob * 0.5, 0.0)
	_brim.rotation.z = -_yaw_lag * 0.02
	for ci in range(_collar.size()):
		var flap: Node3D = _collar[ci]
		var sx: float = -1.0 if ci == 0 else 1.0
		flap.position = Vector3(sx * 0.66 + _yaw_lag * 0.012, -0.50 - bob * 1.4 + _lens_tension * 0.03, -0.60)

	# moustache droops + swings into view
	_mst_spring = _spring1(_mst_spring, mustache_glitch, delta, 0)
	var mg: float = _mst_spring.x
	_mustache.position = Vector3(sin(_time * 3.1) * 0.02 * mg + mg * 0.05, -0.56 + mg * 0.20 + bob, -0.60)
	_mustache.rotation = Vector3(0.0, 0.0, mg * 0.55 + sin(_time * 5.2) * 0.12 * mg)
	# eye stalks pop down from under the brim and goggle about
	_eye_spring = _spring1(_eye_spring, eye_glitch, delta, 1)
	var eg: float = _eye_spring.x
	for ei in range(_eyes.size()):
		var ex: float = -1.0 if ei == 0 else 1.0
		var eye: Node3D = _eyes[ei]
		eye.position = Vector3(ex * (0.34 + eg * 0.05), 0.56 - eg * 0.23 + sin(_time * 4.0 + float(ei) * 2.0) * 0.02 * eg, -0.60)
		eye.rotation.z = ex * eg * 0.25 + sin(_time * 3.3 + float(ei)) * 0.10 * eg
		var pup: MeshInstance3D = _pupils[ei]
		var to_cam: Vector3 = (-eye.position).normalized()
		pup.position = to_cam * 0.078 + Vector3(cos(_time * 6.0 * ex + float(ei)) * 0.022 * eg, sin(_time * 7.0 + float(ei) * 1.7) * 0.022 * eg, 0.0)
		pup.look_at(pup.global_position + cam_head.global_transform.basis * to_cam, cam_head.global_transform.basis.y)
	# smile sticker peels off and flaps
	_mouth_spring = _spring1(_mouth_spring, mouth_glitch, delta, 2)
	var og: float = _mouth_spring.x
	_mouth.position = Vector3(0.36 - og * 0.05, -0.58 + og * 0.24 + bob, -0.60)
	_mouth.rotation = Vector3(sin(_time * 9.0) * 0.5 * og, 0.25 * og, -0.5 * og + sin(_time * 4.4) * 0.14 * og)

	# ------------------------------------------------ TORSO
	var holding: bool = not held_item_spec.is_empty()
	var heavy: bool = holding and str(held_item_spec.get("weight_key", "light")) == "heavy"
	var sensing: bool = _tactile_mode != "none" and not holding and not arms_tucked
	var breathe: float = sin(_time * 2.4) * 0.010
	var target: Vector3 = HAND_REST + Vector3(0.0, breathe, 0.0)
	if arms_tucked:
		target = HAND_TUCK
	elif holding:
		target = HAND_HOLD + Vector3(0.0, (-0.043 if heavy else 0.0) + sin(_time * (2.0 if heavy else 3.4)) * (0.006 if heavy else 0.014), 0.0)
	elif sensing:
		target = HAND_SENSE + Vector3(0.0, sin(_time * 5.0) * 0.012, 0.0)
	# thrust on grab / place
	var thrust: float = sin(clampf(arm_reach, 0.0, 1.0) * PI * 0.5)
	target += Vector3(0.0 if holding else -0.07 * thrust, 0.07 * thrust, -0.20 * thrust)
	var curl: float = 0.88 if holding else (0.03 if sensing else 0.16 + sin(_time * 2.4) * 0.07)
	_grip = lerpf(_grip, curl, minf(1.0, delta * 13.0))
	for palm in _palms:
		palm.set_blend_shape_value(0, _grip)
	var jitter: float = 0.0
	if _tactile_mode == "cold" and not holding:
		jitter = sin(_time * 46.0) * 0.006
	var walk_swing: float = sin(_walk_phase) * 0.022 * walk_amp
	# Tilt both hands around the load. Only the view model moves, never the grab point.
	var lean := clampf(load_sway,-1.,1.) * (.45 if reduce_motion else 1.) if holding else 0.0
	for hi in range(2):
		var hs: float = -1.0 if hi == 0 else 1.0
		var t: Vector3 = Vector3(target.x * hs, target.y, target.z)
		t.x += -_yaw_lag * 0.02 + jitter * hs + lean * .095
		t.y -= lean * hs * .052
		t.y += absf(sin(_walk_phase + (0.0 if hi == 0 else PI))) * 0.02 * walk_amp
		t.z += walk_swing * hs
		var apivot: Node3D = _left_arm_pivot if hi == 0 else _right_arm_pivot
		apivot.position = _spring(hi, t, delta)
		var palm_in: float = 0.18 if holding else (0.14 if sensing else 0.08)
		var lift: float = 0.24 if holding else (0.33 + sin(_time * 7.0 + hi * 1.6) * 0.045 if sensing else 0.35)
		apivot.rotation.y = lerpf(apivot.rotation.y, hs * palm_in, minf(1.0, delta * 10.0))
		apivot.rotation.x = lerpf(apivot.rotation.x, lift + thrust * 0.16, minf(1.0, delta * 12.0))
		var tilt: float = -0.73 if holding else (0.14 if sensing else 0.25)
		apivot.rotation.z = lerpf(apivot.rotation.z, hs * (tilt + _yaw_lag * 0.03 + jitter * 5.0) - lean * .18, minf(1.0, delta * 10.0))

	_held_item_holder.rotation.z = lerpf(_held_item_holder.rotation.z, -lean * .18, minf(1.,delta*10.))
	if holding:
		var midpoint := (_left_arm_pivot.position + _right_arm_pivot.position) * 0.5
		_held_item_holder.position = midpoint + CLOUD_OFFSET

	_weight_dip = lerpf(_weight_dip, 1.0 if heavy else 0.0, minf(1.0, delta * 5.0))
	var aim_pitch := -0.06
	if sensing and _scan_target_valid:
		var to_item := _scan_target + Vector3.UP * 0.18 - cam_arms.global_position
		aim_pitch = clampf(atan2(to_item.y, Vector2(to_item.x, to_item.z).length()), -0.39, 0.09)
	_arms_pitch = lerpf(_arms_pitch, aim_pitch, minf(1.0, delta * 9.0))
	cam_arms.rotation.x = _arms_pitch - _weight_dip * 0.05 * motion + shake_y * 0.5
	cam_arms.rotation.z = sway_roll * 0.8 + shake_x * 0.5 - _yaw_lag * 0.01
	cam_arms.position.y = 0.11 - _weight_dip * 0.03 * motion
	cam_arms.fov = 72.0 + _fov_kick

	# tactile scan ring hugging the sensed item (layer 4)
	if _scan_ring != null:
		var show_ring: bool = sensing and _scan_target_valid
		_scan_ring.visible = show_ring or _scan_ring_power > 0.02
		_scan_ring_power = lerpf(_scan_ring_power, 1.0 if show_ring else 0.0, minf(1.0, delta * 8.0))
		if _scan_ring.visible:
			_scan_ring.global_position = _scan_target + Vector3(0.0, 0.18 + sin(_time * 2.6) * 0.10, 0.0)
			_scan_ring.rotation.y += delta * 1.4
			var rs: float = 0.85 + (1.0 - _scan_ring_power) * 0.6
			_scan_ring.scale = Vector3(rs, rs, rs)
			var rm := _scan_ring.material_override as ShaderMaterial
			rm.set_shader_parameter("power", _scan_ring_power)
			rm.set_shader_parameter("col", Color(0.5, 0.92, 1.0) if _tactile_mode == "cold" else Color(1.0, 0.66, 0.30))

	# ------------------------------------------------ LEGS
	var stance_n := clampf(height_offset/.5,-1.,1.)
	_animate_steps(delta,speed,stance_n)
	cam_legs.position = LEGS_CAM_POS + Vector3(0.0, height_offset*.52 + bob*.42, 0.0)
	cam_legs.rotation_degrees.x = LEGS_CAM_PITCH - stance_n * 3.5 + rad_to_deg(shake_y) * 0.55
	cam_legs.rotation.z = sway_roll*.86 + shake_x*.5 - _yaw_lag*.01
	cam_legs.fov = 74.0 + _fov_kick * .34 + walk_amp*1.5*motion

	if _stance_streaks != null:
		var moving_h: float = _stance_target - height_offset
		_stance_streaks.emitting = absf(moving_h) > 0.06 and active_role_view == 2
		var pm := _stance_streaks.process_material as ParticleProcessMaterial
		pm.direction = Vector3(0.0, 1.0 if moving_h > 0.0 else -1.0, 0.0)
		pm.color = Color(0.45, 0.95, 1.0, 0.9) if moving_h > 0.0 else Color(1.0, 0.72, 0.30, 0.9)
		_stance_streaks.position.y = 0.15 if moving_h > 0.0 else 1.3


func _spring1(state: Vector2, target: float, delta: float, _idx: int) -> Vector2:
	# x = value, y = velocity: bouncy on the way back to 0 so a fixed part "boings" home
	var v: float = state.y + (target - state.x) * 190.0 * delta
	v *= exp(-11.0 * delta)
	return Vector2(state.x + v * delta, v)


func set_scan_target(world_pos: Vector3, valid: bool) -> void:
	_scan_target_valid = valid
	if valid:
		_scan_target = world_pos


func flash_lens(col: Color, amount: float = 1.0) -> void:
	_lens_flash = maxf(_lens_flash, amount)
	_lens_flash_col = col


func get_disguise_world_pos(kind: String) -> Vector3:
	match kind:
		"mustache":
			return _mustache.global_position
		"eyes":
			return (_eyes[0].global_position + _eyes[1].global_position) * 0.5
	return _mouth.global_position


# --- Discrete Role Actions ---

func trigger_head_fix_face(glitch_kind: String) -> void:
	if not active or input_blocked or not NetworkManager.can_control_role(NetworkManager.Role.HEAD):
		return
	if NetworkManager.is_host_or_solo():
		_do_fix_face(glitch_kind)
	else:
		_rpc_fix_face.rpc_id(1, round_id, glitch_kind)


func trigger_arms_grab_or_pay() -> void:
	if not active or input_blocked or arms_tucked or not NetworkManager.can_control_role(NetworkManager.Role.ARMS):
		return
	if NetworkManager.is_host_or_solo():
		_do_arms_grab_or_pay()
	else:
		_rpc_arms_grab_or_pay.rpc_id(1, round_id)


func trigger_arms_place() -> void:
	if not active or input_blocked or arms_tucked or not NetworkManager.can_control_role(NetworkManager.Role.ARMS):
		return
	if NetworkManager.is_host_or_solo():
		_do_arms_place()
	else:
		_rpc_arms_place.rpc_id(1, round_id)


func _do_fix_face(glitch_kind: String) -> void:
	match glitch_kind:
		"mustache" when mustache_glitch > 0.0:
			mustache_glitch = 0.0
		"eyes" when eye_glitch > 0.0:
			eye_glitch = 0.0
		"mouth" when mouth_glitch > 0.0:
			mouth_glitch = 0.0
		_:
			return
	face_glitch_fixed.emit(glitch_kind)


func _do_arms_grab_or_pay() -> void:
	action_grab_or_pay_requested.emit(get_grab_world_position(), height_stance)


func _do_arms_place() -> void:
	if held_item_spec.is_empty():
		return
	arm_reach = 0.85
	action_place_requested.emit(get_grab_world_position(), height_stance)


func _accept_input(id: int, role: int) -> bool:
	return active and round_id == id and NetworkManager.remote_owns_role(role)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_send_legs_input(id: int, mv: Vector2, spr: bool, stance_in: int, side_in: int = 0) -> void:
	if _accept_input(id, NetworkManager.Role.LEGS) and mv.is_finite():
		_net_legs_move = mv.clamp(Vector2(-1.0, -1.0), Vector2.ONE)
		_net_legs_side = clampi(side_in,-1,1)
		_net_legs_sprint = spr
		_net_legs_stance = clampi(stance_in, -1, 1)
		_net_legs_timeout = 0.35


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_send_arms_input(id: int, tucked: bool) -> void:
	if _accept_input(id, NetworkManager.Role.ARMS):
		_net_arms_tucked = tucked
		_net_arms_timeout = 0.35


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_send_head_yaw(id: int, yaw: float) -> void:
	if _accept_input(id, NetworkManager.Role.HEAD) and is_finite(yaw):
		_net_head_yaw = clampf(yaw, -1.35, 1.35)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_fix_face(id: int, glitch_kind: String) -> void:
	if _accept_input(id, NetworkManager.Role.HEAD):
		_do_fix_face(glitch_kind)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_arms_grab_or_pay(id: int) -> void:
	if _accept_input(id, NetworkManager.Role.ARMS) and not arms_tucked:
		_do_arms_grab_or_pay()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_arms_place(id: int) -> void:
	if _accept_input(id, NetworkManager.Role.ARMS) and not arms_tucked:
		_do_arms_place()


@rpc("authority", "call_remote", "unreliable")
func _rpc_bump(id: int, pos: Vector3) -> void:
	if active and id == round_id:
		impact(.92,to_local(pos).x*2.)
		bump_vibration.emit(pos)
		SoundFX.play_wobble()


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_state(
	id: int, pos: Vector3, yaw: float, m_g: float, e_g: float, mo_g: float,
	h_off: float, stance_target: float, reach: float, tucked: bool, h_yaw: float
) -> void:
	if not active or id != round_id:
		return
	global_position = pos
	rotation.y = yaw
	mustache_glitch = m_g
	eye_glitch = e_g
	mouth_glitch = mo_g
	height_offset = h_off
	_stance_target = stance_target
	height_stance = "high" if h_off > 0.25 else ("low" if h_off < -0.22 else "mid")
	arm_reach = reach
	arms_tucked = tucked
	if not NetworkManager.can_control_role(NetworkManager.Role.HEAD):
		head_yaw_offset = h_yaw
