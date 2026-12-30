extends Node3D

## Root game controller for Totally Earthling! — Full Visual, Shader & VFX Overhaul!
## - Bright sunlit PEAK sky, warm lighting, volumetric sunbeams & GPUParticles3D VFX
## - Live GPU Acoustic Floor Sonar sync for LEGS [3]
## - Juicy comic sparkle bursts, checkout confetti fountain, camera FOV kicks & screen shake!

const MartBuilderScript = preload("res://scripts/MartBuilder.gd")
const TrenchcoatRigScript = preload("res://scripts/TrenchcoatRig.gd")
const HudUIScript = preload("res://scripts/HudUI.gd")
const LobbyUIScript = preload("res://scripts/LobbyUI.gd")
const MartDecorScript = preload("res://scripts/MartDecor.gd")
const Relay = preload("res://scripts/CrewRelay.gd")
const CoatStyle = preload("res://scripts/CoatStyle.gd")
const RankScore = preload("res://scripts/RankScore.gd")

const PRACTICE_POS := Vector3(-4.9,0.1,-3.8)
const SPAWN_POS := Vector3(-4.5, 0.1, 8.8)
const CHECKOUT_RADIUS := 3.1
const REACH_RADIUS := 3.1

signal round_finished(victory: bool, elapsed: float, target_name: String)

var mart: MartBuilderScript
var rig: TrenchcoatRigScript
var hud: HudUIScript
var lobby: LobbyUIScript

var grade := preload("res://scripts/SceneGrade.gd").new()
var mission := preload("res://scripts/EncoreMission.gd").new()
var journey := preload("res://scripts/Journey.gd").new()
var training := false
var walking := false
var _selected_level := 0
var _level_floor := 0
var _bonus_layout := -1
var cover := preload("res://scripts/CoverAct.gd").new()
var mishaps := preload("res://scripts/Mishaps.gd").new()
var playing: bool = false
var match_ended: bool = false
var item_on_belt: bool = false
var paid: bool = false
var suspicion: float = 0.0
var peak_suspicion: float = 0.0
var elapsed_sec: float = 0.0
var belt_scanned: bool = false
var reviewing := false
var _review_left := 0.
var _caught_left := 0.
var wrong_count: int = 0
var fixes_count: int = 0
var input_blocked: bool = false:
	set(value):
		input_blocked = value
		if rig != null:
			rig.input_blocked = value
			if value:
				rig.cancel_glove()
				probe.cancel()
		if value and hud != null:
			hud.inspection.clear()
		if value:
			_inspect_hold_x = false
			_head_rmb_down = false
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if value and team != null and team.game != null:
			team._cancel()

var match_seed: int = 1
var target_spec: Dictionary = {}
var held_item_node: Node3D = null
var belt_item_node: Node3D = null

var _alert_sfx_cd: float = 0.0
var _staff_watching: bool = false
var _nearest_staff_dist: float = 99.0
var _lobby_cam: Camera3D
var _lobby_t: float = 0.0
var _watch_dir: int = 0
var _watch_alert: float = 0.0
var dev_freeze_suspicion: bool = false
var _snapshot_cd: float = 0.0
var difficulty := 0
var run_stage := 0
var run_clears := 0
var run_time := 0.
var run_s_chain := true
var _orders: Array[int] = []
var _last_victory := false
var _in_preparation := false
var _after_preparation: Callable
var balance := 0.
var _sway := 0.
var _last_yaw := 0.
var _bump_recovery := 0.
var _balance_warning := false
var _last_ping := {}
var drops := 0
var relay := Relay.new()
var team := preload("res://scripts/AisleTeam.gd").new()
var probe := preload("res://scripts/GloveProbe.gd").new()
var parcel := preload("res://scripts/ParcelRelay.gd").new()
var bots := preload("res://scripts/BotCrew.gd").new()
var ground := preload("res://scripts/Footwork.gd").new()
var stomp_cooldown := 0.0
var _echoes := PackedVector2Array()
var _echo_origin := Vector2.ZERO
var departed := false
var finish_reason := ""
var _danger_time := 0.0
var _last_warning := 31
var _latched_pos := Vector3.ZERO
var _inspect_hold_x := false
var _head_rmb_down := false
var _head_rmb_drag := 0.0
var duo_temp_id := ""
var duo_felt_id := ""


func _ready() -> void:
	_setup_environment()
	_setup_world()
	_setup_ui()
	bots.game = self
	mishaps.setup(self)
	cover.setup(self)
	NetworkManager.game_started.connect(_start_match)
	NetworkManager.preparation_changed.connect(_on_preparation_changed)
	NetworkManager.session_interrupted.connect(_return_to_lobby)
	NetworkManager.regrouped.connect(_return_to_room)
	if OS.get_cmdline_user_args().has("--bot-test"):
		if OS.get_cmdline_user_args().has("--arms"):
			NetworkManager.start_bot_test.call_deferred(NetworkManager.Role.ARMS)
		else:
			lobby.show_bot_test()
	if not OS.has_feature("editor"):
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots"):
			var cap: Node = load("res://scripts/DevCapture.gd").new()
			cap.main = self
			add_child(cap)
			break


func _fit_world_resolution() -> void:
	# Supersample the 3D world only. Keep the HUD, input coordinates and
	# higher-resolution windows native. Bound pixel cost on ultrawide displays.
	var window := get_window()
	var pixels := window.size.x * window.size.y
	if pixels > 0:
		window.scaling_3d_scale = clampf(sqrt(2304.0 * 1296.0 / pixels), 1.0, 1.25)


func _setup_environment() -> void:
	get_window().size_changed.connect(_fit_world_resolution)
	_fit_world_resolution()
	# Soft storybook daylight: warm key sun through skylights/windows, cool lavender fill,
	# gentle AO + bloom, filmic tonemap tuned so cream walls never clip to white.
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.62, 0.95)
	sky_mat.sky_horizon_color = Color(0.80, 0.92, 0.99)
	sky_mat.sky_curve = 0.09
	sky_mat.ground_bottom_color = Color(0.56, 0.80, 0.56)
	sky_mat.ground_horizon_color = Color(0.80, 0.92, 0.94)
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.08
	sky_mat.sky_energy_multiplier = 0.85
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.84, 0.98)
	env.ambient_light_energy = 0.44
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.6
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssao_light_affect = 0.25
	env.ssil_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.93, 1.0)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env_node.environment = env
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = MartDecorScript.SUN_ROT_DEG
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.95, 0.84)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	# Cover the playable diagonal with a close and a far cascade. Four
	# passes were re-submitting the entire store beyond its far wall.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = .30
	sun.directional_shadow_max_distance = 36.0
	sun.light_angular_distance = 1.2
	add_child(sun)
	grade.setup(self,env,sun)


func _setup_world() -> void:
	mart = MartBuilderScript.new()
	add_child(mart)
	target_spec = mart.build_mart(101)

	rig = TrenchcoatRigScript.new()
	rig.name = "TrenchcoatRig"  # RPC paths must match regardless of generated scenery.
	add_child(rig)
	grade.apply(1,rig)
	team.name = "AisleTeam"
	add_child(team)
	probe.name = "GloveProbe"
	probe.game = self
	add_child(probe)
	parcel.name = "ParcelRelay"
	parcel.game = self
	add_child(parcel)
	journey.name = "Journey"
	journey.game = self
	add_child(journey)
	mission.name = "FieldMission"
	mission.game = self
	add_child(mission)
	add_child(ground)
	ground.configure(self)
	rig.ground = ground
	rig.visible = false
	rig.reset_rig(SPAWN_POS)
	rig.action_grab_or_pay_requested.connect(_on_grab_or_pay_requested)
	rig.action_place_requested.connect(_on_place_requested)
	rig.face_glitch_fixed.connect(_on_face_glitch_fixed)
	rig.bump_vibration.connect(_on_rig_bump_vibration)
	rig.footstep_vibration.connect(_on_rig_footstep_vibration)
	rig.face_glitch_started.connect(_on_face_glitch_started)
	rig.disguise_breakdown.connect(_on_disguise_breakdown)
	mart.item_scanned.connect(_on_item_scanned)
	_connect_npcs()

	# slow orbiting showcase camera behind the lobby
	_lobby_cam = Camera3D.new()
	_lobby_cam.fov = 58.0
	_lobby_cam.cull_mask = 1 | 16
	add_child(_lobby_cam)
	_lobby_cam.current = true


func _connect_npcs() -> void:
	for npc in mart.staff_npcs:
		if not npc.became_alert.is_connected(_on_npc_became_alert):
			npc.became_alert.connect(_on_npc_became_alert)


func _on_npc_became_alert(npc: Node3D) -> void:
	if not playing or match_ended:
		return
	rig.impact(.56,signf(rig.to_local(npc.global_position).x))
	VfxManager.ring_pop(self, npc.global_position + Vector3(0.0, 2.4, 0.0), Color(1.0, 0.4, 0.3), 0.9, 0.35)


func _on_face_glitch_started(_glitch_kind: String) -> void:
	if playing and not match_ended:
		SoundFX.play_slip()


func _on_disguise_breakdown(tier: int, world_pos: Vector3) -> void:
	if playing and not match_ended and not training:
		VfxManager.spawn_button_pop(self, world_pos, tier)
		SoundFX.play_slip()


func _on_item_scanned() -> void:
	if playing and not match_ended and item_on_belt and not belt_scanned and not paid and NetworkManager.is_host_or_solo():
		var version := relay.revision+1
		if not NetworkManager.is_solo:
			_rpc_scan_complete.rpc(match_seed,version)
		_rpc_scan_complete(match_seed,version)


@rpc("authority", "call_remote", "reliable")
func _rpc_scan_complete(round_id: int, version: int) -> void:
	if not _in_round(round_id) or not item_on_belt or paid or reviewing or version <= relay.revision:
		return
	relay.revision = version
	relay.tuned = false
	belt_scanned = true
	stomp_cooldown = 0.0
	_echoes.clear()
	rig.flash_lens(Color(1.0, 0.45, 0.4), 0.25)


func _setup_ui() -> void:
	hud = HudUIScript.new()
	add_child(hud)
	hud.restart_requested.connect(_restart_match)
	hud.regroup_requested.connect(_regroup)
	hud.run_requested.connect(_start_run)
	hud.encore_requested.connect(_start_encore)
	hud.continue_requested.connect(_continue_run)
	hud.lobby_requested.connect(_return_to_lobby)
	hud.face_fix_clicked.connect(_on_hud_face_fix_clicked)
	hud.team_input.connect(_team_input)
	hud.inspection.face_discovered.connect(_on_pack_face_discovered)
	hud.inspection.on_right_click = _on_inspection_right_click

	lobby = LobbyUIScript.new()
	lobby.name = "Lobby"
	add_child(lobby)
	lobby.show_lobby()


func _on_preparation_changed() -> void:
	if NetworkManager.is_solo:
		_after_preparation = Callable()
		rig.set_style(CoatStyle.selected())
	else:
		rig.set_style(NetworkManager.coat_style)
	if _in_preparation == NetworkManager.preparing:
		return
	_in_preparation = NetworkManager.preparing
	if _in_preparation:
		if playing:
			_stop_round(true)
		hud.hide_end_screen()
		lobby.show_preparation()
		SoundFX.score.enter("tailor")


func _start_match() -> void:
	if not NetworkManager.match_active:
		return
	if NetworkManager.bot_test:
		_selected_level = difficulty
		_level_floor = 0
		_start_run()
		return
	var level := difficulty if NetworkManager.is_solo else NetworkManager.difficulty
	# A regroup resumes the existing campaign. A new entry chooses its floor.
	if not _after_preparation.is_valid():
		_selected_level = level
		_level_floor = level if level in [0,1,2] else 0
	if NetworkManager.entry == NetworkManager.Entry.DEPART:
		lobby.hide_lobby()
		journey.start_walk()
		return
	if not NetworkManager.is_host_or_solo():
		return
	if not NetworkManager.is_solo and _after_preparation.is_valid():
		var resume := _after_preparation
		_after_preparation = Callable()
		resume.call()
		return
	if NetworkManager.entry == NetworkManager.Entry.LAUNDRY:
		_bonus_layout = randi_range(1,1000000000)
		_launch(1,4,0.)
	elif NetworkManager.entry == NetworkManager.Entry.REHEARSE:
		_launch(0,-1,0.)
	elif level == 3:
		_start_run()
	else:
		_launch(level,0,0.)


func _start_run() -> void:
	if not NetworkManager.is_host_or_solo() or not NetworkManager.match_active or (playing and not match_ended):
		return
	if _retry_in_preparation(_start_run):
		return
	# The checkpoint fixes the store order, crane settings and flight route.
	_orders.clear()
	for i in 3:
		_orders.append(randi_range(1,1000000000))
	_launch(_level_floor,1,0.)


func _start_encore() -> void:
	if NetworkManager.bot_test or not NetworkManager.is_host_or_solo() or not playing or not match_ended:
		return
	var cleared := _last_victory and run_stage in [3,4]
	if not cleared and not GameProfile.encore_unlocked():
		return
	_bonus_layout = randi_range(1,1000000000)
	if not _retry_in_preparation(_launch.bind(1,4,0.)):
		_launch(1,4,0.)


func _continue_run() -> void:
	if run_stage == 4:
		if NetworkManager.is_host_or_solo() and playing and match_ended and not _last_victory:
			if not _retry_in_preparation(_launch.bind(1,4,0.)):
				_launch(1,4,0.)
		return
	if not NetworkManager.is_host_or_solo() or not playing or not match_ended or run_stage == 0 or run_clears == 3:
		return
	if _retry_in_preparation(_launch.bind(maxi(run_clears,_level_floor),run_clears+1,run_time)):
		return
	_launch(maxi(run_clears,_level_floor),run_clears+1,run_time)


func _launch(level: int, stage: int, total: float) -> void:
	var id := randi_range(1,2147483646)
	if id == match_seed:
		id += 1
	var layout := _bonus_layout if stage == 4 else (id if stage <= 0 else _orders[stage-1])
	_rpc_begin_match(id,level,stage,total,layout)
	if not NetworkManager.is_solo:
		_rpc_begin_match.rpc(id,level,stage,total,layout)
		if mission.active:
			mission.publish()


@rpc("authority", "call_remote", "reliable")
func _rpc_begin_match(p_seed: int, level: int, stage: int, total: float, layout: int) -> void:
	if not NetworkManager.match_active:
		return
	difficulty = clampi(level,0,2)
	training = stage == -1
	run_stage = maxi(0,stage)
	run_clears = 0 if stage == 4 else maxi(0,stage-1)
	if stage == 1:
		run_s_chain = true
	if stage == 4:
		_bonus_layout = layout
	run_time = total
	_begin_match_with_seed(p_seed,layout)


func _begin_match_with_seed(p_seed: int, layout := -1) -> void:
	journey.reset()
	parcel.reset()
	SoundFX.private_world = run_stage in [0,1]
	SoundFX.reset_effects()
	VfxManager.clear_transients()
	hud.inspection.clear()
	match_seed = p_seed
	mishaps.reset()
	cover.reset()
	reviewing = false
	_review_left = 0.
	_caught_left = 0.
	_last_ping.clear()
	drops = 0
	duo_temp_id = ""
	duo_felt_id = ""
	_reset_balance()
	relay = Relay.new()
	probe.reset()
	stomp_cooldown = 0.0
	_echoes.clear()
	departed = false
	finish_reason = ""
	_danger_time = 0.0
	_last_warning = 31
	input_blocked = false
	lobby.hide_lobby()
	playing = true
	match_ended = false
	_last_victory = false
	item_on_belt = false
	belt_scanned = false
	wrong_count = 0
	fixes_count = 0
	_snapshot_cd = 0.0
	_alert_sfx_cd = 0.0
	paid = false
	suspicion = 0.0
	peak_suspicion = 0.0
	elapsed_sec = 0.0
	held_item_node = null
	belt_item_node = null
	_staff_watching = false
	_nearest_staff_dist = 99.0

	target_spec = mart.build_mart(layout if layout >= 0 else match_seed,-1 if training else maxi(1,run_stage))
	grade.apply(4 if run_stage == 4 else mart.location,rig)
	mission.reset(run_stage,target_spec.get("layout",0))
	team.reset(self)
	ground.reset(match_seed,difficulty)
	for npc in mart.staff_npcs:
		npc.move_speed *= [1.0,1.08,1.28][difficulty]
	_connect_npcs()
	rig.reset_rig(_spawn())
	rig.set_style(CoatStyle.selected() if NetworkManager.is_solo else NetworkManager.coat_style)
	rig.briefing = not training
	rig.glitch_scale = 0. if training or mission.active else [.78,1.0,1.18][difficulty]
	rig.round_id = match_seed
	rig.active = true
	rig.visible = true
	rig.set_role_camera(NetworkManager.local_role)
	if NetworkManager.bot_test:
		bots.reset()
		if OS.get_cmdline_user_args().has("--arms"):
			print("AI crew started | stage=",run_stage," human=",NetworkManager.Role.keys()[NetworkManager.local_role])
	SoundFX.set_suspicion_tension(0.0)

	hud.visible = true
	hud.hide_end_screen()
	SoundFX.score.enter("tailor" if training else ["sneak","sneak","depot","orbit","orbit"][run_stage])
	if training or run_stage == 4:
		hud.story.clear()
	else:
		hud.story.begin(run_stage,match_seed)
		SoundFX.play_overlord_decree()


func _spawn() -> Vector3:
	if mission.active:
		return mission.spawn()
	return PRACTICE_POS if training else SPAWN_POS


func _restart_match() -> void:
	if not NetworkManager.is_host_or_solo() or not playing or not match_ended:
		return
	if NetworkManager.bot_test:
		if _last_victory:
			_start_run()
		else:
			_continue_run()
		return
	if run_stage and not _last_victory and not NetworkManager.is_solo:
		_continue_run()
		return
	var level := 0 if run_stage else clampi(difficulty,0,2)
	if not _retry_in_preparation(_launch.bind(level,0,0.)):
		_launch(level,0,0.)


# Keep the checkpoint on the host. Only a complete, buckled stack can trigger
# the deferred launch, which still gets a fresh network round ID.
func _retry_in_preparation(launch: Callable) -> bool:
	if NetworkManager.is_solo or not match_ended or _last_victory:
		return false
	_after_preparation = launch
	NetworkManager.regroup()
	return true


func _regroup() -> void:
	if playing and match_ended and not NetworkManager.is_solo and multiplayer.is_server():
		if run_stage == 4:
			_after_preparation = _launch.bind(1,4,0.)
		elif run_stage and run_clears < 3:
			_after_preparation = _launch.bind(maxi(run_clears,_level_floor),run_clears+1,run_time)
		elif run_stage:
			# A completed run has no checkpoint. Reopen route selection so
			# the new stack can choose the unlocked laundry together.
			_after_preparation = Callable()
		else:
			_after_preparation = _launch.bind(difficulty,0,0.)
		NetworkManager.regroup()


func _return_to_room() -> void:
	_stop_round()
	lobby.show_lobby()
	lobby._room()


func _return_to_lobby() -> void:
	_stop_round()
	NetworkManager.leave_session()
	lobby.show_lobby()


func _stop_round(keep_checkpoint := false) -> void:
	if NetworkManager.bot_test:
		bots.stop()
	mishaps.stop()
	cover.reset()
	journey.reset()
	mission.reset(0,0)
	training = false
	parcel.reset()
	SoundFX.private_world = false
	SoundFX.reset_effects()
	VfxManager.clear_transients()
	hud.inspection.clear()
	rig.end_counter_shot()
	reviewing = false
	_review_left = 0.
	_caught_left = 0.
	duo_temp_id = ""
	duo_felt_id = ""
	if not keep_checkpoint:
		_level_floor = 0
		_orders.clear()
		_after_preparation = Callable()
		if run_stage == 4 or NetworkManager.bot_test:
			difficulty = _selected_level
		elif run_stage:
			difficulty = 3
		run_stage = 0
		run_clears = 0
		run_time = 0.
		run_s_chain = true
	playing = false
	input_blocked = false
	match_ended = false
	rig.active = false
	rig.visible = false
	_lobby_cam.current = true
	hud.story.clear()
	hud.visible = false
	SoundFX.score.enter("lobby")
	SoundFX.set_suspicion_tension(0.0)


func _on_pack_face_discovered(_side_seen: bool, back_seen: bool) -> void:
	if training and back_seen:
		journey.coach.report(journey.coach.HEAD_BACK)


func _on_hud_face_fix_clicked(glitch_kind: String) -> void:
	if playing and not match_ended and not input_blocked:
		rig.trigger_head_fix_face(glitch_kind)
		if training:
			journey.coach.report(journey.coach.HEAD_READY)


func _on_rig_bump_vibration(world_pos: Vector3) -> void:
	if playing and not match_ended:
		mishaps.jolt(clampf(rig.to_local(world_pos).x * 2.,-1.,1.))
	if playing and not match_ended and NetworkManager.is_host_or_solo() and held_item_node != null and not rig.arms_tucked and _bump_recovery <= 0.:
		_bump_recovery = .41
		_sway = -.8 if _sway > 0. else .8
		balance = minf(1.,balance+.54)
		if balance >= 1.:
			_spill()
	# a wall / shelf thump: sharp white shockwave + a slower echo that maps the obstacle
	mart.spawn_vibration_ripple(world_pos, Color(0.8, 0.86, 0.95), 2.6, 0.55)
	mart.spawn_vibration_ripple(world_pos, Color(0.40, 0.58, 0.90), 5.2, 1.6)
	VfxManager.spawn_sonar_sparks(self, Vector3(world_pos.x, 0.25, world_pos.z), Color(0.7, 0.85, 1.0, 0.8), 6, 1.6)
	rig.flash_lens(Color(1.0, 1.0, 1.0), 0.12)


func _on_rig_footstep_vibration(world_pos: Vector3, loud: bool, yaw: float, _side: float) -> void:
	var col: Color = Color(0.60, 1.0, 0.74) if loud else Color(0.30, 0.86, 0.62)
	mart.spawn_vibration_ripple(world_pos, col, 3.2 if loud else 2.1, 1.25 if loud else 1.05)
	mart.add_footprint(world_pos, yaw, Color(0.36, 1.0, 0.66), false, 4.5)


func _sync_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless" or not get_window().has_focus():
		return
	if rig != null and rig._glove_captured:
		return
	var role := NetworkManager.local_role
	var want_capture := playing and not match_ended and not walking and not reviewing \
		and _caught_left <= 0. and not input_blocked \
		and lobby._page.is_empty() and not lobby.chat_visible() \
		and not Input.is_key_pressed(KEY_ALT) \
		and (role != NetworkManager.Role.LEGS or not rig.classic_legs)
	var target_mode := Input.MOUSE_MODE_CAPTURED if want_capture else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != target_mode:
		Input.mouse_mode = target_mode


func _on_inspection_right_click() -> bool:
	if not rig.next_face_glitch().is_empty():
		rig.trigger_head_fix_next()
		journey.coach.report(journey.coach.HEAD_READY)
		return true
	return false


func _toggle_inspection(hold_x: bool) -> void:
	if hud.inspection.visible:
		hud.inspection.clear(true)
		_inspect_hold_x = false
		_sync_mouse_mode()
		return
	var item := _select_item(rig.get_grab_world_position())
	if item:
		_inspect_hold_x = hold_x
		hud.inspection.lift(item)
		journey.coach.report(journey.coach.HEAD_READY)
		_sync_mouse_mode()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var code: int = event.keycode
	if code == KEY_SPACE:
		# Route a dialogue press before Space can activate a focused result button.
		# Keep that press out of held-key stance polling, even on the last line.
		if event.pressed and not event.echo:
			var in_entrance := not match_ended and not departed and rig.global_position.distance_to(_spawn()) > .5
			rig.dialogue_space_held = playing and not walking and not input_blocked and not in_entrance and hud.story._box.is_visible_in_tree()
			if rig.dialogue_space_held:
				hud.story.advance()
		if rig.dialogue_space_held:
			get_viewport().set_input_as_handled()
			if not event.pressed:
				rig.dialogue_space_held = false
			return
	if GameProfile.Controls.matches_key("mishap_brace", code):
		if playing and not walking and not input_blocked and not match_ended and not reviewing and _caught_left <= 0. and mishaps.card >= 0:
			if event.pressed and not event.echo:
				if code == KEY_SPACE:
					rig.mishap_space_held = true
				mishaps.press()
				get_viewport().set_input_as_handled()
			elif not event.pressed and code == KEY_SPACE and rig.mishap_space_held:
				rig.mishap_space_held = false
				get_viewport().set_input_as_handled()
			elif code == KEY_SPACE and rig.mishap_space_held:
				get_viewport().set_input_as_handled()
		elif not event.pressed and code == KEY_SPACE and rig.mishap_space_held:
			rig.mishap_space_held = false


func _unhandled_input(event: InputEvent) -> void:
	if walking:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE and NetworkManager.is_host_or_solo():
			journey.walk.finish()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		probe.release()
	if event is InputEventKey and not event.pressed and GameProfile.Controls.matches_key("interact", event.keycode):
		probe.release()
	if event is InputEventKey and event.keycode == KEY_X and not event.pressed:
		if _inspect_hold_x:
			hud.inspection.clear(true)
			_inspect_hold_x = false
			_sync_mouse_mode()
		return
	if not playing or input_blocked or match_ended:
		return
	if (reviewing or _caught_left > 0.) and not (event is InputEventKey and event.keycode == KEY_M):
		return
	if event is InputEventKey and event.pressed and not event.echo and GameProfile.Controls.matches_key("mishap_brace", event.keycode) and mishaps.card >= 0:
		mishaps.press()
		return
	if team.handle_input(event):
		return
	var role: int = NetworkManager.local_role
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.keycode
		if NetworkManager.bot_test and role != NetworkManager.Role.ARMS and not mission.active and code == KEY_N:
			bots.next_candidate()
			return
		if mission.active and code not in [KEY_1,KEY_2,KEY_3,KEY_TAB,KEY_M,KEY_K]:
			_handle_mission_key(role, code)
			return
		if code in [KEY_1, KEY_2, KEY_3]:
			var desired: int = code - KEY_1
			if desired != role and NetworkManager.can_view_role(desired):
				hud.inspection.clear()
				_inspect_hold_x = false
				probe.cancel()
				rig.cancel_glove()
				NetworkManager.local_role = desired
				rig.set_role_camera(desired)
				parcel.change_seat()
				_sync_mouse_mode()
			return
		if code == KEY_TAB:
			if NetworkManager.is_solo and not NetworkManager.bot_test:
				NetworkManager.solo_strict_controls = not NetworkManager.solo_strict_controls
				hud.show_speech("다리 시점에서만 이동" if NetworkManager.solo_strict_controls else "모든 시점에서 이동", 1.8)
			return
		if code == KEY_M:
			var m: bool = SoundFX.toggle_mute()
			hud.show_speech("사운드 OFF" if m else "사운드 ON", 1.5)
			return
		if code == KEY_K and role == NetworkManager.Role.HEAD:
			rig.head_pitch = -0.05
			rig.head_yaw_offset = 0.0
			return
		if code == KEY_X:
			if role == NetworkManager.Role.LEGS:
				parcel.listen()
			elif role == NetworkManager.Role.HEAD and not rig.choosing:
				_toggle_inspection(true)
			return
		if code == KEY_R:
			if role == NetworkManager.Role.HEAD and hud.inspection.visible:
				hud.inspection.reset_view()
			elif cover.active and role == NetworkManager.Role.HEAD:
				cover.tip()
			elif role == NetworkManager.Role.HEAD and _select_item(rig.get_grab_world_position()) == null:
				rig.head_pitch = -0.05
				rig.head_yaw_offset = 0.0
			else:
				_team_input(-1)
			return
		if GameProfile.Controls.matches_key("interact", code):
			if role == NetworkManager.Role.HEAD:
				if hud.inspection.visible:
					hud.inspection.clear(true)
					_inspect_hold_x = false
					_sync_mouse_mode()
				elif NetworkManager.is_duo() and held_item_node != null and _near_checkout():
					rig.trigger_arms_place()
				elif NetworkManager.is_duo() and item_on_belt:
					rig.trigger_arms_grab_or_pay()
				elif cover.active:
					cover.tip()
				elif not rig.choosing:
					_toggle_inspection(false)
				return
			if role == NetworkManager.Role.ARMS:
				if held_item_node != null and _near_checkout():
					rig.trigger_arms_place()
				elif item_on_belt:
					rig.trigger_arms_grab_or_pay()
				elif held_item_node == null:
					probe.press()
				return
			if role == NetworkManager.Role.LEGS and not rig.classic_legs:
				_team_input(-3)
				journey.coach.report(journey.coach.LEGS_STOMP)
				return
		if GameProfile.Controls.matches_key("face_fix", code):
			if role == NetworkManager.Role.HEAD:
				rig.trigger_head_fix_next()
				journey.coach.report(journey.coach.HEAD_READY)
				return
		if GameProfile.Controls.matches_key("drop_item", code) and role == NetworkManager.arms_actor_role():
			rig.trigger_arms_place()
			return
		if code == KEY_F:
			if role == NetworkManager.arms_actor_role() and item_on_belt:
				rig.trigger_arms_grab_or_pay()
			elif role == NetworkManager.Role.LEGS:
				_team_input(-3)
				journey.coach.report(journey.coach.LEGS_STOMP)
	elif event is InputEventMouse:
		if mission.active:
			_handle_mission_mouse(role, event)
			return
		match role:
			NetworkManager.Role.HEAD:
				_handle_head_mouse(event)
			NetworkManager.Role.ARMS:
				if held_item_node:
					if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed:
						if NetworkManager.bot_test and not rig.arms_tucked:
							bots.go_checkout()
					else:
						rig.glove_input(event)
				elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					if item_on_belt:
						rig.trigger_arms_grab_or_pay()
					else:
						probe.press()
			NetworkManager.Role.LEGS:
				_handle_legs_mouse(event)
	elif event is InputEventJoypadButton and event.pressed:
		_handle_joy_button(role, event.button_index)


func mark_duo_felt(id: String) -> void:
	if NetworkManager.is_duo() and held_item_node != null and held_item_node.item_id == id:
		duo_felt_id = id


func _duo_check_temp() -> void:
	if not NetworkManager.is_duo() or NetworkManager.local_role != NetworkManager.Role.HEAD or held_item_node == null or rig.arms_tucked:
		return
	duo_temp_id = held_item_node.item_id
	var cold: bool = held_item_node.temp_key == "cold"
	rig.trigger_duo_temp(cold)
	rig.flash_lens(Color("78e6ff") if cold else Color("ffb463"), 0.22)
	SoundFX.play_focus()
	GameProfile.rumble(0.24 if cold else 0.10, 0.06 if cold else 0.22, 0.08)


func _handle_joy_button(role: int, btn: JoyButton) -> void:
	if mishaps.card >= 0 and btn == JOY_BUTTON_A:
		mishaps.press()
		GameProfile.rumble(0.28, 0.22, 0.09)
		return
	if btn in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT]:
		var desired := 0 if btn == JOY_BUTTON_DPAD_LEFT else (1 if btn == JOY_BUTTON_DPAD_UP else 2)
		if desired != role and NetworkManager.can_view_role(desired):
			hud.inspection.clear()
			_inspect_hold_x = false
			probe.cancel()
			rig.cancel_glove()
			NetworkManager.local_role = desired
			rig.set_role_camera(desired)
			parcel.change_seat()
			_sync_mouse_mode()
		return
	if mission.active:
		match btn:
			JOY_BUTTON_A:
				_handle_mission_key(role, GameProfile.Controls.key_for("interact"))
			JOY_BUTTON_X:
				if role == mission.shield_role():
					mission.action(KEY_G)
				else:
					_handle_mission_key(role, KEY_Z)
			JOY_BUTTON_Y:
				mission.action(KEY_Z)
			JOY_BUTTON_LEFT_SHOULDER:
				if role == NetworkManager.Role.HEAD:
					mission.action(KEY_Q)
				elif role == NetworkManager.Role.LEGS:
					rig.step_wheel_stance(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				if role == NetworkManager.Role.HEAD:
					mission.action(KEY_E)
				elif role == NetworkManager.Role.LEGS:
					rig.step_wheel_stance(1)
		return
	match btn:
		JOY_BUTTON_A:
			if role == NetworkManager.Role.HEAD:
				if hud.inspection.visible:
					hud.inspection.clear(true)
					_inspect_hold_x = false
					_sync_mouse_mode()
				elif NetworkManager.is_duo() and held_item_node != null and _near_checkout():
					rig.trigger_arms_place()
				elif NetworkManager.is_duo() and held_item_node != null:
					parcel.duo_shake()
				elif NetworkManager.is_duo() and item_on_belt:
					rig.trigger_arms_grab_or_pay()
				elif cover.active:
					cover.tip()
				elif not rig.choosing:
					_toggle_inspection(false)
			elif role == NetworkManager.Role.ARMS:
				if held_item_node != null and _near_checkout():
					rig.trigger_arms_place()
				elif item_on_belt:
					rig.trigger_arms_grab_or_pay()
				elif held_item_node == null:
					probe.press()
			elif role == NetworkManager.Role.LEGS:
				_team_input(-3)
				journey.coach.report(journey.coach.LEGS_STOMP)
				GameProfile.rumble(0.28, 0.42, 0.10)
		JOY_BUTTON_B:
			if role == NetworkManager.Role.HEAD and hud.inspection.visible:
				hud.inspection.clear(true)
				_inspect_hold_x = false
				_sync_mouse_mode()
			elif role == NetworkManager.arms_actor_role():
				rig.trigger_arms_place()
		JOY_BUTTON_X:
			if role == NetworkManager.Role.HEAD:
				if hud.inspection.visible and rig.get_face_weirdness() <= 0.05:
					hud.inspection.reset_view()
				elif NetworkManager.is_duo() and held_item_node != null and rig.next_face_glitch().is_empty():
					_duo_check_temp()
				else:
					rig.trigger_head_fix_next()
					journey.coach.report(journey.coach.HEAD_READY)
			elif role == NetworkManager.Role.LEGS:
				parcel.listen()
		JOY_BUTTON_Y, JOY_BUTTON_RIGHT_STICK:
			_team_input(-1)
		JOY_BUTTON_LEFT_SHOULDER:
			if role == NetworkManager.Role.LEGS:
				rig.step_wheel_stance(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			if role == NetworkManager.Role.LEGS:
				rig.step_wheel_stance(1)


func _handle_head_mouse(event: InputEventMouse) -> void:
	if hud.inspection.visible:
		hud.inspection.handle_mouse(event)
		return
	if event is InputEventMouseMotion and _head_rmb_down:
		_head_rmb_drag += event.relative.length()
		return
	if not event is InputEventMouseButton:
		return
	var duo := NetworkManager.is_duo()
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if not event.pressed:
				return
			var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			if duo and held_item_node != null:
				parcel.duo_shake()
				_sync_mouse_mode()
			elif duo and item_on_belt:
				rig.trigger_arms_grab_or_pay()
			elif cover.active:
				cover.tip()
			elif duo and captured and not rig.choosing and _select_item(rig.get_grab_world_position()) != null:
				probe.press()
			elif captured and not rig.choosing and _select_item(rig.get_grab_world_position()) != null:
				_toggle_inspection(false)
			else:
				_sync_mouse_mode()
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					if duo and held_item_node != null and rig.next_face_glitch().is_empty():
						_duo_check_temp()
					else:
						rig.trigger_head_fix_next()
						journey.coach.report(journey.coach.HEAD_READY)
				else:
					_head_rmb_down = true
					_head_rmb_drag = 0.0
			elif _head_rmb_down:
				_head_rmb_down = false
				if _head_rmb_drag < 8.0:
					if duo and held_item_node != null and rig.next_face_glitch().is_empty():
						_duo_check_temp()
					else:
						rig.trigger_head_fix_next()
						journey.coach.report(journey.coach.HEAD_READY)


func _handle_legs_mouse(event: InputEventMouse) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_team_input(-3)
			journey.coach.report(journey.coach.LEGS_STOMP)
			_sync_mouse_mode()
		MOUSE_BUTTON_RIGHT:
			parcel.listen()
		MOUSE_BUTTON_WHEEL_UP:
			rig.step_wheel_stance(1)
		MOUSE_BUTTON_WHEEL_DOWN:
			rig.step_wheel_stance(-1)


func _handle_mission_key(role: int, code: int) -> void:
	var duo := NetworkManager.is_duo()
	match role:
		NetworkManager.Role.HEAD:
			if duo and (GameProfile.Controls.matches_key("defend_tuck", code) or code == KEY_G):
				mission.action(KEY_G)
			elif duo and mission.inside() and mission.is_grip_phase() and mission.eff_operator() == 0 and (GameProfile.Controls.matches_key("interact", code) or code == KEY_F):
				mission.action(KEY_F)
			elif GameProfile.Controls.matches_key("interact", code) or code == KEY_R:
				mission.action(KEY_R)
			elif code == KEY_LEFT or (code == KEY_A and mission.cold and mission.inside() and mission.phase == 2):
				mission.action(KEY_Q)
			elif code == KEY_RIGHT or (code == KEY_D and mission.cold and mission.inside() and mission.phase == 2):
				mission.action(KEY_E)
			else:
				mission.action(code)
		NetworkManager.Role.ARMS:
			if GameProfile.Controls.matches_key("interact", code) or code == KEY_F:
				mission.action(KEY_F)
			elif GameProfile.Controls.matches_key("defend_tuck", code) or code == KEY_G:
				mission.action(KEY_G)
			else:
				mission.action(code)
		NetworkManager.Role.LEGS:
			if code == KEY_F or (GameProfile.Controls.matches_key("interact", code) and not rig.classic_legs):
				mission.action(KEY_F)
			else:
				mission.action(code)


func _handle_mission_mouse(role: int, event: InputEventMouse) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	var duo := NetworkManager.is_duo()
	match role:
		NetworkManager.Role.HEAD:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					if duo and mission.inside() and mission.is_grip_phase() and mission.eff_operator() == 0:
						mission.action(KEY_F)
					else:
						mission.action(KEY_R)
					_sync_mouse_mode()
				MOUSE_BUTTON_RIGHT:
					if duo:
						mission.action(KEY_G)
				MOUSE_BUTTON_WHEEL_UP:
					mission.action(KEY_E)
				MOUSE_BUTTON_WHEEL_DOWN:
					mission.action(KEY_Q)
		NetworkManager.Role.ARMS:
			if event.button_index == MOUSE_BUTTON_LEFT:
				mission.action(KEY_F)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				mission.action(KEY_G)
		NetworkManager.Role.LEGS:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					mission.action(KEY_F)
					_sync_mouse_mode()
				MOUSE_BUTTON_WHEEL_UP:
					rig.step_wheel_stance(1)
				MOUSE_BUTTON_WHEEL_DOWN:
					rig.step_wheel_stance(-1)


func _near_checkout() -> bool:
	return rig.global_position.distance_to(mart.checkout_pos) < CHECKOUT_RADIUS and rig.global_position.x < mart.belt_drop_pos.x


# The preview, highlight, and actual pickup share one reach test. Prefer a product
# under the palms over a closer one just off the centerline.
func _select_item(_grab_pos: Vector3) -> Node3D:
	if held_item_node != null or item_on_belt or paid:
		return null
	var origin := rig.global_position
	var bay: int = mart.plate_at(origin)
	if bay < 0:
		return null
	var row := ["low","mid","high"].find(rig.height_stance)
	var best: Node3D
	var score := .66
	# Prefer the current slot until the next product is clearly closer to the glove.
	for col in 4:
		var it: Node3D = mart.shop_items[bay*12 + row*4 + col]
		if not it.in_world or it.on_belt or not it.is_accessible_from(origin):
			continue
		var offset := rig.to_local(it.home_pos)
		offset.y = 0
		var distance := offset.length()
		if distance > REACH_RADIUS or -offset.z < distance * .6:
			continue
		var lateral := absf(offset.x) - (.105 if team._focus_id == it.item_id else 0.)
		if lateral < score:
			best = it
			score = lateral
	return best


func _physics_process(delta: float) -> void:
	if playing and not match_ended:
		if NetworkManager.bot_test:
			bots.tick(delta)
		probe.tick(delta)
		mishaps.tick(delta)
		_update_carry(delta)


func _process(delta: float) -> void:
	if walking:
		return
	if not playing:
		_lobby_t += delta
		var ang: float = _lobby_t * 0.07 + 0.6
		var eye := Vector3(sin(ang) * 6.4, 2.5 + sin(_lobby_t * 0.11) * 0.25, 3.6 + cos(ang) * 5.2)
		_lobby_cam.global_position = eye
		_lobby_cam.look_at(Vector3(sin(ang + 2.6) * 2.0, 1.25, -3.6), Vector3.UP)
		return
	if mission.active:
		if not match_ended:
			_process_field(delta)
		return
	var fwd3: Vector3 = -rig.global_transform.basis.z
	mart.update_sonar_player(rig.global_position, Vector2(fwd3.x, fwd3.z).normalized(), clampf(rig.height_offset / 0.5, -1.0, 1.0))
	mart.set_guides(held_item_node != null and not bots.inspecting_item(), item_on_belt and not paid, paid)
	if match_ended:
		return

	if _caught_left > 0.:
		if NetworkManager.is_host_or_solo():
			_caught_left = maxf(0.,_caught_left-delta)
			if _caught_left == 0.:
				_finish_match(false)
		return
	if reviewing:
		_tick_review(delta)
		return

	if not departed and NetworkManager.is_host_or_solo() and rig.global_position.distance_to(_spawn()) > .5:
		_depart(match_seed)
		if not NetworkManager.is_solo:
			_depart.rpc(match_seed)
	if departed and not training:
		elapsed_sec += delta
		if _update_deadline():
			return
	_alert_sfx_cd = maxf(0.0, _alert_sfx_cd - delta)
	stomp_cooldown = maxf(0.,stomp_cooldown-delta)
	if training:
		journey.coach.tick(delta)

	var nearest_item := _select_item(rig.get_grab_world_position())
	team.tick(delta,nearest_item)
	if NetworkManager.is_host_or_solo() and relay.stamps != 0 and held_item_node == null and not item_on_belt:
		if nearest_item == null or nearest_item.item_id != relay.candidate or _latched_pos.distance_to(rig.global_position) > 1.1:
			_set_shelf("",0)
		elif relay.stamps & Relay.LEGS and rig.height_stance != nearest_item.height_tier:
			_set_shelf(relay.candidate,relay.stamps & Relay.HEAD)
	match NetworkManager.local_role:
		NetworkManager.Role.HEAD:
			mart.highlight(nearest_item)
		NetworkManager.Role.ARMS:
			var focus := nearest_item if _within_glove_reach(nearest_item) else null
			var clarity := rig.reach_for_item(focus,probe.progress(focus))
			mart.highlight(focus,clarity)
		NetworkManager.Role.LEGS:
			mart.highlight(null)

	var total_rate: float = 0.0
	var watched_any: bool = false
	var min_staff_d: float = 99.0
	var face_weird: float = rig.get_face_weirdness()
	var sus_hands: bool = rig.is_suspicious_hands()
	var watcher: Node3D = null
	var best_alert: float = -1.0

	for npc in mart.staff_npcs:
		if mishaps.card == mishaps.CROSSING:
			npc.notice_crossing(rig.global_position,mishaps.origin)
		var res: Dictionary = npc.evaluate_player(rig.global_position, face_weird, sus_hands, delta)
		var rate: float = float(res["suspicion_rate"])
		var looking: bool = bool(res["looking_at_player"])
		var d: float = float(res["dist"])
		if not npc.is_clerk and d < min_staff_d:
			min_staff_d = d
		if looking:
			watched_any = true
		total_rate += rate
		if looking and not npc.is_clerk and float(res["alert"]) >= best_alert:
			best_alert = float(res["alert"])
			watcher = npc

	_staff_watching = watched_any
	_nearest_staff_dist = min_staff_d
	# where is the stare coming from, relative to where HEAD is looking?
	_watch_dir = 0
	_watch_alert = 0.0
	if watcher != null:
		var to_w: Vector3 = watcher.global_position - rig.global_position
		var view_yaw: float = rig.rotation.y + rig.head_yaw_offset
		var rel: float = wrapf(atan2(-to_w.x, -to_w.z) - view_yaw, -PI, PI)
		_watch_alert = maxf(0.0, best_alert)
		if absf(rel) < 0.62:
			_watch_dir = 2
		elif absf(rel) > 2.3:
			_watch_dir = 3
		else:
			_watch_dir = -1 if rel > 0.0 else 1

	cover.tick(delta,watcher)
	if training or dev_freeze_suspicion or not departed:
		total_rate = 0.0
	if NetworkManager.is_host_or_solo():
		if total_rate > 0.1:
			_danger_time = minf(2.,_danger_time+delta)
			var scale_rate: float = [.42,.61,.80][difficulty] * (.66 if NetworkManager.is_solo else 1.)
			total_rate = minf(total_rate*scale_rate, [11.,17.,22.][difficulty])
			total_rate *= smoothstep(.10,1.55,_danger_time)
			suspicion = minf(100.0, suspicion + total_rate * delta)
		else:
			_danger_time = maxf(0.,_danger_time-delta*1.5)
			suspicion = maxf(0.0, suspicion - 5.5 * delta)
		peak_suspicion = maxf(peak_suspicion, suspicion)

		if suspicion >= 100.0:
			_finish_match(false)
			return

		if paid and relay.solved and rig.global_position.distance_to(mart.exit_pos) < 2.25:
			_finish_match(true)
			return

		if not NetworkManager.is_solo:
			_snapshot_cd -= delta
			if _snapshot_cd <= 0.0:
				_snapshot_cd = 0.1
				var patrols: Array = []
				for npc in mart.staff_npcs:
					patrols.append(npc.patrol_snapshot())
				_rpc_snapshot.rpc(match_seed, suspicion, elapsed_sec, patrols, balance, _sway, held_item_node != null, relay.revision,ground.snapshot())

	if _alert_sfx_cd <= 0.0 and total_rate > 8.0:
		_alert_sfx_cd = 1.25
		SoundFX.play_suspicion_alert()
		GameProfile.rumble(0.22, 0.28, 0.10)
	rig.set_nervous_and_staff_watch(suspicion, _staff_watching)
	SoundFX.set_suspicion_tension(suspicion)

	var state: Dictionary = _build_hud_state(nearest_item)
	# An inspection is tied to the original reach, never the next item that
	# happens to enter range as the team moves. E or X must be pressed again.
	if hud.inspection.visible and (state.role != 0 or nearest_item != hud.inspection.subject or input_blocked or state.shelf.choice >= 0 or (_inspect_hold_x and not Input.is_key_pressed(KEY_X))):
		hud.inspection.clear()
		_inspect_hold_x = false
	_sync_mouse_mode()
	hud.update_role_hud(state)
	if suspicion >= 66. and not paid and not item_on_belt:
		hud.story.cue("alarm")
	hud.story.obstructed(input_blocked or lobby.chat_visible() or hud._speech_left > 0.)


func _process_field(delta: float) -> void:
	if not departed and NetworkManager.is_host_or_solo() and rig.global_position.distance_to(_spawn()) > .5:
		_depart(match_seed)
		if not NetworkManager.is_solo:
			_depart.rpc(match_seed)
	if departed and mission.step < 3:
		elapsed_sec += delta
		if _update_deadline():
			return
	mission.tick(delta)
	if match_ended:
		return
	_sync_mouse_mode()
	hud.update_field(mission)
	hud.story.obstructed(input_blocked or lobby.chat_visible() or hud._speech_left > 0.)


func _within_glove_reach(item: Node3D) -> bool:
	return item != null and not input_blocked and not rig.arms_tucked and not rig.choosing \
			and (not NetworkManager.bot_test or bots.can_pick(item))


func _build_hud_state(nearest_item: Node3D) -> Dictionary:
	var role: int = NetworkManager.local_role
	var duo := NetworkManager.is_duo()
	var arms_actor := NetworkManager.arms_actor_role()
	var near_checkout := _near_checkout()

	var in_reach := _within_glove_reach(nearest_item) if role == arms_actor else nearest_item != null
	var grip := probe.progress(nearest_item) if role == arms_actor else 0.
	var tactile_scan := {"mode":"empty"}
	if role == arms_actor and in_reach and not rig.arms_tucked:
		tactile_scan.mode = "grip" if grip > 0. else "ready"

	var focus := Vector2(-1.,-1.)
	if in_reach and role != 2:
		var camera := get_viewport().get_camera_3d()
		if camera and not camera.is_position_behind(nearest_item.global_position):
			var target: Vector3 = nearest_item.cloud_center() if role == 1 else nearest_item.global_position + Vector3.UP*.16
			focus = camera.unproject_position(target) / get_viewport().get_visible_rect().size
			if not Rect2(.085,.14,.83,.72).has_point(focus):
				focus = Vector2(-1.,-1.)

	var order := {"name": str(match_seed)}
	match role:
		0:
			# Only the three reference drawings, never which one to take.
			order.listed = mart.recipe_lists[nearest_item.bay_id] if nearest_item else []
			if duo:
				order.temp_key = target_spec.temp_key
		1:
			for field in Relay.FEEL:
				order[field] = target_spec[field]
		2:
			order.echo_id = target_spec.echo_id
			if duo:
				order.weight_key = target_spec.weight_key
				order.texture_key = target_spec.texture_key
	var duo_temp := ""
	var duo_weight := ""
	var duo_texture := ""
	if duo and held_item_node != null:
		if role == 0 and duo_temp_id == held_item_node.item_id:
			duo_temp = held_item_node.temp_key
		elif role == 2 and duo_felt_id == held_item_node.item_id:
			duo_weight = held_item_node.weight_key
			duo_texture = held_item_node.texture_key
	return {
		"role": role,
		"duo_mode": duo,
		"duo_temp": duo_temp,
		"duo_weight": duo_weight,
		"duo_texture": duo_texture,
		"focus_uv": focus,
		"run_stage": run_stage,
		"training": training,
		"balance": balance,
		"sway": _sway,
		"departed": departed,
		"limit": Relay.SECONDS[difficulty],
		"at_shelf": in_reach,
		"inspecting_item": bots.inspecting_item(),
		"shelf": team.state(nearest_item,role),
		"footwork": ground.state() if role == 2 else {},
		"shelf_slot": nearest_item.row_idx*4+nearest_item.column_idx if nearest_item != null else -1,

		"reachable": nearest_item != null and nearest_item.height_tier == rig.height_stance,
		"marks": relay.stamps if nearest_item != null and relay.candidate == nearest_item.item_id else 0,
		"face_clear": relay.face_clear(rig),
		"solved": relay.solved,
		"revision": relay.revision,
		"touch": grip,
		"tuned": relay.tuned,
		"stomp_cooldown": stomp_cooldown,
		"echoes": _echoes if role == 2 else PackedVector2Array(),
		"echo_origin": _echo_origin,
		"player_pos": Vector2(rig.position.x,rig.position.z),
		"heading": rig.rotation.y,
		"bearing": _sonar_direction() if role == 2 else Vector2.ZERO,

		"target_spec": order,
		"item_on_belt": item_on_belt,
		"belt_scanned": belt_scanned,
		"holding": held_item_node != null,
		"near_checkout": near_checkout,
		"elapsed_sec": elapsed_sec,
		"paid": paid,
		"suspicion": suspicion,
		"staff_watching": _staff_watching,
		"mustache_glitch": rig.mustache_glitch,
		"eye_glitch": rig.eye_glitch,
		"mouth_glitch": rig.mouth_glitch,
		"tactile_scan": tactile_scan,
		"arms_tucked": rig.arms_tucked,
		"stance": rig.height_stance,
		"classic_legs": rig.classic_legs,
		"nearest_staff_dist": _nearest_staff_dist,
		"watch_dir": _watch_dir,
		"watch_alert": _watch_alert,
	}


func _sonar_direction() -> Vector2:
	if not paid and not item_on_belt and held_item_node == null:
		if NetworkManager.bot_test and not mission.active:
			return bots.bearing()
		return Vector2.ZERO
	var goal: Vector3
	if paid:
		goal = mart.exit_pos
	elif held_item_node != null or item_on_belt:
		goal = mart.checkout_pos
	var local := rig.to_local(goal)
	return Vector2(local.x,local.z)


func _reset_balance() -> void:
	balance = 0.
	_sway = 0.
	_bump_recovery = 0.
	_last_yaw = rig.rotation.y
	rig.load_sway = 0.
	_balance_warning = false


func _update_carry(delta: float) -> void:
	if held_item_node == null:
		return
	if NetworkManager.is_host_or_solo():
		_bump_recovery = maxf(0.,_bump_recovery-delta)
		var speed := Vector2(rig.velocity.x,rig.velocity.z).length()
		var spin := clampf(wrapf(rig.rotation.y-_last_yaw,-PI,PI)/maxf(delta,.001)/rig.TURN_SPEED,-1.,1.)
		_last_yaw = rig.rotation.y
		var sprint := smoothstep(4.45,5.7,speed)
		var pull := absf(spin) * sprint * (1.14 if held_item_node.weight_key == "heavy" else .93)
		if rig.arms_tucked:
			balance = move_toward(balance,0.,delta*1.55)
		elif pull > .12:
			balance = minf(1.,balance+delta*pull*(.66+.1*difficulty))
		elif _bump_recovery <= 0.:
			balance = move_toward(balance,0.,delta*(.68 if speed < 1. else .26))
		if _bump_recovery <= 0.:
			var swing := spin*minf(speed/5.,1.)*.34 + sin(elapsed_sec*10.)*balance*.73
			_sway = lerpf(_sway,0. if rig.arms_tucked else clampf(swing,-1.,1.),1.-exp(-delta*11.))
		if balance >= 1.:
			_spill()
			return
	rig.load_sway = _sway
	if balance > .48 and not _balance_warning:
		_balance_warning = true
		SoundFX.play_unsteady()
	elif balance < .28:
		_balance_warning = false


func _spill() -> void:
	suspicion = 0. if training else minf(100.,suspicion+10.)
	_move_item(held_item_node,ItemAction.SPILL)
	if suspicion >= 100.:
		_finish_match(false)


# A ping is deliberately a request, never a generated answer or action.
func _ping() -> void:
	if not playing or match_ended or input_blocked:
		return
	var role := NetworkManager.local_role
	if NetworkManager.is_host_or_solo():
		_signal_team(role)
	else:
		_request_ping.rpc_id(1,match_seed,role)


@rpc("any_peer","call_remote","reliable")
func _request_ping(id: int, role: int) -> void:
	if _in_round(id) and NetworkManager.remote_owns_role(role):
		_signal_team(role)


func _signal_team(role: int) -> void:
	var now := Time.get_ticks_msec()
	var reading := mission.active and mission.inside() and mission.eff_source() >= 0
	if mission.active and mission.inside() and role != mission.eff_source():
		return
	var channel := (3 + mission.step*3 + role) if reading else role
	if now-int(_last_ping.get(channel,-1300)) < 1200:
		return
	_last_ping[channel] = now
	if NetworkManager.bot_test and mission.active:
		bots.field.ping(role)
	var calls := ["외형을 확인할게요","촉감을 확인할게요","구역으로 출발해요"]
	if mission.active:
		calls = mission.calls()
	elif paid:
		calls = ["초록 문으로 가요","결제 끝! 탈출해요","출구로 갑니다!"]
	elif item_on_belt:
		calls = ["표정 확인 중!","직원에게 맡길게요","여기서 기다릴게요"]
	elif held_item_node != null:
		calls = ["주위를 살필게요","잠깐, 천천히!","꼭 잡아요!"]
	elif _select_item(rig.get_grab_world_position()) != null:
		calls = ["이 칸에서 멈춰요!","손이 닿게 맞춰 줘요","이 칸 맞아요?"]
	if _staff_watching and role == 0 and not item_on_belt:
		calls[0] = "직원이 봐요! 손 숨겨요"
	_receive_ping(match_seed,role,calls[role])
	if not NetworkManager.is_solo:
		_receive_ping.rpc(match_seed,role,calls[role])


@rpc("authority","call_remote","reliable")
func _receive_ping(id: int, role: int, message: String) -> void:
	if _in_round(id):
		hud.ping(role,message,mission.active)
		SoundFX.play_call(role)


func _on_grab_or_pay_requested(grab_pos: Vector3, stance: String) -> void:
	if not playing or match_ended or not NetworkManager.is_host_or_solo() or paid or reviewing or _caught_left > 0.:
		return
	if item_on_belt:
		if not belt_scanned:
			_broadcast_speech("직원이 바코드를 읽고 있어요.")
		elif not relay.tuned:
			_broadcast_speech("다리가 F로 계산대 벨트를 고정해 주세요.")
		elif not relay.face_clear(rig):
			_broadcast_speech("머리가 Q / E / F로 빨간 표정을 모두 고쳐야 해요.")
		elif not _near_checkout():
			_broadcast_speech("노란 계산대 앞으로 돌아오세요.")
		elif belt_item_node != null:
			_begin_review(match_seed,relay.revision,elapsed_sec,suspicion)
			if not NetworkManager.is_solo:
				_begin_review.rpc(match_seed,relay.revision,elapsed_sec,suspicion)
		return
	# Human shelf pickups come exclusively from the timed mouse grip.
	if NetworkManager.bot_test and NetworkManager.local_role != NetworkManager.Role.ARMS:
		var item := _select_item(grab_pos)
		if item and item.height_tier == stance and relay.felt_id == item.item_id and relay.ready(item.item_id):
			_move_item(item,ItemAction.TAKE)


func _on_place_requested(_place_pos: Vector3, _stance: String) -> void:
	if not playing or match_ended or not NetworkManager.is_host_or_solo() or held_item_node == null:
		return
	if not _near_checkout():
		# Restore the shelf slot and clue height. Free drops could be lost inside walls.
		_move_item(held_item_node, ItemAction.RETURN)
	else:
		# The barcode starts a challenge for every product, even a decoy.
		_move_item(held_item_node, ItemAction.BELT)


enum ItemAction { TAKE, RETURN, BELT, SPILL }


func _move_item(item: Node3D, action: ItemAction) -> void:
	var item_id: String = item.item_id
	_apply_item_action(item, action)
	if not NetworkManager.is_solo:
		_rpc_move_item.rpc(match_seed, item_id, action, suspicion)


@rpc("authority", "call_remote", "reliable")
func _rpc_move_item(round_id: int, item_id: String, action: ItemAction, meter: float) -> void:
	if not _in_round(round_id):
		return
	suspicion = meter
	for item in mart.shop_items:
		if item.item_id == item_id:
			_apply_item_action(item, action)
			return


func _apply_item_action(item: Node3D, action: ItemAction) -> void:
	parcel.change_item()
	cover.cancel()
	rig.brace = 0
	duo_temp_id = ""
	duo_felt_id = ""
	_reset_balance()
	if action == ItemAction.TAKE:
		probe.reset()
		relay.felt_id = item.item_id
		rig.arm_reach = 1.0
		held_item_node = item
		item.pick_up()
		rig.set_held_item_visual(item.get_spec_dict(), item)
		rig.punch_fov(3.0)
		var pos := item.global_position
		VfxManager.spawn_comic_burst(self, pos + Vector3.UP * 0.25, Color(0.32, 0.96, 0.68), 14)
		SoundFX.foley.play("grab")
		if not training:
			hud.story.cue("take")
		return

	held_item_node = null
	rig.set_held_item_visual({})
	if action == ItemAction.BELT:
		rig.at_register = true
		item.place_at(mart.belt_drop_pos, "mid", true)
		belt_item_node = item
		item_on_belt = true
		mart.start_belt_ride(item)
		rig.punch_fov(4.2)
		VfxManager.spawn_comic_burst(self, mart.belt_drop_pos + Vector3.UP * 0.25, Color(1.0, 0.86, 0.24), 28)
		SoundFX.score.enter("till")
		SoundFX.foley.play("belt")
		rig.mustache_glitch = maxf(rig.mustache_glitch, 0.65)
		rig.eye_glitch = maxf(rig.eye_glitch, 0.55)
		if not training:
			hud.story.cue("scan")
		return

	relay.clear_shelf()
	item.place_at(item.home_pos, item.home_tier, false)
	if action == ItemAction.SPILL:
		drops += 1
		rig.impact(1.,signf(_sway))
		rig.react_comic("tumble")
		rig.flash_lens(Color("#ff795a"),.2)
		VfxManager.spawn_slapstick_spill(self, rig.global_position + Vector3.UP * 1.35)
		SoundFX.play_spill()
		if not training:
			hud.story.cue("drop")
		hud.show_speech("상품을 원래 선반에 반납했어요." if training else "놓쳤어요!  의심 +10%  ·  상품이 선반으로 돌아갔어요.",3.2)
		return
	if action == ItemAction.RETURN:
		bots.returned_item()
		VfxManager.spawn_dust_puff(self, item.home_pos + Vector3.UP * 0.05, 8)
		SoundFX.foley.play("return")
		hud.show_speech("상품을 원래 선반에 반납했어요.", 1.8)
		return


@rpc("authority","call_remote","reliable")
func _begin_review(round_id: int, version: int, elapsed: float, meter: float) -> void:
	if not _in_round(round_id) or reviewing or paid or version != relay.revision:
		return
	if not item_on_belt or belt_item_node == null or not belt_scanned or not relay.tuned:
		return
	relay.solved = true
	reviewing = true
	_review_left = Relay.REVIEW_SECONDS
	elapsed_sec = elapsed
	suspicion = meter
	rig.active = false
	mart.begin_review()
	rig.frame_counter(Vector3(mart.belt_drop_pos.x,mart.belt_drop_pos.y,mart.BELT_SCAN_Z))
	hud.update_role_hud(_build_hud_state(null))
	hud.start_review()
	SoundFX.score.enter("jury")
	SoundFX.play_review_tick(0)


func _tick_review(delta: float) -> void:
	_review_left = maxf(0.,_review_left - delta)
	var fraction := 1. - _review_left / Relay.REVIEW_SECONDS
	hud.review_progress(fraction)
	SoundFX.score.judge(fraction)
	# Guests wait for the reliable announcement even if their local animation ends.
	if _review_left > 0. or not NetworkManager.is_host_or_solo():
		return
	var offering: Dictionary = belt_item_node.get_spec_dict()
	var mismatch := Relay.discrepancy(target_spec,offering)
	var meter := 0. if training else minf(100.,suspicion + (18. if mismatch >= 0 else 0.))
	if not NetworkManager.is_solo:
		_announce_review.rpc(match_seed,relay.revision,mismatch,meter)
	_announce_review(match_seed,relay.revision,mismatch,meter)


@rpc("authority","call_remote","reliable")
func _announce_review(round_id: int, version: int, mismatch: int, meter: float) -> void:
	if not _in_round(round_id) or not reviewing or version != relay.revision or mismatch < -1 or mismatch > 2:
		return
	reviewing = false
	_review_left = 0.
	suspicion = meter
	peak_suspicion = maxf(peak_suspicion, suspicion)
	rig.at_register = false
	rig.active = true
	var accepted := mismatch == -1
	rig.end_counter_shot()
	mart.end_review(accepted)
	hud.announce_review(mismatch)
	SoundFX.score.enter("escape" if accepted else ("tailor" if training else "sneak"))
	SoundFX.set_suspicion_tension(suspicion)
	SoundFX.play_verdict(accepted)
	if accepted:
		paid = true
		mart.set_exit_doors_open(true)
		mart.celebrate_payment()
		rig.punch_fov(6.5)
		rig.trigger_shake(0.03)
		rig.flash_lens(Color(1.0,0.92,0.6),0.55)
		if not training:
			hud.story.cue("paid")
	else:
		wrong_count += 1
		var item := belt_item_node
		VfxManager.spawn_alert_sparks(self,item.global_position+Vector3.UP*.3)
		item.place_at(item.home_pos,item.home_tier,false)
		item_on_belt = false
		belt_item_node = null
		belt_scanned = false
		stomp_cooldown = 0.
		_echoes.clear()
		relay.reset_checkout()
		rig.react_comic("reject")
		rig.impact(.65, 1.)
		rig.trigger_shake(.08)
		rig.flash_lens(Color(1.,.3,.25),.4)
		GameProfile.rumble(0.45, 0.65, 0.22)
		VfxManager.spawn_sweat_drops(self, rig.global_position + Vector3.UP * 2.05, 9)
		if not training:
			hud.story.cue("wrong")
		if suspicion >= 100.:
			# Show the robot's rejection before the failure receipt takes over.
			_caught_left = 1.8
			rig.active = false
	hud.update_role_hud(_build_hud_state(null))


func _on_face_glitch_fixed(glitch_kind: String) -> void:
	_rpc_face_fixed(glitch_kind)
	if not NetworkManager.is_solo:
		_rpc_face_fixed.rpc(glitch_kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_face_fixed(glitch_kind: String) -> void:
	fixes_count += 1
	VfxManager.spawn_face_fix(self, rig.get_disguise_world_pos(glitch_kind))
	rig.flash_lens(Color(0.6, 1.0, 0.8), 0.16)
	rig.punch_fov(2.4)
	SoundFX.foley.play("repair",["mustache","eyes","mouth"].find(glitch_kind))
	if NetworkManager.local_role == NetworkManager.Role.HEAD:
		GameProfile.rumble(0.16, 0.0, 0.06)


func _broadcast_speech(msg: String) -> void:
	SoundFX.play_denied()
	hud.show_speech(msg, 2.2)
	if not NetworkManager.is_solo:
		_rpc_show_speech.rpc(msg)


@rpc("authority", "call_remote", "reliable")
func _rpc_show_speech(line: String) -> void:
	SoundFX.play_denied()
	hud.show_speech(line, 2.2)


# Continuous values must never queue behind old frames. Only game events are reliable.
@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _rpc_snapshot(round_id: int, meter: float, elapsed: float, patrols: Array, risk: float, tilt: float, carrying: bool, version: int, foot: Vector3 = Vector3.ZERO) -> void:
	if not _in_round(round_id) or reviewing or _caught_left > 0. or version != relay.revision:
		return
	suspicion = meter
	peak_suspicion = maxf(peak_suspicion, suspicion)
	elapsed_sec = elapsed
	ground.restore(foot)
	if held_item_node != null and carrying:
		balance = risk
		_sway = tilt
	for i in range(mart.staff_npcs.size()):
		mart.staff_npcs[i].apply_patrol_snapshot(patrols[i])


func _finish_match(victory: bool) -> void:
	if not playing or match_ended:
		return
	var solved := mission.step == 3 if mission.active else paid and relay.solved
	if victory and not solved:
		return
	if training:
		if victory and NetworkManager.is_host_or_solo():
			journey.depart()
		return
	if not NetworkManager.is_solo:
		_rpc_finish_match.rpc(match_seed, victory, elapsed_sec, wrong_count, fixes_count, finish_reason)
	_rpc_finish_match(match_seed, victory, elapsed_sec, wrong_count, fixes_count, finish_reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_finish_match(round_id: int, victory: bool, p_elapsed: float, wrong: int, fixes: int, reason: String) -> void:
	if not _in_round(round_id):
		return
	finish_reason = reason
	match_ended = true
	parcel.reset()
	SoundFX.private_world = false
	if NetworkManager.bot_test:
		bots.stop()
	_last_victory = victory
	mishaps.stop()
	cover.reset()
	rig.react_comic("win" if victory else "loss")
	rig.active = false
	elapsed_sec = p_elapsed
	wrong_count = wrong
	fixes_count = fixes
	SoundFX.set_suspicion_tension(0.0)
	if victory:
		GameProfile.rumble(0.45, 0.55, 0.28)
		if not mission.active:
			VfxManager.spawn_checkout_celebration(self, rig.global_position + Vector3.UP * 1.5)
	else:
		GameProfile.rumble(0.35, 0.70, 0.24)
	# A checkpoint can replay this exact order. Don't hand out its SKU on defeat.
	var tname: String = str(target_spec.get("name", "마왕 공물")) if victory else "미발견"
	if run_stage in [1,2,3]:
		run_time += elapsed_sec
		if victory:
			run_clears = run_stage
	var rank_result := RankScore.evaluate({
		"victory": victory,
		"elapsed": elapsed_sec,
		"stage": run_stage,
		"difficulty": difficulty,
		"wrong": wrong_count,
		"drops": drops,
		"fixes": fixes_count,
		"peak_suspicion": peak_suspicion,
		"impacts": mission.impacts if mission.active else 0,
		"tumbles": mishaps.tumbles,
		"skids": mishaps.skids,
		"saves": mishaps.saves,
	})
	if run_stage in [1,2,3] and (not victory or str(rank_result.grade) != "S"):
		run_s_chain = false
	# Record once per accepted round, even if the result UI is rebuilt.
	var personal_best := false
	var reward_result := {}
	if victory and not NetworkManager.bot_test:
		if run_stage == 4:
			personal_best = GameProfile.record_encore(elapsed_sec,NetworkManager.is_solo)
		elif mission.active:
			personal_best = GameProfile.record_field(run_stage,elapsed_sec,NetworkManager.is_solo,run_time if run_stage == 3 else 0.)
		else:
			personal_best = GameProfile.record(tname,elapsed_sec,NetworkManager.is_solo,wrong_count+drops)
		var rank_key := RankScore.stage_key(run_stage, difficulty)
		var run_s_complete := run_stage == 3 and run_s_chain and str(rank_result.grade) == "S"
		reward_result = GameProfile.record_rank(rank_key, str(rank_result.grade), int(rank_result.total), run_s_complete)
	round_finished.emit(victory, elapsed_sec, tname)
	hud.show_end_screen(victory, elapsed_sec, tname, wrong_count, fixes_count, 0, reason, difficulty,run_stage,run_time,drops,personal_best,rank_result,reward_result)
	SoundFX.score.enter("win" if victory else "loss")
	if victory:
		SoundFX.play_victory()
	else:
		SoundFX.play_collapse()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _in_round(id: int) -> bool:
	return playing and not match_ended and id == match_seed


@rpc("authority","call_remote","reliable")
func _depart(id: int) -> void:
	if _in_round(id):
		departed = true
		rig.briefing = false
		hud.story.clear()


func _update_deadline() -> bool:
	var limit: int = Relay.SECONDS[difficulty]
	if limit == 0:
		return false
	var left := ceili(limit - elapsed_sec)
	if left <= 0 and NetworkManager.is_host_or_solo():
		finish_reason = "마감 시간 초과"
		_finish_match(false)
		return true
	if left < _last_warning and left > 0 and (left <= 10 or left == 30):
		_last_warning = left
		SoundFX.play_countdown(left)
		if left == 30 or left == 10:
			hud.show_speech(tr("남은 시간 %d초!" if mission.active else "마트 마감까지 %d초!") % left,1.4)
	return false


# An action stamped while the player was looking at the previous shelf must
# not silently transfer to a new item if the legs have moved in the meantime.
func _team_input(action: int) -> void:
	if not playing or match_ended or input_blocked or reviewing or _caught_left > 0. or (paid and action != -3):
		return
	var role := NetworkManager.local_role
	if not NetworkManager.can_control_role(role):
		return
	if mission.active:
		if action == -3:
			mission.action(KEY_F)
		return
	if action == -2 and role == NetworkManager.arms_actor_role() and item_on_belt:
		rig.trigger_arms_grab_or_pay()
		return
	var id := ""
	if action == -1:
		if role == 1 or held_item_node != null or item_on_belt:
			return
		var candidate := _select_item(rig.get_grab_world_position())
		if candidate == null:
			hud.show_speech("선반 앞으로 이동해 물건을 정면에 두세요.", 1.7)
			return
		id = candidate.item_id
	elif action == -3:
		if role != 2 or stomp_cooldown > 0.:
			return
	else:
		return
	if NetworkManager.is_host_or_solo():
		_resolve_input(role,id,action,relay.revision)
	else:
		_request_input.rpc_id(1,match_seed,role,id,action,relay.revision)


@rpc("any_peer","call_remote","reliable")
func _request_input(round_id: int, role: int, id: String, action: int, version: int) -> void:
	if _in_round(round_id) and NetworkManager.remote_owns_role(role):
		_resolve_input(role,id,action,version)


func _resolve_input(role: int, id: String, action: int, version: int) -> void:
	if mission.active or not NetworkManager.is_host_or_solo() or reviewing or _caught_left > 0.:
		return
	if action == -3:
		if role != 2 or stomp_cooldown > 0. or version != relay.revision:
			return
		var tune := item_on_belt and belt_scanned and not paid and not relay.solved and not relay.tuned
		if tune and not _near_checkout():
			_broadcast_speech("계산대 앞으로 돌아가서 좌클릭이나 E로 벨트를 고정하세요.")
			return
		var origin := rig.global_position
		if held_item_node == null and not paid and not item_on_belt:
			var bay: int = mart.plate_at(origin)
			if bay >= 0:
				team.sample(bay)
		if not NetworkManager.is_solo:
			_stomp_event.rpc(match_seed,version,origin,tune)
		_stomp_event(match_seed,version,origin,tune)
		return
	if paid:
		return
	if action == -1 and (role == 0 or role == 2) and version == relay.revision:
		var item := _select_item(rig.get_grab_world_position())
		if item == null or item.item_id != id:
			_broadcast_speech("물건이 바뀌었어요. 잠깐 멈추고 다시 확인하세요.")
			return
		if role == 2 and rig.height_stance != item.height_tier:
			_broadcast_speech("다리가 선반 높이를 맞춘 뒤 R을 누르세요.")
			return
		if role == 2 and not team.can_brace(item):
			if not team.sampled_bay(item.bay_id):
				_broadcast_speech("발을 고정하려면 좌클릭이나 E로 위치를 먼저 확인해요.")
			else:
				_broadcast_speech("칸 중앙에서 잠시 멈춰요.")
			return
		if role == 0:
			var dir: Vector3 = item.global_position - rig.global_position
			var gaze := wrapf(atan2(-dir.x,-dir.z)-rig.rotation.y-rig.head_yaw_offset,-PI,PI)
			if absf(gaze) > .91:
				_broadcast_speech("머리가 진열대 정면을 본 뒤 다시 확인하세요.")
				return
		if relay.candidate == id and relay.stamps & (1 << role):
			return
		relay.mark(id,role)
		_latched_pos = rig.global_position
		_set_shelf(id,relay.stamps)
		return


@rpc("authority","call_remote","reliable")
func _stomp_event(round_id: int, version: int, origin: Vector3, tune: bool) -> void:
	if not _in_round(round_id) or version != relay.revision:
		return
	stomp_cooldown = 3.
	_echoes.clear()
	if tune:
		relay.tuned = true
		SoundFX.foley.play("locked")
	rig.stomp()
	await get_tree().create_timer(.15,false).timeout
	if not _in_round(round_id) or version != relay.revision:
		return
	_echo_origin = Vector2(origin.x,origin.z)
	for npc in mart.staff_npcs:
		var point := Vector2(npc.global_position.x,npc.global_position.z)
		if not npc.is_clerk and point.distance_to(_echo_origin) <= 8.:
			_echoes.append(point)
	mart.stomp(origin)
	SoundFX.play_stomp()


func _set_shelf(id: String, marks: int) -> void:
	_shelf_state(match_seed,id,marks)
	if not NetworkManager.is_solo:
		_shelf_state.rpc(match_seed,id,marks)


@rpc("authority","call_remote","reliable")
func _shelf_state(round_id: int, id: String, marks: int) -> void:
	if not _in_round(round_id):
		return
	relay.candidate = id if marks else ""
	relay.stamps = marks
	rig.brace = 0
	if marks & Relay.LEGS:
		rig.brace = 1 if rig.height_stance == "high" else (-1 if rig.height_stance == "low" else 0)
	if marks:
		SoundFX.play_stamp(marks)
