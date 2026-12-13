extends Node

## Dev-only screenshot harness. Activated ONLY with user args, e.g.
##   godot --path . -- --shots=C:/some/dir
## Walks through lobby + the three role views at several vantage points, saves PNGs, then quits.
## Optional: --only=head_a,legs_a  to capture a subset.

var main: Node3D
var out_dir: String = "user://shots"
var only: PackedStringArray = []
var exec_expr: String = ""
var selftest: bool = false

# name, role (-1 = lobby), rig pos, rig yaw deg, head yaw deg, head pitch, settle seconds, extra action
const SHOTS := [
	{"n": "lobby", "role": -1, "wait": 1.2},
	{"n": "head_a", "role": 0, "pos": Vector3(-4.5, 0.1, 8.8), "yaw": 0.0, "hyaw": 0.0, "pitch": -0.05, "wait": 6.0},
	{"n": "head_b", "role": 0, "pos": Vector3(-3.0, 0.1, 1.5), "yaw": -40.0, "hyaw": 0.0, "pitch": -0.08, "wait": 1.2},
	{"n": "head_c", "role": 0, "pos": Vector3(3.0, 0.1, 2.5), "yaw": -75.0, "hyaw": 0.0, "pitch": -0.10, "wait": 1.2},
	{"n": "head_d", "role": 0, "pos": Vector3(-4.5, 0.1, -5.5), "yaw": 0.0, "hyaw": 0.0, "pitch": 0.0, "wait": 1.2},
	{"n": "head_e", "role": 0, "pos": Vector3(0.0, 0.1, 4.0), "yaw": 180.0, "hyaw": 0.0, "pitch": 0.0, "wait": 1.2},
	{"n": "head_f", "role": 0, "pos": Vector3(-2.9, 0.1, -1.0), "yaw": 10.0, "hyaw": 0.0, "pitch": -0.05, "wait": 1.2, "act": "glitch"},
	{"n": "arms_a", "role": 1, "pos": Vector3(-1.75, 0.1, -4.1), "yaw": -90.0, "wait": 1.4},
	{"n": "arms_b", "role": 1, "pos": Vector3(-4.5, 0.1, -7.9), "yaw": 0.0, "wait": 1.4, "act": "tiptoe"},
	{"n": "arms_c", "role": 1, "pos": Vector3(5.9, 0.1, 4.6), "yaw": -90.0, "wait": 1.4, "act": "grab"},
	{"n": "arms_d", "role": 1, "pos": Vector3(5.9, 0.1, 4.6), "yaw": -90.0, "wait": 0.9, "act": "pay"},
	{"n": "legs_a", "role": 2, "pos": Vector3(-4.5, 0.1, 8.8), "yaw": 0.0, "wait": 1.6},
	{"n": "legs_b", "role": 2, "pos": Vector3(0.0, 0.1, 1.5), "yaw": 0.0, "wait": 1.6, "act": "walk"},
	{"n": "legs_c", "role": 2, "pos": Vector3(2.0, 0.1, 5.5), "yaw": -60.0, "wait": 1.6, "act": "tiptoe"},
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			out_dir = a.substr(8)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
		elif a == "--selftest":
			selftest = true
		elif a.begins_with("--exec="):
			exec_expr = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run() -> void:
	await _wait(0.6)
	if selftest:
		await _selftest()
		get_tree().quit()
		return
	var started: bool = false
	for s in SHOTS:
		var sname: String = str(s["n"])
		if only.size() > 0 and not only.has(sname):
			continue
		var role: int = int(s["role"])
		if role >= 0:
			if not started:
				NetworkManager.start_solo(role)
				started = true
			NetworkManager.local_role = role
			main.rig.set_role_camera(role)
			main.rig.global_position = s["pos"]
			main.rig.rotation.y = deg_to_rad(float(s.get("yaw", 0.0)))
			main.rig.velocity = Vector3.ZERO
			main.rig.head_yaw_offset = deg_to_rad(float(s.get("hyaw", 0.0)))
			main.rig.head_pitch = float(s.get("pitch", -0.05))
			main.set("dev_freeze_suspicion", true)
			var act: String = str(s.get("act", ""))
			main.rig.set("dev_force_stance", 1 if act == "tiptoe" else 0)
			main.rig.set("dev_force_move", Vector2(0.0, 1.0) if act == "walk" else Vector2.ZERO)
			if act == "glitch":
				main.rig.mustache_glitch = 0.8
				main.rig.eye_glitch = 0.7
			elif act == "grab":
				_dev_grab_target()
			elif act == "pay":
				if main.held_item_node == null:
					_dev_grab_target()
				main.rig.trigger_arms_place()
				await _wait(2.6)
				NetworkManager.local_role = 2
				main._team_input(-3)
				NetworkManager.local_role = 0
				for feature in ["mustache","eyes","mouth"]:
					main.rig.trigger_head_fix_face(feature)
				NetworkManager.local_role = 1
				for glyph in main.relay.answer():
					main._team_input(glyph)
				main.rig.trigger_arms_grab_or_pay()
				assert(main.reviewing and not main.paid)
				await _wait(3.0)
				assert(main.paid and not main.reviewing)
		if exec_expr != "" and role >= 0:
			var ex := Expression.new()
			if ex.parse(exec_expr, ["main"]) == OK:
				ex.execute([main], self)
		await _wait(float(s.get("wait", 1.0)))
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join(sname + ".png"))
		print("[shot] ", sname, "  fps=", Engine.get_frames_per_second())
	SoundFX.quit_game()


func _dev_grab_target() -> void:
	for it in main.mart.shop_items:
		if bool(it.is_overlord_target):
			main.relay.mark(it.item_id,0)
			main.relay.mark(it.item_id,2)
			main.held_item_node = it
			it.pick_up()
			main.rig.set_held_item_visual(it.get_spec_dict())
			return


func _read_pulses() -> void:
	NetworkManager.local_role = 2
	main.rig.set_role_camera(2)
	main._team_input(-3)
	assert(main.relay.tuned)
	NetworkManager.local_role = 1
	main.rig.set_role_camera(1)


## Plays one full round (and the failure paths) through the real game code so any script error surfaces.
func _selftest() -> void:
	var rig = main.rig
	var mart = main.mart
	NetworkManager.start_solo(1)
	await _wait(0.5)
	main.dev_freeze_suspicion = true
	print("[selftest] target=", main.target_spec.get("name"), " zone=", main.target_spec.get("zone_key"))
	# 1) face glitches + fixes
	NetworkManager.local_role = 0
	rig.set_role_camera(0)
	rig.mustache_glitch = 0.9
	rig.eye_glitch = 0.9
	rig.mouth_glitch = 0.9
	await _wait(0.4)
	for k in ["mustache", "eyes", "mouth"]:
		rig.trigger_head_fix_face(k)
		await _wait(0.2)
	assert(rig.get_face_weirdness() < 0.01)
	# 2) Submit a decoy first, then recover and submit the real offering.
	NetworkManager.local_role = 1
	rig.set_role_camera(1)
	var trap: Node3D = null
	var target: Node3D = null
	for it in mart.shop_items:
		if str(it.trap_kind) == "trap_tactile":
			trap = it
		if bool(it.is_overlord_target):
			target = it
	for attempt in [trap, target]:
		var tier: String = str(attempt.height_tier)
		rig.dev_force_stance = 1 if tier == "high" else (-1 if tier == "low" else 0)
		var fridge: bool = attempt.zone_key == "fridge"
		rig.global_position = mart.stand_for(attempt)
		rig.rotation.y = 0.0 if fridge else -PI / 2.0
		await _wait(0.9)
		rig.trigger_arms_grab_or_pay()
		assert(main.held_item_node == null)
		for role in [2,0,1]:
			NetworkManager.local_role = role
			rig.set_role_camera(role)
			if role == 2:
				main._team_input(-3)
				await _wait(1.16)
			if role != 1:
				main._team_input(-1)
		assert(main.relay.stamps == 5)
		rig.trigger_arms_grab_or_pay()
		await _wait(0.4)
		print("[selftest] holding=", main.held_item_node != null, " stance=", rig.height_stance, " want=", tier)
		assert(main.held_item_node == attempt)
		rig.dev_force_stance = 0
		rig.global_position = Vector3(5.9, 0.1, 4.6)
		rig.rotation.y = deg_to_rad(-90.0)
		await _wait(0.6)
		var prior: int = main.wrong_count
		rig.trigger_arms_place()
		rig.trigger_arms_grab_or_pay()
		assert(main.item_on_belt and main.belt_item_node == attempt and not main.belt_scanned)
		assert(not main.paid and not main.reviewing and main.wrong_count == prior)
		await _wait(2.4)
		assert(main.belt_scanned and main.wrong_count == prior)
		main._team_input(0)
		rig.trigger_arms_grab_or_pay()
		assert(main.relay.entered.is_empty() and not main.reviewing and not main.paid)
		_read_pulses()
		if attempt == trap:
			var old_code: Array = main.relay.answer()
			main._team_input(old_code[0])
			main._team_input(old_code[0])
			assert(main.relay.errors == 1 and not main.relay.tuned and not main.reviewing)
			assert(main.wrong_count == prior and main.relay.entered.is_empty())
			_read_pulses()
			assert(main.relay.answer() != old_code)
		for glyph in main.relay.answer():
			main._team_input(glyph)
		assert(main.relay.solved)
		rig.trigger_arms_grab_or_pay()
		assert(not main.reviewing and not main.paid)
		NetworkManager.local_role = 0
		rig.set_role_camera(0)
		for k in ["mustache","eyes","mouth"]:
			rig.trigger_head_fix_face(k)
		NetworkManager.local_role = 1
		rig.set_role_camera(1)
		var version: int = main.relay.revision
		rig.trigger_arms_grab_or_pay()
		assert(main.reviewing and not rig.active and not main.paid)
		var elapsed: float = main.elapsed_sec
		var meter: float = main.suspicion
		await _wait(0.5)
		rig.trigger_arms_grab_or_pay()
		main._team_input(0)
		await _wait(2.0)
		assert(main.reviewing and not main.paid and main.wrong_count == prior)
		assert(main.elapsed_sec == elapsed and main.suspicion == meter)
		await _wait(0.55)
		assert(not main.reviewing and rig.active and main.paid == (attempt == target))
		assert(main.wrong_count == 1)
		assert(main.relay.errors == 1)
		if attempt == trap:
			assert(not main.item_on_belt and not main.belt_scanned and main.belt_item_node == null)
			assert(main.relay.revision > version and not main.relay.tuned and not main.relay.solved)
			assert(main.relay.stamps == 0 and main.relay.candidate.is_empty())
			assert(attempt.in_world and not attempt.on_belt and attempt.global_position == attempt.home_pos)
			assert(main.suspicion > meter + 14.)
		print("[selftest] paid=", main.paid, " wrong=", main.wrong_count, " suspicion=", snappedf(main.suspicion, 0.1))
	# 3) walk LEGS into a wall, tip-toe, crouch
	NetworkManager.local_role = 2
	rig.set_role_camera(2)
	rig.global_position = Vector3(9.0, 0.1, 9.0)
	rig.rotation.y = deg_to_rad(-90.0)
	rig.dev_force_move = Vector2(0.0, 1.0)
	await _wait(1.0)
	rig.dev_force_move = Vector2.ZERO
	rig.dev_force_stance = 1
	await _wait(0.5)
	rig.dev_force_stance = -1
	await _wait(0.5)
	rig.dev_force_stance = 0
	# 4) escape -> victory screen, then restart, then force a defeat
	rig.global_position = Vector3(0.0, 0.1, 10.2)
	await _wait(1.0)
	print("[selftest] ended=", main.match_ended)
	assert(main.match_ended and main.paid and main.suspicion < 100.0)
	main._restart_match()
	await _wait(0.6)
	main.dev_freeze_suspicion = false
	main.suspicion = 99.9
	rig.mustache_glitch = 1.0
	rig.global_position = mart.staff_npcs[1].global_position + Vector3(0.0, 0.1, 1.2)
	await _wait(1.5)
	print("[selftest] defeat ended=", main.match_ended)
	assert(main.match_ended and main.suspicion >= 100.0)
	main._return_to_lobby()
	await _wait(0.5)
	print("[selftest] done")
