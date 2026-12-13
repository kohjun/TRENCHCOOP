extends "res://tests/UIFlow.gd"

## Isolated rehearsal save. Use --restore on the second pass.
const SAVE := "res://.shots/journey-qa.cfg"
var film := false
var restore := false


func run() -> void:
	if not GameProfile.save_path.ends_with("-qa.cfg"):
		check(false,"use --profile-test")
		return
	restore = OS.get_cmdline_user_args().has("--restore")
	GameProfile.save_path = SAVE
	GameProfile.file.clear()
	if restore:
		check(GameProfile.file.load(SAVE) == OK and GameProfile.setting("training_done",false),"completion persisted")
		GameProfile.set_option("reduce_motion",true)
	elif not film:
		GameProfile.save()
	var before := GameProfile.wins()
	NetworkManager.solo_strict_controls = false
	await wait(.8)
	await click("혼자 잠입")
	await shot("journey-solo")
	await click("분장실에서 연습하기")
	await wait(.5)
	check(main.training and main.playing and main.mart.shop_items.size() == 24,"24 training products")
	check(not main.ground.visible and not main.departed and not main.hud._mirror.visible,"practice spawn")
	await shot("journey-start")
	if not film and not restore:
		await _shop("trap_zone")
		check(main.wrong_count == 1 and not main.paid and not main.item_on_belt,"decoy returned")
		check(main.suspicion == 0 and not GameProfile.setting("training_done",false),"safe failure")
		check(not main.hud.review.detail.text.contains("18%"),"no penalty in training verdict")
		await shot("journey-rejected")
		await wait(2.)
	await _shop("target")
	check(main.paid and main.suspicion == 0 and main.elapsed_sec == 0,"safe checkout")
	await wait(1.9)
	press(KEY_1)
	await _turn(atan2(rig.position.x,rig.position.z-main.mart.exit_pos.z))
	await shot("journey-gate")
	await _walk(main.mart.exit_pos)
	check(main.walking and not main.playing and not main.hud.visible,"leave together")
	await wait(.69)
	await shot("journey-walk")
	if restore:
		press(KEY_SPACE)
	else:
		await wait(2.4)
		await shot("journey-title")
		await wait(1.18)
		await shot("journey-doors")
	for i in 85:
		if not main.walking:
			break
		await wait(.08)
	check(main.playing and main.run_stage == 1 and not main.training and main.mart.location == 1,"Stage 1")
	check(not main.paid and not main.departed and not main.relay.solved and main.mart.shop_items.size() == 72,"fresh order")
	check(GameProfile.wins()==before and GameProfile.setting("training_done",false),"no career wins")
	await wait(.85)
	await shot("journey-mart")
	if film:
		await wait(2.)
	else:
		for stage in [1,2,3]:
			press(KEY_1)
			check(main.run_stage == stage and main.mart.location == stage,"location")
			main.dev_freeze_suspicion = true
			await shot("journey-%d-entry"%stage)
			if stage == 1:
				await _shop("target")
				check(main.paid,"payment stage 1")
				rig.position = main.mart.exit_pos
			else:
				await _field_stage(stage)
			await wait(.7)
			check(main.match_ended and main.run_clears==stage,"completed stage %d"%stage)
			await shot("journey-%d-receipt"%stage)
			if stage < 3:
				await click("다음 구역")
				await wait(.6)
		check(GameProfile.wins()==before+3,"career excludes rehearsal")
	finish()


func _field_stage(stage: int) -> void:
	var m = main.mission
	var prefix := "field-%d-"%stage
	check(m.active and main.mart.shop_items.is_empty() and main.mart.staff_npcs.is_empty(),"field only")
	press(KEY_F1)
	await shot(prefix+"guide")
	check(lobby._page == "guide","field guide")
	press(KEY_F1)
	await wait(.2)
	press(KEY_3)
	await shot(prefix+"radar")
	press(KEY_1)
	for i in 3:
		var pad: Vector3 = m.target()
		rig.position = pad + .1 * Vector3.UP
		rig.rotation.y = (PI if i==2 else 0.) if m.cold else (-m.side*PI*.5)
		await wait(.34)
		check(m.inside() and m.step == i and m.phase == 0,"ready pad %d"%i)
		await shot(prefix+"pad%d"%i)
		press(KEY_Z)
		await wait(.22)
		if i==0:
			await shot(prefix+"ping")
			check(main.hud._ping_left > 0., "station ping")
		if m.cold:
			press(KEY_3)
			edge(KEY_C,m.clue(0)==0)
			edge(KEY_SPACE,m.clue(0)==2)
			await wait(.18)
			if i==0:
				await shot(prefix+"brake")
			press(KEY_F)
			edge(KEY_C,false)
			edge(KEY_SPACE,false)
			check(m.phase == 1,"lift brake")
			press(KEY_2)
			for j in posmod(int(m.clue(2))-m.pressure,5):
				press(KEY_L)
			await shot(prefix+"pressure%d"%i)
			press(KEY_F)
			check(m.phase == 2,"pressure lock")
			press(KEY_1)
			for j in posmod(int(m.clue(1))-m.setting,3):
				press(KEY_E)
			await shot(prefix+"pipe%d"%i)
			press(KEY_R)
		else:
			press(KEY_2)
			for j in posmod(int(m.sector())-m.setting,8):
				press(KEY_L)
			await shot(prefix+"tune%d"%i)
			press(KEY_F)
			check(m.phase == 1,"star lock")
			for role in [0,2]:
				press(KEY_1 if role==0 else KEY_3)
				await shot(prefix+("signal" if role==0 else "thrust")+str(i))
				for frame in 200:
					if m.in_window(role):
						break
					await get_tree().process_frame
				press(KEY_R if role==0 else KEY_F)
				if role==0:
					check(m.phase == 2,"signal lock")
			press(KEY_1)
		check(m.step == i+1,"station %d done"%i)
		await shot(prefix+"after%d"%i)
		if i==0:
			press(KEY_2)
			press(KEY_G)
			await shot(prefix+"shield")
			check(m.shield>0. and m.charge>0., "shield on")
			press(KEY_1)
		if i==2:
			await wait(.61)
			await shot(prefix+"outro")
			if not m.cold:
				check(main.mart.hall._ship.position.z < -21., "ship flies during frozen result clock")
	await wait(1.1)
	check(main.match_ended and not main.paid and main.run_clears == stage,"no checkout")


func _turn(yaw: float) -> void:
	var angle := wrapf(yaw-rig.rotation.y,-PI,PI)
	if absf(angle) < .022:
		return
	var key := KEY_A if angle > 0. else KEY_D
	edge(key,true)
	for i in 220:
		await get_tree().physics_frame
		if wrapf(yaw-rig.rotation.y,-PI,PI)*signf(angle) <= .020:
			break
	edge(key,false)


func _walk(target: Vector3) -> void:
	var v: Vector3 = target - rig.position
	v.y = 0.
	v = v.normalized()
	await _turn(atan2(-v.x,-v.z))
	edge(KEY_W,true)
	for i in 375:
		await get_tree().physics_frame
		if main.walking or (target-rig.position).dot(v) < .39:
			break
	edge(KEY_W,false)
	if not main.walking:
		await wait(.45)
		check(rig.position.distance_to(target) < .6,"walk to "+str(target)+" from "+str(rig.position))


func _turn_pack() -> void:
	var p := get_viewport().get_visible_rect().size*.5
	var click_event := InputEventMouseButton.new()
	click_event.position = p
	click_event.button_index = MOUSE_BUTTON_LEFT
	click_event.pressed = true
	Input.parse_input_event(click_event)
	for i in 22:
		var move := InputEventMouseMotion.new()
		move.relative = Vector2(14,0)
		move.position = p + Vector2(14*(i+1),0)
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(move)
		await get_tree().process_frame
	click_event.position += Vector2(308,0)
	click_event.pressed = false
	Input.parse_input_event(click_event)
	await wait(.12)


func _shop(kind: String) -> void:
	var item: Node3D
	for obj in main.mart.shop_items:
		if obj.trap_kind == kind:
			item = obj
			break
	check(item != null,"product exists "+kind)
	var rehearsal: bool = main.training and kind=="target"
	var stance := KEY_SPACE if item.height_tier == "high" else (KEY_C if item.height_tier == "low" else KEY_NONE)
	var pos: Vector3 = main.mart.stand_for(item)
	pos.y = .1
	press(KEY_1)
	if rehearsal:
		await _walk(pos)
		await _turn(0.)
	else:
		rig.position = pos
		rig.rotation.y = 0. if item.bay_id<2 else -PI*.5
	if stance != KEY_NONE:
		edge(stance,true)
	await wait(.48)
	check(main.team._focus_id==item.item_id,"focus "+item.item_id)
	if rehearsal:
		await shot("journey-shelf")
		edge(KEY_X,true)
		await shot("journey-front")
		await _turn_pack()
		check(absf(main.hud.inspection._yaw) > 1.3,"rotate in hand")
		await shot("journey-pack")
		edge(KEY_X,false)
		press(KEY_Z)
		await wait(.54)
		press(KEY_2)
		await shot("journey-touch")
		if not film:
			press(KEY_F)
			check(main.held_item_node==null,"no stamps")
		press(KEY_1)
	press(KEY_R)
	press(KEY_3)
	press(KEY_F)
	await wait(1.2)
	if rehearsal:
		await shot("journey-feet")
	press(KEY_R)
	press(KEY_2)
	check(main.relay.stamps == 5,"both stamps")
	if rehearsal:
		await shot("journey-both")
	press(KEY_F)
	check(main.held_item_node==item,"take item")
	if stance != KEY_NONE:
		edge(stance,false)
	if rehearsal:
		await wait(.34)
		press(KEY_1)
		await _walk(main.mart.checkout_pos)
		await _turn(-PI*.5)
		await shot("journey-checkout")
		press(KEY_2)
	else:
		rig.position = Vector3(5.9,.1,4.6)
		rig.rotation.y = -PI*.5
	await wait()
	press(KEY_G)
	press(KEY_1)
	await wait(2.34)
	check(main.belt_scanned and not main.paid,"verdict withheld")
	press(KEY_3)
	press(KEY_F)
	if rehearsal:
		await shot("journey-numbers")
	press(KEY_1)
	if rehearsal:
		await shot("journey-symbols")
	for k in [KEY_Q,KEY_E,KEY_F]:
		press(k)
	press(KEY_2)
	if main.training and kind!="target":
		var wrong: int = (main.relay.answer()[0]+1)%3
		press([KEY_J,KEY_K,KEY_L][wrong])
		press(KEY_J)
		await wait(.28)
		check(not main.relay.tuned and main.relay.errors==1 and main.suspicion==0.,"retry cipher safely")
		press(KEY_3)
		press(KEY_F)
		press(KEY_2)
	for glyph in main.relay.answer():
		press([KEY_J,KEY_K,KEY_L][glyph])
		if rehearsal:
			await wait(.44)
	press(KEY_F)
	await wait(.82)
	check(main.reviewing and not main.paid,"robot deliberation")
	if rehearsal:
		await shot("journey-review")
	await wait(2.2)
	check(not main.reviewing,"review complete")
