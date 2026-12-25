extends "res://tests/CoopFlow.gd"

# Real three-process loopback using the normal room invitation and assembly.
# Seed a cleared campaign on the host only. Players stack and buckle up
# before the host presses the real bonus button. Locations are staged.
# The crew exchanges clues through the HUD, no test RPC carries answers.
func _host() -> void:
	await _step("ready")
	GameProfile.record_run(80.,false)
	NetworkManager.start_multiplayer_match()
	await _plan_and_buckle(["guest3","guest2","host"],0)
	var laundry: Button = main.lobby._prep._laundry
	_check(laundry!=null and laundry.is_visible_in_tree(),"unlocked choice after buckling")
	laundry.pressed.emit()
	await _until(func(): return main.playing and main.run_stage==4,"host button launch")
	_check(NetworkManager.local_role==0 and main.difficulty==1,"host is head")
	print("LAUNDRY entered through dressing room")
	await _wait(.8)
	var m = main.mission
	main._finish_match(true)
	_check(not main.match_ended,"run cannot bypass the sock")
	rig.position = m.target()+Vector3(0,.1,2.1)
	await _wait(.18)
	rig.rotation.y += m.aim_error()
	_press(KEY_R)
	await _until(func(): return m.step==1,"reel")
	await _wait(.8)
	rig.position = Vector3(6,.1,0)
	await _relay(1)
	await _until(func(): return m.step==2,"spin")
	await _wait(1.2)
	rig.position = m.target()+Vector3.UP*.1
	await _relay(2)
	await _until(func(): return m.phase==1,"brake")
	await _until(func(): return m.aligned(),"dryer")
	_press(KEY_R)
	await _until(func(): return main.match_ended,"dryer flight")
	await _relay(3)
	await _step("leave")
	await _until(func(): return not main.playing,"return after disconnect")


func _relay(index: int) -> void:
	acknowledgements.clear()
	_cue.rpc(index)
	await _until(func(): return acknowledgements.size()==3,"crew confirmation")


@rpc("authority","call_local","reliable")
func _cue(index: int) -> void:
	var m = main.mission
	await _wait(.22)
	_check(main.run_stage==4 and m.laundry and m.step==index,"synchronized laundry")
	var role := NetworkManager.local_role
	if index == 1:
		_check(SoundFX.score.scene_name()=="orbit","bonus soundtrack")
		_check(NetworkManager.entry==NetworkManager.Entry.LAUNDRY,"shared entry")
		_check(NetworkManager.peer_names[multiplayer.get_unique_id()]==["host","guest2","guest3"][role],"stack roles retained")
		if role!=0:
			_check(not GameProfile.encore_unlocked(),"guest needs no previous run")
	if index == 3:
		_check(main.match_ended and main._last_victory and main.wrong_count==0,"laundry receipt")
		print("LAUNDRY WIN role=",role)
		_ack.rpc_id(1,[])
		return
	await _until(func(): return m.inside(),"approach")
	var source := 2 if index==1 else 1
	if role!=0:
		for slot in 3:
			if slot!=role or role!=source:
				_check(m.clue(slot)==-1,"private tag")
	if role==source:
		_check(m.clue(role)>=0,"received private tag")
		_press(KEY_Z)
	await _until(func(): return is_inf(main.hud._ping_left),"team clue",4)
	var spoken: String = main.hud._message.text
	var reading := -1
	for i in (4 if index==1 else 3):
		if m.localize_ping(("wash/" if index==1 else "dry/")+str(i)) == spoken:
			reading = i
	_check(reading>=0,"read localized clue")
	print("LAUNDRY CUE role=",role," label=",spoken)
	await _wait(.28)
	if index==1 and role==1:
		_key(KEY_F,true)
		await _until(func(): return m.setting==reading,"detergent detent")
		_key(KEY_F,false)
	if index==2 and role==2:
		_key(KEY_C,reading==0)
		_key(KEY_SPACE,reading==2)
		await _until(func(): return rig.height_stance==["low","mid","high"][reading],"height")
		_press(KEY_F)
		await _wait(.16)
		_key(KEY_C,false)
		_key(KEY_SPACE,false)
	_ack.rpc_id(1,[])
