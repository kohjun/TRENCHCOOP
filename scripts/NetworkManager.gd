extends Node

## Solo practice, or a three-player, host-authoritative ENet listen server.
enum Role { HEAD, ARMS, LEGS }
enum StackAction { CONFIRM, WITHDRAW, STEP_DOWN, BUCKLE }

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 3
const UNASSIGNED := -1
const STACK_ORDER := [Role.LEGS, Role.ARMS, Role.HEAD]
const EMPTY_PLAN := [0,0,0]
const DUO_EMPTY_PLAN := [0,-1,0]
const Style = preload("res://scripts/CoatStyle.gd")
const Alien = preload("res://scripts/AlienStyle.gd")
const Lan = preload("res://scripts/LanRooms.gd")
const Internet = preload("res://scripts/InternetInvite.gd")
const SteamBridge = preload("res://scripts/SteamRooms.gd")
const RelayPeer = preload("res://scripts/OnlineRelayPeer.gd")
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ROLE_NAMES := {
	Role.HEAD: "상단 · 머리 (눈 · 외형 단서 · 직원 앞 표정 고치기)",
	Role.ARMS: "중앙 · 몸통 (잠긴 코트 안에서 손을 뻗어 상품 찾기 · 촉감 감별)",
	Role.LEGS: "하단 · 다리 (진동으로 길 찾기 · 상품 소리 감별 · 벨트 고정)",
}
const DUO_ROLE_NAMES := {
	Role.HEAD: "상체 · 머리+팔 (시야 · 포장 검사 · 표정 · 집기 · 온도 · 방어막)",
	Role.LEGS: "하체 · 다리+팔 (이동 · 높이 · 소나 · 소리 · 무게 · 질감 · 제동)",
}
const ROLE_SHORT := {Role.HEAD: "머리", Role.ARMS: "몸통", Role.LEGS: "다리"}
const DUO_ROLE_SHORT := {Role.HEAD: "상체", Role.LEGS: "하체"}

signal peers_changed
signal rooms_changed
signal status_changed(message: String)
signal game_started
signal session_interrupted
signal regrouped
signal preparation_changed
signal invitation_changed
signal steam_requested(lobby: int)

var is_solo := true
var duo_mode := false
var bot_test := false
var solo_strict_controls := false
var local_role: int = Role.HEAD
var peer_roles: Dictionary = {}
var peer_names: Dictionary = {}
var peer_ready: Dictionary = {}
var peer_aliens: Dictionary = {}
var match_active := false
var preparing := false
# Proposals use the same bottom-to-top order as the physical tower. A zero
# means vacant, and -1 marks the unused middle slot in 2-player Duo mode.
var role_plan: Array = EMPTY_PLAN.duplicate()
var role_votes: Array = []
var role_shuffled := false
var _pick_floor := 0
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
var _lan_race := false
var _lan_race_name := ""
var _lan_race_code := ""
var _reserved: Dictionary = {}
var _join_timeout := 0.0
var _loopback := false
var _room_epoch := 0
var _stack_revision := 0
var internet := Internet.new()
var steam := SteamBridge.new()
var via_steam := false
var via_relay := false
var relay_ready := false
var relay_error := ""
var _relay_peer: RelayPeer
var retry_invite := ""
var _active_invite := ""
enum Entry { QUICK, REHEARSE, DEPART, LAUNDRY }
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
	if not _loopback:
		steam.setup()
		steam.requested.connect(_offer_lobby)
		steam.opened.connect(_steam_opened)
		steam.admitted.connect(_steam_joined)
		steam.failed.connect(_steam_failed)
		if steam.available:
			_offer_lobby.call_deferred(steam.launch_lobby(OS.get_cmdline_args()))


func _exit_tree() -> void:
	if via_relay and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	steam.close()
	internet.finish()


func _process(delta: float) -> void:
	if steam.available:
		steam.poll()
	if internet.poll():
		invitation_changed.emit()
	if _join_timeout > 0.0:
		_join_timeout -= delta
		if _join_timeout <= 0.0:
			_on_connection_failed()
	if searching:
		_poll_rooms()
	elif not is_solo and not via_steam and not via_relay and not match_active and not preparing and multiplayer.is_server():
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
	if is_solo or via_steam or not multiplayer.is_server() or room_code.is_empty():
		return ""
	if via_relay:
		return room_code
	if address.is_empty():
		address = local_addresses()[0]
	return "TC1|%s|%d|%s" % [address, _port, room_code]


func open_internet() -> Error:
	if _loopback or via_steam or via_relay or is_solo or preparing or match_active or not multiplayer.is_server():
		return ERR_UNAVAILABLE
	return internet.request(_port)


func internet_invite() -> String:
	if internet.state != Internet.State.READY or is_solo or via_steam or via_relay or not multiplayer.is_server():
		return ""
	return "TC1|%s|%d|%s" % [internet.address,internet.port,room_code]


func _offer_lobby(id: int) -> void:
	# Never interrupt a party or silently replace the active peer.
	if id > 0 and is_solo and not match_active and not preparing:
		steam_requested.emit(id)


func _steam_opened() -> void:
	invitation_changed.emit()


func _steam_failed() -> void:
	if via_steam:
		leave_session()
	status_changed.emit(Internet.copy("steam_failed"))


func join_steam(id: int, nickname: String) -> Error:
	if not steam.available or id <= 0 or not is_solo or match_active:
		return ERR_UNAVAILABLE
	leave_session()
	via_steam = true
	is_solo = false
	solo_strict_controls = true
	_pending_name = _clean_name(nickname)
	_active_invite = "Steam/" + str(id)
	steam.join(id)
	status_changed.emit("방장에게 연결 중…")
	return OK


func _steam_joined(owner: int, code: String) -> void:
	if not via_steam or not _valid_code(code):
		_steam_failed()
		return
	var peer := steam.make_peer(owner)
	if not peer:
		_steam_failed()
		return
	_pending_code = code
	_join_timeout = 12.
	_net.multiplayer_peer = peer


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
	_lan_race = false
	_pending_code = code
	_pending_name = nickname
	status_changed.emit("같은 네트워크에서 방을 찾는 중…")
	rooms_changed.emit()
	return OK


func stop_search() -> void:
	if searching:
		_lan.close()
		searching = false
		if _lan_race:
			_lan_race = false
			_lan_race_code = ""
			_lan_race_name = ""
		else:
			_pending_code = ""


func _poll_rooms() -> void:
	var changed := false
	for entry in _lan.find_rooms():
		if _lan_race:
			if via_relay and peer_roles.is_empty():
				var target_name := _lan_race_name
				var target_code := _lan_race_code
				stop_search()
				join_game(entry.address, entry.port, target_name, target_code)
			else:
				stop_search()
			return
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
		if _lan_race:
			stop_search()
			return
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


func start_solo(start_role: int = Role.HEAD, training := false, bonus := false) -> void:
	if bonus and (training or not GameProfile.encore_unlocked()):
		return
	_start_local(start_role,Entry.LAUNDRY if bonus else (Entry.REHEARSE if training else Entry.QUICK),false)


func start_bot_test(role: int) -> void:
	if role in STACK_ORDER and is_solo and not match_active:
		_start_local(role,Entry.QUICK,true)


func _start_local(start_role: int, route: Entry, with_bots: bool) -> void:
	leave_session()
	entry = route
	bot_test = with_bots
	solo_strict_controls = with_bots
	local_role = clampi(start_role, 0, 2)
	peer_roles = {1: local_role}
	peer_names = {1: "솔로 외계인"}
	match_active = true
	game_started.emit()


func host_game(port: int = DEFAULT_PORT, player_name: String = "방장", level: int = 0, use_steam := false, use_relay := false) -> Error:
	if port < 1 or port > 65534:
		return ERR_INVALID_PARAMETER
	leave_session()
	var code := ""
	for byte in Crypto.new().generate_random_bytes(6):
		code += CODE_ALPHABET[byte % CODE_ALPHABET.length()]
	if use_steam:
		var relay := steam.make_peer()
		if not relay:
			_steam_failed()
			return ERR_UNAVAILABLE
		_net.multiplayer_peer = relay
		via_steam = true
	elif use_relay:
		var rpeer := RelayPeer.new()
		rpeer.relay_ready.connect(_on_relay_ready)
		rpeer.relay_failed.connect(_on_relay_failed)
		var err := rpeer.create_host(code)
		if err != OK:
			status_changed.emit("인터넷 중계 서버에 연결할 수 없어요. 'LAN 방'을 이용해 보세요.")
			return err
		_relay_peer = rpeer
		via_relay = true
		relay_ready = false
		relay_error = ""
		_net.multiplayer_peer = rpeer
	else:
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
	room_code = code
	coat_style = Style.selected()
	local_role = UNASSIGNED
	peer_roles = {1: UNASSIGNED}
	peer_names = {1: _clean_name(player_name)}
	peer_ready = {1: false}
	peer_aliens = {1: Vector2i(Alien.my_skin(), Alien.my_eye())}
	if via_steam:
		steam.host(room_code)
		status_changed.emit(Internet.copy("steam_creating"))
	elif via_relay:
		status_changed.emit("온라인 방 여는 중…")
	elif _lan.listen(port, room_code) != OK:
		status_changed.emit("주변 방 검색을 사용할 수 없어요. 초대 문구를 보내세요.")
	else:
		status_changed.emit("친구 두 명에게 초대 문구를 보내세요.")
	peers_changed.emit()
	return OK


func _on_relay_ready(_endpoint: String) -> void:
	if is_solo or not via_relay:
		return
	relay_ready = true
	relay_error = ""
	if multiplayer.is_server():
		status_changed.emit(tr("온라인 방 열림! 친구에게 코드 %s를 알려주세요.") % room_code)
		invitation_changed.emit()


func _on_relay_failed(reason: String) -> void:
	if is_solo or not via_relay:
		return
	relay_ready = false
	relay_error = reason
	if multiplayer.is_server():
		invitation_changed.emit()


func join_relay(code: String, player_name: String = "외계인", also_probe_lan := false, lan_port: int = DEFAULT_PORT) -> Error:
	code = code.strip_edges().to_upper()
	if not _valid_code(code):
		status_changed.emit("방장이 알려준 여섯 자리 코드를 입력하세요.")
		return ERR_INVALID_PARAMETER
	leave_session()
	var rpeer := RelayPeer.new()
	rpeer.relay_ready.connect(_on_relay_ready)
	rpeer.relay_failed.connect(_on_relay_failed)
	var err := rpeer.create_client(code)
	if err != OK:
		status_changed.emit("인터넷 중계 서버에 연결할 수 없어요. 인터넷 연결을 확인하세요.")
		return err
	_relay_peer = rpeer
	via_relay = true
	relay_ready = false
	relay_error = ""
	_net.multiplayer_peer = rpeer
	is_solo = false
	solo_strict_controls = true
	_pending_name = _clean_name(player_name)
	_pending_code = code
	_active_invite = code
	_join_timeout = 13.0
	if also_probe_lan and lan_port >= 1 and lan_port <= 65534:
		if _lan.search(code, lan_port + 1) == OK:
			searching = true
			_lan_race = true
			_lan_race_name = player_name
			_lan_race_code = code
	status_changed.emit("방 코드로 연결 중…")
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
	var use_online_code := (not _loopback) or (not RelayPeer.configured_relays().is_empty())
	if address.contains("|"):
		var parts := address.split("|")
		if parts.size() != 4 or parts[0] != "TC1" or not parts[2].is_valid_int():
			status_changed.emit("초대 문구 전체를 다시 붙여넣으세요.")
			return ERR_INVALID_PARAMETER
		address = parts[1]
		port = parts[2].to_int()
		code = parts[3].to_upper()
	elif _valid_code(address.to_upper()):
		if use_online_code:
			return join_relay(address.to_upper(), player_name, not _loopback, port)
		return _search(port, address.to_upper(), player_name)
	elif address.is_empty() and _valid_code(code):
		if use_online_code:
			return join_relay(code, player_name, not _loopback, port)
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
	_active_invite = "TC1|%s|%d|%s" % [address,port,code]
	_join_timeout = 8.0
	status_changed.emit("방장에게 연결 중…")
	peers_changed.emit()
	return OK


func leave_session() -> void:
	internet.close()
	steam.close()
	via_steam = false
	if _relay_peer != null:
		if _relay_peer.relay_ready.is_connected(_on_relay_ready):
			_relay_peer.relay_ready.disconnect(_on_relay_ready)
		if _relay_peer.relay_failed.is_connected(_on_relay_failed):
			_relay_peer.relay_failed.disconnect(_on_relay_failed)
		_relay_peer = null
	via_relay = false
	relay_ready = false
	relay_error = ""
	_active_invite = ""
	retry_invite = ""
	var had_stack := preparing or not stack_ids.is_empty()
	match_active = false
	preparing = false
	_clear_roles()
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
	peer_aliens.clear()
	is_solo = true
	duo_mode = false
	bot_test = false
	local_role = Role.HEAD
	solo_strict_controls = false
	if had_stack:
		preparation_changed.emit()
	peers_changed.emit()


func is_host_or_solo() -> bool:
	return is_solo or (multiplayer.multiplayer_peer != null and multiplayer.is_server())


func is_duo() -> bool:
	return not is_solo and duo_mode


func team_size() -> int:
	return 2 if (not is_solo and peer_roles.size() == 2) else MAX_PLAYERS


func _empty_plan() -> Array:
	return DUO_EMPTY_PLAN.duplicate() if (not is_solo and peer_roles.size() == 2) else EMPTY_PLAN.duplicate()


func active_roles() -> Array[int]:
	return [Role.LEGS, Role.HEAD] if is_duo() else [Role.LEGS, Role.ARMS, Role.HEAD]


func arms_actor_role() -> int:
	return Role.HEAD if is_duo() else Role.ARMS


func can_act_arms() -> bool:
	return can_control_role(arms_actor_role())


func remote_owns_arms_actor() -> bool:
	return remote_owns_role(arms_actor_role())


func role_label(role: int) -> String:
	if is_duo():
		return str(DUO_ROLE_SHORT.get(role, ROLE_SHORT.get(role, "")))
	return str(ROLE_SHORT.get(role, ""))


func can_control_role(role: int) -> bool:
	if is_solo:
		return local_role == role or (not bot_test and not solo_strict_controls and role == Role.LEGS)
	return match_active and peer_roles.get(multiplayer.get_unique_id(), -1) == role


func can_view_role(role: int) -> bool:
	return role in STACK_ORDER and ((is_solo and not bot_test) or can_control_role(role))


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
	var default_slot := clampi(peer_roles.size() - 1, 0, 2)
	peer_aliens[id] = Vector2i(default_slot, default_slot)
	_reset_ready()
	_sync()
	status_changed.emit(tr("%s 입장 · %d/3명") % [peer_names[id], peer_roles.size()])


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and peer_roles.has(id):
		peer_roles.erase(id)
		peer_names.erase(id)
		peer_aliens.erase(id)
		if match_active:
			_interrupt_session("동료가 퇴장하여 작전을 종료했습니다.")
			return
		_reset_ready()
		_sync()
		status_changed.emit("동료가 나갔어요. 빈자리에 다시 초대하세요.")


func _on_connection_failed() -> void:
	if not is_solo:
		var previous := _active_invite
		var was_relay := via_relay
		var err_kind := relay_error
		leave_session()
		retry_invite = previous
		if was_relay and err_kind == "no_room":
			status_changed.emit("코드에 맞는 온라인 방을 찾지 못했어요. 방 코드를 다시 확인하세요.")
		elif was_relay and err_kind == "rejected":
			status_changed.emit("방이 가득 찼거나 이미 작전을 시작했어요.")
		elif was_relay and not err_kind.is_empty():
			status_changed.emit("인터넷 중계 서버에 연결할 수 없어요. 인터넷 연결을 확인하거나 LAN 방을 이용하세요.")
		elif was_relay:
			status_changed.emit("코드에 맞는 온라인 방을 찾지 못했어요. 방 코드를 다시 확인하세요.")
		else:
			status_changed.emit("연결 시간이 초과됐어요. 같은 네트워크와 초대 문구를 확인하세요.")


func _on_server_disconnected() -> void:
	if via_relay and multiplayer.is_server():
		_interrupt_session("인터넷 중계 서버에 연결할 수 없어요. 'LAN 방'으로 같은 네트워크에서 플레이하세요.")
	else:
		_interrupt_session("방장과의 연결이 끊어졌습니다.")


func _interrupt_session(reason: String) -> void:
	var previous := _active_invite
	if match_active or preparing:
		session_interrupted.emit()
	else:
		leave_session()
	retry_invite = previous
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


func peer_alien(pid: int, fallback_role: int = 0) -> Vector2i:
	var v: Variant = peer_aliens.get(pid)
	if v is Vector2i:
		return Vector2i(Alien.clamp_skin(v.x), Alien.clamp_eye(v.y))
	var fb := clampi(fallback_role, 0, 2)
	return Vector2i(fb, fb)


func set_my_alien(skin_idx: int, eye_idx: int) -> void:
	var s := Alien.clamp_skin(skin_idx)
	var e := Alien.clamp_eye(eye_idx)
	Alien.set_my_alien(s, e)
	if not is_solo and multiplayer.multiplayer_peer != null:
		_rpc_set_alien.rpc_id(1, s, e)
	else:
		peers_changed.emit()


@rpc("any_peer", "call_local", "reliable")
func _rpc_set_alien(skin_idx: int, eye_idx: int) -> void:
	if is_solo or not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if not peer_roles.has(sender):
		return
	var look := Vector2i(Alien.clamp_skin(skin_idx), Alien.clamp_eye(eye_idx))
	if peer_aliens.get(sender) == look:
		return
	peer_aliens[sender] = look
	_rpc_sync_aliens.rpc(peer_aliens)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_aliens(aliens: Dictionary) -> void:
	if is_solo or (multiplayer.get_remote_sender_id() != 1 and multiplayer.get_remote_sender_id() != 0):
		return
	peer_aliens = aliens.duplicate()
	if preparing:
		preparation_changed.emit()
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
	_rpc_sync_roster.rpc(peer_roles, peer_names, peer_ready, difficulty, _room_epoch, peer_aliens)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_roster(roles: Dictionary, names: Dictionary, readiness: Dictionary, level: int, epoch: int, aliens: Dictionary = {}) -> void:
	if is_solo or multiplayer.get_remote_sender_id() != 1 or match_active or epoch < _room_epoch:
		return
	if preparing and not multiplayer.is_server() and epoch == _room_epoch:
		return
	var leaving_stack := preparing
	preparing = false
	entry = Entry.QUICK
	_room_epoch = epoch
	peer_roles = roles.duplicate()
	peer_names = names.duplicate()
	peer_ready = readiness.duplicate()
	if not aliens.is_empty():
		peer_aliens = aliens.duplicate()
	duo_mode = not is_solo and peer_roles.size() == 2
	_clear_roles()
	difficulty = level
	var my_id := multiplayer.get_unique_id()
	if peer_roles.has(my_id):
		_join_timeout = 0.0
		if _lan_race:
			stop_search()
		local_role = peer_roles[my_id]
		var desired := Vector2i(Alien.my_skin(), Alien.my_eye())
		if not multiplayer.is_server() and peer_aliens.get(my_id) != desired:
			_rpc_set_alien.rpc_id(1, desired.x, desired.y)
	if leaving_stack:
		if multiplayer.is_server():
			if via_steam:
				steam.set_joinable(true)
			elif not via_relay:
				_lan.listen(_port, room_code)
		preparation_changed.emit()
		regrouped.emit()
	peers_changed.emit()


func can_start_match() -> bool:
	if is_solo or match_active or preparing or peer_roles.size() < 2 or peer_roles.size() > MAX_PLAYERS:
		return false
	for id in peer_roles:
		if not peer_ready.get(id, false):
			return false
	return true


func start_multiplayer_match() -> void:
	if is_solo or match_active or preparing or not multiplayer.is_server():
		return
	if not can_start_match():
		status_changed.emit("2명 이상이 모두 준비하면 코트를 입을 수 있어요.")
		return
	_lan.close()
	steam.set_joinable(false)
	_begin_preparation()


func _clear_roles() -> void:
	role_plan = EMPTY_PLAN.duplicate()
	role_votes.clear()
	role_shuffled = false
	_pick_floor = 0
	stack_ids.clear()
	buckled = false


func _begin_preparation() -> void:
	_rpc_preparation.rpc(_stack_revision+1, _empty_plan(), coat_style, false)


func choose_role(role: int) -> void:
	if not preparing or not stack_ids.is_empty() or role not in STACK_ORDER:
		return
	if peer_roles.size() == 2 and role == Role.ARMS:
		return
	var mine := role_plan.find(multiplayer.get_unique_id())
	_rpc_pick_role.rpc_id(1,_stack_revision,mine,role)


@rpc("any_peer","call_local","reliable")
func _rpc_pick_role(revision: int, previous: int, role: int) -> void:
	if not preparing or not multiplayer.is_server() or not stack_ids.is_empty():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not peer_roles.has(sender) or role not in STACK_ORDER or role_plan.find(sender) != previous:
		return
	if peer_roles.size() == 2 and role == Role.ARMS:
		return
	# Two people may tap different free seats on the same frame. Only a
	# still-unassigned player may join a newer, partially filled proposal.
	if revision < _pick_floor or revision > _stack_revision or (revision != _stack_revision and previous != -1):
		return
	var slot := STACK_ORDER.find(role)
	if role_plan[slot] != 0 and role_plan[slot] != sender:
		return
	var plan := role_plan.duplicate()
	if previous >= 0:
		plan[previous] = 0
	if previous != slot:
		plan[slot] = sender
	_rpc_preparation.rpc(_stack_revision+1,plan,coat_style,false)


func shuffle_roles() -> void:
	if not preparing or not multiplayer.is_server() or not stack_ids.is_empty() or peer_roles.size() not in [2, MAX_PLAYERS]:
		return
	if peer_roles.size() == 2:
		var ids := peer_roles.keys()
		var p1 := [ids[0], -1, ids[1]]
		var p2 := [ids[1], -1, ids[0]]
		var chosen: Array = p2 if role_plan == p1 else p1
		_rpc_preparation.rpc(_stack_revision+1, chosen, coat_style, false, [], true)
		return
	# Enumerate the six possible orders once on the host. Exclude an exact
	# repeat, but allow one teammate to keep the same role.
	var options := []
	for legs in peer_roles:
		for arms in peer_roles:
			if arms == legs:
				continue
			var plan := peer_roles.keys()
			plan.erase(legs)
			plan.erase(arms)
			plan = [legs,arms,plan[0]]
			if plan != role_plan:
				options.append(plan)
	_rpc_preparation.rpc(_stack_revision+1,options.pick_random(),coat_style,false,[],true)


func reset_roles() -> void:
	if preparing and multiplayer.is_server() and stack_ids.is_empty() and role_shuffled:
		_rpc_preparation.rpc(_stack_revision+1,_empty_plan(),coat_style,false)


func confirm_roles(consent := true) -> void:
	if not preparing or not stack_ids.is_empty() or role_plan.has(0):
		return
	var slot := role_plan.find(multiplayer.get_unique_id())
	if slot >= 0:
		var action := StackAction.CONFIRM if consent else StackAction.WITHDRAW
		_rpc_stack_action.rpc_id(1,_stack_revision,action,STACK_ORDER[slot])


func step_down() -> void:
	if preparing and stack_ids.has(multiplayer.get_unique_id()):
		_rpc_stack_action.rpc_id(1,_stack_revision,StackAction.STEP_DOWN)


func buckle() -> void:
	if preparing and stack_ids.size() == MAX_PLAYERS and stack_ids.back() == multiplayer.get_unique_id():
		_rpc_stack_action.rpc_id(1,_stack_revision,StackAction.BUCKLE)


@rpc("any_peer","call_local","reliable")
func _rpc_stack_action(revision: int, action: int, role: int = UNASSIGNED) -> void:
	if not preparing or not multiplayer.is_server() or revision != _stack_revision:
		return
	var sender := multiplayer.get_remote_sender_id()
	var slot := role_plan.find(sender)
	if slot < 0 or not peer_roles.has(sender) or role_plan.has(0):
		return
	var required := peer_roles.size()
	match action:
		StackAction.CONFIRM, StackAction.WITHDRAW:
			if not stack_ids.is_empty() or STACK_ORDER[slot] != role:
				return
			var votes := role_votes.duplicate()
			if action == StackAction.CONFIRM:
				if votes.has(sender):
					return
				votes.append(sender)
			else:
				if not votes.has(sender):
					return
				votes.erase(sender)
			# Votes for the same seats commute. Advance the revision only when
			# the last vote locks the tower, so simultaneous accepts all count.
			var locked := votes.size() == required
			_rpc_preparation.rpc(revision+int(locked),role_plan,coat_style,false,votes,role_shuffled)
		StackAction.STEP_DOWN:
			if stack_ids.is_empty():
				return
			var plan := role_plan.duplicate()
			plan[slot] = 0
			_rpc_preparation.rpc(revision+1,plan,coat_style,false)
		StackAction.BUCKLE:
			if buckled or stack_ids.size() != MAX_PLAYERS or slot != MAX_PLAYERS-1:
				return
			_rpc_preparation.rpc(revision+1,role_plan,coat_style,true,role_votes,role_shuffled)


func choose_coat(index: int) -> void:
	if not preparing or not multiplayer.is_server() or index == coat_style:
		return
	if index >= 0 and index < Style.NAMES.size():
		_rpc_preparation.rpc(_stack_revision,role_plan,index,buckled,role_votes,role_shuffled)


@rpc("authority","call_local","reliable")
func _rpc_preparation(revision: int, plan: Array, style: int, sealed: bool, votes: Array = [], shuffled := false) -> void:
	if is_solo or multiplayer.get_remote_sender_id() != 1 or revision < _stack_revision:
		return
	var count := peer_roles.size()
	if style < 0 or style >= Style.NAMES.size() or plan.size() != MAX_PLAYERS or count not in [2, MAX_PLAYERS]:
		return
	var duo := count == 2
	for idx in plan.size():
		var id = plan[idx]
		if typeof(id) != TYPE_INT:
			return
		if id == -1:
			if not duo or idx != 1:
				return
		elif id != 0 and (not peer_roles.has(id) or plan.count(id) != 1):
			return
	if duo and plan[1] != -1:
		return
	if (shuffled or not votes.is_empty()) and plan.has(0):
		return
	for id in votes:
		if typeof(id) != TYPE_INT or id <= 0 or not plan.has(id) or votes.count(id) != 1:
			return
	var locked := votes.size() == count
	if sealed and not locked:
		return
	var empty := DUO_EMPTY_PLAN if duo else EMPTY_PLAN
	if not preparing:
		if revision == _stack_revision or plan != empty or (not match_active and not can_start_match()):
			return
		match_active = false
		preparing = true
		duo_mode = duo
		entry = Entry.QUICK
		local_role = UNASSIGNED
		for id in peer_roles:
			peer_roles[id] = UNASSIGNED
	elif revision == _stack_revision and (plan != role_plan or sealed != buckled or shuffled != role_shuffled or locked != (not stack_ids.is_empty())):
		return
	if plan == empty or not plan.has(0) or not stack_ids.is_empty():
		_pick_floor = revision
	_stack_revision = revision
	duo_mode = duo
	role_plan = plan.duplicate()
	role_votes = votes.duplicate()
	role_shuffled = shuffled
	stack_ids = plan.duplicate() if locked else []
	coat_style = style
	buckled = sealed
	preparation_changed.emit()


func enter_mart(route: Entry = Entry.QUICK) -> void:
	if preparing and multiplayer.is_server() and buckled and stack_ids.size() == MAX_PLAYERS:
		if route == Entry.DEPART and not GameProfile.setting("training_done",false):
			return
		if route == Entry.LAUNDRY and not GameProfile.encore_unlocked():
			return
		_rpc_start_match.rpc(_stack_revision,route)


@rpc("authority", "call_local", "reliable")
func _rpc_start_match(revision: int, route: Entry) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not preparing or not buckled or revision != _stack_revision:
		return
	for slot in STACK_ORDER.size():
		var pid: int = stack_ids[slot]
		if pid > 0:
			peer_roles[pid] = STACK_ORDER[slot]
	duo_mode = peer_roles.size() == 2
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
	elif match_active and peer_roles.size() in [2, MAX_PLAYERS]:
		_begin_preparation()
