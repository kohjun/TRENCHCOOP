extends "res://tests/CoopFlow.gd"

# Controlled starting positions, ordinary player inputs and the production
# field of view, suspicion, defeat and replay paths throughout.
func _run() -> void:
	if not GameProfile.temporary or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	var last_risk := -1.
	var prior_speed := 0.
	for level in 3:
		main.difficulty = level
		NetworkManager.start_solo(0)
		await _wait(.2)
		var scout = main.mart.staff_npcs[1]
		_check(scout.move_speed > prior_speed,"patrol speed increases")
		prior_speed = scout.move_speed
		scout.position = Vector3(-2.9,0,-4.1)
		scout.rotation.y = -PI/2.
		scout._wait_timer = 3.
		rig.position = Vector3(2.9,.1,-4.1)
		rig.mustache_glitch = .92
		rig.eye_glitch = .92
		rig.mouth_glitch = .92
		await _wait(.42)
		_check(main.departed and not scout.is_looking and main.suspicion == 0.,"blocked by shelf")
		rig.position = Vector3(-1.8,.1,-4.1)
		await _wait(1.7)
		var exposed: float = main.suspicion
		_check(scout.is_looking and scout.alert_level>.6 and exposed>last_risk and exposed>0., "escalating detection")
		last_risk = exposed
		_press(KEY_Q)
		_press(KEY_E)
		_press(KEY_F)
		_press(KEY_2)
		rig.arm_reach = 1.
		_key(KEY_SHIFT,true)
		await _wait(.12)
		_check(rig.arms_tucked and not rig.is_suspicious_hands() and rig.get_face_weirdness()==0., "defended")
		_key(KEY_SHIFT,false)
		await _wait(.48)
		_check(main.suspicion < exposed and main.fixes_count==3,"disguise repairs defuse encounter")
		print("PATROL level=%d speed=%.2f exposure=%.3f defended=%.3f repairs=%d" % [level,scout.move_speed,exposed,main.suspicion,main.fixes_count])
		if level < 2:
			main._return_to_lobby()
			continue
		var old: int = main.match_seed
		_press(KEY_1)
		rig.eye_glitch = 1.
		rig.mouth_glitch = 1.
		rig.mustache_glitch = 1.
		await _until(func(): return main.match_ended,"patrol catches exposed disguise",35)
		_check(main.suspicion>=100. and not main._last_victory and GameProfile.wins()==0,"capture")
		main._restart_match()
		await _wait(.3)
		_check(not main.match_ended and main.suspicion==0. and main.match_seed!=old and main.difficulty==level,"new order at same difficulty")
		_check(main.fixes_count==0 and not main.departed and main.elapsed_sec==0.,"clean clock and repairs")
		main._return_to_lobby()
	if not finished:
		finished = true
		print("PASS PatrolFlow shelf occlusion, sight, repair, capture and replay")
		get_tree().quit()
