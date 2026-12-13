extends "res://tests/FieldFlow.gd"

## Capture with --fixed-fps 30 --write-movie .shots/turn.avi -- --profile-test --english.
## Two packs share honey. The lot on the back distinguishes the order.
func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"),"use --profile-test")
	GameProfile.temporary = true
	await wait(.3)
	NetworkManager.start_solo(0)
	main._begin_match_with_seed(84736)
	main.dev_freeze_suspicion = true
	main.hud.story.clear()
	rig._glitch_trigger_cd = 100.
	press(KEY_1)
	var first = main.mart.shop_items[51]
	var second = main.mart.shop_items[50]
	check(first.shape_key=="jar" and second.is_overlord_target and (first.print_run ^ second.print_run) == 1,"lot twins")
	rig.rotation.y = -PI*.5
	rig.head_pitch = -.05
	rig.dev_force_stance = -1
	rig.global_position = main.mart.stand_for(first)
	await wait(1.55)
	await _look(first,false)
	var from: Vector3 = main.mart.stand_for(first)
	var to: Vector3 = main.mart.stand_for(second)
	for i in 21:
		rig.global_position = from.lerp(to,smoothstep(0.,21.,i+1))
		await get_tree().process_frame
	await wait(.38)
	await _look(second,true)
	await wait(.68)
	finish()


func _look(item, close_up: bool) -> void:
	var viewer = main.hud.inspection
	edge(KEY_X,true)
	await wait(.99)
	check_lift(item)
	await _stroke(PI*.5,24)
	await wait(.63)
	await _stroke(PI*.5,24)
	check(is_equal_approx(absf(viewer._yaw),PI),"turn to back")
	if close_up:
		await wait(.27)
		for i in 2:
			mouse(MOUSE_BUTTON_WHEEL_UP,true)
			mouse(MOUSE_BUTTON_WHEEL_UP,false)
			await wait(.11)
		await wait(.87)
		mouse(MOUSE_BUTTON_RIGHT,true)
		mouse(MOUSE_BUTTON_RIGHT,false)
		await wait(.48)
	else:
		await wait(1.04)
	edge(KEY_X,false)
	await wait(.26)
	check(not viewer.visible and item._mesh_root.get_child_count()==1,"restored pack")


func _stroke(angle: float, frames: int) -> void:
	mouse(MOUSE_BUTTON_LEFT,true)
	var previous := Vector2.ZERO
	for i in frames:
		var t := smoothstep(0.,float(frames),i+1)
		var next: Vector2 = Vector2(angle*t,.19*sin(t*PI))/main.hud.inspection.TURN
		var event := InputEventMouseMotion.new()
		event.position = main.hud._layer.size*.5 + next
		event.relative = next-previous
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(event,true)
		previous = next
		await get_tree().process_frame
	mouse(MOUSE_BUTTON_LEFT,false)
