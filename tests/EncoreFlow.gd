extends "res://tests/CoopFlow.gd"

# Stage impact positions on the first two attempts. Then replay both lanes
# from spawn with just movement, role changes and interaction keys.
func _run() -> void:
	if not GameProfile.temporary or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	await _after_triple()
	await _solo_picker()
	if finished:
		return
	NetworkManager.start_solo()
	await _wait(.2)
	for layout in [449,452]:
		await _attempt(layout)
	for wing in [-1,1]:
		await _physical(wing)
	main._rpc_begin_match(248,1,2,0.,45)
	await _wait(.2)
	_check(main.mission.cold and not main.mission.laundry,"return to field")
	main._return_to_lobby()
	if not finished:
		finished = true
		print("PASS EncoreFlow")
		get_tree().quit()


func _after_triple() -> void:
	# Stage a completed flight with a local authority. EncorePeers covers
	# actual network traffic and the three private control channels.
	_check(not GameProfile.encore_unlocked(),"locked before first run")
	NetworkManager.start_solo()
	main._rpc_begin_match(410,2,3,38.,652)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	NetworkManager.is_solo = false
	NetworkManager.peer_roles = {1:0,2:1,3:2}
	NetworkManager.peer_names = {1:"Host",2:"Arms",3:"Legs"}
	main.mission.step = 3
	main.elapsed_sec = 12.
	main._finish_match(true)
	await _wait(.1)
	_check(GameProfile.encore_unlocked() and GameProfile.run_best(false)==50.,"team unlock after flight")
	main.hud.regroup_requested.emit()
	await _wait(.1)
	var prep = main.lobby._prep
	_check(NetworkManager.preparing and prep != null and not prep.retry,"fresh routes after regroup")
	if finished:
		return
	_check(prep._laundry != null and not prep._laundry.visible,"wait for new roles")
	NetworkManager._rpc_preparation.rpc(NetworkManager._stack_revision+1,[1,2,3],0,true,[1,2,3])
	await _wait(.1)
	_check(prep._laundry.is_visible_in_tree(),"laundry offered after changing roles")
	main._return_to_lobby()
	await _wait(.1)
	print("LAUNDRY team unlock and regroup")


func _solo_picker() -> void:
	for level in [0,1,2,3]:
		main.lobby._solo()
		main.lobby._choose_level(level)
		main.lobby.find_child("EncoreButton",true,false).pressed.emit()
		await _wait(.1)
		_check(main.run_stage==4 and main.difficulty==1,"independent laundry timer")
		var layout: int = main._bonus_layout
		main._finish_match(false)
		main.hud.continue_requested.emit()
		await _wait(.1)
		_check(main.run_stage==4 and main._bonus_layout==layout and not main.match_ended,"retry same layout")
		main._return_to_lobby()
		await _wait(.1)
		_check(main.difficulty==level,"restore picker after laundry retry")
	print("LAUNDRY picker preserved across all four options")


func _wash_to(goal: int) -> void:
	_key(KEY_F,true)
	await _until(func(): return main.mission.setting == goal,"wash detent",4)
	_key(KEY_F,false)
	await _wait(.05)


func _attempt(layout: int) -> void:
	main._rpc_begin_match(layout,1,4,0.,layout)
	await _wait(.3)
	var m = main.mission
	_check(m.active and m.laundry and main.mart.shop_items.is_empty(),"bonus hall")
	_check(main.mart.hall.get_bounds().size() == 8,"solids")
	_press(KEY_1)
	rig.position = m.target() + Vector3(0,.05,1.85)
	await _wait(.12)
	rig.rotation.y += m.aim_error()
	m._accept(layout-1,0,0,0,KEY_R)
	_check(m.step==0 and main.departed,"stale")
	_press(KEY_R)
	_check(m.step==1,"hook")
	await _wait(.7)
	var wing := -1 if layout == 449 else 1
	# Test both obstacle types and brake response.
	var soap := Vector3(m._foam_lane*6,.05,2.85)
	rig.height_stance = "low"
	m.steer(soap,Vector3.ZERO,.016)
	_check(m.impacts==0,"grip")
	rig.height_stance = "mid"
	var slip: Vector3 = m.steer(soap,Vector3.ZERO,.016)
	_check(slip.length()>3. and m.impacts==1,"slip")
	m._recovery=0.
	var brush: Vector3 = m.steer(Vector3(m.brush_x(),.1,2.85),Vector3.ZERO,.016)
	_check(brush.length()>3. and m.impacts==2,"brush")
	await _wait(.77)
	rig.position = Vector3(wing*6,.05,0)
	_press(KEY_2)
	await _wash_to((m.wash_value()+1)%4)
	_check(main.wrong_count==1 and m.step==1,"bad cycles")
	await _wait(.98)
	rig.position = Vector3(wing*6,.05,0)
	_press(KEY_3)
	_check(m.calls()[2]=="wash/%d"%m.wash_value(),"team cycles")
	_press(KEY_2)
	await _wash_to(m.wash_value())
	_check(m.step==2 and m.side==wing,"washer")
	await _wait(1.6)
	_press(KEY_3)
	rig.position = m.target()+Vector3.UP*.05
	var height: int = m.clue(1)
	if height != 1:
		_key(KEY_C if height==0 else KEY_SPACE,true)
	await _wait(.36)
	_press(KEY_F)
	if height!=1:
		_key(KEY_C if height==0 else KEY_SPACE,false)
	_check(m.phase==1,"anchor")
	_press(KEY_1)
	rig.rotation.y = PI
	_press(KEY_R)
	_check(main.wrong_count==2 and m.step==2,"bounce")
	await _wait(1.3)
	rig.rotation.y += m.aim_error()
	_press(KEY_R)
	_check(m.step==3,"flight")
	await _wait(2.2)
	_check(main.match_ended and main._last_victory,"outro")
	print("LAUNDRY layout=",layout," lane=",wing," impacts=",m.impacts," faults=",main.wrong_count)


func _physical(wing: int) -> void:
	main._rpc_begin_match(712+wing,1,4,0.,449)
	await _wait(.3)
	var m = main.mission
	_press(KEY_3)
	await _walk(Vector2(0,6.6))
	_press(KEY_1)
	for i in 300:
		if m.inside() and m.aligned():
			break
		await get_tree().physics_frame
	_press(KEY_R)
	_check(m.step==1,"catch on foot")
	await _wait(.5)
	_press(KEY_3)
	_key(KEY_C,true)
	await _wait(.35)
	await _walk(Vector2(6*wing,5.2))
	await _turn(0.)
	if wing==1:
		_press(KEY_2)
		_press(KEY_G)
		_press(KEY_3)
	await _walk(Vector2(6*wing,0))
	_key(KEY_C,false)
	_check(m.inside() and m.impacts==0,"route to washer")
	var tag: int = m.wash_value()
	_press(KEY_2)
	await _wash_to(tag)
	_check(m.step==2,"physical spin")
	var height: int = m.clue(1)
	await _wait(1.)
	_press(KEY_3)
	await _walk(Vector2(6*wing,-4.8))
	await _walk(Vector2(0,-4.8))
	await _turn(0.)
	_key(KEY_C,height==0)
	_key(KEY_SPACE,height==2)
	await _wait(.4)
	_press(KEY_F)
	_key(KEY_C,false)
	_key(KEY_SPACE,false)
	_check(m.phase==1,"legs locked")
	_press(KEY_1)
	for i in 300:
		if m.aligned():
			break
		await get_tree().physics_frame
	_press(KEY_R)
	await _wait(2.1)
	_check(main.match_ended and main._last_victory and main.wrong_count==0,"physical toss")
	print("LAUNDRY WALK lane=",wing," elapsed=",main.elapsed_sec," impacts=",m.impacts)
