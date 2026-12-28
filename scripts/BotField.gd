extends RefCounted

## Field partners follow the same movement, station and signal rules as the
## crew. A player's private clue stays private until they send it with Z.
var game
var _pilot: WeakRef
var pilot:
	set(value):
		_pilot = weakref(value) if value else null
	get:
		return _pilot.get_ref() if _pilot else null
var _shared := -1
var _operation := -1
var _delay := 0.


func reset() -> void:
	_shared = -1
	_operation = -1
	_delay = 0.


func ping(role: int) -> void:
	var m = game.mission
	if m.active and m.inside() and role == m.source_role():
		_shared = m.step*3 + m.phase
		_delay = .35


func tick(delta: float) -> void:
	var m = game.mission
	var human := NetworkManager.local_role
	if m.step >= 3 or m.laundry:
		return
	var pos: Vector3 = game.rig.position
	if human != 1 and m.charge <= 0. and game.departed:
		var zone: String = m.hazard(pos,1.6)
		if m.heat > .5 or (zone in ["jets","vapor"] and (m.danger(zone) or m.closing(zone))):
			_press(1,KEY_G)
	if not m.inside():
		_operation = -1
		if human != 2:
			_travel(m,pos)
		return
	if human != 2:
		pilot.brake()
	var step: int = m.step*3 + m.phase
	var source: int = m.source_role()
	var operator: int = m.operator_role()
	if step != _operation:
		_operation = step
		_delay = .55
	if source == human:
		if _shared != step:
			return
		pilot.say(operator,"Got it!","알겠어!")
	if operator == human:
		if source >= 0 and not is_inf(game.hud._ping_left):
			game._signal_team(source)
		return
	_delay -= delta
	if m.cold and operator == 2:
		pilot.stance = m.clue(0)-1
		if game.rig.height_stance != ["low","mid","high"][m.clue(0)]:
			return
	if _delay > 0. or m.lockout > 0.:
		return
	if m.cold:
		match operator:
			2: _press(2,KEY_F)
			1: _squeeze(m.clue(2))
			0: _align_pipe(m.setting,m.clue(1))
	elif operator == 1:
		_squeeze(m.symbols.find(m.clue(0)))
	elif m.in_window(operator):
		_press(operator,KEY_R if operator == 0 else KEY_F)


func _travel(m, pos: Vector3) -> void:
	# Hold outside the piston until the open interval leaves time to cross.
	if m.cold and m.step == 2 and pos.z >= -2.75 and pos.z < .6 and (m.press_down() or (pos.z < -1.1 and m.closing("press"))):
		pilot.brake()
		pilot.say(2,"Waiting for the press to lift.","압축기가 올라가면 건널게!")
		return
	var zone: String = m.hazard(pos,1.6)
	var low: bool = zone == "ice" or (zone in ["vapor","jets"] and m.shield < .9)
	var goal: Vector3 = m.waypoint()
	pilot.go_to(goal,.6,-1 if low else 0)
	if NetworkManager.local_role != 0:
		pilot.aim_at(goal + Vector3.UP*1.4)
	elif m.cold:
		pilot.say(2,"On the pad, send me the height with Q or middle-click.","발판에 도착하면 Q나 휠클릭으로 높이를 알려 줘!")
	else:
		pilot.say(2,"On the pad, send Arms the star with Q or middle-click.","발판에 도착하면 Q나 휠클릭으로 몸통에게 별을 알려 줘!")


func _squeeze(goal: int) -> void:
	var m = game.mission
	if not m.gripping:
		_press(1,KEY_F)
	elif m.notch() == goal:
		m._release_grip(goal)


func _align_pipe(value: int, goal: int) -> void:
	if value == goal:
		_press(0,KEY_R)
	else:
		_press(0,KEY_E if posmod(goal-value,3) == 1 else KEY_Q)


func _press(role: int, key: int) -> void:
	if role == NetworkManager.local_role:
		return
	var m = game.mission
	m._accept(game.match_seed,m.step,m.phase,role,key)
	_delay = .25
