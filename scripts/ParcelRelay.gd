extends Node

## Send gestures, not audio or the answer. The host checks the owner and the
## current grip. Only the Legs peer synthesizes the sound from its local stock.
const ARMS := NetworkManager.Role.ARMS
const LEGS := NetworkManager.Role.LEGS
const ACTIONS := ["rub","lift","press","release","shake","tap","turn"]
var game
var foley := preload("res://scripts/ParcelFoley.gd").new()
var _grip := 0
var _next := {}
var _solo_shake := 0.
var _bot_item := ""


func _ready() -> void:
	add_child(foley)
	game.rig._touch.gesture.connect(_gesture)


func reset() -> void:
	_grip = 0
	_bot_item = ""
	change_item()


func change_item() -> void:
	_grip += 1
	_solo_shake = 0.
	_next.clear()
	foley.stop_all()


func change_seat() -> void:
	if SoundFX.private_world:
		SoundFX.reset_effects()
		foley.stop_all()
		# One person driving all seats can't hear their own shake. Carry that
		# single demonstration over to Legs, only while holding the same pack.
		if NetworkManager.local_role == LEGS and _solo_shake > 0. and game.held_item_node:
			_play(game.held_item_node,"shake",_solo_shake,1.)
			_solo_shake = 0.


func listen() -> void:
	if SoundFX.private_world and NetworkManager.local_role == LEGS and not game.item_on_belt and not game.paid:
		foley.play_reference(game.target_spec.echo_id)
		game.journey.coach.report(game.journey.coach.LEGS_LISTEN)


func bot_sample(item: Node3D) -> void:
	if not NetworkManager.bot_test or not SoundFX.private_world or NetworkManager.local_role != LEGS:
		return
	if not item:
		_bot_item = ""
	elif _bot_item != item.item_id and game.relay.felt_id == item.item_id and game.team.can_brace(item):
		_bot_item = item.item_id
		_play(item,"shake",.91,1.)


func _play(item: Node3D, action: String, force: float, pitch: float) -> void:
	foley.play(item.sku,action,force,pitch,item.echo_id)


func duo_shake() -> void:
	if not NetworkManager.is_duo() or NetworkManager.local_role != NetworkManager.Role.HEAD or not game.held_item_node or game.rig.arms_tucked:
		return
	game.rig.arm_reach = 0.92
	game.rig.trigger_duo_shake()
	game.rig.trigger_shake(0.014)
	SoundFX.play_focus()
	_gesture("shake", 0.92, 1.0)


func _gesture(action: String, force: float, pitch: float) -> void:
	if not SoundFX.private_world or NetworkManager.local_role != NetworkManager.arms_actor_role() or not game.held_item_node:
		return
	game.journey.coach.record_tactile(action)
	if NetworkManager.is_solo:
		if not NetworkManager.bot_test and action == "shake":
			_solo_shake = force
			game.journey.coach.notify_shake_heard()
		return
	var id: String = game.held_item_node.item_id
	if multiplayer.is_server():
		_forward(game.match_seed,_grip,id,action,force,pitch)
	else:
		_report.rpc_id(1,game.match_seed,_grip,id,action,force,pitch)


func _matches(round_id: int, grip: int, id: String) -> bool:
	return SoundFX.private_world and game._in_round(round_id) and _grip == grip and game.held_item_node != null \
		and game.held_item_node.item_id == id and not game.reviewing and not game.rig.arms_tucked


@rpc("any_peer","call_remote","reliable")
func _report(round_id: int, grip: int, id: String, action: String, force: float, pitch: float) -> void:
	if NetworkManager.remote_owns_arms_actor():
		_forward(round_id,grip,id,action,force,pitch)


func _forward(round_id: int, grip: int, id: String, action: String, force: float, pitch: float) -> void:
	if not _matches(round_id,grip,id) or action not in ACTIONS or not is_finite(force) or not is_finite(pitch):
		return
	var now := Time.get_ticks_msec()
	if now < int(_next.get(action,0)):
		return
	_next[action] = now + (440 if action == "shake" else 65)
	force = clampf(force,0.,1.)
	pitch = clampf(pitch,.86,1.14)
	if NetworkManager.local_role == LEGS:
		_hear(round_id,grip,id,action,force,pitch)
	else:
		var peer = NetworkManager.peer_roles.find_key(LEGS)
		if peer != null:
			_hear.rpc_id(peer,round_id,grip,id,action,force,pitch)
	if action == "shake":
		game.journey.coach.report(game.journey.coach.ARMS_SHAKE)
		game.journey.coach.notify_shake_heard()


@rpc("authority","call_remote","reliable")
func _hear(round_id: int, grip: int, id: String, action: String, force: float, pitch: float) -> void:
	if NetworkManager.local_role == LEGS and _matches(round_id,grip,id):
		_play(game.held_item_node,action,force,pitch)
		if NetworkManager.is_duo() and action in ["shake","rub","lift"]:
			game.mark_duo_felt(id)
		if action == "shake":
			game.journey.coach.report(game.journey.coach.LEGS_LISTEN)
