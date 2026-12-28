extends "res://tests/CoopFlow.gd"

## Godot --headless --fixed-fps 60 tests/FieldWalk.tscn
## Solo walkthrough with physical controls. Only round entry and the layout
## seeds are staged. Movement, impacts, recovery and wins use the normal game.
var field
var crossed := {}


func _run() -> void:
	if DisplayServer.get_name() != "headless" or not GameProfile.temporary:
		get_tree().quit(1)
		return
	NetworkManager.start_solo()
	field = main.mission
	for layout in [45, 47, 48]:
		var stage := 2 if layout == 45 else 3
		main._rpc_begin_match(987 + layout, stage - 1, stage, 0., layout)
		await _wait(.4)
		_check(field.active and field.cold == (stage == 2), "new field")
		_check(rig.position.distance_to(field.spawn()) < .2, "field spawn")
		_check(field.step == 0 and field.impacts == 0 and not main.paid, "clean round")
		_check(main.mart.shop_items.is_empty() and main.mart.staff_npcs.is_empty(), "no shop actors")
		crossed.clear()
		if stage == 2:
			await _depot_route()
		else:
			await _spaceport_route(layout % 2 == 0)
		await _wait(2.2)
		_check(main.match_ended and main.run_clears == stage and main.wrong_count == 0, "field win")
		print("FieldWalk stage %d layout %d elapsed %.1f, impacts %d, crossed %s" % [
			stage, layout, main.elapsed_sec, field.impacts, crossed])
	main._return_to_lobby()
	if not finished:
		finished = true
		print("PASS FieldWalk")
		get_tree().quit()


func _travel(goal: Vector3, low := false, shield := false) -> void:
	_press(KEY_3)
	_key(KEY_C, low)
	await _wait(.15)
	var destination := Vector2(goal.x, goal.z)
	var direction := (destination - _position()).normalized()
	await _turn(atan2(-direction.x, -direction.y))
	if shield:
		# Begin this bridge upright with the next jet burst due mid-crossing.
		while fposmod(main.elapsed_sec, 4.8) < 3.6:
			await get_tree().physics_frame
		_press(KEY_2)
		_press(KEY_G)
		_press(KEY_3)
		_check(field.shield > 0., "shield deployed")
	_key(KEY_W, true)
	for frame in 600:
		var zone: String = field.hazard(rig.position)
		if not zone.is_empty():
			crossed[zone] = crossed.get(zone, 0) + 1
			if zone == "jets" and field.jets() and field.shield > 0.:
				crossed["shielded"] = true
		if (destination - _position()).dot(direction) < (.36 if low else .56):
			break
		await get_tree().physics_frame
	_key(KEY_W, false)
	await _wait(.55)
	_key(KEY_C, false)
	await _wait(.18)
	_check(_position().distance_to(destination) < 1.2, "physical approach to %s" % destination)


func _depot_route() -> void:
	await _travel(field.target(), true)
	_check(crossed.has("ice") and rig.position.x > -7.9, "ice drifts east even when low")
	await _operate_depot()
	await _travel(Vector3(-3.7, 0, -7))
	# Enter the vent upright when it opens. An impact must be recoverable.
	while fposmod(main.elapsed_sec, 5.) > .12:
		await get_tree().physics_frame
	await _travel(field.target())
	_check(crossed.has("vapor") and field.impacts == 1, "vapor hit and recovery")
	var heat: float = field.heat
	_press(KEY_2)
	_press(KEY_G)
	_check(heat > .35 and field.heat < heat and field.shield > 0., "vent heat")
	await _operate_depot()
	await _travel(Vector3(7, 0, -2.5))
	# Start just as the press rises, allowing a full open cycle to cross.
	while not field.press_down():
		await get_tree().physics_frame
	while field.press_down():
		await get_tree().physics_frame
	await _travel(field.target())
	_check(crossed.has("press") and field.impacts == 1, "timed press crossing")
	await _operate_depot()


func _adjust(value: int, goal: int, count: int, left: Key, right: Key) -> void:
	var distance := posmod(goal - value, count)
	for n in mini(distance, count - distance):
		_press(right if distance <= count - distance else left)


func _grip_to(goal: int) -> void:
	_key(KEY_F,true)
	await _until(func(): return field.notch() == goal,"feel selected detent")
	_check(field.gripping,"must release to lock")
	_key(KEY_F,false)
	await _wait(.05)


func _operate_depot() -> void:
	var index: int = field.step
	_check(field.inside() and field.phase == 0, "depot pad")
	var height: int = field.clue(0)
	_press(KEY_3)
	_key(KEY_C, height == 0)
	_key(KEY_SPACE, height == 2)
	await _wait(.25)
	_press(KEY_F)
	_key(KEY_C, false)
	_key(KEY_SPACE, false)
	_check(field.phase == 1, "height latched")
	_press(KEY_2)
	await _grip_to(field.clue(2))
	_check(field.phase == 2, "pressure latched")
	_press(KEY_1)
	_adjust(field.setting, field.clue(1), 3, KEY_LEFT, KEY_RIGHT)
	_press(KEY_R)
	_check(field.step == index + 1, "depot station completed")


func _spaceport_route(via_north: bool) -> void:
	var first: int = field.side
	_check(first == (-1 if via_north else 1), "antenna direction matches layout")
	await _travel(field.target())
	_check(crossed.has("jets") and field.impacts == 1, "jet hit and recovery")
	await _operate_dock()
	# Take both possible detours around the void across the two seeds.
	_check(field.side == -first and field.waypoint() != field.target(), "route via intermediate platform")
	if via_north:
		await _travel(field.DOCK, false, true)
		_check(crossed.has("shielded") and field.impacts == 1, "protected low-gravity crossing")
	else:
		await _travel(field.waypoint(), true)
	await _travel(field.target(), true)
	await _operate_dock()
	await _travel(field.target(), true)
	_check(field.impacts == 1, "magnetic boots prevent further hits")
	await _operate_dock()


func _operate_dock() -> void:
	var index: int = field.step
	_check(field.inside() and field.phase == 0, "orbital pad")
	_press(KEY_2)
	await _grip_to(field.sector())
	_check(field.phase == 1, "sector locked")
	_press(KEY_1)
	while not field.in_window(0):
		await get_tree().physics_frame
	_press(KEY_R)
	_check(field.phase == 2, "head synchronized")
	_press(KEY_3)
	while not field.in_window(2):
		await get_tree().physics_frame
	_press(KEY_F)
	_check(field.step == index + 1, "orbital station completed")
