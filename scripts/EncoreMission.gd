extends "res://scripts/FieldMission.gd"

# Laundry rides the field protocol. Only the host knows both the laundry tag
# and the wet weight. The host sends each reading to its designated seat.
const MACHINES := [Vector3(-6,0,0),Vector3(6,0,0)]
const LAUNCH := Vector3(0,0,-4.8)
const CHUTE := -8.1
var laundry := false
var _kick := Vector3.ZERO
var _foam_lane := -1
var _offset := 0.


func reset(stage: int, layout: int) -> void:
	laundry = stage == 4
	super(stage,layout)
	if not laundry:
		return
	active = true
	_kick = Vector3.ZERO
	_foam_lane = -1 if layout % 2 else 1
	_offset = (layout%73)*.085
	side = 0
	if NetworkManager.is_host_or_solo():
		var rng := RandomNumberGenerator.new()
		rng.seed = layout + 3701
		_answers = [-1,rng.randi_range(0,2),rng.randi_range(0,3)]


func line(en: String, ko: String) -> String:
	return ko if GameProfile.language == "ko" else en


func spawn() -> Vector3:
	return Vector3(0,.1,8.65) if laundry else super()


func loose_sock() -> Vector3:
	var t: float = game.elapsed_sec+_offset
	return Vector3(2.1*sin(t*.7),1.68+.37*sin(t*1.9),5.15+.42*cos(t))


func mouth() -> Vector3:
	return Vector3(1.5*sin(game.elapsed_sec*1.14+_offset),2.16,CHUTE)


func brush_x() -> float:
	return -_foam_lane*(4.65+1.9*sin(game.elapsed_sec*1.45+_offset))


func target() -> Vector3:
	if not laundry:
		return super()
	if step == 0:
		var sock := loose_sock()
		return Vector3(sock.x,0,sock.z)
	if step == 1:
		return MACHINES[0 if game.rig.position.x < 0 else 1]
	return LAUNCH


func inside() -> bool:
	if not laundry:
		return super()
	return step < 3 and game.rig.position.distance_to(target()) <= (3. if step == 0 else PAD)


func waypoint() -> Vector3:
	if not laundry:
		return super()
	var p: Vector3 = game.rig.position
	var wing := -1. if p.x < 0 else 1.
	# Clear the carousel before turning in to the centre.
	if step == 2 and p.z > -2.8:
		return Vector3(wing*3.65,0,-3.7)
	if step == 1 and absf(p.x)<2.6:
		return Vector3(wing*4.3,0,3.8 if p.z>0 else -3.8)
	if step == 0 and p.z < 2.6:
		return Vector3(wing*3.7,0,3.6)
	return target()


func station() -> String:
	if not laundry:
		return super()
	return [line("Catch the sock","양말 낚기"),line("Either washer","세탁기 한 곳"),
		line("Dryer toss","건조기로 슛"),line("Fresh & fluffy!","보송보송!")][step]


func source_role() -> int:
	if not laundry:
		return super()
	return [0,2,1,-1][step]


func operator_role() -> int:
	if not laundry:
		return super()
	return [0,1,2 if phase == 0 else 0,-1][step]


func eff_operator() -> int:
	if not laundry or not NetworkManager.is_duo():
		return super()
	var raw := operator_role()
	return 0 if raw == 1 else raw


func eff_source() -> int:
	if not laundry or not NetworkManager.is_duo():
		return super()
	var raw := source_role()
	return 0 if raw == 1 else raw


func clue_for_seat(role: int) -> int:
	if not laundry or not NetworkManager.is_duo():
		return super(role)
	if role == 0 and step == 2:
		return _answers[1]
	if role == 2 and step == 1:
		return _answers[2]
	return -1


func calls() -> Array:
	if not laundry:
		return super()
	if not inside():
		return ["guide","foam","wheel"]
	var head_call := "dry/%d" % _answers[1] if (NetworkManager.is_duo() and step == 2 and phase == 0) else "hook"
	return [head_call,"dry/%d"%_answers[1],"wash/%d"%wash_value()]


func localize_ping(message: String) -> String:
	if not laundry:
		return super(message)
	var value := message.get_slice("/",1).to_int() if message.contains("/") else 0
	match message.get_slice("/",0):
		"wash": return line("Cycles  %d","세탁 횟수  %d") % (value+1)
		"dry": return line("Height  %s","높이  %s") % tr(HEIGHTS[clampi(value,0,2)])
		"hook": return line("Hold still!","잠깐 멈춰요!")
		"guide": return line("I'll guide us","안내할게요")
		"foam": return line("Bubble ready","거품 준비")
		_: return line("Which way?","어느 쪽이에요?")


func aim_error() -> float:
	var p: Vector3 = (loose_sock() if step == 0 else mouth()) - game.rig.position
	var yaw: float = game.rig.rotation.y + game.rig.head_yaw_offset
	return wrapf(atan2(-p.x,-p.z)-yaw,-PI,PI)


func aligned(grace := 0.) -> bool:
	if step == 0 and game.rig.position.distance_to(target()) < .88:
		return true
	return absf(aim_error()) <= (.51 if step == 0 else .198) + grace


func wash_value() -> int:
	# The fast drum uses an extra rinse. The slower one softens the cloth
	# and changes the height needed to launch it.
	return posmod(_answers[2]+(1 if game.rig.position.x*_foam_lane>0 else 0),4)


func publish(event := "", reason := "") -> void:
	if not laundry:
		super(event,reason)
		return
	_version += 1
	if not NetworkManager.is_solo:
		var dry_owner := 0 if NetworkManager.is_duo() else 1
		for id in NetworkManager.peer_roles:
			if id == 1:
				continue
			var role: int = NetworkManager.peer_roles[id]
			var tags := [-1,-1,-1]
			if role == 2 and step == 1:
				tags[2] = _answers[2]
			if role == dry_owner and step == 2:
				tags[1] = _answers[1]
			_sync.rpc_id(id,game.match_seed,_version,step,phase,setting,pressure,side,tags,[],
				shield,charge,heat,game.wrong_count,impacts,game.elapsed_sec,event,reason)
	_feedback(event,reason)


func _feedback(event: String, reason: String) -> void:
	if not laundry:
		super(event,reason)
		return
	var hall = game.mart.hall
	match event:
		"hook","spin","finish","miss":
			game.hud.clear_reading()
			hall.play_action(self,event)
			if event == "miss":
				SoundFX.play_wobble()
				game.rig.impact(.65)
				game.hud.show_speech(line("Off the rim! Try again","테두리에 튕겼어요! 다시 조준해요"),1.3)
				lockout = 1.25
			elif event == "finish":
				_finish = OUTRO
				game.rig.active = false
				SoundFX.play_dispatch(true)
			else:
				SoundFX.play_stamp(5)
				lockout = .95 if event == "spin" else .42
				game.rig.flash_lens(Color("9af9c1"),.18)
		"slip","bad":
			var brush_msg := line("Brush attack! Upper • Shift / RMB","솔이 왔어요! 상체 • Shift / 우클릭") if NetworkManager.is_duo() else line("Brush attack! Arms • Shift / RMB","솔이 왔어요! 몸통 • Shift / 우클릭")
			var hints := {
				"foam":line("Soap slide! Hold C","비눗물에 미끌! C로 버텨요"),
				"brush":brush_msg,
				"cycles":line("Suds everywhere! Check the cycles","거품 범벅! 세탁 횟수를 확인해요"),
				"stance":line("Too springy! Check the height","통통 튀어요! 높이를 확인해요")}
			game.hud.show_speech(hints[reason],1.35)
			game.rig.impact(.92)
			game.rig.flash_lens(Color("8ffdff"),.23)
			SoundFX.play_skid()
			hall.suds(game.rig.position)
			lockout = .5
		_: super(event,reason)


func _notch_count() -> int:
	return 4 if laundry else super()


func _accept(id: int, index: int, operation: int, role: int, key: int, released := false) -> void:
	if not laundry:
		super(id,index,operation,role,key,released)
		return
	if not active or not game._in_round(id) or step >= 3 or index != step or operation != phase:
		return
	if role < 0 or role >= 3 or not allowed_key(role, key) or lockout > 0. or not game.departed:
		return
	if role == shield_role() and key == KEY_G:
		if charge <= 0.:
			shield = 3.2
			charge = 8.
			publish("vent")
		return
	if not inside() or eff_operator() != role:
		return
	if step == 0 or (step == 2 and phase == 1):
		if key != KEY_R:
			return
		if not aligned(.045):
			if step == 2:
				game.wrong_count += 1
				game.elapsed_sec += 1.
				publish("miss")
			return
		step += 1
		phase = 0
		game.rig.brace = 0
		publish("hook" if step == 1 else "finish")
	elif step == 1:
		if not released:
			if key != KEY_F:
				return
			_begin_grip()
			return
		if setting != wash_value():
			_splash("cycles",Vector3(-signf(game.rig.position.x),0,.2))
			return
		side = int(signf(game.rig.position.x))
		if side != _foam_lane:
			_answers[1] = posmod(_answers[1]+1,3)
		step = 2
		_kick = Vector3.ZERO
		_drift = Vector3.ZERO
		publish("spin")
	else:
		var height: int = ["low","mid","high"].find(game.rig.height_stance)
		if height != _answers[1]:
			_splash("stance",Vector3.BACK)
			return
		game.rig.brace = height-1
		phase = 1
		_drift = Vector3.ZERO
		_kick = Vector3.ZERO
		publish("lock")


func _splash(reason: String, dir: Vector3) -> void:
	var hazard_hit := reason in ["foam","brush"]
	if hazard_hit:
		impacts += 1
	else:
		game.wrong_count += 1
	game.elapsed_sec += 2.
	_recovery = 2.75
	_kick = dir.normalized() * 5.8
	publish("slip" if hazard_hit else "bad",reason)


func hazard(pos: Vector3, margin := 0.) -> String:
	if not laundry:
		return super(pos,margin)
	if absf(pos.z-2.85)> .83+margin:
		return ""
	if pos.x*_foam_lane > 2.2-margin:
		return "foam"
	if absf(pos.x-brush_x()) < .94+margin:
		return "brush"
	return ""


func steer(pos: Vector3, want: Vector3, dt: float) -> Vector3:
	if not laundry:
		return super(pos,want,dt)
	if not game.departed:
		return want
	if step==3 or phase==1:
		return Vector3.ZERO
	var anchored: bool = game.rig.height_stance == "low"
	var zone := hazard(pos)
	if zone != "" and shield <= 0. and _recovery <= 0. and not (anchored and zone == "foam"):
		_splash(zone,Vector3(_foam_lane*.7,0,1.))
	var response := 2.65 if step == 1 and not anchored else 12.
	_drift = _drift.lerp(want,1.-exp(-dt*response))
	_kick *= exp(-dt*4.7)
	return _drift+_kick


func tick(delta: float) -> void:
	if not laundry:
		super(delta)
		return
	_tick_grip(delta)
	var host := NetworkManager.is_host_or_solo()
	if step == 3:
		_finish -= delta
		if host and _finish <= 0.:
			game._finish_match(true)
			return
	else:
		lockout = maxf(0.,lockout-delta)
		_recovery = maxf(0.,_recovery-delta)
		charge = maxf(0.,charge-delta)
		shield = maxf(0.,shield-delta)
		if host and phase==1 and not inside():
			phase = 0
			game.rig.brace = 0
			publish()
	if host and not NetworkManager.is_solo:
		_interval -= delta
		if _interval <= 0.:
			_interval = .12
			_clock.rpc(game.match_seed,_version,game.elapsed_sec,0.)
	game.mart.hall.animate(self,delta)
	SoundFX.set_suspicion_tension(68. if phase or hazard(game.rig.position,.65)!="" else 8.)
