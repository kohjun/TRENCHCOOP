extends "res://tests/FieldWalk.gd"

## Stage abnormal states explicitly. FieldWalk covers normal physical routes.
func _mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = get_viewport().get_visible_rect().get_center()
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	if DisplayServer.get_name() != "headless" or not GameProfile.temporary:
		get_tree().quit(1)
		return
	NetworkManager.start_solo()
	field = main.mission
	main._rpc_begin_match(735,1,2,0.,45)
	await _wait(.2)
	var pad: Vector3 = field.target()
	rig.position = pad+Vector3.RIGHT*1.75
	_check(field.inside(),"edge of interaction radius")
	rig.position.x += .001
	_check(not field.inside(),"outside interaction radius")
	rig.position = pad+Vector3.UP*.1
	await _wait(.15)
	var height: int = field.clue(0)
	_press(KEY_3)
	_key(KEY_C,height==0)
	_key(KEY_SPACE,height==2)
	await _wait(.2)
	_press(KEY_F)
	_key(KEY_C,false)
	_key(KEY_SPACE,false)
	_check(field.phase==1,"braked")
	var saved: int = field.pressure
	for args in [[734,0,1,1],[735,1,1,1],[735,0,0,1],[735,0,1,2]]:
		field._accept(args[0],args[1],args[2],args[3],KEY_F)
	_check(not field.gripping and field.pressure==saved and main.wrong_count==0,"reject stale round, station, operation and role")
	_press(KEY_2)
	_press(KEY_L)
	_check(field.pressure == saved and not field.gripping,"legacy key does not operate valve")
	_key(KEY_F,true)
	_press(KEY_1)
	await _wait(.12)
	_key(KEY_F,false)
	_check(not field.gripping and field.phase == 1 and main.wrong_count == 0,"switching roles cancels grip")
	_press(KEY_2)
	var started: float = main.elapsed_sec
	_press(KEY_F)
	_press(KEY_F)
	await _wait(.05)
	_check(field.phase==1 and main.wrong_count==1 and absf(main.elapsed_sec-started-3.)<.12,"single pressure penalty")
	await _wait(.62)
	await _grip_to(field.clue(2))
	_press(KEY_1)
	_press(KEY_R)
	_check(field.phase==2 and main.wrong_count==2,"wrong pipe")
	await _wait(.62)
	_adjust(field.setting,field.clue(1),3,KEY_LEFT,KEY_RIGHT)
	_press(KEY_R)
	_check(field.step==1 and field.phase==0,"pipe recovery")
	rig.position = field.spawn()
	_check(field.waypoint()==pad,"guide back to bend")
	field.heat = .9999
	await _wait(.1)
	_check(field.impacts==1 and field.heat<.46,"overheat and recover")
	await _wait(.31)
	_press(KEY_2)
	_press(KEY_G)
	_check(field.shield>3. and field.heat<.1,"vent")
	await _wait(.3)
	_press(KEY_G)
	_check(field.shield<3. and field.charge>7.,"cooldown")
	# Timed out in the last few seconds after a penalty.
	rig.position = field.target()+Vector3.UP*.1
	await _wait(.25)
	main.elapsed_sec = main.Relay.SECONDS[1]-1.
	field._fail("승강기 높이를 다시 맞춰요")
	await _wait(.12)
	_check(main.match_ended and not main._last_victory and GameProfile.wins()==0,"no partial credit")
	main._rpc_begin_match(736,2,3,0.,48)
	await _wait(.2)
	rig.position = field.target()+Vector3.UP*.1
	await _wait(.22)
	_press(KEY_2)
	_mouse(true)
	await _wait(.21)
	_check(field.gripping and field.grip_progress() > 0.,"left mouse builds pressure")
	await _until(func(): return field.setting == field.sector(),"mouse reaches star")
	_check(field.phase == 0,"holding on the star does not auto-lock")
	_mouse(false)
	await _wait(.06)
	_check(field.phase == 1 and not field.gripping,"left mouse release locks star")
	for role in [0,2]:
		_press(KEY_1 if role==0 else KEY_3)
		var key := KEY_R if role==0 else KEY_F
		while field.in_window(role,.08):
			await get_tree().physics_frame
		var operation: int = field.phase
		_press(key)
		_check(field.phase==operation and main.wrong_count==operation,"mistimed pulse stays on same step")
		await _wait(.6)
		while not field.in_window(role):
			await get_tree().physics_frame
		_press(key)
	_check(field.step==1 and not main.match_ended,"resynchronize")
	rig.position = field.target()+Vector3.UP*.1
	await _wait(.23)
	await _operate_dock()
	rig.position = field.spawn()
	_check(absf(field.waypoint().x)==10.,"return via antenna")
	rig.position = field.target()+Vector3.UP*.1
	await _wait(.3)
	await _operate_dock()
	var recorded: float = main.elapsed_sec
	await _wait(2.05)
	_check(main.match_ended and GameProfile.wins()==1 and main.elapsed_sec==recorded,"outro does not inflate time")
	main._return_to_lobby()
	if not finished:
		finished = true
		print("PASS FieldEdge boundaries, stale commands, penalties, cooldowns, route recovery, timing and outro")
		get_tree().quit()
