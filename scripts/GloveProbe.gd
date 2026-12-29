extends Node

## A grip only picks a shelf position. No material information leaves this node.
const DURATION := .26
enum Edge { DOWN, CANCEL, FINISH }
var game
var _id := ""
var _elapsed := 0.
var _remote := false
var _finished := false
var _bot := false


func _notification(what: int) -> void:
	if not _remote and not _bot and what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		cancel()


func reset() -> void:
	_id = ""
	_elapsed = 0.
	_remote = false
	_finished = false
	_bot = false


func _focus() -> Node3D:
	if not game.playing or game.match_ended or game.mission.active or game.reviewing or game._caught_left > 0.:
		return null
	if game.rig.arms_tucked or not game.rig.active or (game.input_blocked and not _remote):
		return null
	var item: Node3D = game._select_item(game.rig.get_grab_world_position())
	if NetworkManager.bot_test and not game.bots.can_pick(item):
		return null
	return item


func press() -> void:
	var actor := NetworkManager.arms_actor_role()
	if NetworkManager.local_role != actor or not NetworkManager.can_act_arms() or not _id.is_empty():
		return
	var item := _focus()
	if not item or game.rig.choosing:
		return
	_id = item.item_id
	if not NetworkManager.is_host_or_solo():
		_request.rpc_id(1,game.match_seed,_id,Edge.DOWN)


func bot_touch(item: Node3D) -> void:
	if NetworkManager.bot_test and NetworkManager.local_role != 1 and _id.is_empty() and game.relay.felt_id != item.item_id and item == _focus():
		_id = item.item_id
		_bot = true


func release() -> void:
	if not _remote and not _bot and not _finished:
		cancel()


func cancel() -> void:
	if _id.is_empty() or _remote:
		return
	if not NetworkManager.is_host_or_solo():
		_request.rpc_id(1,game.match_seed,_id,Edge.CANCEL)
	reset()


@rpc("any_peer","call_remote","reliable")
func _request(round_id: int, id: String, edge: int) -> void:
	if not game._in_round(round_id) or not NetworkManager.remote_owns_arms_actor() or id.is_empty():
		return
	if edge == Edge.DOWN and _id.is_empty():
		_remote = true
		var item := _focus()
		if not item or item.item_id != id:
			reset()
			_abort.rpc_id(multiplayer.get_remote_sender_id(),round_id,id)
			return
		_id = id
	elif _remote and _id == id:
		if edge == Edge.CANCEL:
			reset()
		elif edge == Edge.FINISH:
			_finished = true


@rpc("authority","call_remote","reliable")
func _abort(round_id: int, id: String) -> void:
	if game._in_round(round_id) and _id == id:
		reset()


func tick(dt: float) -> void:
	if _id.is_empty():
		if _bot or not NetworkManager.bot_test or game.held_item_node or game.item_on_belt:
			return
		if not game.relay.felt_id.is_empty():
			var focus := _focus()
			if not focus or focus.item_id != game.relay.felt_id:
				game.relay.felt_id = ""
		return
	var item := _focus()
	if not item or item.item_id != _id:
		if _remote:
			_abort.rpc(game.match_seed,_id)
			reset()
		else:
			cancel()
		return
	var holding_key := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or (not NetworkManager.is_duo() and GameProfile.Controls.is_pressed("interact"))
	if not _remote and not _bot and not _finished and not holding_key:
		cancel()
		return
	_elapsed += dt
	if _elapsed < DURATION:
		return
	if _bot:
		game.relay.felt_id = _id
		reset()
	elif not NetworkManager.is_host_or_solo():
		# A network stall must never turn a short click into a pickup.
		if not _finished:
			_finished = true
			_request.rpc_id(1,game.match_seed,_id,Edge.FINISH)
	elif not _remote or _finished:
		game._move_item(item,game.ItemAction.TAKE)


func progress(item: Node3D) -> float:
	return minf(1.,_elapsed/DURATION) if item and _id == item.item_id else 0.
