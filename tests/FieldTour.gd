extends "res://tests/FieldWalk.gd"

## Godot --fixed-fps 30 tests/FieldTour.tscn -- --field-tour --english
## One uninterrupted solo take. Only the two round entries are staged.

func _run() -> void:
	if not GameProfile.temporary or not OS.get_cmdline_user_args().has("--field-tour"):
		get_tree().quit(1)
		return
	NetworkManager.start_solo()
	NetworkManager.solo_strict_controls = false
	field = main.mission
	for stage in [2, 3]:
		print("FieldTour stage ", stage, " frame ", Engine.get_process_frames())
		main._rpc_begin_match(987 + stage, stage - 1, stage, main.run_time, 41 + 2 * stage)
		_press(KEY_1)
		await _wait(2.8)
		for index in 3:
			print("FieldTour approach ", index + 1, " frame ", Engine.get_process_frames())
			if stage == 2:
				if index == 2:
					await _approach(Vector3(7, 0, -2.8))
					while not field.press_down():
						await get_tree().physics_frame
					while field.press_down():
						await get_tree().physics_frame
				await _approach(field.target(), index == 0, index == 1)
				if index == 1:
					await _turn(0.) # Face the regulator after crossing the steam curtain.
				await _lift()
			else:
				if index == 1:
					await _approach(Vector3(0, 0, 10), true, false, true)
				await _approach(field.target(), index != 1, index == 1)
				await _turn(-field.side * PI * .5)
				await _transmit()
			_check(field.step == index + 1, "station completed")
			await _wait(.7)
		await _wait(3.1)
		_check(main.match_ended and main.run_clears == stage and main.wrong_count == 0, "tour clear")
		_check(field.impacts == 0 and rig.active_role_view == 0, "uninterrupted head view at dispatch")
	if not finished:
		finished = true
		print("PASS FieldTour frames ", Engine.get_process_frames())
		get_tree().quit()


func _approach(goal: Vector3, low := false, protect := false, sonar := false) -> void:
	var dest := Vector2(goal.x, goal.z)
	var dir := (dest - _position()).normalized()
	await _turn(atan2(-dir.x, -dir.y))
	if protect:
		_press(KEY_2)
		await _wait(.65)
		_press(KEY_G)
		await _wait(.3)
		_press(KEY_1)
	_key(KEY_C, low)
	_key(KEY_W, true)
	for frame in 600:
		if sonar and frame in [90, 219]:
			_press(KEY_3 if frame == 90 else KEY_1)
		if (dest - _position()).dot(dir) < (.36 if low else .56):
			break
		await get_tree().physics_frame
	_key(KEY_W, false)
	await _wait(.42)
	_key(KEY_C, false)
	await _wait(.4)
	_check(_position().distance_to(dest) < 1.2, "walk to %s" % dest)


func _call_and_switch(role: Key) -> void:
	if field.phase == 0:
		print("FieldTour station ", field.step + 1, " frame ", Engine.get_process_frames())
	_press(KEY_Z)
	if field.source_role() >= 0:
		_check(main.hud._ping_left > 0., "shared reading")
	await _wait(.75)
	_press(role)
	await _wait(.84)


func _dial_to(value: int, goal: int, count: int, left: Key, right: Key) -> void:
	var distance := posmod(goal - value, count)
	for n in mini(distance, count - distance):
		_press(right if distance <= count - distance else left)
		await _wait(.34)
	await _wait(.35)


func _lift() -> void:
	await _call_and_switch(KEY_3)
	_key(KEY_C, field.clue(0) == 0)
	_key(KEY_SPACE, field.clue(0) == 2)
	await _wait(.65)
	_press(KEY_F)
	_key(KEY_C, false)
	_key(KEY_SPACE, false)
	await _call_and_switch(KEY_2)
	await _dial_to(field.pressure, field.clue(2), 5, KEY_J, KEY_L)
	_press(KEY_F)
	await _call_and_switch(KEY_1)
	await _dial_to(field.setting, field.clue(1), 3, KEY_Q, KEY_E)
	_press(KEY_R)


func _transmit() -> void:
	await _call_and_switch(KEY_2)
	await _dial_to(field.setting, field.sector(), 8, KEY_J, KEY_L)
	_press(KEY_F)
	await _call_and_switch(KEY_1)
	while not field.in_window(0):
		await get_tree().physics_frame
	_press(KEY_R)
	await _call_and_switch(KEY_3)
	while not field.in_window(2):
		await get_tree().physics_frame
	_press(KEY_F)
	_press(KEY_1)
