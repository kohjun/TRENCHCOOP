extends "res://scripts/BotDrive.gd"

## Offline teammates operate only the two empty seats. A candidate must fit
## their two clue sets. The third clue and the decision belong to the player.
const HEAD := 0
const ARMS := 1
const LEGS := 2
const Relay = preload("res://scripts/CrewRelay.gd")
const Team = preload("res://scripts/AisleTeam.gd")
var field := preload("res://scripts/BotField.gd").new()
var tuck := false
var candidates: Array[Node3D] = []
var index := 0
var _human := -1
var _cooldown := 0.
var _face_wait := 0.
var _ready_time := 0.
var _turn := 0.
var _guide := Vector2.ZERO
var _speaker := 0
var _call := ""
var _in_reach: Node3D
var _to_checkout := false


func reset() -> void:
	super.reset()
	_human = NetworkManager.local_role
	candidates.clear()
	index = 0
	_in_reach = null
	_to_checkout = false
	tuck = false
	_guide = Vector2.ZERO
	_turn = .28
	_ready_time = 0.
	_cooldown = .55
	_face_wait = .6
	field.game = game
	field.pilot = self
	field.reset()
	if game.mission.active:
		return
	var order: Dictionary = game.target_spec
	for item in game.mart.shop_items:
		if _human != HEAD and item.recipe not in order.recipes:
			continue
		if _human != ARMS and not _matches_touch(item,order):
			continue
		if _human != LEGS and item.echo_id != order.echo_id:
			continue
		candidates.append(item)
	# Start close to the entrance. The order does not encode the answer.
	candidates.shuffle()
	if _human == LEGS:
		candidates.sort_custom(_closer)


func _closer(a: Node3D, b: Node3D) -> bool:
	var pos: Vector3 = game.rig.global_position
	return pos.distance_squared_to(a.home_pos) < pos.distance_squared_to(b.home_pos)


func _matches_touch(item: Node3D, order: Dictionary) -> bool:
	for key in Relay.FEEL:
		if item.get(key) != order[key]:
			return false
	return true


func stop() -> void:
	brake()
	tuck = false
	_in_reach = null
	_to_checkout = false
	candidates.clear()
	field.pilot = null
	game.hud.bot_call(0,"")


func say(role: int, english: String, korean: String) -> void:
	_speaker = role
	_call = korean if GameProfile.language == "ko" else english


func bearing() -> Vector2:
	return _guide


func next_candidate() -> void:
	if _human == ARMS or candidates.is_empty() or game.held_item_node or game.item_on_belt or game.paid or game.rig.choosing:
		return
	game.hud.inspection.clear()
	game.probe.cancel()
	if game.relay.stamps:
		game._set_shelf("",0)
	index = (index+1)%candidates.size()
	game.parcel.bot_sample(null)
	_ready_time = 0.
	_cooldown = .4
	SoundFX.play_click()


func can_pick(item: Node3D) -> bool:
	return _human != ARMS or (item != null and item == _in_reach)


func inspecting_item() -> bool:
	return NetworkManager.bot_test and _human == ARMS and game.held_item_node != null and not _to_checkout


func go_checkout() -> void:
	if inspecting_item():
		_to_checkout = true


func returned_item() -> void:
	# Only a deliberate return advances this seat. A spill retries the same item.
	if not NetworkManager.bot_test or _human != ARMS or candidates.is_empty():
		return
	_to_checkout = false
	_in_reach = null
	index = (index+1)%candidates.size()


func tick(delta: float) -> void:
	brake()
	_in_reach = null
	if not game.held_item_node:
		_to_checkout = false
	tuck = false
	_guide = Vector2.ZERO
	_call = ""
	if game.input_blocked or game.reviewing or game._caught_left > 0. or not game.rig.active:
		game.hud.bot_call(0,"")
		return
	_cooldown = maxf(_cooldown-delta,0.)
	_turn = maxf(_turn-delta,0.)
	if not game.mission.active and _human != HEAD:
		_fix_face(delta)
	if game.cover.active:
		_cover()
	elif game.mission.active:
		field.tick(delta)
	elif game.paid:
		_exit()
	elif game.item_on_belt:
		_checkout()
	elif game.held_item_node:
		_carry()
	elif not candidates.is_empty():
		_shelf(delta)
	if game.mishaps.card >= 0:
		_incident()
	game.hud.bot_call(_speaker,_call)


func _incident() -> void:
	var event = game.mishaps
	if _turn <= 0. and event.age >= .24:
		for role in 3:
			if role != _human and event.can_press(role):
				event._accept(role,event.serial,event.mask)
				_turn = .32
				break
	if event.can_press(_human):
		say((_human+1)%3,"Your turn! Press Space!","네 차례야! 지금 Space 눌러!")


func _fix_face(delta: float) -> void:
	if game.relay.face_clear(game.rig):
		_face_wait = .52
		return
	_face_wait -= delta
	if _face_wait <= 0.:
		_face_wait = .36
		var rig = game.rig
		rig._do_fix_face("mustache" if rig.mustache_glitch > .15 else ("eyes" if rig.eye_glitch > .15 else "mouth"))


func _cover() -> void:
	if _human != HEAD:
		game.cover.tip(HEAD)
	if _human != ARMS:
		tuck = true
	if _human != LEGS:
		stance = -1
	match _human:
		HEAD: say(ARMS,"Fix your disguise (RMB/F), then tip your hat with E!","변장부터 고치고(우클릭/F) E로 모자를 살짝 들어 줘!")
		ARMS: say(HEAD,"Quick, hold Shift to hide our hands!","손 보이겠다! Shift 꾹 눌러 줘!")
		LEGS: say(HEAD,"Hold C! We need to duck!","C 꾹 눌러! 우리 좀 숙이자!")


func _shelf(delta: float) -> void:
	var item := candidates[index]
	var stand: Vector3 = game.mart.stand_for(item)
	var tag := Team.address(item)
	var rig = game.rig
	if _human == LEGS:
		_guide_legs(item,stand,tag)
	else:
		var arrived := go_to(stand,.108,item.row_idx-1)
		var facing := arrived and face(item.home_pos)
		if not facing or rig.height_stance != item.height_tier:
			if _human == ARMS:
				say(LEGS,"I’ll take us to %s."%tag,"%s 칸으로 갈게!"%tag)
			else:
				say(LEGS,"Let’s try %s. Press N to skip."%tag,"%s 칸 어때? 다른 건 N으로 보자."%tag)
			return
		if not game.team.sampled_bay(item.bay_id):
			if game.stomp_cooldown <= 0.:
				game._resolve_input(LEGS,"",-3,game.relay.revision)
			say(LEGS,"Give me a second to line up at %s."%tag,"%s 칸 앞에 딱 맞춰 설게."%tag)
			return
	if game._select_item(rig.get_grab_world_position()) != item:
		game.parcel.bot_sample(null)
		_ready_time = 0.
		return
	if _human == ARMS:
		aim_at(item.home_pos)
		_in_reach = item
		return
	var relay = game.relay
	if relay.felt_id != item.item_id:
		game.probe.bot_touch(item)
	if _human == LEGS:
		game.parcel.bot_sample(item)
	if _human != HEAD and aim_at(item.home_pos) and not (relay.stamps & Relay.HEAD) and _cooldown <= 0.:
		game._resolve_input(HEAD,item.item_id,-1,relay.revision)
		_cooldown = .38
	if _human != LEGS and game.team.can_brace(item) and not (relay.stamps & Relay.LEGS) and _cooldown <= 0.:
		game._resolve_input(LEGS,item.item_id,-1,relay.revision)
		_cooldown = .38
	if not relay.ready(item.item_id):
		_ready_time = 0.
		if _human == HEAD:
			say(ARMS,"Press E for a closer look. R to take it, N to skip.","E를 눌러 포장을 봐. 이거면 R, 다른 걸 보려면 N이야.")
		return
	if relay.felt_id != item.item_id:
		say(ARMS,"Let me feel it first…","잠깐, 만져 볼게.")
		return
	_ready_time += delta
	if _ready_time >= .45 and not rig.arms_tucked and not game.hud.inspection.visible:
		rig._do_arms_grab_or_pay()
		_ready_time = 0.
		_cooldown = .65
	elif game.hud.inspection.visible:
		say(ARMS,"Close the pack with E and I’ll grab it!","E로 포장을 닫으면 내가 집을게!")
	else:
		say(ARMS,"I'll take it!","내가 집을게!")


func _guide_legs(item: Node3D, stand: Vector3, tag: String) -> void:
	var rig = game.rig
	var classic: bool = rig.classic_legs
	var here: Vector3 = rig.global_position
	here.y = 0.
	stand.y = 0.
	var next := _waypoint(here,stand)
	var local: Vector3 = rig.to_local(next)
	_guide = Vector2(local.x,local.z)
	var bay: int = item.bay_id
	if game.mart.plate_at(here) != bay:
		if classic:
			say(HEAD,"%s! Walk with W/S, turn with A/D. N to skip."%tag,"%s 칸이야! W/S로 걷고 A/D로 돌아 봐. 다음 건 N이야."%tag)
		else:
			say(HEAD,"%s! Walk with WASD, steer with mouse. N to skip."%tag,"%s 칸이야! WASD로 걷고 마우스로 방향을 돌려 봐. 다음 건 N이야."%tag)
	elif not game.team.sampled_bay(bay):
		var stomp := "F" if classic else "LMB / E"
		var stomp_ko := "F" if classic else "좌클릭 / E"
		say(ARMS,"%s! Stomp with %s to get your bearings."%[tag,stomp],"%s 칸이야! 여기서 %s로 발을 굴려 봐."%[tag,stomp_ko])
	elif game.team._sample_lock > 0.:
		say(HEAD,"Hold still a sec…","잠깐만 그대로 있어 줘…")
	elif here.distance_to(stand) > .26:
		var side := "A" if _yaw(stand) > 0 else "D"
		if absf(_yaw(stand)) < .4:
			side = "W"
		elif absf(_yaw(stand)) > 2.74:
			side = "S"
		say(HEAD,"%s! Tap %s to get closer, or N to skip."%[tag,side],"%s 칸까지 %s로 조금만 더! 다른 건 N으로 보자."%[tag,side])
	elif absf(_yaw(item.home_pos)) > .10:
		if classic:
			var turn := "A" if _yaw(item.home_pos) > 0 else "D"
			say(HEAD,"%s! Turn with %s to face it, or N to skip."%[tag,turn],"%s 칸을 보게 %s로 돌아 줘. 다른 건 N으로 보자."%[tag,turn])
		else:
			var dir_en := "left" if _yaw(item.home_pos) > 0 else "right"
			var dir_ko := "왼쪽" if _yaw(item.home_pos) > 0 else "오른쪽"
			say(HEAD,"%s! Turn mouse %s to face it, or N to skip."%[tag,dir_en],"%s 칸을 보게 마우스를 %s으로 돌려 줘. 다른 건 N으로 보자."%[tag,dir_ko])
	elif item.height_tier != rig.height_stance:
		say(HEAD,["Scroll down (or hold C) for bottom row.","Scroll to middle row.","Scroll up (or hold Space) for top row."][item.row_idx]+" Press N to skip.",
			["아래칸이야. 휠을 내리거나 C를 꾹 눌러 줘.","가운데 칸이야. 휠로 중간 높이에 맞춰 줘.","위칸이야. 휠을 올리거나 Space를 꾹 눌러 줘."][item.row_idx]+" 다른 건 N으로 보자.")
	elif game.team.can_brace(item):
		say(ARMS,"I’ll shake it! Right-click to compare, R to take it or N to skip.","흔들어 볼게! 우클릭으로 주문 소리랑 비교해 봐. 이거면 R, 다음 건 N이야.")
	else:
		say(ARMS,"Stand still so I can reach it. Press N to skip.","손이 닿게 잠깐 멈춰 줘. 다른 건 N으로 보자.")


func _carry() -> void:
	if inspecting_item():
		# Stay planted at the rack until the player decides where to go.
		stance = game.held_item_node.row_idx-1
		return
	var rig = game.rig
	if _human != ARMS:
		tuck = not game._near_checkout() and (game._staff_watching or game.balance > .24)
	if _human != LEGS:
		if not go_to(game.mart.checkout_pos,.6) or not face(game.mart.belt_drop_pos):
			say(LEGS,"Next stop, checkout!","계산대로 갈게!")
			return
	if not game._near_checkout():
		say(ARMS,"Follow the yellow marker to checkout.","노란 표시를 따라 계산대로 가 줘.")
	elif _human == ARMS:
		say(LEGS,"We’re here! Press E to set it on the belt.","다 왔다! E로 벨트에 올려 줘.")
	elif not rig.arms_tucked and _cooldown <= 0.:
		rig._do_arms_place()
		_cooldown = .55


func _checkout() -> void:
	var relay = game.relay
	var rig = game.rig
	if not game._near_checkout():
		if _human == LEGS:
			say(ARMS,"Back to the yellow counter!","노란 계산대로 돌아와 줘!")
		else:
			go_to(game.mart.checkout_pos,.6)
		return
	if not game.belt_scanned:
		say((_human+1)%3,"They’re scanning it now…","이제 바코드 찍는다…")
		return
	if not relay.tuned:
		if _human == LEGS:
			var stomp := "F" if rig.classic_legs else "LMB / E"
			var stomp_ko := "F" if rig.classic_legs else "좌클릭 / E"
			say(ARMS,"Can you stop the belt with %s?"%stomp,"%s로 벨트 좀 멈춰 줄래?"%stomp_ko)
		elif _cooldown <= 0. and game.stomp_cooldown <= 0.:
			game._resolve_input(LEGS,"",-3,relay.revision)
			_cooldown = .65
		return
	if not relay.face_clear(rig):
		if _human == HEAD:
			say(ARMS,"Quick! Right-click or press F to fix the red bits.","들키겠다! 우클릭이나 F로 빨간 곳부터 고쳐 줘.")
	elif _human == ARMS:
		say(HEAD,"Press E (or left-click) to hand it over. Fingers crossed!","E(또는 좌클릭)로 건네 줘. 제발 맞아라!")
	elif _cooldown <= 0. and not rig.arms_tucked:
		rig._do_arms_grab_or_pay()


func _exit() -> void:
	if _human == LEGS:
		say(HEAD,"Green doors! That’s our way out!","초록 문으로 나가자!")
	else:
		go_to(game.mart.exit_pos,1.15)
		say(LEGS,"I'll get us to the green doors!","초록 문까지 내가 갈게!")
