extends Node

## An optional way to defuse a real patrol encounter while carrying goods.
## Only the hat-tip is a new request. The host reads the other two poses
## from the same rig simulation that patrols use for detection.
const WINDOW := 4.2
const SOLO_WINDOW := 6.5
const HOLD := .28
const RELIEF := 14.
var game
var panel
var active := false
var wins := 0
var serial := 0
var mask := 0
var left := 0.
var duration := 0.
var _seen := {}
var _staff := -1
var _look := 0.
var _tip := false
var _together := 0.
var _lost := 0.


func setup(owner_game) -> void:
	game = owner_game
	name = "CoverAct"
	game.add_child(self)
	panel = preload("res://scripts/CrewCutaway.gd").new()
	panel.setup(self)
	game.hud._layer.add_child(panel)


func reset() -> void:
	cancel()
	_seen.clear()
	wins = 0
	serial = 0


func cancel() -> void:
	active = false
	left = 0.
	mask = 0
	_staff = -1
	_look = 0.
	panel.clear()


func _eligible() -> bool:
	return game.playing and game.departed and not game.match_ended and not game.training \
		and not game.mission.active and game.held_item_node != null and not game.paid \
		and not game.reviewing and not game.item_on_belt and game._caught_left <= 0. \
		and not game.rig.at_register and not game.ground.on_plate(game.rig.position) \
		and game.mishaps.card < 0


func tick(dt: float, watcher: Node3D) -> void:
	if not NetworkManager.is_host_or_solo():
		left = maxf(0.,left-dt)
		return
	if not _eligible():
		if active:
			_settle(false)
		_look = 0.
		return
	if not active:
		if watcher == null or game.input_blocked or game.mishaps.banner_left > 0. \
				or not game.rig.is_suspicious_hands() or watcher.global_position.distance_to(game.rig.global_position)>4.:
			_look = 0.
			return
		var index: int = game.mart.staff_npcs.find(watcher)
		if index < 0 or _seen.has(index):
			_look = 0.
			return
		if index != _staff:
			_staff = index
			_look = 0.
		_look += dt
		if _look >= .18:
			_start(game.match_seed,serial+1,index)
			if not NetworkManager.is_solo:
				_start.rpc(game.match_seed,serial,index)
		return
	left -= dt
	var npc = game.mart.staff_npcs[_staff]
	var watching: bool = npc.is_looking and npc.global_position.distance_to(game.rig.global_position)<5.6
	_lost = 0. if watching else _lost+dt
	if left <= 0. or _lost > .45:
		_settle(false)
		return
	var rig = game.rig
	var bits := int(_tip and rig.get_face_weirdness() <= .15)
	if NetworkManager.is_solo and not NetworkManager.bot_test:
		# One keyboard can visit all three seats in any order.
		bits |= mask & 6
		if NetworkManager.local_role == 1 and rig.arms_tucked:
			bits |= 2
		if NetworkManager.local_role == 2 and rig.height_stance == "low":
			bits |= 4
	else:
		bits |= int(rig.arms_tucked)<<1 | int(rig.height_stance == "low")<<2
	if bits != mask:
		_marks(game.match_seed,serial,bits)
		if not NetworkManager.is_solo:
			_marks.rpc(game.match_seed,serial,bits)
	_together = _together+dt if bits == 7 and watching else 0.
	if _together >= HOLD:
		_settle(true)


@rpc("authority","call_remote","reliable")
func _start(id: int, number: int, index: int) -> void:
	if not game._in_round(id) or number <= serial or index < 0 or index >= game.mart.staff_npcs.size():
		return
	active = true
	serial = number
	_staff = index
	_seen[index] = true
	_tip = false
	_together = 0.
	_lost = 0.
	mask = 0
	duration = SOLO_WINDOW if NetworkManager.is_solo else WINDOW
	left = duration
	panel.pose("brace")
	SoundFX.play_focus()


func tip(role := NetworkManager.local_role) -> void:
	if not active or role != 0 or (not NetworkManager.bot_test and NetworkManager.local_role != 0):
		return
	_tip = true
	if not NetworkManager.is_host_or_solo():
		_request.rpc_id(1,game.match_seed,serial)


@rpc("any_peer","call_remote","reliable")
func _request(id: int, number: int) -> void:
	if active and number == serial and game._in_round(id) and NetworkManager.remote_owns_role(0):
		_tip = true


@rpc("authority","call_remote","reliable")
func _marks(id: int, number: int, value: int) -> void:
	if not active or serial != number or not game._in_round(id):
		return
	var gained := value & ~mask
	mask = value
	if gained:
		SoundFX.play_call(0 if gained & 1 else (1 if gained & 2 else 2))


func _settle(success: bool) -> void:
	if success:
		game.suspicion = maxf(0.,game.suspicion-RELIEF)
	_finish(game.match_seed,serial,success)
	if not NetworkManager.is_solo:
		_finish.rpc(game.match_seed,serial,success)


@rpc("authority","call_remote","reliable")
func _finish(id: int, number: int, success: bool) -> void:
	if not active or serial != number or not game._in_round(id):
		return
	var staff := _staff
	cancel()
	if success:
		wins += 1
		game.rig.react_comic("bow")
		game.mart.staff_npcs[staff].greet()
		panel.pose("bow")
		SoundFX.play_stamp(5)
