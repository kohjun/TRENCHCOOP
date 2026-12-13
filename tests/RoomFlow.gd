extends Node

## Four independent headless processes. Only the test driver uses marker files.
## Readiness, names, LAN discovery, the tower and admission use real sockets.
@onready var net := NetworkManager
var directory: String
var port: int
var status := ""
var seat := ""
var starts := 0


func _ready() -> void:
	if not OS.has_feature("editor") or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	seat = args[0]
	port = args[1].to_int()
	directory = "res://.shots/" + args[2] + "/"
	net.status_changed.connect(func(s: String): status = s)
	net.game_started.connect(func(): starts += 1)
	net.session_interrupted.connect(net.leave_session)
	get_tree().create_timer(35).timeout.connect(func(): _check(false, "timeout " + status))
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		push_error("FAIL %s %s, %s" % [seat, note, status])
		get_tree().quit(1)


func _mark(key: String, data: String = "ok") -> void:
	var f := FileAccess.open(directory + key, FileAccess.WRITE)
	f.store_string(data)
	f.close()
	print(seat, " ", key)


func _wait(key: String) -> void:
	while not FileAccess.file_exists(directory + key) or FileAccess.get_file_as_string(directory + key).is_empty():
		await get_tree().process_frame


func _run() -> void:
	if seat == "host":
		await _host()
	else:
		await _wait("invite")
		var invite := FileAccess.get_file_as_string(directory + "invite")
		var code := invite.get_slice("|", 3)
		_check(invite.begins_with("TC1|127.0.0.1|") and code.length() == 6, "invite format")
		if seat == "probe":
			await _probe(invite, code)
		else:
			await _guest(invite, code)
	_check(net.is_solo and net.peer_roles.is_empty() and net.peer_ready.is_empty(), "cleanup")
	_check(not net.preparing and net.stack_ids.is_empty() and not net.buckled, "clear preparation")
	print("PASS ", seat)
	get_tree().quit()


func _host() -> void:
	_check(net.host_game(port, "조르곤", 1) == OK, "create")
	_mark("invite", net.invite_string())
	await _wait("first")
	_check(net.peer_names.values().has("조르곤 2"), "duplicate nickname")
	net.set_ready(true)
	net.start_multiplayer_match()
	_check(not net.match_active and not net.preparing and net.peer_roles.size() == 2, "missing third")
	_mark("second")
	while net.peer_roles.size() < 3:
		await get_tree().process_frame
	_check(not net.peer_ready.values().has(true), "new roster resets ready")
	net.start_multiplayer_match()
	_check(not net.match_active and not net.preparing, "not ready")
	_check(net.peer_roles.values().count(-1) == 3, "no roles before assembly")
	_mark("full")
	await _wait("rejected")
	_mark("depart")
	while net.peer_roles.size() != 2:
		await get_tree().process_frame
	_check(not net.peer_names.values().has("두번째"), "released slot")
	_mark("rejoin")
	while net.peer_roles.size() != 3:
		await get_tree().process_frame
	_check(net.peer_names.values().has("복귀"), "new name synchronized")
	net.set_difficulty(2)
	net.set_ready(true)
	while not net.can_start_match():
		await get_tree().process_frame
	var original := net.room_code
	net.start_multiplayer_match()
	net.climb()
	_mark("assembling")
	await _wait("locked")
	await _wait("saw_tower")
	_mark("interrupt")
	while net.peer_roles.size() != 2:
		await get_tree().process_frame
	_check(not net.preparing and net.stack_ids.is_empty() and not net.peer_ready.values().has(true), "abandoned tower cleared")
	_check(net.room_code == original and starts == 0, "room preserved on interruption")
	_mark("reopen")
	while net.peer_roles.size() != 3:
		await get_tree().process_frame
	net.set_ready(true)
	while not net.can_start_match():
		await get_tree().process_frame
	net.set_difficulty(0)
	_check(not net.peer_ready.values().has(true), "difficulty invalidates ready")
	net.set_ready(true)
	while not net.can_start_match():
		await get_tree().process_frame
	net.climb()
	net.buckle()
	net.enter_mart()
	_check(net.stack_ids.is_empty() and not net.match_active and not net.buckled, "no climbing in room")
	net.start_multiplayer_match()
	_check(net.preparing and starts == 0 and not net.match_active, "all ready opens preparation only")
	net.choose_coat(3)
	net.choose_coat(-1)
	net.choose_coat(4)
	_check(net.coat_style == 3, "invalid coat ignored")
	var stale := net._stack_revision
	net.climb()
	net.climb()
	net._rpc_stack_action.rpc_id(1, stale, net.StackAction.STEP_DOWN)
	net.buckle()
	net.enter_mart()
	_check(net.stack_ids == [1] and not net.buckled and starts == 0, "one slot each, no early buckle")
	_mark("assembled_base")
	await _wait("tried_entry")
	while not net.buckled:
		await get_tree().process_frame
	_check(net.stack_ids == [1, net.peer_names.find_key("조르곤 2"), net.peer_names.find_key("복귀")], "order of arrival")
	_check(starts == 0 and net.preparing and net.coat_style == 3, "guest cannot enter or recolour")
	_mark("step_down")
	while net.stack_ids.size() != 1:
		await get_tree().process_frame
	net.enter_mart()
	_check(net.stack_ids == [1] and not net.buckled and not net.match_active, "remove middle and top, undo buckle")
	_mark("rebuild")
	while not net.buckled:
		await get_tree().process_frame
	_check(net.stack_ids == [1, net.peer_names.find_key("복귀"), net.peer_names.find_key("조르곤 2")], "changed roles")
	net.enter_mart()
	_check(starts == 1 and net.match_active and not net.preparing and net.local_role == net.Role.LEGS, "host entry")
	_mark("started")
	await _wait("late")
	net.leave_session()
	_mark("closed")


func _guest(invite: String, code: String) -> void:
	if seat == "first":
		_check(net.search_rooms(port) == OK, "discover")
		while net.searching and net.rooms.is_empty():
			await get_tree().process_frame
		_check(net.rooms.size() == 1 and net.rooms[0].name == "조르곤" and not net.rooms[0].has("code"), "private listing")
		_check(net.join_game(code.to_lower(), port, "조르곤") == OK, "code search")
		while net.peer_roles.size() < 2:
			await get_tree().process_frame
		net.set_ready(true)
		while not net.peer_ready.get(multiplayer.get_unique_id(), false):
			await get_tree().process_frame
		_mark("first")
	else:
		await _wait("second")
		_check(net.join_game(invite, 7777, "두번째") == OK, "invite")
		await _wait("depart")
		_check(net.peer_roles.size() == 3 and net.difficulty == 1, "joined")
		net.leave_session()
		await _wait("rejoin")
		_check(net.join_game("127.0.0.1:%d" % port, 7777, "복귀", code) == OK, "direct rejoin")
	while net.difficulty != 2 or net.peer_roles.size() != 3:
		await get_tree().process_frame
	net.set_ready(true)
	while not net.preparing or net.stack_ids.is_empty():
		await get_tree().process_frame
	if seat == "first":
		_mark("saw_tower")
	await _wait("interrupt")
	if seat == "second":
		net.leave_session()
		await _wait("reopen")
		_check(net.join_game(invite, port, "복귀") == OK, "rejoin interrupted preparation")
	else:
		while net.preparing:
			await get_tree().process_frame
		_check(not net.is_solo and net.room_code == code and net.stack_ids.is_empty(), "stay connected to same room")
	while net.peer_roles.size() != 3:
		await get_tree().process_frame
	net.set_ready(true)
	while net.difficulty != 0:
		await get_tree().process_frame
	net.set_ready(true)
	await _wait("assembled_base")
	while net.stack_ids.size() != 1:
		await get_tree().process_frame
	_check(net.preparing and starts == 0 and net.coat_style == 3, "preparation synced")
	if seat == "first":
		net.choose_coat(1)
		net.climb()
		net.climb()
		net.buckle()
	else:
		while net.stack_ids.size() != 2:
			await get_tree().process_frame
		net.climb()
	while net.stack_ids.size() != 3:
		await get_tree().process_frame
	if seat == "second":
		_check(not net.buckled, "arms cannot fasten coat")
		net.buckle()
		while not net.buckled:
			await get_tree().process_frame
		net.enter_mart()
		_mark("tried_entry")
	await _wait("step_down")
	if seat == "first":
		net.step_down()
	await _wait("rebuild")
	if seat == "second":
		while net.stack_ids.size() != 1 or net.buckled:
			await get_tree().process_frame
		net.climb()
	else:
		while net.stack_ids.size() != 2:
			await get_tree().process_frame
		net.climb()
		while net.stack_ids.size() != 3:
			await get_tree().process_frame
		net.buckle()
	await net.game_started
	_check(starts == 1 and net.room_code == code and net.match_active and not net.preparing, "authority start")
	_check(net.local_role == (net.Role.HEAD if seat == "first" else net.Role.ARMS), "role after rebuild")
	while net.match_active:
		await get_tree().process_frame


func _rejected(invite: String, reason: String) -> void:
	_check(net.join_game(invite) == OK, "connect for " + reason)
	while not net.is_solo:
		_check(net.peer_roles.is_empty(), "rejected guest saw roster")
		await get_tree().process_frame
	_check(status.contains(reason), "expected " + reason)


func _probe(invite: String, code: String) -> void:
	_check(net.join_game("127.0.0.1", port) == ERR_INVALID_PARAMETER, "missing code")
	_check(net.join_game("TC1|127.0.0.1|x|ABC234") == ERR_INVALID_PARAMETER, "invalid port")
	var wrong := "AAAAAA" if code != "AAAAAA" else "BBBBBB"
	await _rejected(invite.left(-6) + wrong, "코드")
	await _wait("full")
	await _rejected(invite, "세 명")
	_mark("rejected")
	await _wait("assembling")
	await _rejected(invite, "시작")
	_mark("locked")
	await _wait("started")
	await _rejected(invite, "시작")
	_mark("late")
	await _wait("closed")
	await _rejected(invite, "시간")
