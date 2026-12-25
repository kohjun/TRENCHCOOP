extends "res://tests/CoopFlow.gd"

## --headless --fixed-fps 60 tests/BotFlow.tscn -- --profile-test
## Play only one seat at a time. No scripted character transforms, bot action
## calls, suspicion freeze, or simulated shelf and register state.
var _seat := -1


func _ready() -> void:
	if not OS.has_feature("editor") or not GameProfile.save_path.ends_with("-qa.cfg"):
		get_tree().quit(1)
		return
	get_tree().create_timer(355.).timeout.connect(func(): _check(false,"test deadline"))
	_run.call_deferred()


func _process(delta: float) -> void:
	super._process(delta)
	if not main.playing or main.match_ended:
		return
	if main.mishaps.can_press(_seat):
		_press(KEY_B)
	if main.cover.active and _seat == 0:
		_press(KEY_R)


func _run() -> void:
	var records: String = GameProfile.file.encode_to_text()
	var initial_level: int = main.difficulty
	for role in 3:
		_seat = role
		auto_fix = role == 0
		NetworkManager.start_bot_test(role)
		# Keep the floor plan repeatable; teammate candidate order stays random.
		main._orders[0] = [45,49,84736][role]
		main._launch(0,1,0.)
		await _wait(.25)
		_check(main.playing and main.run_stage == 1 and NetworkManager.bot_test,"entry")
		_check(main.bots.candidates.size() == 3,"only the other two clues")
		for i in 3:
			_press([KEY_1,KEY_2,KEY_3][i])
			_check(NetworkManager.can_control_role(i) == (i == role),"ownership")
		_press(KEY_TAB)
		_check(NetworkManager.local_role == role and NetworkManager.solo_strict_controls,"role lock")
		if role == 0:
			await _play(false)
		await _play(true)
		_check(main._last_victory and main.run_clears == 1,"mart cleared")
		print("BotFlow role=",role," seconds=",snappedf(main.elapsed_sec,.1)," errors=",main.wrong_count)
		_check(GameProfile.file.encode_to_text() == records,"no trophies or profile changes")
		main._continue_run()
		await _wait(.15)
		_check(main.mission.active and main.run_stage == 2 and NetworkManager.local_role == role,"field handoff")
		main._return_to_lobby()
		await _wait(.1)
		_check(main.difficulty == initial_level and not NetworkManager.bot_test and not NetworkManager.solo_strict_controls,"restore session")
	NetworkManager.start_solo(1)
	_press(KEY_3)
	_check(NetworkManager.local_role == 2,"ordinary solo seat switching")
	main._return_to_lobby()
	if not finished:
		print("PASS BotFlow")
		finished = true
		get_tree().quit()


func _pointer(button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = get_viewport().get_visible_rect().get_center()
	event.global_position = event.position
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _inspect_candidates() -> void:
	var bots = main.bots
	for attempt in bots.candidates.size()+1:
		var item: Node3D = bots.candidates[bots.index]
		await _until(func(): return bots.can_pick(item),"AI aligns at selected shelf")
		_press(KEY_N)
		_check(bots.candidates[bots.index] == item,"N never skips the current shelf")
		if attempt == 0:
			_key(KEY_F,true)
			await _wait(.85)
			_key(KEY_F,false)
			_pointer(MOUSE_BUTTON_LEFT,true)
			await _wait(.16)
			_pointer(MOUSE_BUTTON_LEFT,false)
			await _wait(.7)
			_check(main.held_item_node == null and bots.can_pick(item),"F and a short click cannot pick up")
		_pointer(MOUSE_BUTTON_LEFT,true)
		await _wait(.8)
		_pointer(MOUSE_BUTTON_LEFT,false)
		_check(main.held_item_node == item and bots.inspecting_item(),"long left press picks up the item")
		_check(main.relay.stamps == 0,"inspection does not require partner stamps")
		_check(main.hud._handling.is_visible_in_tree() and main.hud._go_checkout.is_visible_in_tree(),"held controls available")
		var spot := _position()
		_press(KEY_N)
		_pointer(MOUSE_BUTTON_RIGHT,true)
		await _wait(.75)
		_pointer(MOUSE_BUTTON_RIGHT,false)
		_check(main.held_item_node == item and bots.candidates[bots.index] == item,"N and squeezing cannot replace or drop the item")
		_check(spot.distance_to(_position()) < .1 and bots.inspecting_item(),"AI waits at the rack")
		if attempt > 0 and item.is_overlord_target:
			_pointer(MOUSE_BUTTON_MIDDLE,true)
			_pointer(MOUSE_BUTTON_MIDDLE,false)
			_check(not bots.inspecting_item() and main.held_item_node == item,"middle click commits the held item")
			return
		_press(KEY_G)
		_check(main.held_item_node == null and item.in_world and bots.candidates[bots.index] != item,"G returns before moving on")
		print("returned ",item.item_id," then approaching ",bots.candidates[bots.index].item_id)
	_check(false,"inspect each candidate before checkout")


func _play(correct: bool) -> void:
	var bots = main.bots
	if _seat == 1:
		await _inspect_candidates()
	var item = bots.candidates[bots.index]
	if _seat != 1:
		for i in bots.candidates.size():
			if item.is_overlord_target == correct:
				break
			_press(KEY_N)
			item = bots.candidates[bots.index]
	_check(item.is_overlord_target == correct,"cycle through shortlist")
	print("approach ",_seat," ",item.item_id," correct=",correct)
	if _seat == 2:
		var stand: Vector3 = main.mart.stand_for(item)
		await _walk(Vector2(stand.x,3.75))
		await _cross_tiles(stand.x)
		await _walk(Vector2(stand.x,stand.z))
		await _turn(-PI*.5)
		_key(KEY_C,true)
		await _wait(.35)
		_check(main.team._focus_id == item.item_id,"reached shelf")
		_press(KEY_F)
		await _until(func(): return main.team.can_brace(item),"read plate")
	if _seat != 1:
		var partner_marks := 4 if _seat == 0 else 1
		await _until(func(): return main.relay.candidate == item.item_id and main.relay.stamps == partner_marks,"partners at shelf")
		await _wait(.75)
		_check(main.held_item_node == null and main.relay.stamps == partner_marks,"no pickup without player")
		_press(KEY_R)
	await _until(func(): return main.held_item_node == item,"pick up after player input")
	print("picked ",_seat," ",item.item_id)
	if _seat == 2:
		_key(KEY_C,false)
		var lane: float = main.mart.stand_for(item).x
		await _cross_tiles(lane)
		await _walk(Vector2(lane,3.75))
		await _walk(Vector2(5.65,5.1))
	if _seat == 1:
		await _until(func(): return main._near_checkout(),"reach cashier")
		await _wait(1.1)
		_check(main.held_item_node == item,"wait for G")
		_press(KEY_G)
	await _until(func(): return main.belt_scanned,"scan")
	print("scanned ",_seat)
	if _seat == 2:
		_check(not main.relay.tuned,"wait for player stomp")
		_press(KEY_F)
	await _until(func(): return main.relay.tuned,"tune")
	if _seat == 1:
		await _wait(1.4)
		for key in [KEY_J,KEY_K,KEY_L]:
			_press(key)
		_check(not main.reviewing and not main.relay.solved,"no symbol input or auto-payment")
		_press(KEY_F)
	await _until(func(): return main.reviewing,"review")
	await _wait(1.)
	_check(not main.paid,"no early verdict")
	await _until(func(): return not main.reviewing,"verdict")
	_check(main.paid == correct,"robot verdict")
	if not correct:
		_check(main.wrong_count == 1 and not main.match_ended and not main.item_on_belt,"try again after rejection")
		return
	if _seat == 2:
		await _walk(Vector2(0.,10.5))
	await _until(func(): return main.match_ended,"escape")
