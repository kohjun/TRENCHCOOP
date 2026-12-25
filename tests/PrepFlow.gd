extends Node

## Three real ENet clients. Files synchronize the test cameras, never the game.
## Only connection setup and the first loss are staged. Use tests/prep.ps1.
const Grip = preload("res://tests/MouseGrip.gd")
const SEATS := ["host", "guest2", "guest3"]
const NICKS := ["별사탕", "구름", "우주먼지"]
const MainScene := preload("res://scenes/Main.tscn")
var main
var seat: int
var port: int
var folder: String
var camera: bool
var failed := false
var phase := "setup"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.has_feature("editor") or args.size() != 4 or not GameProfile.save_path.ends_with("-qa.cfg"):
		get_tree().quit(1)
		return
	seat = SEATS.find(args[0])
	port = args[1].to_int()
	if seat < 0 or port < 1024 or port > 65534 or args[2].length() != 32 or not args[2].is_valid_hex_number():
		get_tree().quit(1)
		return
	process_mode = PROCESS_MODE_ALWAYS
	folder = "res://.shots/prep/%s/" % args[2]
	camera = DisplayServer.get_name() != "headless"
	GameProfile.file.clear()
	GameProfile.save_path = folder + SEATS[seat] + ".cfg"
	GameProfile.set_option("name", NICKS[seat])
	get_tree().create_timer(145.).timeout.connect(func(): _check(false, "deadline"))
	main = MainScene.instantiate()
	add_child(main)
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not failed:
		failed = true
		push_error("FAIL %s %s | %s" % [SEATS[seat], phase, message])
		get_tree().quit(1)


func _wait_for(condition: Callable, label: String) -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			_check(false, "waiting for " + label)
			return
		await get_tree().process_frame


func _write(name: String, value := "ok") -> void:
	var f := FileAccess.open(folder + name, FileAccess.WRITE)
	_check(f != null, "create marker " + name)
	if f:
		f.store_string(value)
		f.close()


func _barrier(tag: String) -> void:
	_write(tag + "." + SEATS[seat])
	for player in SEATS:
		var path: String = folder + tag + "." + player
		await _wait_for(func(): return FileAccess.file_exists(path), tag + " " + player)


func _capture(tag: String) -> void:
	phase = tag
	# Let the climb, coat pop or receipt animation settle on every GPU.
	await get_tree().create_timer(.59).timeout
	if camera:
		await RenderingServer.frame_post_draw
		if NetworkManager.preparing:
			var prep = main.lobby._prep
			_check(prep._people.size() == 3 and is_instance_valid(prep._disguise), "all stage models loaded")
			_check(prep._disguise.visible == NetworkManager.buckled, "correct outer disguise")
			_check(prep._elbows.size() == 4, "both carriers have two independent elbows")
			for i in 2:
				var loaded := NetworkManager.stack_ids.size() > i+1
				var right: Node3D = prep._elbows[i*2]
				var left: Node3D = prep._elbows[i*2+1]
				_check(right.get_parent().get_parent() == prep._people[i], "own right arm")
				_check(left.get_parent().get_parent() == prep._people[i], "own left arm")
				var a: Vector3 = prep._people[i].to_local(right.to_global(Vector3(0,.166,.045)))
				var b: Vector3 = prep._people[i].to_local(left.to_global(Vector3(0,.166,.045)))
				_check(a.distance_to(b*Vector3(-1,1,1)) < .002, "mirrored wrists")
				var pad: float = prep.RISE[i+1]-prep.RISE[i]
				_check(a.y >= pad if loaded else a.y < pad-.18, "support only the next passenger")
			for alien in prep._people:
				_check(alien.visible != NetworkManager.buckled, "inner models follow coat")
		var img := get_viewport().get_texture().get_image()
		var filename: String = SEATS[seat] + "-" + tag + ".png"
		_check(not img.is_empty() and img.save_png(folder + filename) == OK, "save " + filename)
		print("SHOT ", filename, " ", img.get_size())
	await _barrier(tag)


func _click(caption: String, events := [true, false]) -> void:
	phase = caption
	await get_tree().create_timer(.3).timeout
	var hit: Button
	for control in main.find_children("*", "Button", true, false):
		if control.is_visible_in_tree() and (control.text == caption or control.name == caption):
			hit = control
			break
	if not is_instance_valid(hit) or hit.disabled:
		_check(false, "missing or disabled button")
		return
	var transform := hit.get_global_transform_with_canvas()
	var rect := transform * Rect2(Vector2.ZERO, hit.size)
	_check(get_viewport().get_visible_rect().encloses(rect), "button outside viewport " + str(rect))
	var pos := rect.get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	get_viewport().push_input(motion, true)
	_check(get_viewport().gui_get_hovered_control() == hit, "button obscured at " + str(pos))
	for down in events:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		get_viewport().push_input(e, true)
	print("CLICK ", caption, " ", pos)


func _run() -> void:
	await _barrier("loaded")
	if seat == 0:
		_check(NetworkManager.host_game(port, NICKS[seat]) == OK, "listen")
		_write("invite", NetworkManager.invite_string())
		_write("open")
	else:
		await _wait_for(func(): return FileAccess.file_exists(folder + "open"), "host")
		var invite := FileAccess.get_file_as_string(folder + "invite")
		_check(NetworkManager.join_game(invite, port, NICKS[seat]) == OK, "join")
	await _wait_for(func(): return NetworkManager.peer_names.size() == 3, "complete roster")
	main.lobby._room()
	await _click("준비 완료")
	await _wait_for(NetworkManager.can_start_match, "three ready")
	_check(NetworkManager.peer_roles.values().count(-1) == 3, "no role assignment in room")
	await _capture("00-room")
	if seat == 0:
		await _click("작전 시작")
	await _assemble("01", [0,1,2], 1)
	await _training()
	var old_seed: int = main.match_seed
	var old_role := NetworkManager.local_role
	var checkpoint: Dictionary = main.target_spec.duplicate(true)
	if seat == 0:
		main._finish_match(false)
	await _wait_for(func(): return main.match_ended, "failure receipt")
	await _capture("02-failure")
	if seat == 0:
		await _click("이 단계 다시")
	await _assemble("03", [2,0,1], 3)
	_check(main.match_seed != old_seed and NetworkManager.local_role != old_role, "new round and new role")
	_check(not main.training and main.run_stage == 1 and main.target_spec == checkpoint, "same order on retry")
	await _barrier("verified")
	if seat == 0:
		main._return_to_lobby()
	await _wait_for(func(): return NetworkManager.is_solo, "disconnect")
	_check(not main.playing and not NetworkManager.preparing and main.lobby._scene.visible, "back to lobby")
	_check(not GameProfile.save_error, "isolated profile")
	print("PASS prep ", SEATS[seat])
	get_tree().quit()


func _shuffle_and_reset() -> void:
	var previous := [0,0,0]
	for draw in 2:
		if seat == 0:
			await _click("RoleShuffle")
		await _wait_for(func(): return not NetworkManager.role_plan.has(0) and NetworkManager.role_plan != previous, "new shuffle")
		var proposal := NetworkManager.role_plan.duplicate()
		for id in NetworkManager.peer_names:
			_check(proposal.count(id) == 1, "one seat per player")
		_check(NetworkManager.role_votes.is_empty() and NetworkManager.stack_ids.is_empty(), "shuffle requires fresh consent")
		var tag := "shuffle-%d" % draw
		if seat == 0:
			_write(tag,JSON.stringify(proposal))
		await _barrier(tag)
		_check(FileAccess.get_file_as_string(folder+tag) == JSON.stringify(proposal), "same shuffled seats on all peers")
		previous = proposal
		if draw == 0:
			if seat == 0:
				await _click("RoleConfirm")
			await _wait_for(func(): return NetworkManager.role_votes == [1], "host approves first shuffle")
			if seat == 1:
				await _click("RoleConfirm", [true])
			await _barrier("first-vote")
		else:
			if seat == 1:
				await _click("RoleConfirm", [false])
			await _barrier("released-after-reroll")
			await get_tree().create_timer(.4).timeout
			_check(NetworkManager.role_votes.is_empty(), "releasing a held mouse cannot accept a reroll")
			await _barrier("no-stale-vote")
	if seat == 0:
		await _click("RoleReset")
	await _wait_for(func(): return NetworkManager.role_plan == [0,0,0], "return to manual picks")
	await _barrier("manual-again")


func _assemble(prefix: String, order: Array, style: int) -> void:
	await _wait_for(func(): return NetworkManager.preparing, "dressing room")
	_check(not main.playing and not main.hud._result.is_visible_in_tree(), "results hidden")
	_check(main.lobby._prep.is_visible_in_tree() and NetworkManager.stack_ids.is_empty(), "empty stage")
	_check(NetworkManager.role_plan == [0,0,0] and NetworkManager.role_votes.is_empty(), "manual selection by default")
	if seat == 0:
		await _click("Coat%d" % style)
	await _wait_for(func(): return NetworkManager.coat_style == style, "team coat")
	await _capture(prefix + "-0-empty")
	if prefix == "01":
		await _shuffle_and_reset()
	# Pick Head first to prove that succession is independent of click order.
	var expected := [0,0,0]
	for i in 3:
		var slot: int = [2,0,1][i]
		var actor: int = order[slot]
		expected[slot] = NetworkManager.peer_names.find_key(NICKS[actor])
		if seat == actor:
			await _click("Role%d" % NetworkManager.STACK_ORDER[slot])
		await _wait_for(func(): return NetworkManager.role_plan == expected, "role plan " + str(expected))
		_check(NetworkManager.stack_ids.is_empty() and NetworkManager.role_votes.is_empty(), "choice does not automatically confirm")
		_check(not NetworkManager.buckled and not NetworkManager.match_active, "no early entry")
		if i < 2:
			await _capture(prefix + "-" + str(i+1) + "-stack")
	await _barrier(prefix+"-picked")
	if seat != 0:
		await _click("RoleConfirm")
	await _wait_for(func(): return NetworkManager.role_votes.size() == 2, "both guests agree")
	_check(NetworkManager.stack_ids.is_empty() and not NetworkManager.buckled, "two votes cannot start stacking")
	await _barrier(prefix+"-guests")
	if seat == 0:
		await _click("RoleConfirm")
	await _wait_for(func(): return NetworkManager.stack_ids == expected, "stack by unanimous agreement")
	await get_tree().create_timer(.95).timeout
	await _capture(prefix+"-3-stack")
	_check(not main.playing and NetworkManager.local_role == -1,"no assignment before host opens door")
	if seat == order.back():
		await _click("코트 조이기")
	await _wait_for(func(): return NetworkManager.buckled, "sealed")
	_check(NetworkManager.preparing and not main.playing, "wait for host")
	await _capture(prefix + "-4-buckled")
	if seat == 0:
		await _click("합동 연습" if prefix == "01" else "작전 재개")
	await _wait_for(func(): return main.playing and not main.match_ended, "mart")
	_check(main.rig.active and NetworkManager.local_role == 2 - order.find(seat), "correct viewpoint")
	_check(not NetworkManager.preparing and NetworkManager.coat_style == style, "team style retained")
	await _capture(prefix + "-5-entry")


func _key(code: Key, down: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code,true)
	_key(code,false)


func _turn(yaw: float) -> void:
	var offset := wrapf(yaw - main.rig.rotation.y, -PI, PI)
	if absf(offset) < .022:
		return
	var key := KEY_A if offset > 0. else KEY_D
	_key(key,true)
	while absf(wrapf(yaw - main.rig.rotation.y, -PI, PI)) > .022:
		await get_tree().physics_frame
	_key(key,false)


func _walk(target: Vector3) -> void:
	var direction: Vector3 = target - main.rig.global_position
	direction.y = 0.
	direction = direction.normalized()
	await _turn(atan2(-direction.x,-direction.z))
	_key(KEY_W,true)
	while not main.walking and (target - main.rig.global_position).dot(direction) > .36:
		await get_tree().physics_frame
	_key(KEY_W,false)
	if not main.walking:
		await get_tree().create_timer(.48).timeout
		_check(main.rig.global_position.distance_to(target) < .55,"walk to " + str(target))


func _say(message: String) -> void:
	_tap(KEY_ENTER)
	_check(main.lobby._chat.editing and main.input_blocked, "team chat opened")
	main.lobby._chat._entry.text = message
	_tap(KEY_ENTER)
	_check(not main.lobby._chat.editing and not main.input_blocked, "team chat sent")


func _training() -> void:
	phase = "practice"
	_check(main.training and main.mart.location == -1 and main.mart.shop_items.size() == 24,"only two cooler bays")
	_check(main.mart.staff_npcs == [main.mart.clerk_npc] and not main.ground.visible,"clerk only, no hazards")
	_check(main.rig.global_position.distance_to(main.PRACTICE_POS) < .25 and not main.departed,"spawn in training room")
	_check(not GameProfile.setting("training_done",false),"first session")
	var item: Node3D
	var decoy: Node3D
	for product in main.mart.shop_items:
		if product.trap_kind == "target":
			item = product
		if product.trap_kind == "trap_sound":
			decoy = product
	_check(item != null and decoy != null and item.bay_id != decoy.bay_id, "a decoy misses the sound clue")
	if seat == 0:
		await _walk(main.mart.stand_for(item))
		await _turn(0.)
		_key(KEY_SPACE,item.height_tier == "high")
		_key(KEY_C,item.height_tier == "low")
	await _wait_for(func(): return main.departed and main.team._focus_id == item.item_id,"real movement to target row")
	await _capture("01-6-shelf")
	if seat == 2:
		_key(KEY_X,true)
	if seat == 1:
		await Grip.hold(get_tree(),.2)
	if seat == 0:
		_tap(KEY_F)
	await _wait_for(func(): return main.team.sampled_bay(item.bay_id) and main.team._sample_lock <= 0., "plate read")
	_check(main.held_item_node == null and main.relay.stamps == 0, "short click leaves the product on the shelf")
	_check(main._build_hud_state(item).target_spec.has("echo_id") == (seat == 0), "only Legs get the listening reference")
	_check(main.hud.inspection.visible == (seat == 2), "only Head examines package")
	await _capture("01-7-inspection")
	if seat == 2:
		_key(KEY_X,false)
	await _barrier("inspection-done")
	if seat == 1:
		Grip.edge(get_viewport(),true)
	await _wait_for(func(): return main.held_item_node == item,"Arms pick up without waiting for confirmations")
	if seat == 1:
		Grip.edge(get_viewport(),false)
	if seat == 0:
		_key(KEY_SPACE,false)
		_key(KEY_C,false)
	if seat == 1:
		_key(KEY_SHIFT,true)
	await _wait_for(func(): return main.rig.arms_tucked, "Arms conceal item")
	if seat == 0:
		await _walk(main.mart.checkout_pos)
		await _turn(-PI*.5)
	await _wait_for(func(): return main._near_checkout(),"reach checkout")
	await _barrier("counter-facing")
	await _capture("01-8-counter")
	if seat == 1:
		_key(KEY_SHIFT,false)
	await _wait_for(func(): return not main.rig.arms_tucked, "Arms ready at counter")
	if seat == 1:
		_tap(KEY_G)
	await _wait_for(func(): return main.belt_scanned,"cashier scans")
	_check(main.item_on_belt and not main.paid and not main.reviewing,"scan conceals verdict")
	await _capture("01-9-scanned")
	await _handoff()
	await _wait_for(func(): return main.reviewing,"review begins")
	_check(not main.paid and not main.rig.active,"wait for robot")
	await _capture("01-a-review")
	await _wait_for(func(): return main.paid, "robot approves")
	_check(main.suspicion == 0. and main.elapsed_sec == 0. and main.wrong_count == 0, "untimed safe rehearsal")
	if seat == 0:
		await _turn(atan2(main.rig.global_position.x,main.rig.global_position.z-main.mart.exit_pos.z))
	await _barrier("door-facing")
	await _capture("01-b-door")
	if seat == 0:
		await _walk(main.mart.exit_pos)
	await _wait_for(func(): return main.walking, "walk to Stage 1")
	_check(not main.playing and not main.rig.active,"controls paused during walk")
	await _capture("01-c-walk")
	await _wait_for(func(): return main.playing and not main.training and not main.walking, "arrival")
	_check(main.run_stage == 1 and main.mart.location == 1 and main.mart.shop_items.size() == 72,"full Stage 1")
	_check(main.rig.active and NetworkManager.local_role == 2-seat and NetworkManager.coat_style == 1,"same stack")
	_check(not main.paid and not main.belt_scanned and not main.relay.solved,"clean checkout")
	var saved := ConfigFile.new()
	_check(GameProfile.save_path == folder + SEATS[seat] + ".cfg" and saved.load(GameProfile.save_path) == OK,"isolated save")
	_check(saved.get_value("options","training_done",false) and GameProfile.wins() == 0,"training saved without win")
	await _capture("01-d-arrival")


func _handoff() -> void:
	# Report readiness over team chat. Only the final handoff starts review.
	if seat == 0:
		_tap(KEY_F)
	if seat == 2:
		for key in [KEY_Q,KEY_E,KEY_F]:
			_tap(key)
	await _wait_for(func(): return main.relay.tuned and main.relay.face_clear(main.rig), "Legs tune, Head repairs disguise")
	if seat == 0:
		_say("진동 확인")
	if seat == 2:
		_say("변장 완료")
	await _wait_for(func(): return main.lobby._chat.history.size() == 2,"both readiness messages")
	var messages := str(main.lobby._chat.history)
	_check(messages.contains("진동 확인") and messages.contains("변장 완료"),"ready messages delivered")
	_check(not main.relay.solved and not main.paid and not main.reviewing,"no automatic submission")
	await _barrier("ready-to-submit")
	if seat == 1:
		_tap(KEY_F)
