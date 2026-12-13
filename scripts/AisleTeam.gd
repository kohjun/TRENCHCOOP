extends Node

## One authoritative focus, independent opinions. Pins identify a shelf position,
## never the product name, attributes, or the result of comparing it to the order.
const HOLD := .32
const REPEAT := .32
const TOKENS := ["여기","후보","재확인","제외"]
const RACKS := ["A","B","C","D","E","F"]
var game
var sampled := 0
var reads := {}
var notes := []
var _last := {}
var _press := -1.
var _picked := -1
var _sender := -1
var _item := ""
var _sample_lock := 0.
var _sample_origin := -1
var _hold_time := 0.
var _focus_id := ""
var _cache := {}


func reset(main) -> void:
	game = main
	_cancel()
	sampled = 0
	reads.clear()
	notes.clear()
	_last.clear()
	_cache.clear()
	for obj in main.mart.shop_items:
		_cache[obj.item_id] = obj
	_focus_id = ""
	_sample_origin = -1
	_hold_time = 0.
	_sample_lock = 0.


static func address(item: Node3D) -> String:
	return "%s%d·%d" % [RACKS[item.bay_id],item.row_idx+1,item.column_idx+1]


func _cancel() -> void:
	_press = -1.
	_picked = -1
	_item = ""
	_sender = -1
	game.rig.choosing = false


func key(event: InputEventKey) -> bool:
	if event.echo:
		return false
	if _press >= 0. and event.pressed and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
		var direction := -1 if event.keycode in [KEY_A,KEY_LEFT] else 1
		_picked = 1+posmod(maxi(1,_picked)-1+direction,3)
		game.rig.choosing = true
		return true
	if event.keycode != KEY_Z:
		return false
	if event.pressed:
		if _press < 0.:
			var nearest: Node3D = game._select_item(game.rig.get_grab_world_position())
			if nearest == null:
				game._ping()
			else:
				_press = 0.
				_item = nearest.item_id
				_sender = NetworkManager.local_role
	elif _press >= 0.:
		if _sender == NetworkManager.local_role:
			submit(_item,maxi(_picked,0))
		_cancel()
	return true


func submit(id: String, opinion: int) -> void:
	var role := NetworkManager.local_role
	if NetworkManager.is_host_or_solo():
		_accept(role,id,opinion)
	else:
		_request.rpc_id(1,game.match_seed,role,id,opinion)


@rpc("any_peer","call_remote","reliable")
func _request(round_id: int,role: int,id: String,opinion: int) -> void:
	if game._in_round(round_id) and NetworkManager.remote_owns_role(role):
		_accept(role,id,opinion)


func _accept(role: int,id: String,opinion: int) -> void:
	if not NetworkManager.is_host_or_solo() or not game.playing or game.match_ended or game.reviewing:
		return
	if opinion < 0 or opinion > 3 or role < 0 or role > 2 or not _cache.has(id):
		return
	if role == 1 and game.rig.arms_tucked:
		return
	var now := Time.get_ticks_msec()
	if now-int(_last.get(role,-1000)) < REPEAT*1000.:
		return
	var focus: Node3D = game._select_item(game.rig.get_grab_world_position())
	if focus == null or focus.item_id != id:
		return
	_last[role] = now
	_receive(game.match_seed,role,id,opinion)
	if not NetworkManager.is_solo:
		_receive.rpc(game.match_seed,role,id,opinion)


@rpc("authority","call_remote","reliable")
func _receive(round_id: int,role: int,id: String,opinion: int) -> void:
	if not game._in_round(round_id) or not _cache.has(id):
		return
	var entry := {"id":id,"votes":[-1,-1,-1]}
	for old in notes:
		if old.id == id:
			entry = old
			notes.erase(old)
			break
	if opinion != 0 or entry.votes[role] < 0:
		entry.votes[role] = opinion
	entry["role"] = role
	notes.push_front(entry)
	if notes.size() > 3:
		notes.pop_back()
	# The sender has the pin and their updated vote in view already.
	if role != NetworkManager.local_role:
		game.hud.ping(role,"%s    %s" % [address(_cache[id]),tr(TOKENS[opinion])])
	SoundFX.foley.play("pin" if opinion==0 else "vote",role)


func tick(delta: float,focus: Node3D) -> void:
	var current := "" if focus == null else str(focus.item_id)
	if _press >= 0.:
		if current != _item or _sender != NetworkManager.local_role or game.input_blocked or game.reviewing:
			_cancel()
		else:
			_press += delta
			if _press >= HOLD and _picked < 0:
				_picked = 1
				game.rig.choosing = true
	_sample_lock = maxf(0.,_sample_lock - delta)
	if current != _focus_id or current.is_empty():
		_hold_time = 0.
	_focus_id = current
	if focus:
		var local: Vector3 = game.rig.to_local(focus.home_pos)
		var margin: float = [.33,.27,.226][game.difficulty]
		if absf(local.x) <= margin and game.rig.velocity.length() < .47:
			_hold_time += delta
		else:
			_hold_time = 0.


func is_centered(focus: Node3D) -> bool:
	return focus != null and focus.item_id == _focus_id and _hold_time >= .12


func sampled_bay(bay: int) -> bool:
	return bay >= 0 and (sampled & (1<<bay)) != 0


func can_brace(focus: Node3D) -> bool:
	return is_centered(focus) and sampled_bay(focus.bay_id) and _sample_lock <= 0.


func sample(bay: int) -> void:
	var rhythm: int = game.mart.pattern_for_bay(bay)
	if not NetworkManager.is_solo:
		for peer in NetworkManager.peer_roles:
			if peer != 1:
				_read.rpc_id(peer,game.match_seed,bay,rhythm if NetworkManager.peer_roles[peer] == 2 else -1)
	_read(game.match_seed,bay,rhythm if NetworkManager.is_solo or NetworkManager.local_role == 2 else -1)


@rpc("authority","call_remote","reliable")
func _read(round_id: int,bay: int,rhythm: int) -> void:
	if not game._in_round(round_id) or bay < 0 or bay >= 6:
		return
	sampled |= 1 << bay
	_sample_origin = bay
	_sample_lock = 1.02
	if rhythm >= 0 and rhythm <= 5:
		reads[bay] = rhythm
		await get_tree().create_timer(.15,false).timeout
		if game._in_round(round_id) and NetworkManager.local_role == 2:
			SoundFX.play_pattern(rhythm)


func markers(focus: Node3D,role: int,bay: int) -> Array:
	var result := []
	var cam := get_viewport().get_camera_3d()
	for entry in notes:
		var obj: Node3D = _cache[entry.id]
		var point := Vector2(-1,-1)
		if role != 2 and cam and obj.in_world and obj.bay_id == bay:
			var pos: Vector3 = obj.home_pos + Vector3.UP*.21
			if not cam.is_position_behind(pos):
				var p := cam.unproject_position(pos)/get_viewport().get_visible_rect().size
				var limit := Rect2(.24,.29,.52,.42) if role == 1 else Rect2(.045,.20,.91,.61)
				if limit.has_point(p):
					point = p
		var offset := Vector2.ZERO
		if role == 2:
			var local: Vector3 = game.rig.to_local(obj.home_pos)
			offset = Vector2(local.x,local.z)
		result.append({"uv":point,"tag":address(obj),"votes":entry.votes,"active":obj == focus,
			"dir":offset,"tier":obj.row_idx,"who":entry.role})
	return result


func state(focus: Node3D,role: int) -> Dictionary:
	var bay: int = game.mart.plate_at(game.rig.global_position)
	var visible: bool = not game.item_on_belt and not game.held_item_node and not game.paid
	var pattern: int = reads.get(bay,-1) if role == 2 and visible else -1
	return {"bay":bay if visible else -1,"pattern":pattern,
		"sampled":sampled_bay(bay),"listening":_sample_lock if _sample_origin == bay else 0.,
		"centered":is_centered(focus),"braced":can_brace(focus),
		"offset":game.rig.to_local(focus.home_pos).x if focus else 0.,
		"tag":address(focus) if focus else "",
		"notes":markers(focus,role,bay) if visible else [],"choice":_picked,
		"row":focus.row_idx if focus else -1,"col":focus.column_idx if focus else -1,
		"has_guide":game.paid or game.held_item_node != null or game.item_on_belt}
