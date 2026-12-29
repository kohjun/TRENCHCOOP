extends Node

## The server owns station outcomes, hazards and the campaign clock.
## Discrete commands carry a round ID, station and operation. The analog
## sweep uses the same clock on each seat, with a small network margin.
const DOCK := Vector3(0,0,-11)
const FROST := [Vector3(-8,0,-7),Vector3(7,0,-7),Vector3(7,0,8)]
const FROST_NAMES := ["화물 인양","압력 조절","급속 냉동"]
const STARS := ["별","달","해","고리 행성","왕관","눈송이","운동화","하트"]
const HEIGHTS := ["아래","가운데","위"]
const ALLOWED := [[KEY_Q,KEY_E,KEY_R],[KEY_F,KEY_G],[KEY_F]]
const DETENT_TIME := .55
const PAD := 1.75
const OUTRO := 1.85
var game
var active := false
var cold := false
var step := 0
var phase := 0
var pressure := 0
var setting := 0
var side := 0
var symbols: Array = []
var lockout := 0.
var shield := 0.
var charge := 0.
var heat := 0.
var impacts := 0
var _seed := 0
var _answers := [-1,-1,-1]
var _start_side := 0
var _stun := 0.
var _finish := 0.
var _interval := 0.
var _drift := Vector3.ZERO
var _recovery := 0.
var _last_ping := -1
var _version := 0
var gripping := false
var _local_grip := false
var _grip_time := 0.
var _previous_notch := -1


func reset(stage: int, layout: int) -> void:
	_cancel_grip()
	active = stage in [2,3]
	cold = stage == 2
	step = 0
	phase = 0
	_version = 0
	pressure = 0
	setting = 0
	_seed = layout
	_start_side = 1 if layout%2 else -1
	side = 0 if cold else _start_side
	symbols = []
	_answers = [-1,-1,-1]
	lockout = 0.
	shield = 0.
	charge = 0.
	heat = 0.
	impacts = 0
	_stun = 0.
	_finish = 0.
	_interval = 0.
	_drift = Vector3.ZERO
	_recovery = 0.
	_last_ping = -1
	if active and NetworkManager.is_host_or_solo():
		_prepare_station()


func spawn() -> Vector3:
	return Vector3(-8 if cold else 0,.1,10)


func target() -> Vector3:
	if cold:
		return FROST[mini(step,2)]
	return DOCK if step >= 2 else Vector3(side*10,0,0)


func inside() -> bool:
	return step < 3 and game.rig.position.distance_to(target()) <= PAD


func waypoint() -> Vector3:
	# Route around solid shelves and the central void, even after a wrong turn.
	var p: Vector3 = game.rig.position
	if cold:
		if p.x < -4. and p.z > -5.4 and step > 0:
			return FROST[0]
		if (step == 0 and p.x > 4. and p.z > -5.4) or (step == 2 and p.x < 5.6):
			return FROST[1]
	elif step < 2 and p.x*side < -1.25:
		return DOCK if p.z < -1.5 else Vector3(0,0,10)
	elif step == 2 and p.z > 1.5:
		return Vector3(10 if p.x >= 0 else -10,0,0)
	return target()


func source_role() -> int:
	if cold:
		return [0,2,1][phase]
	return 0 if phase == 0 else -1


func shield_role() -> int:
	return 0 if NetworkManager.is_duo() else 1


func eff_operator() -> int:
	var raw := operator_role()
	if not NetworkManager.is_duo() or raw != 1:
		return raw
	return 0 if cold else 2


func eff_source() -> int:
	var raw := source_role()
	if not NetworkManager.is_duo() or raw != 1:
		return raw
	return 2


func is_grip_phase() -> bool:
	return operator_role() == 1


func clue_for_seat(role: int) -> int:
	if not NetworkManager.is_duo():
		return clue(role)
	if cold:
		if role == 0:
			return _answers[0]
		if role == 2:
			return _answers[1] if phase == 2 else _answers[2]
	elif role == 0:
		return _answers[0]
	return -1


func allowed_key(role: int, key: int) -> bool:
	if not NetworkManager.is_duo():
		return role >= 0 and role < ALLOWED.size() and key in ALLOWED[role]
	if role == 0:
		return key in [KEY_Q, KEY_E, KEY_R, KEY_F, KEY_G]
	if role == 2:
		return key == KEY_F
	return false


func closing(zone: String) -> bool:
	var t: float = game.elapsed_sec
	match zone:
		"vapor": return fposmod(t,5.) > 4.1
		"press": return fposmod(t+1.3,5.4) > 4.4
		"jets": return fposmod(t,4.8) > 3.9
	return false


func station() -> String:
	if step == 3:
		return "냉동 운송 완료" if cold else "도킹 완료"
	if cold:
		return FROST_NAMES[step]
	return "접안 관제소" if step == 2 else ("서쪽 안테나" if side < 0 else "동쪽 안테나")


func operator_role() -> int:
	return ([2,1,0] if cold else [1,0,2])[phase]


func clue(role: int) -> int:
	return _answers[role]


func sector() -> int:
	return symbols.find(_answers[0])


func _prepare_station() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed+7919*step
	phase = 0
	game.rig.brace = 0
	if cold:
		_answers = [rng.randi_range(0,2),rng.randi_range(0,2),rng.randi_range(0,4)]
		pressure = (_answers[2]+rng.randi_range(1,4))%5
		setting = (_answers[1]+rng.randi_range(1,2))%3
	else:
		symbols = range(8)
		for i in range(7,0,-1):
			var j := rng.randi_range(0,i)
			var saved: int = symbols[j]
			symbols[j] = symbols[i]
			symbols[i] = saved
		_answers = [rng.randi_range(0,7),rng.randi_range(0,7),rng.randi_range(0,7)]
		# Arms has a shuffled chart, not the target. The other seats see
		# only their own capture windows.
		setting = (sector()+rng.randi_range(1,7))%8
		side = (_start_side if step == 0 else -_start_side) if step < 2 else 0


func cursor(role: int) -> float:
	var period := 4.6-.35*step
	var value: float = game.elapsed_sec / period
	return fposmod(value if role == 0 else .65-value,1.)


func center(role: int) -> float:
	return float(_answers[1 if role == 0 else 2])/8.


func aperture() -> float:
	return .14-.018*step


func in_window(role: int, grace := 0.) -> bool:
	return absf(wrapf(cursor(role)-center(role),-.5,.5)) <= aperture()+grace


func publish(event := "", reason := "") -> void:
	_version += 1
	if not NetworkManager.is_solo:
		var duo := NetworkManager.is_duo()
		for id in NetworkManager.peer_roles:
			if id == 1:
				continue
			var role: int = NetworkManager.peer_roles[id]
			var clues := [-1,-1,-1]
			if cold:
				clues[role] = _answers[role]
				if duo and role == 2:
					clues[1] = _answers[1]
			elif role == 0:
				clues[0] = _answers[0]
				clues[1] = _answers[1]
			elif role == 2:
				clues[2] = _answers[2]
			var chart_owner := 2 if duo else 1
			var chart := symbols if not cold and role == chart_owner else []
			_sync.rpc_id(id,game.match_seed,_version,step,phase,setting,pressure,side,clues,chart,
				shield,charge,heat,game.wrong_count,impacts,game.elapsed_sec,event,reason)
	_feedback(event,reason)


@rpc("authority","call_remote","reliable")
func _sync(id: int, version: int, index: int, operation: int, selector: int, gauge: int, wing: int,
		clues: Array, chart: Array, power: float, cooldown: float, temperature: float, faults: int,
		hits: int, elapsed: float, event: String, reason: String) -> void:
	if not active or not game._in_round(id) or version <= _version:
		return
	_version = version
	step = index
	phase = operation
	setting = selector
	pressure = gauge
	side = wing
	_answers = clues
	symbols = chart
	shield = power
	charge = cooldown
	heat = temperature
	impacts = hits
	game.wrong_count = faults
	game.elapsed_sec = elapsed
	_feedback(event,reason)


func _feedback(event: String, reason: String) -> void:
	if event in ["lock","advance","finish"]:
		game.hud.clear_reading()
	match event:
		"turn":
			SoundFX.play_control(cold,pressure if cold and phase == 1 else setting)
			if is_grip_phase():
				game.rig.arm_reach = .96
				if NetworkManager.local_role == eff_operator():
					_grip_time = 0.
					if not game.rig.reduce_motion:
						game.rig.trigger_shake(.012)
		"lock":
			SoundFX.play_stamp(1 if phase == 1 else 5)
			if NetworkManager.local_role == NetworkManager.arms_actor_role():
				game.rig.arm_reach = .8
		"vent":
			SoundFX.play_valve(cold)
		"error","hit":
			if event == "error":
				lockout = .55
				SoundFX.play_denied()
			else:
				SoundFX.play_skid()
				game.rig.impact(.84)
				game.rig.react_comic("slip" if cold else "float")
				game.mishaps.jolt(1. if cold else -1.)
				var tint := Color("9ff3ff") if cold else Color("ff9955")
				var contact: Vector3 = game.rig.global_position - game.rig.global_basis.z * .86
				VfxManager.ring_pop(game,contact + Vector3.UP*.2,tint,1.15,.32,1,false)
				VfxManager.spawn_comic_burst(game,contact+Vector3.UP,tint,12)
			game.hud.show_speech(reason,1.8)
			game.rig.flash_lens(Color("fe7144"),.23)
		"advance","finish":
			SoundFX.play_dispatch(not cold)
			game.rig.flash_lens(Color("68ffdd"),.25)
			_last_ping = -1
			if event == "finish":
				_finish = OUTRO
				game.rig.active = false
			else:
				game.hud.show_speech(tr("다음 목적지   %s") % tr(station()),1.45)


func action(key: int) -> void:
	var role := NetworkManager.local_role
	if not active or step >= 3 or game.input_blocked or role < 0 or not allowed_key(role, key):
		return
	if role == eff_operator() and is_grip_phase() and key == KEY_F:
		if _local_grip or not inside() or lockout > 0.:
			return
		_local_grip = true
		_grip_time = 0.
	if NetworkManager.is_host_or_solo():
		_accept(game.match_seed,step,phase,role,key)
	else:
		_request.rpc_id(1,game.match_seed,step,phase,role,key)


@rpc("any_peer","call_remote","reliable")
func _request(id: int, index: int, operation: int, role: int, key: int) -> void:
	if NetworkManager.remote_owns_role(role):
		_accept(id,index,operation,role,key)


func _cancel_grip() -> void:
	gripping = false
	_local_grip = false
	_grip_time = 0.
	_previous_notch = -1


func _notification(what: int) -> void:
	if _local_grip and what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_interrupt_grip()


func _interrupt_grip() -> void:
	if _local_grip and not NetworkManager.is_host_or_solo() and game._in_round(game.match_seed):
		_request_release.rpc_id(1,game.match_seed,step,phase,-1)
	_cancel_grip()


func _begin_grip() -> void:
	if not gripping:
		gripping = true
		_grip_time = 0.
		_previous_notch = -1


func notch() -> int:
	return pressure if cold else setting


func grip_progress() -> float:
	return clampf(_grip_time / DETENT_TIME,0.,1.) if _local_grip else 0.


func _notch_count() -> int:
	return 5 if cold else 8


func _set_notch(value: int) -> void:
	if cold:
		pressure = value
	else:
		setting = value


# The host advances the spring one click at a time. A peer can release at
# the notch they actually saw just before a click crossed the network.
func _tick_grip(delta: float) -> void:
	if not _local_grip and not gripping:
		return
	var op := eff_operator()
	if step >= 3 or not is_grip_phase() or not inside() or lockout > 0. or _stun > 0.:
		_interrupt_grip()
		return
	if _local_grip:
		if NetworkManager.local_role != op or game.input_blocked:
			_interrupt_grip()
			return
		if not (GameProfile.Controls.is_pressed("interact") or Input.is_key_pressed(KEY_F) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			_local_grip = false
			if NetworkManager.is_host_or_solo():
				_release_grip(notch())
			else:
				_request_release.rpc_id(1,game.match_seed,step,phase,notch())
			return
	game.rig.arm_reach = maxf(.55,game.rig.arm_reach)
	_grip_time += delta
	if gripping and _grip_time >= DETENT_TIME:
		_grip_time = 0.
		_previous_notch = notch()
		_set_notch((_previous_notch + 1) % _notch_count())
		publish("turn")


@rpc("any_peer","call_remote","reliable")
func _request_release(id: int, index: int, operation: int, value: int) -> void:
	if game._in_round(id) and index == step and operation == phase and NetworkManager.remote_owns_role(eff_operator()):
		_release_grip(value)


func _release_grip(value: int) -> void:
	if not gripping:
		return
	var previous := value == _previous_notch and _grip_time < .22
	_cancel_grip()
	if value < 0 or not inside() or lockout > 0. or _stun > 0. or (value != notch() and not previous):
		return
	_set_notch(value)
	_accept(game.match_seed,step,phase,eff_operator(),KEY_F,true)


func _accept(id: int, index: int, operation: int, role: int, key: int, released := false) -> void:
	if not active or not game._in_round(id) or step >= 3 or index != step or operation != phase:
		return
	if role < 0 or role > 2 or not allowed_key(role, key) or lockout > 0. or _stun > 0.:
		return
	if role == shield_role() and key == KEY_G:
		if charge <= 0. and game.departed:
			heat = maxf(0.,heat-.38)
			shield = 3.2
			charge = 8.
			publish("vent")
		return
	if not inside() or eff_operator() != role:
		return
	if is_grip_phase() and not released:
		if key != KEY_F:
			return
		_begin_grip()
		return
	if cold:
		if phase == 0:
			if ["low","mid","high"].find(game.rig.height_stance) != _answers[0]:
				_fail("승강기 높이를 다시 맞춰요")
				return
			game.rig.brace = _answers[0]-1
		elif phase == 1:
			if pressure != _answers[2]:
				_fail("압력이 달라요. 다리의 눈금을 확인해요")
				return
		else:
			if key in [KEY_Q,KEY_E]:
				setting = posmod(setting+(1 if key == KEY_E else -1),3)
				publish("turn")
				return
			if key != KEY_R:
				return
			if setting != _answers[1]:
				_fail("배관이 달라요. 하체의 번호를 확인해요" if NetworkManager.is_duo() else "배관이 달라요. 몸통의 번호를 확인해요")
				return
	elif phase == 0:
		if setting != sector():
			_fail("다른 별이에요. 머리가 본 신호를 확인해요")
			return
	else:
		if key != (KEY_R if role == 0 else KEY_F):
			return
		if not in_window(role,.035):
			_fail("신호가 고리를 지날 때 다시 눌러요")
			return
	phase += 1
	if phase < 3:
		publish("lock")
		return
	phase = 0
	step += 1
	game.rig.brace = 0
	if step < 3:
		_prepare_station()
		heat = .12 if cold else 0.
		publish("advance")
	else:
		publish("finish")


func _fail(reason: String) -> void:
	game.wrong_count += 1
	game.elapsed_sec += 3.
	publish("error",reason)


func vapor() -> bool:
	return fposmod(game.elapsed_sec,5.) < 3.15


func press_down() -> bool:
	return fposmod(game.elapsed_sec+1.3,5.4) < 2.35


func jets() -> bool:
	return fposmod(game.elapsed_sec,4.8) < 2.25


func hazard(pos: Vector3, margin := 0.) -> String:
	if cold:
		if pos.x < -5 and absf(pos.z-4.5) <= 1.5+margin:
			return "ice"
		if pos.z < -4 and absf(pos.x) <= 2.+margin:
			return "vapor"
		if pos.x > 4 and absf(pos.z-.5) <= 1.5+margin:
			return "press"
	else:
		var local := Vector2(absf(pos.x)-5.,pos.z-(5. if pos.z>=0 else -5.5))
		var tangent := Vector2(1.,-1. if pos.z>=0 else 1.1).normalized()
		if absf(local.dot(tangent)) <= 1.7+margin and absf(local.dot(tangent.orthogonal())) < 3.45:
			return "jets"
	return ""


func danger(zone: String) -> bool:
	match zone:
		"ice": return true
		"press": return press_down()
		"vapor": return vapor()
		"jets": return jets()
	return false


func steer(pos: Vector3, want: Vector3, dt: float) -> Vector3:
	if not active or not game.departed:
		return want
	if step == 3 or _stun > 0.:
		return Vector3.ZERO
	if phase > 0 and inside():
		# A secured crane or dish holds the stack on the work pad.
		return Vector3.ZERO
	var zone := hazard(pos)
	var low: bool = game.rig.height_stance == "low"
	if cold:
		if zone == "ice":
			_drift = _drift.lerp(want,dt*2.)
			return _drift + Vector3.RIGHT*(.35 if low else 1.55)
		_drift = want
		if zone == "press" and press_down():
			# Stop at the near edge; reversing always lets the crew back out.
			if want.z > .01 and pos.z < .6:
				_hit("압축기가 열릴 때까지 기다려요")
				return Vector3(0,0,-1.5)
		if zone == "vapor" and vapor() and not low and shield <= 0.:
			_hit("냉기 분출! C로 몸을 낮춰요")
	else:
		var floating := pos.z < -1.8 and pos.z > -9.5 and not low
		_drift = _drift.lerp(want,minf(1.,dt*(2. if floating else 14.)))
		if zone == "jets" and jets() and not low and shield <= 0.:
			_hit("추진기 분사! C로 자석화를 고정해요")
			return _drift+Vector3(signf(pos.x),0,signf(pos.z)).normalized()*2.7
		return _drift
	return want


func _hit(reason: String, overheat := false) -> void:
	if _recovery > 0.:
		return
	_recovery = 2.4
	impacts += 1
	if cold:
		heat = .43 if overheat else minf(1.,heat+.25)
		game.elapsed_sec += 4.
	else:
		game.elapsed_sec += 2.
	_stun = .22
	publish("hit",reason)


func tick(delta: float) -> void:
	_tick_grip(delta)
	var host := NetworkManager.is_host_or_solo()
	if step == 3:
		_finish -= delta
		if host and _finish <= 0.:
			game._finish_match(true)
			return
	else:
		lockout = maxf(0.,lockout-delta)
		_stun = maxf(0.,_stun-delta)
		_recovery = maxf(0.,_recovery-delta)
		charge = maxf(0.,charge-delta)
		shield = maxf(0.,shield-delta)
		if cold and step > 0 and shield <= 0.:
			heat = minf(1.,heat+delta*.014)
			if host and heat >= 1.:
				_hit("냉각 경고! 상체 Shift / 우클릭으로 열을 빼요" if NetworkManager.is_duo() else "냉각 경고! 몸통 Shift / 우클릭으로 열을 빼요",true)
		if host and phase > 0 and not inside():
			phase = 0
			game.rig.brace = 0
			publish()
	if host and not NetworkManager.is_solo:
		_interval -= delta
		if _interval <= 0.:
			_interval = .12
			_clock.rpc(game.match_seed,_version,game.elapsed_sec,heat)
	if cold:
		game.mart.hall.sync(step,setting,1. if step==3 else phase/3.,vapor(),press_down(),game.elapsed_sec)
	else:
		var visual_clock: float = game.elapsed_sec + (OUTRO-_finish if step == 3 else 0.)
		game.mart.hall.sync(step,side,setting/8.,phase>0,jets(),visual_clock)
	if not cold and inside() and phase > 0 and eff_operator() == NetworkManager.local_role:
		if in_window(eff_operator()):
			if _last_ping != phase:
				SoundFX.play_ping()
				_last_ping = phase
		else:
			_last_ping = -1
	var urgency: float = maxf(heat, .55 if danger(hazard(game.rig.position)) else .0)
	SoundFX.set_suspicion_tension(urgency*90.)


@rpc("authority","call_remote","unreliable_ordered",1)
func _clock(id: int, version: int, elapsed: float, temp: float) -> void:
	if active and game._in_round(id) and version == _version:
		game.elapsed_sec = elapsed
		heat = temp


func calls() -> Array:
	if not inside():
		return ["발판으로 안내할게요","냉각 장치 준비" if cold else "방어막 준비","방향을 알려 주세요"]
	if cold:
		var legs_call := ("pipe/%d" % _answers[1]) if (NetworkManager.is_duo() and phase == 2) else ("pressure/%d" % _answers[2])
		return ["height/%d"%_answers[0],"pipe/%d"%_answers[1],legs_call]
	return ["star/%d"%_answers[0],"수신기 준비","추진 신호 대기"]


func localize_ping(message: String) -> String:
	if message.contains("/"):
		var value := message.get_slice("/",1).to_int()
		match message.get_slice("/",0):
			"height": return tr("높이  %s") % tr(HEIGHTS[value])
			"pipe": return tr("배관  %d") % (value+1)
			"pressure": return tr("압력  %d") % (value+1)
			"star": return tr("신호  %s") % tr(STARS[value])
	return tr(message)
