extends Node

## Solo practice, or a three-player, host-authoritative ENet listen server.
enum Role { HEAD, ARMS, LEGS }
enum StackAction { CLIMB, STEP_DOWN, BUCKLE }

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 3
const UNASSIGNED := -1
const STACK_ORDER := [Role.LEGS, Role.ARMS, Role.HEAD]
const Style = preload("res://scripts/CoatStyle.gd")
const Lan = preload("res://scripts/LanRooms.gd")
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ROLE_NAMES := {
	Role.HEAD: "상단 · 머리 (눈 · 외형 단서 · 직원 앞 표정 고치기)",
	Role.ARMS: "중앙 · 몸통 (단추 틈 시야 · 촉감 단서 · 양팔 집기/놓기)",
	Role.LEGS: "하단 · 다리 (진동 탐색 · 높이 고정 · 계산대 번호 판독)",
}
const ROLE_SHORT := {Role.HEAD: "머리", Role.ARMS: "몸통", Role.LEGS: "다리"}

signal peers_changed
signal rooms_changed
signal status_changed(message: String)
signal game_started
signal session_interrupted
signal regrouped
signal preparation_changed

var is_solo := true
var solo_strict_controls := false
var local_role: int = Role.HEAD
var peer_roles: Dictionary = {}
var peer_names: Dictionary = {}
var peer_ready: Dictionary = {}
var match_active := false
var preparing := false
var stack_ids: Array = []
var coat_style := 0
var buckled := false
var room_code := ""
var difficulty := 0
var searching := false
var rooms: Array[Dictionary] = []

var _net: SceneMultiplayer
var _lan: Lan
var _port := DEFAULT_PORT
var _pending_name := ""
var _pending_code := ""
var _reserved: Dictionary = {}
var _join_timeout := 0.0
var _loopback := false
var _room_epoch := 0
var _stack_revision := 0
enum Entry { QUICK, REHEARSE, DEPART }
var entry := Entry.QUICK


func _ready() -> void:
	_loopback = DisplayServer.get_name() == "headless"
	if OS.has_feature("editor"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--shots") or arg in ["--profile-test","--locale-test","--field-tour"]:
				_loopback = true
	_lan = Lan.new(_loopback)
	_net = multiplayer as SceneMultiplayer
	_net.auth_callback = _on_auth
	_net.auth_timeout = 5.0
	_net.peer_authenticating.connect(_on_authenticating)
	_net.peer_authentication_failed.connect(_on_auth_failed)
	_net.peer_connected.connect(_on_peer_connected)
	_net.peer_disconnected.connect(_on_peer_disconnected)
	_net.connection_failed.connect(_on_connection_failed)
	_net.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	if _join_timeout > 0.0:
		_join_timeout -= delta
		if _join_timeout <= 0.0:
			_on_connection_failed()
	if searching:
		_poll_rooms()
	elif not is_solo and not match_active and not preparing and multiplayer.is_server():
		_lan.respond(_port, peer_names[1], peer_roles.size(), difficulty)


func local_addresses() -> PackedStringArray:
	var local := PackedStringArray()
	if not _loopback:
		for ip in IP.get_local_addresses():
			if ip.contains(":") or ip.begins_with("127.") or ip.begins_with("169.254.") or local.has(ip):
				continue
			if ip.begins_with("192.168."):
				local.insert(0, ip)
			else:
				local.append(ip)
	if local.is_empty():
		local.append("127.0.0.1")
	return local


func invite_string(address: String = "") -> String:
	if is_solo or not multiplayer.is_server() or room_code.is_empty():
		return ""
	if address.is_empty():
		address = local_addresses()[0]
	return "TC1|%s|%d|%s" % [address, _port, room_code]


func search_rooms(port: int = DEFAULT_PORT) -> Error:
	return _search(port, "", "")


func _search(port: int, code: String, nickname: String) -> Error:
	if not is_solo or match_active:
		return ERR_BUSY
	if port < 1 or port > 65534:
		return ERR_INVALID_PARAMETER
	stop_search()
	rooms.clear()
	var err := _lan.search(code, port + 1)
	if err != OK:
		status_changed.emit("주변 방을 찾을 수 없습니다. 초대 문구로 참가하세요.")
		return err
	searching = true
	_pending_code = code
	_pending_name = nickname
	status_changed.emit("같은 네트워크에서 방을 찾는 중…")
	rooms_changed.emit()
	return OK


func stop_search() -> void:
	if searching:
		_lan.close()
		searching = false
		_pending_code = ""


func _poll_rooms() -> void:
	var changed := false
	for entry in _lan.find_rooms():
		if not _pending_code.is_empty():
			join_game(entry.address, entry.port, _pending_name, _pending_code)
			return
		var existing := rooms.find_custom(func(r): return r.address == entry.address)
		if existing < 0:
			if rooms.size() < 24:
				rooms.append(entry)
				changed = true
		elif rooms[existing] != entry:
			rooms[existing] = entry
			changed = true
	if _lan.expired():
		var by_code := not _pending_code.is_empty()
		stop_search()
		if by_code:
			status_changed.emit("코드에 맞는 방이 없어요. 초대 문구 전체로 참가하세요.")
		elif rooms.is_empty():
			status_changed.emit("주변에 열린 방이 없어요. 초대 문구로도 참가할 수 있어요.")
		else:
			status_changed.emit(tr("주변 방 %d개를 찾았어요.") % rooms.size())
		changed = true
	if changed:
		rooms_changed.emit()


func start_solo(start_role: int = Role.HEAD, training := false) -> void:
	leave_session()
	entry = Entry.REHEARSE if training else Entry.QUICK
	local_role = clampi(start_role, 0, 2)
	peer_roles = {1: local_role}
	peer_names = {1: "솔로 외계인"}
	match_active = true
	game_started.emit()


func host_game(port: int = DEFAULT_PORT, player_name: String = "방장", level: int = 0) -> Error:
	if port < 1 or port > 65534:
		return ERR_INVALID_PARAMETER
	leave_session()
	var peer := ENetMultiplayerPeer.new()
	if _loopback:
		peer.set_bind_ip("127.0.0.1")
	# Two participant slots, plus pending connections so full rooms can explain rejection.
	var err := peer.create_server(port, MAX_PLAYERS + 1)
	if err != OK:
		status_changed.emit(tr("방을 열 수 없습니다. UDP %d 포트를 확인하세요.") % port)
		return err
	_net.multiplayer_peer = peer
	is_solo = false
	solo_strict_controls = true
	difficulty = clampi(level, 0, 3)
	_port = port
	for byte in Crypto.new().generate_random_bytes(6):
		room_code += CODE_ALPHABET[byte % CODE_ALPHABET.length()]
	coat_style = Style.selected()
	local_role = UNASSIGNED
	peer_roles = {1: UNASSIGNED}
	peer_names = {1: _clean_name(player_name)}
	peer_ready = {1: false}
	if _lan.listen(port, room_code) != OK:
		status_changed.emit("주변 방 검색을 사용할 수 없어요. 초대 문구를 보내세요.")
	else:
		status_changed.emit("친구 두 명에게 초대 문구를 보내세요.")
	peers_changed.emit()
	return OK


func _valid_code(code: String) -> bool:
	if code.length() != 6:
		return false
	for c in code:
		if not "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".contains(c):
			return false
	return true


func join_game(address: String = "", port: int = DEFAULT_PORT, player_name: String = "외계인", code: String = "") -> Error:
	address = address.strip_edges()
	code = code.strip_edges().to_upper()
	if address.contains("|"):
		var parts := address.split("|")
		if parts.size() != 4 or parts[0] != "TC1" or not parts[2].is_valid_int():
			status_changed.emit("초대 문구 전체를 다시 붙여넣으세요.")
			return ERR_INVALID_PARAMETER
		address = parts[1]
		port = parts[2].to_int()
		code = parts[3].to_upper()
	elif _valid_code(address.to_upper()):
		return _search(port, address.to_upper(), player_name)
	elif address.is_empty() and _valid_code(code):
		return _search(port, code, player_name)
	elif address.count(":") == 1:
		var raw_port := address.get_slice(":", 1)
		port = raw_port.to_int() if raw_port.is_valid_int() else 0
		address = address.get_slice(":", 0)
	if address.to_lower() == "localhost":
		address = "127.0.0.1"
	if not address.is_valid_ip_address() or port < 1 or port > 65534 or (_loopback and address != "127.0.0.1"):
		status_changed.emit("초대 문구나 방장의 IP 주소와 코드를 입력하세요.")
		return ERR_INVALID_PARAMETER
	if not _valid_code(code):
		status_changed.emit("방장이 알려준 여섯 자리 코드를 입력하세요.")
		return ERR_INVALID_PARAMETER
	leave_session()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		status_changed.emit("연결할 수 없습니다. 주소를 확인하세요.")
		return err
	_net.multiplayer_peer = peer
	is_solo = false
	solo_strict_controls = true
	_pending_name = _clean_name(player_name)
	_pending_code = code
	_join_timeout = 8.0
	status_changed.emit("방장에게 연결 중…")
	peers_changed.emit()
	return OK


func leave_session() -> void:
	var had_stack := preparing or not stack_ids.is_empty()
	match_active = false
	preparing = false
	stack_ids.clear()
	buckled = false
	coat_style = 0
	_room_epoch = 0
	_stack_revision = 0
	entry = Entry.QUICK
	_join_timeout = 0.0
	stop_search()
	_lan.close()
	rooms.clear()
	_reserved.clear()
	room_code = ""
	_pending_name = ""
	_pending_code = ""
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		if peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			for id in multiplayer.get_peers():
				if not multiplayer.is_server() and id != 1:
					continue
				var remote: ENetPacketPeer = peer.get_peer(id)
				if remote != null:
					remote.peer_disconnect_now()
		multiplayer.multiplayer_peer = null
		peer.close()
	peer_roles.clear()
	peer_names.clear()
	peer_ready.clear()
	is_solo = true
	local_role = Role.HEAD
	solo_strict_controls = false
	if had_stack:
		preparation_changed.emit()
	peers_changed.emit()


func is_host_or_solo() -> bool:
	return is_solo or (multiplayer.multiplayer_peer != null and multiplayer.is_server())


func can_control_role(role: int) -> bool:
	if is_solo:
		return local_role == role or (not solo_strict_controls and role == Role.LEGS)
	return match_active and peer_roles.get(multiplayer.get_unique_id(), -1) == role


func can_view_role(role: int) -> bool:
	return role >= Role.HEAD and role <= Role.LEGS and (is_solo or can_control_role(role))


func remote_owns_role(role: int) -> bool:
	if is_solo or not match_active or not multiplayer.is_server() or role not in STACK_ORDER:
		return false
	var sender := multiplayer.get_remote_sender_id()
	return sender > 1 and peer_roles.get(sender, UNASSIGNED) == role


func is_viewing_role(role: int) -> bool:
	return local_role == role


func _clean_name(pname: String) -> String:
	var trimmed := pname.replace("|", " ").strip_escapes().strip_edges().left(12)
	return trimmed if not trimmed.is_empty() else tr("외계인")


func _guest_name(pname: String) -> String:
	# Distinguish teammates in chat even when everyone kept the default name.
	var base := _clean_name(pname)
	var taken := peer_names.values() + _reserved.values()
	var result := base
	var next := 2
	while taken.has(result):
		result = base.left(10) + " " + str(next)
		next += 1
	return result


# Complete Godot's pre-connection handshake before exposing any roster or gameplay RPC.
func _on_authenticating(id: int) -> void:
	if not multiplayer.is_server() and id == 1:
		_net.send_auth(id, ("TC1|%s|%s" % [_pending_code, _pending_name]).to_utf8_buffer())


func _on_auth(id: int, data: PackedByteArray) -> void:
	if data.size() > 96:
		return
	var message := data.get_string_from_utf8()
	if multiplayer.is_server():
		if _reserved.has(id):
			return
		var fields := message.split("|")
		var reply := "ok"
		if fields.size() != 3 or fields[0] != "TC1" or fields[1] != room_code:
			reply = "code"
		elif match_active or preparing:
			reply = "playing"
		elif peer_roles.size() + _reserved.size() >= MAX_PLAYERS:
			reply = "full"
		_net.send_auth(id, reply.to_utf8_buffer())
		if reply == "ok":
			_reserved[id] = _guest_name(fields[2])
			_net.complete_auth(id)
	elif id == 1:
		if message == "ok":
			room_code = _pending_code
			_net.complete_auth(id)
		else:
			var errors := {"code": "방 코드가 맞지 않아요.", "playing": "이미 작전을 시작한 방이에요.", "full": "이미 세 명이 모인 방이에요."}
			_fail_join.call_deferred(str(errors.get(message, "올바른 초대인지 확인하세요.")), multiplayer.multiplayer_peer)


func _fail_join(reason: String, peer: MultiplayerPeer) -> void:
	if not is_solo and multiplayer.multiplayer_peer == peer and not match_active:
		leave_session()
		status_changed.emit(reason)


func _on_auth_failed(id: int) -> void:
	_reserved.erase(id)
	if id == 1 and not is_solo and not multiplayer.is_server():
		_fail_join.call_deferred("입장 확인 시간이 초과됐어요.", multiplayer.multiplayer_peer)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server() or not _reserved.has(id):
		return
	peer_names[id] = _reserved[id]
	_reserved.erase(id)
	peer_roles[id] = UNASSIGNED
	_reset_ready()
	_sync()
	status_changed.emit(tr("%s 입장 · %d/3명") % [peer_names[id], peer_roles.size()])


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and peer_roles.has(id):
		peer_roles.erase(id)
		peer_names.erase(id)
		if match_active:
			_interrupt_session("동료가 퇴장하여 작전을 종료했습니다.")
			return
		_reset_ready()
		_sync()
		status_changed.emit("동료가 나갔어요. 빈자리에 다시 초대하세요.")


func _on_connection_failed() -> void:
	if not is_solo:
		leave_session()
		status_changed.emit("연결 시간이 초과됐어요. 같은 네트워크와 초대 문구를 확인하세요.")


func _on_server_disconnected() -> void:
	_interrupt_session("방장과의 연결이 끊어졌습니다.")


func _interrupt_session(reason: String) -> void:
	if match_active or preparing:
		session_interrupted.emit()
	else:
		leave_session()
	status_changed.emit(reason)


func _reset_ready() -> void:
	_room_epoch += 1
	peer_ready.clear()
	for id in peer_roles:
		peer_ready[id] = false


func set_difficulty(level: int) -> void:
	if is_solo or not multiplayer.is_server() or match_active or preparing or difficulty == level:
		return
	difficulty = clampi(level, 0, 3)
	_reset_ready()
	_sync()


func request_role(role: int) -> void:
	if is_solo:
		local_role = clampi(role, 0, 2)
		peers_changed.emit()


func set_ready(value: bool) -> void:
	if not is_solo and not match_active and not preparing and not peer_roles.is_empty():
		_rpc_ready.rpc_id(1, value, _room_epoch)


@rpc("any_peer", "call_local", "reliable")
func _rpc_ready(value: bool, epoch: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_solo or not multiplayer.is_server() or match_active or preparing or not peer_roles.has(sender):
		return
	if epoch != _room_epoch or peer_ready.get(sender) == value:
		return
	peer_ready[sender] = value
	_sync()


func _sync() -> void:
	_rpc_sync_roster.rpc(peer_roles, peer_names, peer_ready, difficulty, _room_epoch)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_roster(roles: Dictionary, names: Dictionary, readiness: Dictionary, level: int, epoch: int) -> void:
	if is_solo or multiplayer.get_remote_sender_id() != 1 or match_active or epoch < _room_epoch:
		return
	if preparing and not multiplayer.is_server() and epoch == _room_epoch:
		return
	var leaving_stack := preparing
	preparing = false
	entry = Entry.QUICK
	stack_ids.clear()
	buckled = false
	_room_epoch = epoch
	peer_roles = roles.duplicate()
	peer_names = names.duplicate()
	peer_ready = readiness.duplicate()
	difficulty = level
	var my_id := multiplayer.get_unique_id()
	if peer_roles.has(my_id):
		_join_timeout = 0.0
		local_role = peer_roles[my_id]
	if leaving_stack:
		if multiplayer.is_server():
			_lan.listen(_port, room_code)
		preparation_changed.emit()
		regrouped.emit()
	peers_changed.emit()


func can_start_match() -> bool:
	if is_solo or match_active or preparing or peer_roles.size() != MAX_PLAYERS:
		return false
	for id in peer_roles:
		if not peer_ready.get(id, false):
			return false
	return true


func start_multiplayer_match() -> void:
	if is_solo or match_active or preparing or not multiplayer.is_server():
		return
	if not can_start_match():
		status_changed.emit("세 명이 모두 준비하면 코트를 입을 수 있어요.")
		return
	_lan.close()
	_begin_preparation()


func _begin_preparation() -> void:
	_rpc_preparation.rpc(_stack_revision + 1, [], coat_style, false)


func climb() -> void:
	if preparing and not stack_ids.has(multiplayer.get_unique_id()):
		_rpc_stack_action.rpc_id(1, _stack_revision, StackAction.CLIMB)


func step_down() -> void:
	if preparing and stack_ids.has(multiplayer.get_unique_id()):
		_rpc_stack_action.rpc_id(1, _stack_revision, StackAction.STEP_DOWN)


func buckle() -> void:
	if preparing and stack_ids.size() == MAX_PLAYERS and stack_ids.back() == multiplayer.get_unique_id():
		_rpc_stack_action.rpc_id(1, _stack_revision, StackAction.BUCKLE)


# The sender can only move themselves. Require the exact stack they saw so two
# simultaneous climbers never silently claim different roles with one click.
@rpc("any_peer", "call_local", "reliable")
func _rpc_stack_action(revision: int, action: int) -> void:
	if not preparing or not multiplayer.is_server() or revision != _stack_revision:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_roles.has(sender) or peer_roles.size() != MAX_PLAYERS:
		return
	var ids := stack_ids.duplicate()
	var slot := ids.find(sender)
	match action:
		StackAction.CLIMB:
			if slot >= 0 or ids.size() >= MAX_PLAYERS:
				return
			ids.append(sender)
		StackAction.STEP_DOWN:
			if slot < 0:
				return
			ids.resize(slot)
		StackAction.BUCKLE:
			if buckled or ids.size() != MAX_PLAYERS or slot != MAX_PLAYERS - 1:
				return
		_:
			return
	_rpc_preparation.rpc(_stack_revision + 1, ids, coat_style, action == StackAction.BUCKLE)


func choose_coat(index: int) -> void:
	if not preparing or not multiplayer.is_server() or index == coat_style:
		return
	if index >= 0 and index < Style.NAMES.size():
		# Recolouring does not change the position another player can claim.
		_rpc_preparation.rpc(_stack_revision, stack_ids, index, buckled)


@rpc("authority", "call_local", "reliable")
func _rpc_preparation(revision: int, ids: Array, style: int, sealed: bool) -> void:
	if is_solo or multiplayer.get_remote_sender_id() != 1 or revision < _stack_revision:
		return
	if style < 0 or style >= Style.NAMES.size() or ids.size() > MAX_PLAYERS:
		return
	if sealed and ids.size() != MAX_PLAYERS:
		return
	for id in ids:
		if not peer_roles.has(id) or ids.count(id) != 1:
			return
	if not preparing:
		if revision == _stack_revision or not ids.is_empty() or peer_roles.size() != MAX_PLAYERS:
			return
		if not match_active and not can_start_match():
			return
		match_active = false
		preparing = true
		entry = Entry.QUICK
		local_role = UNASSIGNED
		for id in peer_roles:
			peer_roles[id] = UNASSIGNED
	elif revision == _stack_revision and (ids != stack_ids or sealed != buckled):
		return
	_stack_revision = revision
	stack_ids = ids.duplicate()
	coat_style = style
	buckled = sealed
	preparation_changed.emit()


func enter_mart(route: Entry = Entry.QUICK) -> void:
	if preparing and multiplayer.is_server() and buckled and stack_ids.size() == MAX_PLAYERS:
		if route == Entry.DEPART and not GameProfile.setting("training_done",false):
			return
		_rpc_start_match.rpc(_stack_revision,route)


@rpc("authority", "call_local", "reliable")
func _rpc_start_match(revision: int, route: Entry) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not preparing or not buckled or revision != _stack_revision:
		return
	for slot in STACK_ORDER.size():
		peer_roles[stack_ids[slot]] = STACK_ORDER[slot]
	local_role = peer_roles[multiplayer.get_unique_id()]
	preparing = false
	entry = route
	match_active = true
	preparation_changed.emit()
	game_started.emit()


func regroup() -> void:
	if is_solo or not multiplayer.is_server():
		return
	if preparing:
		_reset_ready()
		_sync()
	elif match_active and peer_roles.size() == MAX_PLAYERS:
		_begin_preparation()
