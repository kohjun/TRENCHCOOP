extends CharacterBody3D

## Stylized Toon 1st-Person 3-Alien Trenchcoat Rig (Visual & VFX Overhaul):
## - [1] HEAD: Clean open sunlit view + screen-space Sobel ink outline + subtle fedora brim + camera juice!
## - [2] TORSO: Gloved hands and a manipulable mystery cloud on layer 4.
## - [3] LEGS: Interior boots only. Vibrations are read from the HUD receiver.

signal action_grab_or_pay_requested(grab_world_pos: Vector3, height_stance: String)
signal action_place_requested(place_world_pos: Vector3, height_stance: String)
signal face_glitch_fixed(glitch_kind: String)
signal bump_vibration(world_pos: Vector3)
signal footstep_vibration(world_pos: Vector3, loud: bool, yaw: float, side: float)
signal face_glitch_started(glitch_kind: String)
signal disguise_breakdown(tier: int, world_pos: Vector3)

const MOVE_SPEED: float = 4.35
const SIDESTEP_SPEED := 1.6
const SPRINT_MULT: float = 1.42
const TURN_SPEED: float = 2.35
const Style = preload("res://scripts/CoatStyle.gd")
const Alien = preload("res://scripts/AlienStyle.gd")

var load_sway := 0.0
const ComicPose = preload("res://scripts/ComicPose.gd")
var comic_push := Vector3.ZERO
var comic_lean := Vector2.ZERO
var _comic := ComicPose.new()
var _take := 0.
var reduce_motion := false
var _wearables: Array[ShaderMaterial] = []
var _felt: ShaderMaterial
var _band: ShaderMaterial
var _fabric: ShaderMaterial
var _thread: ShaderMaterial
var _foot_paint: ShaderMaterial
var _eye_stalk_mat: ShaderMaterial
var _eye_pupil_mat: ShaderMaterial
var _ant_stalk_mat: ShaderMaterial

var active: bool = false
var input_blocked: bool = false
var dialogue_space_held := false
var mishap_space_held := false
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
var classic_legs := false
var stance_toggle := false
var _wheel_stance: int = 0
var _wheel_cd := 0.0
var _legs_mouse_rad := 0.0
var _stance_key_prev := 0

var _touch := preload("res://scripts/GloveSense.gd").new()
var _glove_captured := false
var _glove_pointer := Vector2.ZERO
var _pickup_age := 1.
var _extension := 0.
var _reach_center := Vector2.ZERO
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

# Guest snapshot smoothing & high-refresh sub-tick visual interpolation
const NET_SNAP_DIST_SQ := 1.44
const NET_SNAP_YAW := 1.25
const NET_EXTRAPOLATE_MAX := 0.065
const NET_POS_RATE := 22.0
const NET_YAW_RATE := 24.0
var _net_has_snapshot := false
var _net_target_pos := Vector3.ZERO
var _net_target_yaw := 0.0
var _net_target_vel := Vector3.ZERO
var _net_target_yaw_vel := 0.0
var _net_rx_age := 0.0
var _net_last_rx_usec := 0
var _smooth_pos := Vector3.ZERO
var _smooth_yaw := 0.0
var _prev_phys_pos := Vector3.ZERO
var _prev_phys_yaw := 0.0
var _last_sim_pos := Vector3.ZERO
var _last_sim_yaw := 0.0
var _relay_sync_cd := 0.0
var _relay_last_legs_sig := Vector4i(99, 99, 99, 99)
var _relay_last_tucked := false

const MeshKit = preload("res://scripts/MeshKit.gd")

const HAND_REST := Vector3(0.338, -0.259, -0.585)
const HAND_HOLD := Vector3(0.271, -0.115, -0.615)
const HAND_TUCK := Vector3(0.36, -0.94, -0.28)
const CLOUD_OFFSET := Vector3(0.0, 0.035, -0.235)
const BRIM_REST := Vector3(0.0, 0.47, -0.16)
const LEGS_CAM_POS := Vector3(0.0, 1.80, 0.30)
const LEGS_CAM_PITCH: float = -22.0

var _walk_phase: float = 0.0
var _prev_yaw: float = 0.0
var _yaw_lag: float = 0.0
var _stance_target: float = 0.0
var _lens_tension: float = 0.0
var _lens_flash: float = 0.0
var _lens_flash_col: Color = Color.WHITE
var _hand_pos: Array = []
var _hand_vel: Array = []
var _palms: Array[MeshInstance3D] = []
var _glove_paint: ShaderMaterial
var _grip: float = 0.0
var choosing := false
var ground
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
var _brim: Node3D
var _collar: Array = []
var _mustache: Node3D
var _eyes: Array = []
var _pupils: Array = []
var _mouth: Node3D
var _antennae: Array[Node3D] = []
var _coat_buttons: Array[MeshInstance3D] = []
var _fp_button: MeshInstance3D
var _fp_btn_t := 0.0
var _fp_btn_vel := Vector3.ZERO
var breakdown_tier := 0
var _sweat_cd := 0.0

# 2P Duo Upper (cam_head) 1st-person gloved hands & carried item viewmodel
var _duo_carry: Node3D
var _duo_left_hand: Node3D
var _duo_right_hand: Node3D
var _duo_held_holder: Node3D
var _duo_glove_paint: ShaderMaterial
var _duo_palms: Array[MeshInstance3D] = []
var _duo_shake_t := 0.0
var _duo_temp_t := 0.0
var _duo_temp_sign := 0.0
var _duo_tuck_blend := 0.0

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
const Cloud = preload("res://scripts/MysteryCloud.gd")
var _held_item_holder: Node3D
var _held_cloud: Node3D
var _lining: MeshInstance3D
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


var _joy_glove_drag := false
var _joy_glove_press := false


func _ready() -> void:
	_build_collision()
	_build_visuals()
	_build_cameras()
	set_style(Style.selected())
	set_reduce_motion(GameProfile.setting("reduce_motion",false))
	load_look_options()
	set_role_camera(0)
	GameProfile.graphics_changed.connect(_apply_graphics)
	NetworkManager.peers_changed.connect(refresh_alien_styles)
	_touch.gesture.connect(_on_glove_gesture)
	_apply_graphics()


func _apply_graphics() -> void:
	var op := 0.98 if GameProfile.outline_enabled else 0.0
	for cam in [cam_head, cam_arms]:
		if cam != null:
			var lens: ShaderMaterial = cam.get_meta("lens", null)
			if lens != null:
				lens.set_shader_parameter("outline_opacity", op)


func _on_glove_gesture(action: String, strength: float, _pitch: float) -> void:
	if not active or active_role_view != 1:
		return
	var s := clampf(strength, 0.2, 1.0)
	match action:
		"tap": GameProfile.rumble(0.16, 0.0, 0.04)
		"shake": GameProfile.rumble(0.28 * s, 0.16 * s, 0.07)
		"press": GameProfile.rumble(0.12 + 0.18 * s, 0.08 * s, 0.06)
		"release": GameProfile.rumble(0.10, 0.0, 0.03)
		_: GameProfile.rumble(0.08 * s, 0.0, 0.03)


func set_style(index: int) -> void:
	Style.dress_trio(_disguise,index)
	var lens: ShaderMaterial = cam_arms.get_meta("lens")
	lens.set_shader_parameter("coat_dye",Style.CLOTH[index].darkened(.38))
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
	refresh_alien_styles()


func refresh_alien_styles() -> void:
	var crew := Alien.active_crew()
	var skins: Array = crew.skins
	var eyes: Array = crew.eyes
	var head_s := Alien.clamp_skin(int(skins[0]))
	var arms_s := Alien.clamp_skin(int(skins[1]))
	var legs_s := Alien.clamp_skin(int(skins[2]))
	var head_e := Alien.clamp_eye(int(eyes[0]))
	var head_skin_col: Color = Alien.SKIN_COLORS[head_s]
	var arms_skin_col: Color = Alien.SKIN_COLORS[arms_s]
	var legs_skin_col: Color = Alien.SKIN_COLORS[legs_s]
	var head_eye_col: Color = Alien.EYE_COLORS[head_e]

	if _disguise != null:
		Alien.dress_disguise(_disguise, skins)
	if _ant_stalk_mat != null:
		_ant_stalk_mat.set_shader_parameter("pigment", head_skin_col)
	if _eye_stalk_mat != null:
		_eye_stalk_mat.set_shader_parameter("albedo_color", head_skin_col)
	if _eye_pupil_mat != null:
		_eye_pupil_mat.set_shader_parameter("albedo_color", Color(0.08, 0.06, 0.14).lerp(head_eye_col, 0.42))
	if _glove_paint != null:
		_glove_paint.set_shader_parameter("pigment", Color.WHITE.lerp(arms_skin_col, 0.46))
	if _duo_glove_paint != null:
		_duo_glove_paint.set_shader_parameter("pigment", Color.WHITE.lerp(head_skin_col, 0.46))
	if _foot_paint != null:
		_foot_paint.set_shader_parameter("custom_shin", legs_s != 2)
		_foot_paint.set_shader_parameter("shin_color", legs_skin_col)


func set_reduce_motion(enabled: bool) -> void:
	reduce_motion = enabled
	if enabled:
		_comic = ComicPose.new()
		_take = 0.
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
	for joint in ["Captain","CaptainEyes","Fedora","BootL","BootR","Wave","Carry","Coat"]:
		_outside[joint] = _disguise.find_child(joint,true,false)
	if _outside.Coat:
		var brass := VisualAssets.cartoon_paint(Color("ffcd39"))
		for bi in 2:
			var btn := _part(MeshKit.cyl(0.055, 0.035, 12), Vector3(0.11, 0.72 - bi * 0.24, 0.42), brass, _outside.Coat, EXTERIOR_LAYER, Vector3(90.0, 0.0, 0.0))
			_coat_buttons.append(btn)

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
	_foot_paint = paint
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
		var kick := _comic.scissor*side
		var spread := absf(_comic.hips.x)*.052 + _comic.squash*.048
		var shoe: Node3D = _outside.BootL if i == 0 else _outside.BootR
		shoe.position.y = .145 + lift*.102 + stomp_lift*.14 + maxf(0.,kick)*.13
		shoe.position.z = .063 - stride*.126 + kick*.21
		shoe.rotation.x = lift*.18 + kick*.45
		var width := .632 + crouch*.060 - reach*.048 + lift*.02 + spread
		foot.position = Vector3(
			side*width + turn*.026 + settle*.008 + shuffle - _comic.hips.x*.073,
			-.616 + lift*(.080 + run*.046) + stomp_lift*.138 - impact*.039 + reach*.078 - crouch*.043 + _comic.hop*.11 + maxf(kick,0.)*.125,
			-1.00 + side*.016 + stride*(.107 + run*.037) + reach*.032 - crouch*.042 - kick*.12)
		foot.rotation_degrees = Vector3(
			37. + 6.*crouch - 12.*reach - lift*(8.+run*5.) + 5.*stride + 9.*stomp_lift - impact*5.,
			-side*(48. + crouch*9. - reach*4. + lift*4.) + turn*9. - lateral*lift*8.,
			side*(settle*1.4 + lift*4. + crouch*4. + stomp_lift*8.) - shuffle*48.)
		foot.rotation.x += kick*.31 + _comic.hips.y*.21
		foot.rotation.z += _comic.hips.x*.25
		if _shins[i]:
			_shins[i].rotation_degrees = Vector3(70. - crouch*3. + reach*16. + lift*13. - stride*8. + impact*9.,18.,-side*turn*6.)


func _build_hands() -> void:
	# Keep the view model inside the player's collision radius, so the counter
	# cannot cut through the wrists. The grab point stays in world units.
	var foreground := Node3D.new()
	foreground.scale = Vector3.ONE * 0.19
	cam_arms.add_child(foreground)
	_lining = MeshInstance3D.new()
	_lining.name = "InsidePocket"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.5,.73)
	_lining.mesh = quad
	_lining.layers = 4
	_lining.position.z = -.26
	_lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var backing := ShaderMaterial.new()
	backing.shader = VisualAssets.get_shader("res://shaders/glove_lining.gdshader")
	backing.render_priority = -80
	backing.set_shader_parameter("lining",VisualAssets.get_texture("res://assets/textures/trenchcoat_lining.png"))
	_lining.material_override = backing
	cam_arms.add_child(_lining)
	_lining.hide()
	_glove_paint = VisualAssets.cartoon_paint(Color.WHITE, true)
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
				if mesh.name.begins_with("TrenchSleeve"):
					mesh.material_override = sleeve
					mesh.set_instance_shader_parameter(&"cuff_side",1. if is_right else -1.)
					mesh.extra_cull_margin = .56
				else:
					mesh.material_override = _glove_paint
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


func _build_cameras() -> void:
	cam_head = Camera3D.new()
	cam_head.fov = 76.0
	cam_head.near = 0.06
	cam_head.cull_mask = 1 | 8 | 16
	cam_head.position = Vector3(0.0, 0.04, -0.12)
	_head_pivot.add_child(cam_head)
	VisualAssets.attach_outline_postprocess(cam_head, 8)
	_build_disguise()

	# TORSO camera: layer 1 (mart) + layer 4 (anonymous proxies and gloves)
	cam_arms = Camera3D.new()
	cam_arms.fov = 72.0
	cam_arms.near = 0.05
	cam_arms.far = 70.0
	cam_arms.cull_mask = 5
	# Stay inside the collision capsule even against a wall. The grab marker
	# remains out at arm's length, independent of the interior viewpoint.
	cam_arms.position = Vector3(0.0, 0.11, 0.23)
	_arms_view_pivot.add_child(cam_arms)
	VisualAssets.attach_outline_postprocess(cam_arms, 4)
	var lens := cam_arms.get_meta("lens") as ShaderMaterial
	lens.set_shader_parameter("tactile_view", true)
	lens.set_shader_parameter("coat_lining",VisualAssets.get_texture("res://assets/textures/trenchcoat_lining.png"))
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
	var pupil: ShaderMaterial = VisualAssets.toon(Color(0.12, 0.10, 0.12), 0.2)
	var stalk: ShaderMaterial = VisualAssets.toon(Color(0.42, 0.86, 0.52), 0.45)
	_eye_pupil_mat = pupil
	_eye_stalk_mat = stalk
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

	# nervous alien antennae peeking from under the fedora brim at high suspicion (50%+)
	var ant_stalk := VisualAssets.cartoon_paint(Color("5fe1b0"))
	_ant_stalk_mat = ant_stalk
	var ant_bulb := VisualAssets.cartoon_paint(Color("ffcd39"))
	for sx4 in [-1.0, 1.0]:
		var ant := Node3D.new()
		ant.position = Vector3(sx4 * 0.25, 0.54, -0.56)
		ant.scale = Vector3(1.0, 0.01, 1.0)
		ant.visible = false
		cam_head.add_child(ant)
		_part(MeshKit.cyl(0.016, 0.20, 8), Vector3(0.0, -0.10, 0.0), ant_stalk, ant, 8)
		_part(MeshKit.sphere(0.042, 10), Vector3(0.0, -0.21, 0.0), ant_bulb, ant, 8)
		_antennae.append(ant)

	# 1st-person popping brass coat button that arcs past HEAD when suspicion crosses 50% / 80%
	var fp_brass := VisualAssets.cartoon_paint(Color("ffcd39"))
	_fp_button = _part(MeshKit.cyl(0.032, 0.014, 14), Vector3(0.0, -0.45, -0.52), fp_brass, cam_head, 8, Vector3(90.0, 0.0, 0.0))
	_fp_button.visible = false

	_build_duo_hands()


func _build_duo_hands() -> void:
	# 2P Duo Upper (HEAD + Arms) 1st-person gloved hands & carried item on layer 8.
	# Only shown in Duo mode while carrying an item, keeping 3P HEAD spotless.
	_duo_carry = Node3D.new()
	_duo_carry.name = "DuoCarryHands"
	_duo_carry.scale = Vector3.ONE * 0.165
	_duo_carry.position = Vector3(0.0, -0.04, -0.06)
	_duo_carry.visible = false
	cam_head.add_child(_duo_carry)

	_duo_glove_paint = VisualAssets.cartoon_paint(Color.WHITE, true)
	var duo_sleeve := VisualAssets.cartoon_paint(Color.WHITE, true)
	_wearables.append(duo_sleeve)

	for arm_idx in range(2):
		var is_right: bool = (arm_idx == 1)
		var hs: float = 1.0 if is_right else -1.0
		var pivot := Node3D.new()
		pivot.position = Vector3(hs * 0.28, -0.34, -0.66)
		pivot.rotation = Vector3(0.24, hs * 0.18, hs * -0.73)
		_duo_carry.add_child(pivot)
		if is_right:
			_duo_right_hand = pivot
		else:
			_duo_left_hand = pivot
		var hand_glb: Node3D = VisualAssets.instantiate_glb("res://assets/models/picker_hand.glb")
		if hand_glb != null:
			hand_glb.scale.x = 1.0 if is_right else -1.0
			pivot.add_child(hand_glb)
			for part in hand_glb.find_children("*", "MeshInstance3D", true, false):
				var mesh := part as MeshInstance3D
				mesh.layers = 8
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mesh.name.begins_with("TrenchSleeve"):
					mesh.material_override = duo_sleeve
					mesh.set_instance_shader_parameter(&"cuff_side", 1.0 if is_right else -1.0)
					mesh.extra_cull_margin = 0.56
				else:
					mesh.material_override = _duo_glove_paint
				if mesh.find_blend_shape_by_name("Grip") == 0:
					mesh.set_blend_shape_value(0, 0.78)
					_duo_palms.append(mesh)
		else:
			_part(MeshKit.sphere(0.10, 12), Vector3(0.0, 0.0, -0.2), _duo_glove_paint, pivot, 8)

	_duo_held_holder = Node3D.new()
	_duo_held_holder.position = Vector3(0.0, -0.26, -0.84)
	_duo_carry.add_child(_duo_held_holder)


func set_role_camera(role_idx: int) -> void:
	if role_idx != active_role_view:
		cancel_glove()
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


func _can_handle() -> bool:
	return active and not input_blocked and not arms_tucked and not choosing and _review_cam == null \
			and not held_item_spec.is_empty() and active_role_view == 1 and NetworkManager.can_control_role(1)


func glove_input(event: InputEvent) -> void:
	if not _can_handle():
		return
	if event is InputEventMouseMotion:
		if (_touch.dragging or (_touch.pressing and _lining.visible)) and not _glove_captured:
			_capture_glove(event.position)
		_touch.move(event.relative)
	elif event is InputEventMouseButton and event.button_index in [
			MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_touch.button(event.button_index,event.pressed)
		if not _touch.dragging and not _touch.pressing:
			_free_pointer()


func _capture_glove(at: Vector2) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and DisplayServer.get_name() != "headless":
		_glove_pointer = at
		_glove_captured = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _free_pointer() -> void:
	if _glove_captured and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if is_inside_tree() and get_window().has_focus():
			get_viewport().warp_mouse(_glove_pointer)
	_glove_captured = false


# Aim the local glove model at the same world point used for the hold ring.
# This must never move the physical grab point or the networked stance.
func reach_for_item(item: Node3D, progress: float) -> float:
	_extension = 0.
	if progress <= 0. or not item or arms_tucked or active_role_view != 1 or not held_item_spec.is_empty():
		return 0.
	var point := cam_arms.to_local(item.cloud_center())
	if point.z >= -cam_arms.near:
		return 0.
	_reach_center = Vector2(point.x,point.y)*(.98/-point.z)
	_reach_center = _reach_center.clamp(Vector2(-.64,-.46),Vector2(.64,.44))
	_extension = smoothstep(0.,.80,progress)
	return smoothstep(.07,.89,_extension)


func cancel_glove() -> void:
	_extension = 0.
	_free_pointer()
	_touch.reset()
	if _glove_paint:
		_glove_paint.set_shader_parameter(&"contact_heat",0.)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		dialogue_space_held = false
		mishap_space_held = false
		_legs_mouse_rad = 0.0
	if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_EXIT_TREE]:
		cancel_glove()


func set_held_item_visual(spec: Dictionary, world_item: Node3D = null) -> void:
	_extension = 0.
	_pickup_age = 1. if spec.is_empty() else 0.
	_free_pointer()
	_touch.equip(spec)
	_glove_paint.set_shader_parameter(&"contact_heat",0.)
	held_item_spec = {} if spec.is_empty() else {"held": true}
	# Keep the original grip for a continuous drag. A motionless hold gives no clue.
	if _can_handle() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_touch.button(MOUSE_BUTTON_LEFT,true)
	if _held_item_holder != null:
		for c in _held_item_holder.get_children():
			_held_item_holder.remove_child(c)
			c.queue_free()
	_held_cloud = null
	_lining.visible = spec.get("echo_id",-1) >= 0
	if _lining.visible:
		var style := Style.selected() if NetworkManager.is_solo else NetworkManager.coat_style
		_lining.material_override.set_shader_parameter("dye",Style.CLOTH[style].darkened(.38))
		_lining.material_override.set_shader_parameter("draw_in",1. if reduce_motion else 0.)

	_update_duo_held_visual(spec, world_item)

	if spec.is_empty() or _held_item_holder == null:
		return
	# All products share this silhouette. Size, shape and paint belong to HEAD.
	var visual := Cloud.make_held()
	_held_cloud = visual
	_held_item_holder.add_child(visual)
	if active and active_role_view == 1:
		GameProfile.rumble(0.20, 0.12, 0.07)
	if reduce_motion:
		return
	# Juicy pop-in scale when grabbing into hands!
	var final_sc: Vector3 = visual.scale
	visual.scale = final_sc * 0.45
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(visual, "scale", final_sc, 0.24)


func _update_duo_held_visual(spec: Dictionary, world_item: Node3D) -> void:
	_duo_shake_t = 0.0
	_duo_temp_t = 0.0
	_duo_temp_sign = 0.0
	if _duo_glove_paint != null:
		_duo_glove_paint.set_shader_parameter(&"contact_heat", 0.0)
	if _duo_carry == null or _duo_held_holder == null:
		return
	for c in _duo_held_holder.get_children():
		_duo_held_holder.remove_child(c)
		c.queue_free()
	if spec.is_empty() or not NetworkManager.is_duo():
		_duo_carry.visible = false
		return
	_duo_carry.visible = true
	var visual: Node3D = null
	var src_root: Variant = world_item.get("_mesh_root") if world_item != null else null
	if src_root is Node3D and (src_root as Node3D).get_child_count() > 0:
		var pack_copy := (src_root as Node3D).duplicate(Node.DUPLICATE_USE_INSTANTIATION) as Node3D
		if pack_copy != null:
			pack_copy.position = Vector3.ZERO
			pack_copy.rotation = Vector3.ZERO
			pack_copy.scale = Vector3.ONE
			pack_copy.visible = true
			var combined := AABB()
			var has_box := false
			for part in pack_copy.find_children("*", "GeometryInstance3D", true, false):
				var gi := part as GeometryInstance3D
				gi.layers = 8
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if gi is MeshInstance3D:
					var b := (gi as MeshInstance3D).get_aabb()
					combined = b if not has_box else combined.merge(b)
					has_box = true
			var max_dim := maxf(0.16, maxf(combined.size.x, maxf(combined.size.y, combined.size.z))) if has_box else 0.36
			var norm_sc := 0.34 / max_dim
			var pivot := Node3D.new()
			pivot.rotation = Vector3(0.08, 0.24, 0.0)
			pack_copy.scale = Vector3.ONE * norm_sc
			if has_box:
				pack_copy.position = -combined.get_center() * norm_sc
			pivot.add_child(pack_copy)
			visual = pivot
	if visual == null:
		visual = Cloud.make_held()
		for part in visual.find_children("*", "GeometryInstance3D", true, false):
			var gi := part as GeometryInstance3D
			gi.layers = 8
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_duo_held_holder.add_child(visual)
	if active and active_role_view == 0:
		GameProfile.rumble(0.18, 0.10, 0.06)
	if not reduce_motion:
		var final_sc := visual.scale
		visual.scale = final_sc * 0.42
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK)
		tw.set_ease(Tween.EASE_OUT)
		tw.tween_property(visual, "scale", final_sc, 0.24)


func trigger_duo_shake() -> void:
	if not NetworkManager.is_duo() or held_item_spec.is_empty():
		return
	_duo_shake_t = 0.46
	if active and active_role_view == 0:
		GameProfile.rumble(0.22, 0.14, 0.08)


func trigger_duo_temp(is_cold: bool) -> void:
	if not NetworkManager.is_duo() or held_item_spec.is_empty():
		return
	_duo_temp_t = 2.6
	_duo_temp_sign = -1.0 if is_cold else 1.0
	if active and active_role_view == 0:
		GameProfile.rumble(0.14, 0.08, 0.06)


func set_nervous_and_staff_watch(suspicion_pct: float, watched_now: bool) -> void:
	_nervous_level = clampf(suspicion_pct / 100.0, 0.0, 1.0)
	_staff_watching = watched_now
	var next_tier := breakdown_tier
	if suspicion_pct >= 80.0:
		next_tier = 2
	elif suspicion_pct >= 50.0:
		next_tier = maxi(breakdown_tier, 1)
	elif suspicion_pct < 40.0:
		next_tier = 0
	if next_tier == breakdown_tier:
		return
	var climbing := next_tier > breakdown_tier
	breakdown_tier = next_tier
	for i in _coat_buttons.size():
		_coat_buttons[i].visible = i >= breakdown_tier
	if climbing:
		if active:
			react_comic("bump" if breakdown_tier == 1 else "tumble")
			trigger_shake(0.025 if breakdown_tier == 1 else 0.045)
			if _fp_button != null and not reduce_motion:
				_fp_button.visible = true
				_fp_button.position = Vector3(0.04 if breakdown_tier == 1 else -0.04, -0.34, -0.52)
				_fp_button.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				_fp_btn_t = 0.72
				_fp_btn_vel = Vector3(0.45 if breakdown_tier == 1 else -0.52, 0.92, -0.36)
		disguise_breakdown.emit(breakdown_tier, global_position + Vector3.UP * 1.45 - global_basis.z * 0.45)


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
	return to_global(Vector3(0.0, 1.32 + height_offset, -1.50))


func visual_position() -> Vector3:
	return _body_pivot.global_position if _body_pivot != null else global_position


func reset_rig(spawn_pos: Vector3) -> void:
	end_counter_shot()
	comic_push = Vector3.ZERO
	comic_lean = Vector2.ZERO
	_comic = ComicPose.new()
	_take = 0.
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
	breakdown_tier = 0
	_sweat_cd = 0.0
	_fp_btn_t = 0.0
	if _fp_button != null:
		_fp_button.visible = false
	_duo_shake_t = 0.0
	_duo_temp_t = 0.0
	_duo_temp_sign = 0.0
	_duo_tuck_blend = 0.0
	if _duo_carry != null:
		_duo_carry.visible = false
	for btn in _coat_buttons:
		btn.visible = true
	for ant in _antennae:
		ant.visible = false
		ant.scale = Vector3(1.0, 0.01, 1.0)
	_stance_target = 0.0
	load_sway = 0.0
	_held_item_holder.rotation.z = 0.0
	_lens_tension = 0.0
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
	_wheel_stance = 0
	_wheel_cd = 0.0
	_legs_mouse_rad = 0.0
	_stance_key_prev = 0
	mishap_space_held = false
	_net_has_snapshot = false
	_net_target_pos = spawn_pos
	_net_target_yaw = 0.0
	_net_target_vel = Vector3.ZERO
	_net_target_yaw_vel = 0.0
	_net_rx_age = 0.0
	_net_last_rx_usec = 0
	_smooth_pos = spawn_pos
	_smooth_yaw = 0.0
	_prev_phys_pos = spawn_pos
	_prev_phys_yaw = 0.0
	_last_sim_pos = spawn_pos
	_last_sim_yaw = 0.0
	if _body_pivot != null:
		_body_pivot.position = Vector3.ZERO
		_body_pivot.rotation = Vector3.ZERO
	_head_pivot.rotation.y = 0.0
	_hand_pos = [HAND_REST * Vector3(-1.0, 1.0, 1.0), HAND_REST]
	_hand_vel = [Vector3.ZERO, Vector3.ZERO]
	_grip = 0.0
	refresh_alien_styles()
	set_held_item_visual({})
	_animate_rig(0.0)


func load_look_options() -> void:
	look_speed = clampf(GameProfile.setting("look_speed",1.),.25,2.)
	invert_y = GameProfile.setting("invert_y",false)
	classic_legs = bool(GameProfile.setting("classic_legs",false))
	stance_toggle = bool(GameProfile.setting("stance_toggle",false))


func step_wheel_stance(dir: int) -> void:
	if not active or input_blocked or choosing or _wheel_cd > 0.0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) \
			or not NetworkManager.can_control_role(NetworkManager.Role.LEGS):
		return
	_wheel_cd = 0.15
	_wheel_stance = clampi(_wheel_stance + dir, -1, 1)


func _unhandled_input(event: InputEvent) -> void:
	if active and not input_blocked and not choosing and event is InputEventMouseMotion:
		var inspecting: bool = ground != null and ground.game != null and ground.game.hud.inspection.visible
		if inspecting:
			return
		var captured := Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
		var dragging_head: bool = captured or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if dragging_head and NetworkManager.is_viewing_role(NetworkManager.Role.HEAD):
			var drag: Vector2 = event.relative * look_speed
			head_pitch = clampf(head_pitch - drag.y * (-.0032 if invert_y else .0032), -0.78, 0.52)
			var raw_yaw: float = head_yaw_offset - drag.x * 0.0038
			if not classic_legs and NetworkManager.is_solo and not NetworkManager.bot_test \
					and NetworkManager.can_control_role(NetworkManager.Role.LEGS):
				var walking_now := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_S)
				var limit := 0.55 if walking_now else 1.35
				if absf(raw_yaw) > limit:
					var clamped := clampf(raw_yaw, -limit, limit)
					_legs_mouse_rad += clamped - raw_yaw
					raw_yaw = clamped
			head_yaw_offset = clampf(raw_yaw, -1.35, 1.35)
		elif captured and not classic_legs and NetworkManager.is_viewing_role(NetworkManager.Role.LEGS) \
				and NetworkManager.can_control_role(NetworkManager.Role.LEGS):
			_legs_mouse_rad += event.relative.x * look_speed * 0.0038


func react_comic(kind: String) -> void:
	if reduce_motion or _review_cam != null:
		return
	_comic.start(kind)
	if kind in ["win","loss"]:
		_take = 1.25


func _process(_delta: float) -> void:
	if _body_pivot == null:
		return
	if not active or _review_cam != null:
		_body_pivot.position = Vector3.ZERO
		_body_pivot.rotation = Vector3.ZERO
		return
	var f := 1.0 if DisplayServer.get_name() == "headless" else clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	_apply_render_interpolation(f)


func _apply_render_interpolation(fraction: float) -> void:
	if _body_pivot == null:
		return
	var externally_moved := global_position.distance_squared_to(_last_sim_pos) > 0.000001 \
		or absf(wrapf(rotation.y - _last_sim_yaw, -PI, PI)) > 0.0005
	if externally_moved:
		_smooth_pos = global_position
		_smooth_yaw = rotation.y
		_prev_phys_pos = global_position
		_prev_phys_yaw = rotation.y
		_last_sim_pos = global_position
		_last_sim_yaw = rotation.y
		_body_pivot.position = Vector3.ZERO
		_body_pivot.rotation = Vector3.ZERO
		return
	var end_pos := global_position if NetworkManager.is_host_or_solo() else _smooth_pos
	var end_yaw := rotation.y if NetworkManager.is_host_or_solo() else _smooth_yaw
	if _prev_phys_pos.distance_squared_to(end_pos) > NET_SNAP_DIST_SQ:
		_body_pivot.global_position = end_pos
		_body_pivot.global_rotation = Vector3(0.0, end_yaw, 0.0)
		return
	var f := clampf(fraction, 0.0, 1.0)
	var render_pos := _prev_phys_pos.lerp(end_pos, f)
	var render_yaw := lerp_angle(_prev_phys_yaw, end_yaw, f)
	_body_pivot.global_position = render_pos
	_body_pivot.global_rotation = Vector3(0.0, render_yaw, 0.0)
	if NetworkManager.can_control_role(NetworkManager.Role.HEAD):
		_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, head_yaw_offset, minf(1.0, 0.35 + 0.65 * f))


func _step_guest_snapshot(delta: float) -> void:
	if not _net_has_snapshot:
		_smooth_pos = global_position
		_smooth_yaw = rotation.y
		return
	_net_rx_age += delta
	var lead_t := minf(_net_rx_age, NET_EXTRAPOLATE_MAX)
	var decay := 1.0 - 0.5 * (lead_t / NET_EXTRAPOLATE_MAX)
	var predicted_pos := _net_target_pos + _net_target_vel * (lead_t * decay)
	var predicted_yaw := _net_target_yaw + _net_target_yaw_vel * (lead_t * decay)
	var a_pos := 1.0 - exp(-delta * NET_POS_RATE)
	var a_yaw := 1.0 - exp(-delta * NET_YAW_RATE)
	_smooth_pos = _smooth_pos.lerp(predicted_pos, a_pos)
	_smooth_yaw = lerp_angle(_smooth_yaw, predicted_yaw, a_yaw)
	if _review_cam == null:
		_body_pivot.global_position = _smooth_pos
		_body_pivot.global_rotation = Vector3(0.0, _smooth_yaw, 0.0)


func _physics_process(delta: float) -> void:
	# Releases can be consumed by an overlay midway through a gesture.
	if _touch.dragging or _touch.pressing:
		if not _can_handle():
			_joy_glove_drag = false
			_joy_glove_press = false
			cancel_glove()
		else:
			if _touch.dragging and not _joy_glove_drag and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				_touch.button(MOUSE_BUTTON_LEFT,false)
			if _touch.pressing and not _joy_glove_press and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
				_touch.button(MOUSE_BUTTON_RIGHT,false)
			if not _touch.dragging and not _touch.pressing:
				_free_pointer()
	if not active:
		if _take > 0. and _review_cam == null:
			_take = maxf(0.,_take-delta)
			_present_pose(delta)
		_smooth_pos = global_position
		_smooth_yaw = rotation.y
		_prev_phys_pos = global_position
		_prev_phys_yaw = rotation.y
		_last_sim_pos = global_position
		_last_sim_yaw = rotation.y
		if _body_pivot != null:
			_body_pivot.position = Vector3.ZERO
			_body_pivot.rotation = Vector3.ZERO
		return
	var host_mode := NetworkManager.is_host_or_solo()
	if host_mode and _body_pivot != null:
		_body_pivot.position = Vector3.ZERO
		_body_pivot.rotation = Vector3.ZERO
	_prev_phys_pos = global_position if host_mode else _smooth_pos
	_prev_phys_yaw = rotation.y if host_mode else _smooth_yaw
	_bump_cd = maxf(0.0, _bump_cd - delta)
	_wheel_cd = maxf(0.0, _wheel_cd - delta)

	var local_move := Vector2.ZERO
	var local_side := 0
	var local_sprint: bool = false
	var local_stance: int = 0
	var owns_legs := NetworkManager.can_control_role(NetworkManager.Role.LEGS)
	var owns_arms := NetworkManager.can_act_arms()
	var owns_head := NetworkManager.can_control_role(NetworkManager.Role.HEAD)
	var head_picking_pipe: bool = NetworkManager.is_viewing_role(NetworkManager.Role.HEAD) \
		and ground != null and ground.game != null and ground.game.mission.active \
		and ground.game.mission.cold and ground.game.mission.inside() and ground.game.mission.phase == 2
	var has_pad := GameProfile.Controls.has_gamepad()
	var lstick := GameProfile.Controls.joy_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) if has_pad else Vector2.ZERO
	var rstick := GameProfile.Controls.joy_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) if has_pad else Vector2.ZERO
	if owns_legs and not input_blocked and not choosing:
		if Input.is_key_pressed(KEY_W):
			local_move.y += 1.0
		if Input.is_key_pressed(KEY_S):
			local_move.y -= 1.0
		if classic_legs:
			if not head_picking_pipe:
				if Input.is_key_pressed(KEY_A):
					local_move.x -= 1.0
				if Input.is_key_pressed(KEY_D):
					local_move.x += 1.0
			if NetworkManager.is_viewing_role(NetworkManager.Role.LEGS):
				local_sprint = Input.is_key_pressed(KEY_SHIFT)
				local_side = int(Input.is_key_pressed(KEY_E)) - int(Input.is_key_pressed(KEY_Q))
		else:
			if not head_picking_pipe:
				local_side = int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A))
				if Input.is_key_pressed(KEY_LEFT):
					local_move.x -= 1.0
				if Input.is_key_pressed(KEY_RIGHT):
					local_move.x += 1.0
			if NetworkManager.is_viewing_role(NetworkManager.Role.LEGS):
				local_sprint = Input.is_key_pressed(KEY_SHIFT)
			if absf(_legs_mouse_rad) > 0.00001:
				var fine_mult := 0.54 if (ground != null and ground.on_plate(global_position)) else 1.0
				var rate := _legs_mouse_rad / maxf(delta * TURN_SPEED * fine_mult, 0.001)
				local_move.x = clampf(local_move.x + rate, -5.5, 5.5)
				_legs_mouse_rad = 0.0
		if has_pad:
			if absf(lstick.y) > 0.01:
				local_move.y = clampf(local_move.y - lstick.y, -1.0, 1.0)
			if not head_picking_pipe and absf(lstick.x) > 0.15:
				if classic_legs:
					local_move.x = clampf(local_move.x + lstick.x, -1.5, 1.5)
				else:
					local_side = clampi(local_side + (1 if lstick.x > 0.25 else (-1 if lstick.x < -0.25 else 0)), -1, 1)
			if NetworkManager.is_viewing_role(NetworkManager.Role.LEGS):
				if GameProfile.Controls.joy_trigger(JOY_AXIS_TRIGGER_LEFT) > 0.35:
					local_sprint = true
				if absf(rstick.x) > 0.01:
					local_move.x = clampf(local_move.x + rstick.x * 1.45 * look_speed, -5.5, 5.5)
	else:
		_legs_mouse_rad = 0.0
	# Gamepad analog look (Head) and tactile rub/squeeze (Arms)
	if has_pad and not input_blocked and not choosing:
		var inspecting_now: bool = ground != null and ground.game != null and ground.game.hud.inspection.visible
		if not inspecting_now and owns_head and NetworkManager.is_viewing_role(NetworkManager.Role.HEAD) and rstick != Vector2.ZERO:
			var y_sign := -1.0 if invert_y else 1.0
			head_pitch = clampf(head_pitch - rstick.y * y_sign * delta * 1.85 * look_speed, -0.78, 0.52)
			var raw_yaw := head_yaw_offset - rstick.x * delta * 2.35 * look_speed
			if not classic_legs and NetworkManager.is_solo and not NetworkManager.bot_test and owns_legs:
				var lim := 0.55 if absf(local_move.y) > 0.15 else 1.35
				if absf(raw_yaw) > lim:
					var cl := clampf(raw_yaw, -lim, lim)
					local_move.x = clampf(local_move.x + (cl - raw_yaw) / maxf(delta * TURN_SPEED, 0.001), -5.5, 5.5)
					raw_yaw = cl
			head_yaw_offset = clampf(raw_yaw, -1.35, 1.35)
		if _can_handle():
			var rt := GameProfile.Controls.joy_trigger(JOY_AXIS_TRIGGER_RIGHT)
			var want_press := rt > 0.35
			if want_press != _joy_glove_press:
				_joy_glove_press = want_press
				_touch.button(MOUSE_BUTTON_RIGHT, want_press)
			var want_drag := rstick.length() > 0.12
			if want_drag != _joy_glove_drag:
				_joy_glove_drag = want_drag
				_touch.button(MOUSE_BUTTON_LEFT, want_drag)
			if want_drag or want_press:
				_touch.move(rstick * delta * 540.0)
		elif _joy_glove_drag or _joy_glove_press:
			_joy_glove_drag = false
			_joy_glove_press = false
	# Opening the vote strip consumes turns, but must preserve a held row key.
	var high_key := GameProfile.Controls.key_for("stance_high")
	var space_blocked := high_key == KEY_SPACE and (dialogue_space_held or mishap_space_held)
	var high_pressed := not space_blocked and GameProfile.Controls.is_pressed("stance_high")
	var low_pressed := GameProfile.Controls.is_pressed("stance_low")
	if owns_legs and not input_blocked:
		if stance_toggle:
			var raw_dir := 1 if high_pressed else (-1 if low_pressed else 0)
			if raw_dir != 0 and raw_dir != _stance_key_prev:
				_wheel_stance = 0 if _wheel_stance == raw_dir else raw_dir
			_stance_key_prev = raw_dir
			local_stance = _wheel_stance
		else:
			_stance_key_prev = 0
			if high_pressed:
				_wheel_stance = 0
				local_stance = 1
			elif low_pressed:
				_wheel_stance = 0
				local_stance = -1
			else:
				local_stance = _wheel_stance
	else:
		_stance_key_prev = 0

	if NetworkManager.is_solo:
		# Keep wheel-selected posture or held key while switching to the torso to
		# pick up a high or low item. Releasing a held key restores neutral.
		if owns_legs:
			_solo_stance = local_stance
		elif input_blocked:
			_solo_stance = 0
		elif _wheel_stance != 0:
			_solo_stance = _wheel_stance
		elif (_solo_stance > 0 and not high_pressed) or (_solo_stance < 0 and not low_pressed):
			_solo_stance = 0
		local_stance = _solo_stance

	var local_tucked: bool = false
	if owns_arms and not input_blocked:
		if GameProfile.Controls.is_pressed("defend_tuck") and NetworkManager.is_viewing_role(NetworkManager.arms_actor_role()):
			local_tucked = true

	if owns_head and not input_blocked and NetworkManager.local_role == NetworkManager.Role.HEAD:
		if Input.is_key_pressed(KEY_J):
			head_yaw_offset = clampf(head_yaw_offset + delta * 2.1, -1.35, 1.35)
		if Input.is_key_pressed(KEY_L):
			head_yaw_offset = clampf(head_yaw_offset - delta * 2.1, -1.35, 1.35)

	if NetworkManager.is_host_or_solo():
		_net_legs_timeout -= delta
		_net_arms_timeout -= delta
		if NetworkManager.bot_test and not input_blocked:
			var bots = ground.game.bots
			if not owns_legs:
				local_move = Vector2.ZERO if choosing else bots.drive
				local_stance = bots.stance
			if not owns_arms:
				local_tucked = bots.tuck
		elif not NetworkManager.is_solo:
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
			var send_state := true
			if NetworkManager.via_relay:
				_relay_sync_cd -= delta
				if _relay_sync_cd > 0.0:
					send_state = false
				else:
					_relay_sync_cd = 0.04
			if send_state:
				_rpc_sync_state.rpc(
					round_id, global_position, rotation.y, mustache_glitch, eye_glitch, mouth_glitch,
					height_offset, _stance_target, arm_reach, arms_tucked, head_yaw_offset
				)

	else:
		var send_input := true
		if NetworkManager.via_relay:
			_relay_sync_cd -= delta
			var legs_sig := Vector4i(signi(int(roundf(local_move.y * 10.0))), int(local_sprint), local_stance, local_side)
			var changed := (owns_legs and legs_sig != _relay_last_legs_sig) or (owns_arms and local_tucked != _relay_last_tucked)
			if _relay_sync_cd <= 0.0 or changed:
				_relay_sync_cd = 0.04
				_relay_last_legs_sig = legs_sig
				_relay_last_tucked = local_tucked
			else:
				send_input = false
		if send_input:
			if owns_legs:
				_rpc_send_legs_input.rpc_id(1, round_id, local_move, local_sprint, local_stance, local_side)
			if owns_arms:
				_rpc_send_arms_input.rpc_id(1, round_id, local_tucked)
			if owns_head:
				_rpc_send_head_yaw.rpc_id(1, round_id, head_yaw_offset)
		_step_guest_snapshot(delta)
		_client_side_cues()

	if NetworkManager.is_host_or_solo():
		_smooth_pos = global_position
		_smooth_yaw = rotation.y
	_last_sim_pos = global_position
	_last_sim_yaw = rotation.y
	_present_pose(delta)


func _client_side_cues() -> void:
	var cue_pos := _smooth_pos if _net_has_snapshot else global_position
	var moved: float = (cue_pos - _client_prev_pos).length()
	# Measure signed forward and lateral strides from the smoothed visual trajectory.
	var motion := cue_pos - _client_prev_pos if moved < 1.0 else Vector3.ZERO
	var stride := Vector2(global_basis.x.dot(motion),-global_basis.z.dot(motion))
	var tick := get_physics_process_delta_time()
	_client_stride = _client_stride.lerp(stride/tick,1.-exp(-tick*8.))
	_client_prev_pos = cue_pos
	if moved > 0.003 and moved < 1.0:
		velocity = velocity.lerp((-global_transform.basis.z) * minf(MOVE_SPEED, moved * 60.0), 0.3)
		_step_accum += moved
		if _step_accum > 0.45:
			_step_accum = 0.0
			_step_side = -_step_side
			_half_step = not _half_step
			var fast := _client_stride.length() > MOVE_SPEED*1.15
			if _half_step:
				SoundFX.play_step(fast)
				if NetworkManager.is_viewing_role(NetworkManager.Role.LEGS):
					GameProfile.rumble(0.18 if fast else 0.07, 0.12 if fast else 0.0, 0.05)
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


# Knockback obeys the same locks as manual steering. Never call steer twice
# in one tick: the conveyor, pressure and stumble clocks all advance there.
func _allowed_push() -> Vector3:
	if comic_push.is_zero_approx() or not comic_push.is_finite() or input_blocked or at_register or briefing:
		return Vector3.ZERO
	var push := Vector3(comic_push.x,0.,comic_push.z)
	if ground == null:
		return push
	var game = ground.game
	if not game.playing or game.training or game.reviewing or not game.departed:
		return Vector3.ZERO
	var mission = game.mission
	if mission.active:
		if mission.step == 3 or mission._stun > 0. or (mission.phase > 0 and mission.inside()):
			return Vector3.ZERO
		if mission.cold and mission.hazard(global_position) == "press" and mission.press_down() and global_position.z < .6:
			push.z = minf(0.,push.z)
	elif ground._crossing or ground._recover > 0.:
		return Vector3.ZERO
	return push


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
	# Keep the impulse separate from motor acceleration. Otherwise a sustained
	# gust compounds each tick and leaves permanent speed after the rescue.
	var push := _allowed_push()
	var motor := velocity
	if not push.is_zero_approx():
		var horizontal := Vector3(velocity.x,0.,velocity.z) + push
		velocity = horizontal.limit_length(MOVE_SPEED*SPRINT_MULT) + Vector3.UP*motor.y
	move_and_slide()
	if not push.is_zero_approx():
		for i in get_slide_collision_count():
			var normal := get_slide_collision(i).get_normal()
			if motor.dot(normal) < 0.:
				motor = motor.slide(normal)
		velocity = motor
	var moved_dist: float = (global_position - prev_pos).length()
	if moved_dist > 0.005:
		_step_accum += moved_dist
		if _step_accum > 0.45:
			_step_accum = 0.0
			_step_side = -_step_side
			_half_step = not _half_step
			if _half_step:
				SoundFX.play_step(sprint)
				if NetworkManager.is_viewing_role(NetworkManager.Role.LEGS):
					GameProfile.rumble(0.18 if sprint else 0.07, 0.12 if sprint else 0.0, 0.05)
			var right: Vector3 = global_transform.basis.x
			var fwd: Vector3 = -global_transform.basis.z
			footstep_vibration.emit(global_position + right * _step_side * 0.19 + fwd * 0.25, sprint, rotation.y, _step_side)

	if is_on_wall() and _bump_cd <= 0.0 and (absf(move_in.y) > 0.15 or side_in != 0 or not push.is_zero_approx()):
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
	var actual := get_real_velocity() if active and delta > 0. else Vector3.ZERO
	var stride := Vector2(actual.dot(global_basis.x),-actual.dot(global_basis.z))
	if not NetworkManager.is_host_or_solo() and active:
		stride = _client_stride
	var speed := minf(stride.length(),MOVE_SPEED*SPRINT_MULT)
	var walk_amp: float = clampf(speed / MOVE_SPEED, 0.0, 1.0)
	_walk_phase += speed * delta * 3.5
	var motion := 0.0 if reduce_motion else 1.0
	var bob: float = sin(_walk_phase * 2.0) * 0.032 * walk_amp * motion
	var sway_roll: float = cos(_walk_phase) * 0.016 * walk_amp * motion
	var yaw_vel: float = wrapf(rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.0001)
	_prev_yaw = rotation.y
	_yaw_lag = lerpf(_yaw_lag, clampf(yaw_vel, -3.0, 3.0) * motion, minf(1.0, delta * 8.0))
	if not reduce_motion:
		_comic.advance(delta,comic_lean if active else Vector2.ZERO,stride,_yaw_lag)
	var hips := _comic.hips
	var tip := _comic.top

	var shake_x: float = sin(_time * 68.0) * _shake_amount + _recoil.y * 2.
	var shake_y: float = cos(_time * 54.0) * _shake_amount - _recoil.x * 2.

	# smoothed lens state
	_lens_tension = lerpf(_lens_tension, 1.0 if _staff_watching else 0.0, minf(1.0, delta * (5.0 if _staff_watching else 2.2)))
	_lens_flash = maxf(0.0, _lens_flash - delta * 3.2)
	var danger: float = clampf((_nervous_level - 0.45) / 0.55, 0.0, 1.0)
	for cam in [cam_head, cam_arms]:
		var lens: ShaderMaterial = cam.get_meta("lens", null)
		if lens != null:
			lens.set_shader_parameter("tension", _lens_tension if cam == cam_head else _lens_tension * 0.5)
			lens.set_shader_parameter("danger", danger)
			lens.set_shader_parameter("flash", _lens_flash * 0.5)
			lens.set_shader_parameter("flash_color", _lens_flash_col)

	_head_pivot.position.y = 2.12 + height_offset + bob
	_arms_view_pivot.position.y = 1.32 + height_offset + bob * 0.7

	# ------------------------------------------------ HEAD
	var tremble: float = _nervous_level * 0.004 * motion
	_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, head_yaw_offset, minf(1.0, delta * 12.0))
	# Only the exterior pivots tilt. The physical capsule and grab marker
	# remain upright even during a stumble or a partner's rescue.
	_outside.Coat.rotation = Vector3(hips.y*.13,0.,hips.x*.15)
	_outside.Coat.position.y = .25 + _comic.hop*.11
	_outside.Coat.scale.y = 1.0 + (height_offset + bob)*.47 - _recoil.x - _comic.squash*.073
	var bow := _comic.squash if _comic.kind == "bow" else 0.
	_outside.Captain.rotation = Vector3(-head_pitch*.53+tip.y*.18+bow*.48,_head_pivot.rotation.y*.6,sway_roll+tip.x*.14)
	_outside.CaptainEyes.scale.y = 1.-.90*_comic.blink
	_outside.Fedora.position.y = .292 + _comic.hop*.115 + bow*.06
	_outside.Fedora.rotation.x = bow*.27
	_outside.Fedora.rotation.z = (tip.x-hips.x)*.16
	_outside.Wave.rotation.z = .09 + sin(_time*4.)*.14*motion - arm_reach*.25 - hips.x*.33 - _comic.reach*.51
	_outside.Carry.rotation.x = arm_reach*.35 + hips.y*.26 + _comic.reach*.33
	cam_head.rotation.x = clampf(head_pitch,-1.32,1.1) + shake_y * 0.6 + sin(_time * 31.0) * tremble
	cam_head.rotation.z = sway_roll + shake_x * 0.5 - _yaw_lag * 0.012 - tip.x*.031
	cam_head.rotation.x -= tip.y*.028
	cam_head.fov = 76.0 + _fov_kick + (-_lens_tension * 3.5 + walk_amp * 1.2) * motion

	var panic: float = clampf((_nervous_level - 0.45) / 0.55, 0.0, 1.0)
	var panic_jitter: float = sin(_time * 36.0) * 0.011 * panic * motion
	_brim.position = BRIM_REST + Vector3(-tip.x*.035, -_lens_tension * 0.035 + bob * 0.5 - _comic.squash*.066 + _comic.hop*.034 - bow*.054 + absf(panic_jitter) * 1.4, 0.0)
	_brim.rotation.z = -_yaw_lag * 0.02 + tip.x*.092 + panic_jitter * 2.4
	for ci in range(_collar.size()):
		var flap: Node3D = _collar[ci]
		var sx: float = -1.0 if ci == 0 else 1.0
		flap.position = Vector3(sx * 0.66 + _yaw_lag * 0.012 + sx * panic_jitter, -0.50 - bob * 1.4 + _lens_tension * 0.03, -0.60)
		flap.position.y += _comic.squash*.084 + sx*hips.x*.055
	for ai in range(_antennae.size()):
		var ant: Node3D = _antennae[ai]
		var asx: float = -1.0 if ai == 0 else 1.0
		if panic <= 0.01:
			ant.visible = false
			ant.scale = Vector3(1.0, 0.01, 1.0)
		else:
			ant.visible = true
			var wob := sin(_time * (13.0 + panic * 14.0) + float(ai) * 2.1) * (0.28 * panic) * motion
			ant.position = Vector3(asx * (0.24 + panic * 0.04), 0.54 - panic * 0.14, -0.56)
			ant.scale = Vector3(1.0, 0.35 + panic * 0.65, 1.0)
			ant.rotation = Vector3(wob * 0.45, 0.0, asx * (0.18 + panic * 0.24) + wob)
	if breakdown_tier >= 2 and active and not reduce_motion:
		_sweat_cd -= delta
		if _sweat_cd <= 0.0:
			_sweat_cd = 1.15
			VfxManager.spawn_sweat_drops(self, global_position + Vector3.UP * 2.08 - global_basis.z * 0.35, 5)
	else:
		_sweat_cd = 0.0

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

	if _fp_button != null and _fp_btn_t > 0.0:
		_fp_btn_t = maxf(0.0, _fp_btn_t - delta)
		_fp_btn_vel.y -= 3.6 * delta
		_fp_button.position += _fp_btn_vel * delta
		_fp_button.rotation += Vector3(14.0, 9.0, 11.0) * delta
		if _fp_btn_t <= 0.0:
			_fp_button.visible = false

	if _duo_carry != null and _duo_carry.visible:
		_duo_tuck_blend = lerpf(_duo_tuck_blend, 1.0 if arms_tucked else 0.0, minf(1.0, delta * 14.0))
		_duo_shake_t = maxf(0.0, _duo_shake_t - delta)
		_duo_temp_t = maxf(0.0, _duo_temp_t - delta)
		var temp_glow := _duo_temp_sign * clampf(_duo_temp_t / 0.65, 0.0, 1.0)
		if _duo_glove_paint != null:
			_duo_glove_paint.set_shader_parameter(&"contact_heat", temp_glow)
		var shake_env := clampf(_duo_shake_t / 0.16, 0.0, 1.0) * motion
		var duo_sx := sin(_duo_shake_t * 46.0) * 0.14 * shake_env
		var duo_sr := cos(_duo_shake_t * 46.0) * 0.24 * shake_env
		var duo_lean := clampf(load_sway, -1.0, 1.0) * (0.45 if reduce_motion else 1.0)
		var duo_bob := -absf(sin(_walk_phase)) * 0.045 * walk_amp * motion + sin(_time * 2.5) * 0.012 * motion
		var squeeze := absf(temp_glow) * 0.025
		_duo_carry.position = Vector3(
			-_yaw_lag * 0.008 + duo_lean * 0.018 + duo_sx * 0.16,
			-0.04 + duo_bob * 0.16 - _duo_tuck_blend * 0.12,
			-0.06 + _duo_tuck_blend * 0.04
		)
		_duo_carry.rotation = Vector3(_duo_tuck_blend * 0.44, 0.0, -duo_lean * 0.14 + duo_sr)
		if _duo_left_hand != null:
			_duo_left_hand.position.x = -0.28 + squeeze
		if _duo_right_hand != null:
			_duo_right_hand.position.x = 0.28 - squeeze
		var duo_curl := 0.94 if (_duo_shake_t > 0.0 or _duo_temp_t > 0.0) else 0.78
		for dp in _duo_palms:
			dp.set_blend_shape_value(0, duo_curl)

	# ------------------------------------------------ TORSO
	var holding: bool = not held_item_spec.is_empty()
	var handling := holding and _can_handle()
	if handling:
		_touch.update(delta,reduce_motion)
		Cloud.respond(_held_cloud,_touch)
	# Hand feedback stays on this seat. The same cloud never acquires a tint.
	var warmth := maxf(0.,_touch.contact_heat) if handling else 0.
	var chill := maxf(0.,-_touch.contact_heat) if handling else 0.
	var strain := _touch.strain if handling else 0.
	var beat := _touch.wrist_beat if handling else 0.
	_glove_paint.set_shader_parameter(&"contact_heat",warmth*(1.-.12*beat)-chill)
	var height := _touch.lift-.144*strain
	var tremor := .012*chill*beat+.004*strain*sin(_time*36.)*motion
	var breathe: float = sin(_time * 2.4) * 0.010 * motion
	var target: Vector3 = HAND_REST + Vector3(0.0, breathe, 0.0)
	if arms_tucked:
		target = HAND_TUCK
	elif holding:
		if _lining.visible and _pickup_age < .32:
			var draw_in := smoothstep(0.,.28,_pickup_age+delta)
			_lining.material_override.set_shader_parameter("draw_in",1. if reduce_motion else draw_in)
		_pickup_age = minf(1.,_pickup_age+delta)
		var settle := sin(smoothstep(0.,.66,_pickup_age)*PI)
		var carry := .01*sin(_time*2.6) - absf(sin(_walk_phase))*walk_amp*.025
		target = HAND_HOLD + Vector3(0.,height+(carry-.035*settle)*motion+.026*warmth*beat,0.)
	# thrust on grab / place
	var thrust: float = sin(clampf(arm_reach, 0.0, 1.0) * PI * 0.5)
	target += Vector3(0.0 if holding else -0.07 * thrust, 0.07 * thrust, -0.20 * thrust)
	var curl := minf(1.,.74+.26*_touch.squeeze+.19*strain) if holding else .16+sin(_time*2.4)*.07*motion
	curl = lerpf(curl,.60,_extension)
	_grip = lerpf(_grip, curl, minf(1.0, delta * 13.0))
	for palm in _palms:
		palm.set_blend_shape_value(0, _grip)
	var walk_swing: float = sin(_walk_phase) * 0.022 * walk_amp * motion
	# Tilt both hands around the load. Only the view model moves, never the grab point.
	var lean := clampf(load_sway,-1.,1.) * (.45 if reduce_motion else 1.) if holding else 0.0
	if holding:
		lean = clampf(lean + hips.x*.44,-1.,1.)
	for hi in range(2):
		var hs: float = -1.0 if hi == 0 else 1.0
		var t: Vector3 = Vector3(target.x * hs, target.y, target.z)
		if holding and not arms_tucked:
			# Opposite wrist travel rolls the same load between the palms.
			t.z -= hs*.073*_touch.slide
			t.x -= hs*(.019*_touch.squeeze+.060*_touch.squash)
			t.x += _touch.sway.x*.050
			t.y += _touch.sway.y*.045 + hs*_touch.friction*.016
			t.y += .026*_touch.sweep*hs
			t.z += _touch.trail*.020 + strain*.058
			t.x += hs*(.019*chill-.018*strain-.012*warmth)
			t.y -= hs*.020*strain
		t.x += -_yaw_lag * 0.02 + lean * .095
		t.y -= lean * hs * .052
		t.y += absf(sin(_walk_phase + (0.0 if hi == 0 else PI))) * 0.02 * walk_amp * motion
		t.z += walk_swing * hs
		if not arms_tucked:
			t.y += absf(_comic.reach)*.056 + _comic.hop*.039
			t.z -= hips.y*.05
			if not holding:
				t.x += hips.x*.074 - hs*_comic.reach*.062
				t.y += hs*_comic.scissor*.11
				t.z -= _comic.reach*.082
		if _extension > 0.:
			var around := Vector3(_reach_center.x+hs*.207,_reach_center.y-.071,-.77)
			t = t.lerp(around,_extension)
		var apivot: Node3D = _left_arm_pivot if hi == 0 else _right_arm_pivot
		apivot.position = _spring(hi, t, delta)
		# A cold reflex is faster than the wrist spring. Do not damp it a second time.
		apivot.position += Vector3(tremor*.54,hs*tremor,0.)
		var palm_in := .18+.1*_touch.squeeze if holding else .08
		var pitch := .24+height*.45+_touch.sway.y*.15 if holding else .35
		pitch += .09*chill-.09*strain
		palm_in = lerpf(palm_in,.22,_extension)
		pitch = lerpf(pitch,.36,_extension)
		apivot.rotation.y = lerpf(apivot.rotation.y, hs*palm_in - .25*_touch.slide, minf(1.,delta*14.))
		apivot.rotation.x = lerpf(apivot.rotation.x, pitch + thrust*.16, minf(1.,delta*12.))
		var tilt := -.73+.26*_touch.squeeze+.17*_touch.squash+_touch.sway.x*.11 if holding else .25
		tilt += .18*chill-.15*warmth-.30*strain
		tilt = lerpf(tilt,-.63,_extension)
		apivot.rotation.z = lerpf(apivot.rotation.z, hs*(tilt+_yaw_lag*.03)-lean*.18, minf(1.,delta*20.))

	_held_item_holder.rotation.y = _touch.turn
	_held_item_holder.rotation.z = lerpf(_held_item_holder.rotation.z, -lean * .18, minf(1.,delta*10.))
	if holding:
		var midpoint := (_left_arm_pivot.position + _right_arm_pivot.position) * 0.5
		_held_item_holder.position = midpoint + CLOUD_OFFSET

	cam_arms.rotation.x = -.06 + shake_y * 0.5
	cam_arms.rotation.z = sway_roll * 0.8 + shake_x * 0.5 - _yaw_lag * 0.01
	cam_arms.fov = 72.0 + _fov_kick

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

func next_face_glitch() -> String:
	var best := ""
	var best_val := 0.05
	if eye_glitch > best_val:
		best = "eyes"
		best_val = eye_glitch
	if mustache_glitch > best_val:
		best = "mustache"
		best_val = mustache_glitch
	if mouth_glitch > best_val:
		best = "mouth"
		best_val = mouth_glitch
	return best


func trigger_head_fix_next() -> bool:
	var kind := next_face_glitch()
	if kind.is_empty():
		return false
	trigger_head_fix_face(kind)
	return true


func trigger_head_fix_face(glitch_kind: String) -> void:
	if not active or input_blocked or not NetworkManager.can_control_role(NetworkManager.Role.HEAD):
		return
	if NetworkManager.is_host_or_solo():
		_do_fix_face(glitch_kind)
	else:
		_rpc_fix_face.rpc_id(1, round_id, glitch_kind)


func trigger_arms_grab_or_pay() -> void:
	if not active or input_blocked or arms_tucked or not NetworkManager.can_act_arms():
		return
	if NetworkManager.is_host_or_solo():
		_do_arms_grab_or_pay()
	else:
		_rpc_arms_grab_or_pay.rpc_id(1, round_id)


func trigger_arms_place() -> void:
	if not active or input_blocked or arms_tucked or not NetworkManager.can_act_arms():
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


func _accept_arms_input(id: int) -> bool:
	return active and round_id == id and NetworkManager.remote_owns_arms_actor()


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_send_legs_input(id: int, mv: Vector2, spr: bool, stance_in: int, side_in: int = 0) -> void:
	if _accept_input(id, NetworkManager.Role.LEGS) and mv.is_finite():
		_net_legs_move = Vector2(clampf(mv.x, -5.5, 5.5), clampf(mv.y, -1.0, 1.0))
		_net_legs_side = clampi(side_in,-1,1)
		_net_legs_sprint = spr
		_net_legs_stance = clampi(stance_in, -1, 1)
		_net_legs_timeout = 0.35


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_send_arms_input(id: int, tucked: bool) -> void:
	if _accept_arms_input(id):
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
	if _accept_arms_input(id) and not arms_tucked:
		_do_arms_grab_or_pay()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_arms_place(id: int) -> void:
	if _accept_arms_input(id) and not arms_tucked:
		_do_arms_place()


@rpc("authority", "call_remote", "unreliable")
func _rpc_bump(id: int, pos: Vector3) -> void:
	if active and id == round_id:
		impact(.92,to_local(pos).x*2.)
		react_comic("bump")
		bump_vibration.emit(pos)
		SoundFX.play_wobble()
		GameProfile.rumble(0.32, 0.48, 0.12)
		if get_parent() is Node3D:
			VfxManager.spawn_comic_word(get_parent() as Node3D, pos + Vector3.UP * 0.45, "bonk", 0.92)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_state(
	id: int, pos: Vector3, yaw: float, m_g: float, e_g: float, mo_g: float,
	h_off: float, stance_target: float, reach: float, tucked: bool, h_yaw: float
) -> void:
	_apply_sync_state(id, pos, yaw, m_g, e_g, mo_g, h_off, stance_target, reach, tucked, h_yaw, -1)


func _apply_sync_state(
	id: int, pos: Vector3, yaw: float, m_g: float, e_g: float, mo_g: float,
	h_off: float, stance_target: float, reach: float, tucked: bool, h_yaw: float,
	rx_usec: int = -1
) -> void:
	if not active or id != round_id or not pos.is_finite() or not is_finite(yaw):
		return
	# Keep authoritative gameplay coordinates & shelf stance immediate on every peer.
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
	_last_sim_pos = pos
	_last_sim_yaw = yaw
	var now_usec := Time.get_ticks_usec() if rx_usec < 0 else rx_usec
	var teleport := (not _net_has_snapshot) \
		or _smooth_pos.distance_squared_to(pos) > NET_SNAP_DIST_SQ \
		or _net_target_pos.distance_squared_to(pos) > NET_SNAP_DIST_SQ
	if teleport:
		_net_has_snapshot = true
		_net_target_pos = pos
		_net_target_yaw = yaw
		_net_target_vel = Vector3.ZERO
		_net_target_yaw_vel = 0.0
		_net_rx_age = 0.0
		_net_last_rx_usec = now_usec
		_smooth_pos = pos
		_smooth_yaw = yaw
		_prev_phys_pos = pos
		_prev_phys_yaw = yaw
		_client_prev_pos = pos
		if _body_pivot != null:
			_body_pivot.position = Vector3.ZERO
			_body_pivot.rotation = Vector3.ZERO
		return
	var elapsed_usec := maxi(16667, now_usec - _net_last_rx_usec)
	var dt_pkt := clampf(elapsed_usec / 1000000.0, 1.0 / 60.0, 0.25)
	var raw_vel := ((pos - _net_target_pos) / dt_pkt).limit_length(MOVE_SPEED * SPRINT_MULT * 1.25)
	var raw_w := clampf(wrapf(yaw - _net_target_yaw, -PI, PI) / dt_pkt, -TURN_SPEED * 1.5, TURN_SPEED * 1.5)
	_net_target_vel = _net_target_vel.lerp(raw_vel, 0.65)
	_net_target_yaw_vel = lerpf(_net_target_yaw_vel, raw_w, 0.65)
	_net_target_pos = pos
	_net_target_yaw = yaw
	_net_rx_age = 0.0
	_net_last_rx_usec = now_usec
	if absf(wrapf(yaw - _smooth_yaw, -PI, PI)) > NET_SNAP_YAW:
		_smooth_yaw = yaw
		_prev_phys_yaw = yaw
	if _review_cam == null and _body_pivot != null:
		_body_pivot.global_position = _smooth_pos
		_body_pivot.global_rotation = Vector3(0.0, _smooth_yaw, 0.0)
