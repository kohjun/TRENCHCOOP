extends "res://tests/TurnCapture.gd"

## Reproducible audio/video QA. Stage a preparation roster, aisle and meter
## locally, then exercise the same player inputs, mixer and verdict as a run.
func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"),"use --profile-test")
	GameProfile.temporary = true
	GameProfile.file.clear()
	SoundFX.muted = false
	SoundFX.set_gain("music",.8)
	SoundFX.set_gain("effects",.9)
	SoundFX.set_gain("master",1.)
	await wait(4.7)
	check(SoundFX.score.weight("lounge")>.99,"lobby")
	NetworkManager.peer_names = {1:"Nuri",2:"Duri",3:"Moa"}
	NetworkManager.preparing = true
	NetworkManager.preparation_changed.emit()
	await wait(1.25)
	NetworkManager.coat_style = 1
	NetworkManager.preparation_changed.emit()
	await wait(.84)
	NetworkManager.role_plan = [2,3,1]
	for id in NetworkManager.role_plan:
		NetworkManager.role_votes.append(id)
		if NetworkManager.role_votes.size() == 3:
			NetworkManager.stack_ids = NetworkManager.role_plan.duplicate()
		NetworkManager.preparation_changed.emit()
		await wait(.94 if NetworkManager.stack_ids.is_empty() else 1.5)
	NetworkManager.buckled = true
	NetworkManager.preparation_changed.emit()
	await wait(1.55)
	check(SoundFX.score.weight("tailor")>.99,"preparation")
	NetworkManager.leave_session()
	NetworkManager.match_active = true
	NetworkManager.local_role = 0
	NetworkManager.peer_roles = {1:0}
	GameProfile.set_option("style",1)
	main._begin_match_with_seed(84736)
	main.dev_freeze_suspicion = true
	rig._glitch_trigger_cd = 90.
	await wait(3.7)
	edge(KEY_W,true)
	await wait(1.6)
	edge(KEY_W,false)
	await wait(.8)
	check(SoundFX.score.weight("sneak")>.99 and main.departed,"sneaking")
	var item = main.mart.shop_items[50]
	rig.global_position = main.mart.stand_for(item)
	rig.rotation.y = -PI*.5
	rig.head_pitch = -.05
	rig.dev_force_stance = -1
	# Sweep through the whole tension range, then let the host cool down.
	main.create_tween().tween_property(main,"suspicion",94.,6.8)
	await wait(1.5)
	edge(KEY_X,true)
	await wait(.8)
	check_lift(item)
	await _stroke(PI*.5,18)
	await wait(.62)
	await _stroke(PI*.5,18)
	await wait(.96)
	edge(KEY_X,false)
	await wait(.48)
	press(KEY_Z)
	await wait(.53)
	press(KEY_R)
	await wait(.62)
	check(SoundFX.score.weight("pulse")>.6,"danger pulse")
	press(KEY_3)
	await wait(.72)
	check(SoundFX.score.weight("chase")>.4,"high tension")
	press(KEY_F)
	await wait(1.62)
	press(KEY_R)
	await wait(.58)
	check(main.relay.stamps==5,"stamps")
	press(KEY_2)
	await wait(.2)
	await Grip.hold(get_tree())
	check(main.held_item_node == item,"mouse pickup")
	Grip.edge(get_viewport(),true,MOUSE_BUTTON_RIGHT)
	await wait(.82)
	Grip.edge(get_viewport(),false,MOUSE_BUTTON_RIGHT)
	await wait(.8)
	check(main.held_item_node==item,"pickup")
	rig.dev_force_stance = 0
	rig.global_position = Vector3(5.9,.1,4.6)
	rig.rotation.y = -PI*.5
	await wait(.9)
	press(KEY_G)
	await wait(2.6)
	check(main.belt_scanned and SoundFX.score.weight("till")>.9,"counter")
	press(KEY_3)
	await wait(.48)
	press(KEY_F)
	await wait(1.85)
	press(KEY_1)
	await wait(.48)
	for key in [KEY_Q,KEY_E,KEY_F]:
		press(key)
		await wait(.31)
	check(main.relay.tuned and main.relay.face_clear(rig),"ready for handoff")
	await wait(.62)
	# Simulate the teammate submitting while this client watches as Head.
	main._on_grab_or_pay_requested(Vector3.ZERO,"mid")
	await wait(1.34)
	check(main.reviewing and SoundFX.score.weight("jury")>.9,"robot deliberation")
	await wait(2.94)
	check(main.paid and SoundFX.score.scene_name()=="escape","payment")
	finish()
