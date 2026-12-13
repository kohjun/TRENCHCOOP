extends "res://tests/CoopFlow.gd"

## RunFlow handles action sequences. Stage only completed objectives and elapsed
## durations here to exercise the real picker, transitions, results and clocks.
const LIMITS := [[0,240,150], [240,240,150], [150,150,150]]


func _run() -> void:
	if DisplayServer.get_name() != "headless" or not GameProfile.temporary:
		get_tree().quit(1)
		return
	_check(main.Relay.REVIEW_SECONDS == 2.8, "review timing")
	for level in 3:
		await _campaign(level)
		if finished:
			return

	# After leaving a hard campaign, neither a fresh ordinary order nor the
	# explicit three-stage option should inherit the previous difficulty floor.
	for level in [0,3]:
		_pick(level,"1    머리")
		await _wait(.1)
		var stage := 1 if level == 3 else 0
		_check(main.playing and main.run_stage == stage and main.difficulty == 0, "fresh solo level")
		_check(main.run_clears == 0 and main.run_time == 0. and not main.training, "no prior checkpoint")
		_check(main.mart.shop_items.size()==72 and main.Relay.SECONDS[main.difficulty]==0, "ordinary stock and clock")
		main._return_to_lobby()
		await _wait(.1)
	if not finished:
		finished = true
		print("PASS CurveFlow 3 difficulty floors, rehearsal, timeout retry, fresh triple replay, lobby reset")
		get_tree().quit()


func _choose(parent: Node, title: String) -> void:
	for button in parent.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text.begins_with(title) and not button.disabled:
			button.pressed.emit()
			return
	_check(false,"missing button " + title)


func _pick(level: int, entry: String) -> void:
	main.lobby._solo()
	if main.difficulty != level:
		_choose(main.lobby,main.Relay.LEVELS[level])
	_check(main.difficulty == level,"picker level %d"%level)
	_choose(main.lobby,entry)


func _stage_win(duration: float) -> void:
	_check(not main.match_ended and main.playing,"active round")
	if main.mission.active:
		main.mission.step = 3
	else:
		main.paid = true
		main.relay.solved = true
		main.relay.stamps = main.Relay.PAIR
	main.elapsed_sec = duration
	main._finish_match(true)


func _verify(level: int, stage: int, accumulated: float) -> void:
	var limit: int = LIMITS[level][stage-1]
	_check(main.playing and not main.training and not main.match_ended, "campaign active")
	_check(main.run_stage == stage and main.mart.location == stage,"stage and map")
	_check(main.run_clears == stage-1 and main.run_time == accumulated,"time and checkpoint")
	_check(main.difficulty == maxi(level,stage-1) and main.Relay.SECONDS[main.difficulty]==limit,"difficulty curve")
	_check(not main.departed and main.elapsed_sec == 0. and not main.paid, "clean round")
	_check(main.mission.active == (stage > 1) and main.mission.step == 0, "stage objective")
	_check(main.mart.shop_items.size() == (72 if stage == 1 else 0), "stage stock")


func _campaign(level: int) -> void:
	var before := GameProfile.wins()
	_pick(level,"분장실에서 연습하기")
	await _wait(.1)
	_check(main.training and main.mart.shop_items.size()==24 and main.difficulty==0, "unlimited rehearsal")
	_stage_win(0.)
	_check(main.walking and not main.playing, "walk to store")
	_press(KEY_SPACE)
	await _wait(.15)
	_check(not main.walking and GameProfile.wins()==before, "rehearsal excluded")
	var layouts: Array = main._orders.duplicate()
	var total := 0.
	for stage in range(1,4):
		_verify(level,stage,total)
		if stage == 2:
			var round_id: int = main.match_seed
			var goal: Dictionary = main.target_spec.duplicate(true)
			var deadline: int = LIMITS[level][stage-1]
			main.elapsed_sec = deadline-.1
			_check(not main._update_deadline(),"before deadline")
			main.elapsed_sec = deadline
			_check(main._update_deadline() and main.match_ended and not main._last_victory, "deadline loss")
			total += deadline
			_check(main.run_time == total and main.run_clears == 1 and GameProfile.wins()==before+1,"failed attempt counts only toward time")
			_choose(main.hud._result,"이 단계 다시")
			await _wait(.1)
			_verify(level,stage,total)
			_check(main.target_spec == goal and main.match_seed != round_id, "same checkpoint, fresh round")
		_stage_win(10.*stage)
		total += 10.*stage
		_check(main.match_ended and main.run_clears == stage and main.run_time == total, "clear total")
		if stage < 3:
			_choose(main.hud._result,"다음 구역")
			await _wait(.1)
	_check(GameProfile.wins()==before+3,"only wins credited")
	_choose(main.hud._result,"연속 작전")
	await _wait(.1)
	_verify(level,1,0.)
	_check(main._orders.size() == 3 and main._orders != layouts, "new layout on replay")
	print("Curve floor=",level," limits=",LIMITS[level]," accumulated=",total," replay=",main.difficulty)
	main._return_to_lobby()
	await _wait(.1)
