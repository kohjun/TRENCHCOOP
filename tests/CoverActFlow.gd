extends "res://tests/CoopFlow.gd"

# Pin patrols in place. Keep the actual visibility test, role inputs, ground
# detection, timers, held parcel, suspicion and award path.
var guard


func _start_round() -> void:
	NetworkManager.start_solo(0)
	await _wait(.23)
	main._rpc_begin_match(84736,0,1,0.,84736)
	main._depart(84736)
	guard = main.mart.staff_npcs[1]
	guard.global_position = Vector3(.3,0.,1.7)
	guard.rotation.y = PI
	guard._wait_timer = 26.
	main.mart.staff_npcs[2].global_position = Vector3(2.9,0.,-7.8)
	main.mart.staff_npcs[2]._wait_timer = 26.
	rig._glitch_trigger_cd = 90.
	main.mishaps._next = 80.
	rig.global_position = Vector3(0.,.02,4.4)
	rig.rotation.y = 0.


func _run() -> void:
	if not GameProfile.temporary or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	await _start_round()
	var act = main.cover
	await _wait(.4)
	_check(guard.is_looking and not act.active,"empty hands")
	var item = main.mart.shop_items[50]
	main._move_item(item,main.ItemAction.TAKE)
	guard.position = Vector3(-2.9,0,-4.1)
	guard.rotation.y = -PI/2.
	rig.position = Vector3(2.9,.1,-4.1)
	await _wait(.45)
	_check(not guard.is_looking and not act.active,"shelf blocks encounter")
	var blocked := Vector3(0.,0.,-4.1)
	guard.notice_crossing(blocked,blocked)
	_check(guard._yield_left == 0.,"cannot see a melon through a shelf")
	rig.position = Vector3(0.,.02,4.4)
	guard.position = Vector3(.3,0.,1.7)
	guard.rotation.y = PI
	main.suspicion = 52.
	await _wait(.4)
	_check(act.active and act.mask == 0 and act.serial == 1,"real guard triggers")
	_press(KEY_2)
	_press(KEY_R)
	_key(KEY_SHIFT,true)
	await _wait(.18)
	_check(act.mask == 2,"arms cannot tip the hat")
	_key(KEY_SHIFT,false)
	_press(KEY_3)
	_key(KEY_C,true)
	await _wait(.44)
	_check(act.mask == 6 and act.wins == 0,"no head, no bonus")
	_key(KEY_C,false)
	_press(KEY_1)
	rig.mustache_glitch = .83
	_press(KEY_R)
	await _wait(.4)
	_check(act.mask == 6 and act.wins == 0,"loose fake moustache")
	_press(KEY_Q)
	await _wait(.15)
	_check(act.mask == 7 and act.wins == 0,"short overlap")
	var before: float = main.suspicion
	await _wait(.21)
	var delta: float = before-main.suspicion
	_check(not act.active and act.wins == 1 and delta > 11. and delta < 16.,"one award on shared bow")
	_check(guard._greet_left > 0. and main.held_item_node == item and not main.paid,"staff responds, no verdict")
	act._finish(main.match_seed,act.serial,true)
	await _wait(.65)
	_check(not act.active and act.wins == 1 and act.serial == 1,"no replays or farming")
	print("COVER one bow, net relief %.2f, saved item %s" % [delta,item.item_id])
	main._return_to_lobby()
	await _start_round()
	_check(not act.active and act.wins == 0 and act.serial == 0,"new attempt resets")
	main._move_item(main.mart.shop_items[50],main.ItemAction.TAKE)
	await _wait(.4)
	_check(act.active,"offered again on retry")
	_press(KEY_R)
	await _wait(6.6)
	_check(not act.active and not act.wins and not main.match_ended and not main.paid,"ordinary suspicion on timeout")
	main._return_to_lobby()
	await _start_round()
	item = main.mart.shop_items[50]
	main._move_item(item,main.ItemAction.TAKE)
	await _wait(.4)
	_check(act.active,"third attempt")
	main._move_item(item,main.ItemAction.RETURN)
	_check(not act.active and not act.wins and not main.held_item_node,"return cancels immediately")
	guard.alert_level = 0.
	guard._wait_timer = 0.
	var start: Vector3 = guard.position
	guard.notice_crossing(rig.global_position,Vector3(0.,0.,3.75))
	await _wait(.32)
	_check(guard.is_looking and guard.position == start,"yield without losing sight")
	await _wait(.63)
	_check(guard.position.distance_to(start) > .1,"patrol resumes")
	if not finished:
		print("PASS CoverActFlow sight, controls, face, overlap, reward, retry, timeout, cancel")
		finished = true
		get_tree().quit()
