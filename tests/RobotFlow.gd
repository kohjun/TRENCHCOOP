extends "res://tests/UIFlow.gd"

## Boundary case for submitting the wrong item at 82% suspicion.
## Stage the product and meter, then follow the normal checkout from the belt.
func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"), "use --profile-test")
	GameProfile.temporary = true
	GameProfile.file.clear()
	await wait()
	NetworkManager.start_solo(1)
	main.dev_freeze_suspicion = true
	await wait(.5)
	rig.global_position = Vector3(5.9,.1,4.6)
	rig.rotation.y = -PI*.5
	await wait()
	var twin := OS.get_cmdline_user_args().has("--twin")
	for item in main.mart.shop_items:
		if (item.sku == main.mart.Stock.partner(main.target_spec.sku) if twin else item.trap_kind == "trap_sound"):
			check(not twin or (item.trap_kind=="trap_appearance" and item.shape_key == main.target_spec.shape_key and item.echo_id == main.target_spec.echo_id),"same-brand lookalike")
			main.relay.mark(item.item_id,0)
			main.relay.mark(item.item_id,2)
			main.relay.felt_id = item.item_id
			main._move_item(item,main.ItemAction.TAKE)
			break
	press(KEY_G)
	await wait(2.35)
	check(main.belt_scanned and main.wrong_count == 0, "neutral barcode")
	check(SoundFX.score.scene_name()=="till" and SoundFX.score.weight("jury") < .01,"no premature review music")
	press(KEY_3)
	press(KEY_F)
	press(KEY_1)
	for key in [KEY_Q, KEY_E, KEY_F]:
		press(key)
	check(main.relay.tuned and main.relay.face_clear(rig) and not main.reviewing,"ready for handoff")
	# Simulate the host receiving a submission from their torso teammate.
	var legs := OS.get_cmdline_user_args().has("--legs")
	press(KEY_3 if legs else KEY_1)
	await wait(.2)
	main.suspicion = 82.
	main._on_grab_or_pay_requested(Vector3.ZERO,"mid")
	check(main.reviewing and not rig.active, "review starts")
	check(SoundFX.score.scene_name()=="jury","review music starts on submission")
	await wait(1.2)
	await shot("robot_legs" if legs else "robot_head")
	check(main.reviewing and main.suspicion == 82. and not main.match_ended, "no early defeat")
	check(SoundFX.score.scene_name()=="jury" and SoundFX.score.weight("jury") > .5,"same review music at the loss boundary")
	await wait(1.39)
	await shot("legs_caught" if legs else "robot_caught")
	check(main.wrong_count == 1 and main.suspicion == 100. and main._caught_left > 0., "threshold")
	check(main.hud.review.detail.text.contains("18%"),"live orders still show the penalty")
	check(not main.match_ended and not rig.active and main.hud.review.title.text == "주문 불일치", "rejection before receipt")
	check(main.hud.review.detail.text.contains(tr("포장") if twin else tr("상품 소리")), "mismatch attributed to the right role")
	await wait(1.7)
	check(main.match_ended and not main.paid and not rig.active, "caught after verdict")
	check(SoundFX.score.scene_name()=="loss","loss cue after the robot verdict")
	await shot("legs_receipt" if legs else "robot_receipt")
	for label in main.hud._result.find_children("*","Label",true,false):
		check(not label.text.contains(tr(main.target_spec.name)),"receipt masks unearned gift")
	finish()
