extends Node

## Multi-process OnlineRelayPeer integration test.
## Exercises 6-char room code creation, joining, SceneMultiplayer auth,
## alien style sync, readiness, Dressing Room role selection, match start,
## and clean disconnect over MQTT-over-WebSockets (local or live public relay).
@onready var net := NetworkManager
var seat := ""
var directory := ""
var expected_players := 3
var status := ""
var starts := 0
var disconnected := false


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("Usage: -- <host|guest1|guest2> <marker_dir> [expected_players]")
		get_tree().quit(1)
		return
	seat = args[0]
	directory = args[1]
	if not directory.ends_with("/") and not directory.ends_with("\\"):
		directory += "/"
	if args.size() >= 3:
		expected_players = maxi(2, args[2].to_int())
	net.status_changed.connect(func(s: String): status = s)
	net.game_started.connect(func(): starts += 1)
	net.session_interrupted.connect(func():
		disconnected = true
		net.leave_session()
	)
	get_tree().create_timer(35.0).timeout.connect(func(): _check(false, "timeout status=" + status))
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		push_error("FAIL %s %s (status=%s)" % [seat, note, status])
		get_tree().quit(1)


func _mark(key: String, data: String = "ok") -> void:
	var f := FileAccess.open(directory + key, FileAccess.WRITE)
	if f == null:
		_check(false, "cannot write marker " + key)
		return
	f.store_string(data)
	f.close()
	print("RELAY ", seat, " ", key)


func _wait(key: String) -> String:
	while not FileAccess.file_exists(directory + key) or FileAccess.get_file_as_string(directory + key).is_empty():
		await get_tree().process_frame
	return FileAccess.get_file_as_string(directory + key).strip_edges()


func _run() -> void:
	if seat == "host":
		await _run_host()
	else:
		await _run_guest()
	_check(net.is_solo and not net.via_relay and net.peer_roles.is_empty(), "clean teardown")
	print("PASS RELAY ", seat)
	get_tree().quit(0)


func _run_host() -> void:
	_check(net.host_game(NetworkManager.DEFAULT_PORT, "누리방장", 0, false, true) == OK, "host relay")
	_check(net.via_relay and net.room_code.length() == 6, "relay room code")
	_check(net.invite_string() == net.room_code, "relay invite is 6-char code")
	while not net.relay_ready:
		_check(net.relay_error.is_empty(), "relay host error=" + net.relay_error)
		await get_tree().process_frame
	print("RELAY host connected endpoint=", net._relay_peer.current_endpoint, " code=", net.room_code)
	_mark("code", net.room_code)

	while net.peer_roles.size() < expected_players:
		await get_tree().process_frame
	_check(net.peer_names.values().has("모아손님"), "guest1 joined")
	if expected_players >= 3:
		_check(net.peer_names.values().has("두리손님"), "guest2 joined")

	# Wait for guest1 custom alien sync (skin=4, eye=5).
	var g1_id: int = net.peer_names.find_key("모아손님")
	while net.peer_alien(g1_id) != Vector2i(4, 5):
		await get_tree().process_frame
	_mark("roster_ready")

	net.set_ready(true)
	print("RELAY host waiting can_start_match ready=", net.peer_ready, " roles=", net.peer_roles)
	while not net.can_start_match():
		await get_tree().process_frame
	print("RELAY host starting prep")
	net.start_multiplayer_match()
	_check(net.preparing and not net.match_active, "entered preparation")

	net.choose_role(NetworkManager.Role.HEAD)
	print("RELAY host waiting role_plan=", net.role_plan)
	while net.role_plan.count(0) > 0:
		await get_tree().process_frame
	print("RELAY host confirming role_plan=", net.role_plan)
	net.confirm_roles()
	while net.stack_ids.is_empty():
		await get_tree().process_frame
	print("RELAY host buckling stack_ids=", net.stack_ids)
	net.buckle()
	while not net.buckled:
		await get_tree().process_frame
	net.enter_mart()
	_check(net.match_active and starts == 1, "host match started")
	_mark("started")
	await _wait("guests_started")
	net.leave_session()


func _run_guest() -> void:
	var code := await _wait("code")
	var nick := "모아손님" if seat == "guest1" else "두리손님"
	var err: Error
	if not NetworkManager.RelayPeer.configured_relays().is_empty():
		err = net.join_game(code, NetworkManager.DEFAULT_PORT, nick)
	else:
		err = net.join_relay(code, nick)
	_check(err == OK, "join by 6-char code")
	while net.peer_roles.size() < 2 or not net.peer_roles.has(multiplayer.get_unique_id()):
		_check(not net.is_solo, "unexpected drop while joining")
		await get_tree().process_frame
	print("RELAY ", seat, " admitted id=", multiplayer.get_unique_id(), " names=", net.peer_names)
	if seat == "guest1":
		net.set_my_alien(4, 5)
	await _wait("roster_ready")
	var g1_id: int = net.peer_names.find_key("모아손님")
	while net.peer_alien(g1_id) != Vector2i(4, 5):
		await get_tree().process_frame
	print("RELAY ", seat, " alien_synced sending ready")
	net.set_ready(true)
	while not net.preparing:
		await get_tree().process_frame
	var desired_role: int = NetworkManager.Role.LEGS if (expected_players == 2 or seat == "guest1") else NetworkManager.Role.ARMS
	print("RELAY ", seat, " picking role=", desired_role, " rev=", net._stack_revision, " plan=", net.role_plan)
	net.choose_role(desired_role)
	while net.role_plan.count(0) > 0:
		await get_tree().process_frame
	print("RELAY ", seat, " confirming plan=", net.role_plan, " rev=", net._stack_revision)
	net.confirm_roles()
	while starts == 0:
		await get_tree().process_frame
	_check(net.match_active and net.local_role == desired_role, "guest match started with assigned role")
	if seat == "guest1" and expected_players == 2:
		_mark("guests_started")
	elif seat == "guest1":
		_mark("g1_started")
	else:
		await _wait("g1_started")
		_mark("guests_started")
	while not disconnected and not net.is_solo:
		await get_tree().process_frame
	_check(disconnected or net.is_solo, "host disconnect propagated")
