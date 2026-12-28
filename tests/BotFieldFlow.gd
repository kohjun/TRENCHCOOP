extends "res://tests/FieldWalk.gd"

## --headless --fixed-fps 60 tests/BotFieldFlow.tscn -- --profile-test
## Only stage entry and layouts are staged. The test sends keys for one role.
func _ready() -> void:
	if not OS.has_feature("editor") or DisplayServer.get_name() != "headless" or not GameProfile.save_path.ends_with("-qa.cfg"):
		get_tree().quit(1)
		return
	get_tree().create_timer(420.).timeout.connect(func(): _check(false,"field partners deadline"))
	_run.call_deferred()


func _process(_delta: float) -> void:
	if main.playing and main.mishaps.can_press(NetworkManager.local_role):
		_press(KEY_B)


func _run() -> void:
	field = main.mission
	for seat in 3:
		NetworkManager.start_bot_test(seat)
		for stage in [2,3]:
			var layout: int = 45+stage+seat
			main._rpc_begin_match(987+layout,stage-1,stage,0.,layout)
			await _wait(.4)
			_check(NetworkManager.bot_test and field.active and field.cold == (stage == 2),"field test entry")
			_press([KEY_2,KEY_3,KEY_1][seat])
			_check(NetworkManager.local_role == seat,"role lock")
			for index in 3:
				if seat == 2:
					await _drive(index)
				await _until(func(): return field.inside(),"reach pad %d"%index)
				await _operate(index,seat)
			await _wait(2.2)
			_check(main.match_ended and main.run_clears == stage and main.wrong_count == 0,"field win")
			print("BotFieldFlow seat=%d stage=%d elapsed=%.1f impacts=%d"%[seat,stage,main.elapsed_sec,field.impacts])
		main._return_to_lobby()
		_check(not NetworkManager.bot_test,"test mode reset")
	if not finished:
		finished = true
		print("PASS BotFieldFlow")
		get_tree().quit()


func _drive(index: int) -> void:
	if field.cold and index == 2:
		await _travel(Vector3(7,0,-2.5))
		while not field.press_down():
			await get_tree().physics_frame
		while field.press_down():
			await get_tree().physics_frame
		await _travel(field.target())
	else:
		if field.waypoint() != field.target():
			await _travel(field.waypoint(),true)
		await _travel(field.target(),true)


func _operate(index: int, seat: int) -> void:
	var actions := 0
	var signals := 0
	while field.step == index and not finished:
		var phase: int = field.phase
		if field.source_role() == seat:
			await _wait(1.65)
			_check(field.step == index and field.phase == phase,"AI waited for my private clue")
			_press(KEY_Z)
			signals += 1
		elif field.operator_role() == seat:
			await _wait(.7)
			_check(field.step == index and field.phase == phase,"AI waited for my action")
			if field.source_role() >= 0:
				_check(is_inf(main.hud._ping_left),"AI shared a clue")
			if field.cold:
				await _crane(seat)
			elif seat == 1:
				await _grip_to(field.sector())
			else:
				while not field.in_window(seat):
					await get_tree().physics_frame
				_press(KEY_R if seat == 0 else KEY_F)
			actions += 1
		await _until(func(): return field.phase != phase or field.step != index,"pad %d phase %d"%[index,phase])
	_check(actions == 1 and signals == int(field.cold or seat == 0),"human contribution")


func _crane(seat: int) -> void:
	if seat == 2:
		_key(KEY_C,field.clue(0) == 0)
		_key(KEY_SPACE,field.clue(0) == 2)
		await _wait(.25)
		_press(KEY_F)
		_key(KEY_C,false)
		_key(KEY_SPACE,false)
	elif seat == 1:
		await _grip_to(field.clue(2))
	else:
		_adjust(field.setting,field.clue(1),3,KEY_LEFT,KEY_RIGHT)
		_press(KEY_R)
