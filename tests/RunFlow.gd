extends "res://tests/CoopFlow.gd"

## Run with tests/run.ps1. Reuse CoopFlow's local invite, real role input and
## checkout helpers. Only positions, collision events and losses are staged.
## Each seat writes and reopens a unique, disposable QA profile.

# In the depot a human player would speak their private reading. Each test
# peer reports only the value for its own seat before receiving an instruction.
var readings := [-1, -1, -1]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not GameProfile.temporary or DisplayServer.get_name() != "headless" or args.size() != 4:
		get_tree().quit(1)
		return
	if args[1] not in ["host", "guest2", "guest3"] or args[3].length() != 32 or not args[3].is_valid_hex_number():
		get_tree().quit(1)
		return
	GameProfile.save_path = "res://.shots/run-%s/%s.cfg" % [args[3], args[1]]
	GameProfile.temporary = false
	if args[1] == "guest2":
		GameProfile.set_language("ko",false)
	super._ready()


func _solo_tour() -> void:
	NetworkManager.start_solo()
	await _exercise()
	# Enter from the mode picker as well as from the ordinary results screen.
	main.difficulty = 3
	NetworkManager.start_solo(NetworkManager.Role.LEGS)
	await _check_round(1)
	_check(NetworkManager.local_role == NetworkManager.Role.LEGS, "mode picker retains chosen role")
	main._return_to_lobby()


func _host() -> void:
	await _step("ready")
	NetworkManager.start_multiplayer_match()
	await _assemble(["guest3", "guest2", "host"], 0)
	await _step("start")
	await _exercise()


func _exercise() -> void:
	var original: int = main.match_seed
	main._start_run()
	_check(main.run_stage == 0 and main.match_seed == original, "active round cannot be replaced")
	await _all("ping")
	main._finish_match(false)
	await _all("result")
	main._start_run()
	if not NetworkManager.is_solo:
		await _assemble(["host", "guest2", "guest3"], 1)
	var zones := []
	var targets := []
	for stage in range(1, 4):
		if stage > 1:
			main._continue_run()
		await _check_round(stage)
		_check(main.target_spec.zone_key not in zones, "different zone each stage")
		_check(main.target_spec.name not in targets, "different objective each stage")
		zones.append(main.target_spec.zone_key)
		targets.append(main.target_spec.name)
		if stage == 2:
			var old_seed: int = main.match_seed
			var previous: Dictionary = main.target_spec.duplicate(true)
			var home: Vector3 = main.mission.target()
			var banked: float = main.run_time
			rig.global_position += Vector3.RIGHT
			await _wait(.35)
			main.elapsed_sec = main.Relay.SECONDS[main.difficulty]-.04
			await _until(func(): return main.match_ended,"depot timeout")
			_check(not main.finish_reason.is_empty(), "timeout reason")
			await _all("result")
			var retry_time: float = main.run_time
			_check(retry_time > banked and main.run_clears == 1, "failed attempt adds time without a clear")
			main._continue_run()
			if not NetworkManager.is_solo:
				await _assemble(["guest2", "guest3", "host"], 3)
			await _check_round(stage)
			_check(main.match_seed != old_seed, "retry uses fresh network round")
			_check(main.run_time == retry_time, "retry keeps total time")
			_check(main.target_spec == previous and main.mission.target() == home, "retry restores mission layout")
			print("CHECKPOINT PASS")
		var before: float = main.run_time
		if stage == 1:
			await _pickup("target")
			await _balance_test()
			await _pickup("trap_tactile")
			await _submit_offering(false)
			_check(main.wrong_count == 1 and main.run_clears == 0 and not main.match_ended, "rejection keeps checkpoint live")
			print("REJECTION PASS")
			await _pickup("target")
			await _submit_offering(true)
			_check(main.paid and main.relay.solved, "checkout earned")
			rig.global_position = main.mart.exit_pos
			await _until(func(): return main.match_ended, "walk out")
		else:
			await _mission(stage)
		_check(main.run_clears == stage and main.run_time > before, "victory progress")
		await _all("result")
		print("STAGE PASS ", stage, " ", main.target_spec.zone_key)
	var last_seed: int = main.match_seed
	main._continue_run()
	_check(main.match_ended and main.match_seed == last_seed and main.run_clears == 3, "no fourth stage")
	await _all("record")
	main._restart_match()
	await _check_round(0)
	main._return_to_lobby()


func _check_round(stage: int) -> void:
	_check(main.run_stage == stage, "expected stage %d" % stage)
	await _all("round")


func _mission(stage: int) -> void:
	var sites := []
	main._finish_match(true)
	_check(not main.match_ended, "no direct win before the mission is complete")
	await _all("outside")
	for index in 3:
		_check(main.mission.step == index and main.mission.phase == 0, "new station")
		var pad: Vector3 = main.mission.target()
		_check(not sites.has(pad), "visit a different station")
		sites.append(pad)
		rig.global_position = pad + Vector3.UP * .1
		if stage == 2:
			readings.fill(-1)
			await _all("read")
			_check(readings[0] in range(3) and readings[1] in range(3) and readings[2] in range(5), "three valid depot readings")
		await _all("station")
		_check(main.mission.step == index + 1, "advance exactly one station")
		print("STATION PASS ", stage, " ", index + 1, " ", pad)
	await _until(func(): return main.match_ended, "mission finale", 6)


func _seat(role: int) -> bool:
	if NetworkManager.is_solo:
		_press(KEY_1 + role)
	return NetworkManager.local_role == role


@rpc("any_peer", "call_local", "reliable")
func _report(value: int) -> void:
	if multiplayer.is_server():
		var seat: int = NetworkManager.peer_roles.get(multiplayer.get_remote_sender_id(), -1)
		if seat in range(3):
			readings[seat] = value


func _read_depot() -> void:
	await _until(func(): return main.mission.inside(), "arrive at depot device", 3)
	await _wait(.12)
	if NetworkManager.is_solo:
		for role in 3:
			_seat(role)
			readings[role] = main.mission.clue(role)
	else:
		_report.rpc_id(1, main.mission.clue(NetworkManager.local_role))


func _brake(stance: int) -> void:
	_key(KEY_C, stance == 0)
	_key(KEY_SPACE, stance == 2)
	await _until(func(): return rig.height_stance == ["low", "mid", "high"][stance], "height from Head", 2)
	_press(KEY_F)
	await _wait(.12)
	_key(KEY_C, false)
	_key(KEY_SPACE, false)


func _dial(field: StringName, desired: int, count: int, left: Key, right: Key) -> void:
	var current: int = main.mission.get(field)
	var turns := posmod(desired - current, count)
	var direction := 1 if turns * 2 <= count else -1
	for i in mini(turns, count - turns):
		_press(right if direction == 1 else left)
		current = posmod(current + direction, count)
		await _until(func(): return main.mission.get(field) == current, "dial sync " + str(field), 2)
	_check(main.mission.get(field) == desired, "dial set")


func _grip_to(goal: int) -> void:
	_key(KEY_F,true)
	await _until(func(): return main.mission.notch() == goal,"feel next notch",6)
	_key(KEY_F,false)


func _relay_clue(sender: int, expected: String) -> void:
	if _seat(sender):
		_press(KEY_Z)
	await _until(func(): return is_inf(main.hud._ping_left), "shared reading",3)
	_check(main.hud._message.text == expected, "localized clue on each seat")
	# A second crew member cannot erase the reading with a generic ping.
	if _seat((sender+1)%3):
		_press(KEY_Z)
	await _wait(.18)
	_check(main.hud._message.text == expected and is_inf(main.hud._ping_left), "reading stays pinned")


func _depot(state: Dictionary) -> void:
	var values: Array = state.values_by_role
	await _relay_clue(0,tr("높이  %s") % tr(main.mission.HEIGHTS[values[0]]))
	if state.step == 0:
		if _seat(0):
			_press(KEY_R)
		await _wait(.2)
		_check(main.mission.phase == 0, "channel cannot start the crane without a brake")
		if _seat(2):
			await _brake((values[0] + 1) % 3)
		await _wait(.95)
		_check(main.mission.step == 0 and main.mission.phase == 0, "wrong height rejected")
	if _seat(2):
		await _brake(values[0])
	await _until(func(): return main.mission.phase >= 1, "Legs applied brake", 3)
	await _relay_clue(2,tr("압력  %d") % (values[2]+1))
	if _seat(1):
		await _wait(.12)
		await _grip_to(values[2])
	await _until(func(): return main.mission.phase >= 2, "Arms matched pressure", 5)
	await _relay_clue(1,tr("배관  %d") % (values[1]+1))
	if _seat(0):
		await _wait(.12)
		await _dial(&"setting", values[1], 3, KEY_LEFT, KEY_RIGHT)
		_press(KEY_R)


func _pulse(role: int, key: Key) -> void:
	# Tap just after the leading edge. A late tap at the trailing edge can
	# reach the host after the window closes, even on a local connection.
	await _until(func(): return not main.mission.in_window(role), "pulse leaves band", 6)
	await _until(func(): return main.mission.in_window(role), "pulse enters band", 8)
	await _wait(.06)
	_press(key)


func _orbit(state: Dictionary) -> void:
	await _until(func(): return main.mission.inside(), "arrive at orbital device", 3)
	await _wait(.12)
	await _relay_clue(0,tr("신호  %s") % tr(main.mission.STARS[state.star]))
	if state.step == 0:
		if _seat(1):
			await _grip_to((state.sector + 1) % 8)
		await _wait(.95)
		_check(main.mission.phase == 0 and main.mission.step == 0, "wrong constellation rejected")
	if _seat(1):
		await _grip_to(state.sector)
	await _until(func(): return main.mission.phase >= 1, "Arms acquired signal", 10)
	if _seat(0):
		await _pulse(0, KEY_R)
	await _until(func(): return main.mission.phase >= 2, "Head synchronized orbit", 10)
	if _seat(2):
		await _pulse(2, KEY_F)


func _station(state: Dictionary) -> void:
	_check(main.mission.step == state.step and main.mission.target() == state.home, "station sync")
	if state.stage == 2:
		await _depot(state)
	else:
		await _orbit(state)
	await _until(func(): return main.mission.step == state.step + 1, "station complete", 10)
	_check(not main.paid and not main.item_on_belt and not main.relay.solved, "no retail checkout")
	if state.step < 2:
		_check(not main.match_ended and main.mission.phase == 0, "await next station")


func _pickup(kind: String) -> void:
	var item := _item(kind)
	_stage(item)
	if NetworkManager.is_solo:
		_press(KEY_3)
		_key(KEY_SPACE, item.height_tier == "high")
		_key(KEY_C, item.height_tier == "low")
		await _wait(.35)
		_check(main.team._focus_id == item.item_id, "center the correct slot")
		if not main.team.sampled_bay(item.bay_id):
			_press(KEY_F)
			await _wait(1.12)
		_check(main.team.can_brace(item), "plate and posture ready")
		_press(KEY_R)
		_press(KEY_1)
		_press(KEY_R)
		_press(KEY_2)
		await _pick_item(item.item_id)
	else:
		await _step("stance")
		await _step("head")
		await _step("read_plate")
		await _step("legs_second")
		await _step("grab")
	await _all("carry", kind)


func _submit_offering(expect_payment: bool) -> void:
	if not NetworkManager.is_solo:
		await _team_checkout(expect_payment)
		return
	var wrong: int = main.wrong_count
	rig.global_position = main.mart.checkout_pos + Vector3.UP * .1
	_press(KEY_2)
	_press(KEY_G)
	_press(KEY_F)
	_check(main.item_on_belt and not main.belt_scanned and not main.reviewing and not main.paid, "wait for barcode")
	_press(KEY_1)
	await _until(func(): return main.belt_scanned, "solo barcode")
	_repair()
	_solo_read_pulses()
	_check(main.wrong_count == wrong, "barcode and pulses do not reveal product")
	await _submit_for_review(expect_payment)


func _balance_test() -> void:
	# The open foreground allows a running turn without an unintended collision.
	rig.global_position = main.SPAWN_POS
	rig.rotation.y = 0.0
	await _all("turn")
	_check(main.balance > 0.0 and main.balance < 1.0, "running turn destabilises cargo")
	await _all("stop")
	await _until(func(): return main.balance <= .001, "rest restores balance", 6)
	await _all("guard")
	await _collisions()
	await _all("release")
	var prior: float = main.suspicion
	await _collisions()
	_check(main.suspicion > prior, "drop increases suspicion")
	await _all("drop")
	print("BALANCE PASS")


func _collisions() -> void:
	for i in range(4):
		if i > 0:
			await _wait(.48)
		main._on_rig_bump_vibration(Vector3.ZERO)
		if main.held_item_node == null:
			break


func _all(action: String, kind := "target") -> void:
	var state := {
		"seed": main.match_seed, "stage": main.run_stage, "time": main.run_time,
		"clears": main.run_clears, "order": main.target_spec,
		"kind": kind
	}
	if main.run_stage < 2:
		state.home = _item("target").home_pos
	elif action in ["station", "round"]:
		state.home = main.mission.target()
		state.step = main.mission.step
		if action == "station":
			if main.run_stage == 2:
				state.values_by_role = readings.duplicate()
			else:
				state.sector = main.mission.sector()
				state.star = main.mission.clue(0)
	if NetworkManager.is_solo:
		await _observe(action, state)
		return
	acknowledgements.clear()
	_observe.rpc(action, state)
	await _until(func(): return acknowledgements.size() == players, action, 24 if action == "station" else 6)


@rpc("authority", "call_local", "reliable")
func _observe(action: String, state: Dictionary) -> void:
	var solo := NetworkManager.is_solo
	var legs := solo or NetworkManager.local_role == NetworkManager.Role.LEGS
	var arms := solo or NetworkManager.local_role == NetworkManager.Role.ARMS
	match action:
		"ping":
			# In co-op the sender is a guest. Every peer verifies delivery, the
			# ignored repeat, and the first allowed message after cooldown.
			var ping_at := Time.get_ticks_msec()
			if arms:
				_press(KEY_Z)
			await _wait(.24)
			var initial: float = main.hud._ping_left
			_check(initial > 0.0, "Z signal delivered")
			await _wait(.35)
			if arms:
				_press(KEY_Z)
			await _wait(.18)
			var after_repeat: float = main.hud._ping_left
			_check(after_repeat < initial - .25, "Z cooldown")
			# A slow loading frame can advance a SceneTreeTimer on the same
			# frame it was created. Match the host's monotonic cooldown clock.
			await _until(func(): return Time.get_ticks_msec() - ping_at >= 1350, "ping clock")
			if arms:
				_press(KEY_Z)
			await _wait(.21)
			_check(main.hud._ping_left > after_repeat, "Z cooldown expires")
			print("PING PASS")
		"outside":
			_check(not main.mission.inside(), "spawn outside first pad")
			if _seat(2 if state.stage == 2 else 1):
				_press(KEY_F)
			await _wait(.22)
			_check(not main.match_ended and main.mission.step == 0 and main.mission.phase == 0, "interaction requires proximity")
		"read":
			await _read_depot()
		"station":
			await _station(state)
		"round", "result":
			var active := action == "round"
			_check(main.match_ended != active and main.playing, "round/result sync")
			_check(main.run_stage == state.stage and main.match_seed == state.seed, "stage and round ID sync")
			_check(main.run_clears == state.clears and absf(main.run_time - state.time) < .02, "progress sync")
			if active:
				_check(main.target_spec == state.order, "objective sync")
				if state.stage >= 2:
					_check(main.mart.location == state.stage and main.mart.staff_npcs.is_empty(), "dedicated mission map")
					_check(SoundFX.score.scene_name() == ("depot" if state.stage==2 else "orbit"), "dedicated score")
					_check(main.mart.shop_items.is_empty() and main.mart.recipe_lists.is_empty(), "no shopping stock")
					_check(main.mission.step == 0 and main.mission.phase == 0 and main.mission.target() == state.home, "mission reset")
				else:
					_check(_item("target").home_pos == state.home and main.mart.shop_items.size() == 72, "store restored")
				_check(main.difficulty == maxi(0, main.run_stage - 1), "difficulty progression")
				_check(main.run_clears == maxi(0, main.run_stage - 1), "checkpoint progress")
				_check(not main.paid and not main.reviewing and main.held_item_node == null and main.relay.stamps == 0, "cargo reset")
				_check(main.wrong_count == 0 and main.relay.felt_id.is_empty(), "stage resets checkout and touched slot")
				_check(main.drops == 0, "drop count reset")
				_check(main.balance == 0.0 and main.hud._ping_left <= 0.0, "balance and ping reset")
				if main.run_stage == 0:
					_check(main.run_time == 0.0, "ordinary round clears run")
				auto_fix = state.stage < 2
			else:
				if not solo and not multiplayer.is_server():
					main._start_run()
					main._continue_run()
					_check(main.match_ended and main.match_seed == state.seed, "only host changes rounds")
				if main.run_clears < 3:
					_check(GameProfile.run_best(solo) == 0.0, "no partial record")
		"carry":
			if legs:
				_key(KEY_SPACE, false)
				_key(KEY_C, false)
			await _wait(.28)
			_check(main.held_item_node == _item(state.kind), "pickup synced")
		"turn", "stop":
			if legs:
				if solo:
					_press(KEY_3)
				for key in [KEY_W, KEY_RIGHT, KEY_SHIFT]:
					_key(key, action == "turn")
			await _wait(.55 if action == "turn" else .38)
			if action == "turn":
				_check(main.balance > 0.0 and main.held_item_node != null, "instability synced")
		"guard", "release":
			await _wait(.16)
			_check(main.held_item_node != null and main.balance < .02, "rest and protection prevent drops")
			if arms:
				if solo:
					_press(KEY_2)
				_key(KEY_SHIFT, action == "guard")
			await _wait(.25)
			_check(rig.arms_tucked == (action == "guard"), "arm protection sync")
		"drop":
			await _wait(.2)
			var item := _item("target")
			_check(main.held_item_node == null and main.relay.stamps == 0 and main.balance == 0.0, "drop clears stamps")
			_check(main.drops == 1 and main.wrong_count == 0, "drop and wrong order counted separately")
			_check(item.in_world and item.global_position == item.home_pos, "dropped product returns to shelf")
		"record":
			_check(not GameProfile.save_error, "save succeeded")
			_check(not GameProfile.record_run(state.time + 1., solo), "slower completion cannot replace best time")
			var reopened := ConfigFile.new()
			_check(reopened.load(GameProfile.save_path) == OK, "reload isolated profile")
			GameProfile._load_profile()
			_check(not GameProfile.save_error and GameProfile.wins() == 3, "one saved victory for each stage")
			for stage in [2,3]:
				_check(GameProfile.field_best(stage,solo)>0., "field record committed")
				_check(GameProfile.field_best(stage,not solo)==0., "separate field records")
			_check(absf(main.elapsed_sec-GameProfile.field_best(3,solo))<.02,"docking clock persisted")
			_check(absf(GameProfile.run_best(solo) - state.time) < .02, "saved completion time")
			_check(GameProfile.run_best(not solo) == 0.0, "solo and team records separate")
			print("RECORD PASS wins=",GameProfile.wins()," depot=",GameProfile.field_best(2,solo),
				" orbit=",GameProfile.field_best(3,solo)," total=",GameProfile.run_best(solo))
	if not solo:
		_ack.rpc_id(1, [])
