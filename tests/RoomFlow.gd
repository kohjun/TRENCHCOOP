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
	_check(net.role_plan == [0,0,0] and net.role_votes.is_empty(), "clear draft on leave")
	print("PASS ", seat)
	get_tree().quit()


func _shuffle_test() -> void:
	_check(net.role_plan == [0,0,0] and net.role_votes.is_empty(), "manual selection by default")
	net.shuffle_roles()
	var initial := net.role_plan.duplicate()
	var stale := net._stack_revision
	net.confirm_roles()
	_check(net.role_votes == [1], "one vote per player")
	net.shuffle_roles()
	var shuffled := net.role_plan.duplicate()
	_check(initial != shuffled and net.role_votes.is_empty(), "reroll changes plan and clears consent")
	for id in net.peer_roles:
		_check(initial.count(id) == 1 and shuffled.count(id) == 1, "each player gets one seat")
	var mine: int = net.STACK_ORDER[shuffled.find(1)]
	net._rpc_stack_action.rpc_id(1, stale, net.StackAction.CONFIRM, mine)
	net._rpc_stack_action.rpc_id(1, net._stack_revision, net.StackAction.CONFIRM, (mine+1)%3)
	_check(net.role_votes.is_empty(), "stale and mismatched votes rejected")
	net.confirm_roles()
	net.confirm_roles()
	_check(net.role_votes == [1], "repeated approval is idempotent")
	net.confirm_roles(false)
	_check(net.role_votes.is_empty(), "approval can be withdrawn")
	_mark("assembling", str(net._stack_revision))
	await _wait("locked")
	var first: int = net.peer_names.find_key("조르곤 2")
	while not net.role_votes.has(first):
		await get_tree().process_frame
	_check(net.role_plan == shuffled and net.role_votes == [first], "guest cannot change host shuffle")
	net.confirm_roles()
	net.buckle()
	net.enter_mart()
	_check(net.role_votes.size() == 2 and net.stack_ids.is_empty() and not net.buckled and starts == 0, "two votes cannot start")
	net._rpc_preparation.rpc(net._stack_revision+1, shuffled, net.coat_style, true, net.role_votes, true)
	_check(net.stack_ids.is_empty() and not net.buckled, "reject a sealed snapshot without unanimous votes")
	_mark("last_vote")
	while net.stack_ids.is_empty():
		await get_tree().process_frame
	_check(net.stack_ids == shuffled and not net.buckled, "approved shuffle uses exact order")
	await _wait("saw_tower")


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
	await _shuffle_test()
	_mark("interrupt")
	while net.peer_roles.size() != 2:
		await get_tree().process_frame
	_check(not net.preparing and net.stack_ids.is_empty() and not net.peer_ready.values().has(true), "abandoned tower cleared")
	_check(net.role_plan == [0,0,0] and net.role_votes.is_empty(), "interruption clears shuffled agreement")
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
	net.choose_role(net.Role.HEAD)
	net.shuffle_roles()
	net.confirm_roles()
	net.buckle()
	net.enter_mart()
	_check(net.stack_ids.is_empty() and net.role_plan == [0,0,0] and not net.match_active and not net.buckled, "no choosing in room")
	net.start_multiplayer_match()
	_check(net.preparing and starts == 0 and not net.match_active, "all ready opens preparation only")
	net.shuffle_roles()
	net.confirm_roles()
	net.reset_roles()
	_check(not net.role_shuffled and net.role_plan == [0,0,0] and net.role_votes.is_empty(), "return to manual selection")
	net.choose_coat(3)
	net.choose_coat(-1)
	net.choose_coat(4)
	_check(net.coat_style == 3, "invalid coat ignored")
	var first: int = net.peer_names.find_key("조르곤 2")
	var second: int = net.peer_names.find_key("복귀")
	net.choose_role(net.Role.ARMS)
	net.choose_role(net.Role.ARMS)
	_check(net.role_plan == [0,0,0], "release a provisional role")
	_mark("manual", str(net._stack_revision))
	while net.role_plan[2] != second:
		await get_tree().process_frame
	net.choose_role(net.Role.HEAD)
	net.choose_role(-1)
	net.choose_role(3)
	net.confirm_roles()
	_check(net.role_plan == [0,0,second] and net.role_votes.is_empty(), "no stealing, invalid seats or partial votes")
	net.choose_role(net.Role.LEGS)
	var stale := net._stack_revision
	net.buckle()
	net.enter_mart()
	_check(net.stack_ids.is_empty() and not net.buckled and starts == 0, "no early buckle")
	while net.role_plan != [1,first,second]:
		await get_tree().process_frame
	net.confirm_roles()
	await _wait("tried_entry")
	while not net.buckled:
		await get_tree().process_frame
	net._rpc_stack_action.rpc_id(1, stale, net.StackAction.STEP_DOWN)
	_check(net.stack_ids == [1,first,second] and net.buckled, "manual roles independent of order, stale release rejected")
	_check(starts == 0 and net.preparing and net.coat_style == 3, "guest cannot enter or recolour")
	_mark("step_down")
	while not net.stack_ids.is_empty():
		await get_tree().process_frame
	net.enter_mart()
	_check(net.role_plan == [1,0,second] and net.role_votes.is_empty() and not net.buckled and not net.match_active, "step down clears consent and frees only own slot")
	_mark("rebuild")
	while net.role_plan != [1,second,first]:
		await get_tree().process_frame
	net.confirm_roles()
	while not net.buckled:
		await get_tree().process_frame
	_check(net.stack_ids == [1,second,first], "changed roles")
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
	await _wait("assembling")
	var revision := FileAccess.get_file_as_string(directory + "assembling").to_int()
	while not net.preparing or net._stack_revision < revision:
		await get_tree().process_frame
	_check(not net.role_plan.has(0) and net.stack_ids.is_empty(), "shuffle is only a proposal")
	var shuffled := net.role_plan.duplicate()
	if seat == "first":
		net.shuffle_roles()
		net.reset_roles()
	else:
		await _wait("last_vote")
		while net.role_votes.size() != 2:
			await get_tree().process_frame
	net.confirm_roles()
	while net.stack_ids.is_empty():
		await get_tree().process_frame
	_check(net.stack_ids == shuffled and not net.buckled, "shuffled proposal agreed")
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
	await _wait("manual")
	revision = FileAccess.get_file_as_string(directory + "manual").to_int()
	while not net.preparing or net._stack_revision < revision:
		await get_tree().process_frame
	_check(starts == 0 and net.coat_style == 3 and net.stack_ids.is_empty(), "preparation synced")
	if seat == "first":
		net.choose_coat(1)
		while net.role_plan[0] != 1:
			await get_tree().process_frame
		net.choose_role(net.Role.ARMS)
	else:
		net.choose_role(net.Role.HEAD)
	while net.role_plan.has(0):
		await get_tree().process_frame
	net.confirm_roles()
	while net.stack_ids.size() != 3:
		await get_tree().process_frame
	if seat == "first":
		net.buckle()
		_mark("arms_tried")
	else:
		await _wait("arms_tried")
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
	while not net.stack_ids.is_empty():
		await get_tree().process_frame
	if seat == "second":
		net.choose_role(net.Role.ARMS)
	else:
		while net.role_plan[2] != 0:
			await get_tree().process_frame
		net.choose_role(net.Role.HEAD)
	while net.role_plan.has(0):
		await get_tree().process_frame
	net.confirm_roles()
	if seat == "first":
		while net.stack_ids.size() != 3:
			await get_tree().process_frame
		net.buckle()
	while not net.match_active:
		await get_tree().process_frame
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
