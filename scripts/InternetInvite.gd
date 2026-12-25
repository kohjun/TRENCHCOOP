extends RefCounted

## Opt-in, temporary forwarding for a single ENet room. No HTTP service,
## discovery socket, room code or player name is exposed to the gateway.
## The worker only touches values passed to it. All state lives on the main thread.
enum State { OFF, REQUESTING, READY, CLOSING, FAILED }
const SECONDS := 3600
const RENEW_AFTER := 2700
const LABELS := {
	"panel":["Internet invite","인터넷 초대"],
	"open":["Open temporary port","임시 포트 열기"],
	"close":["Close port","포트 닫기"],
	"copy":["Copy internet invite","인터넷 초대 복사"],
	"note":["Only on a router you manage. UPnP forwards a temporary UDP port to this PC. It renews while hosting. Leaving the room requests removal.","직접 관리하는 공유기에서만 사용하세요. UPnP가 이 PC에 임시 UDP 포트를 연결합니다. 방을 유지하는 동안 갱신하고 나가면 해제를 요청합니다."],
	"privacy":["The invite includes your public IP. Share only with your two friends. They must paste the entire invite.","초대에 공인 IP가 포함돼요. 친구 두 명에게만 보내고 초대 문구 전체를 붙여넣도록 하세요."],
	"ready":["Temporary UDP port %d → %d. Ask a friend to test the connection.","임시 UDP 포트 %d → %d. 친구에게 접속을 확인해 달라고 하세요."],
	"waiting":["Requesting a temporary port…","임시 포트를 요청하고 있어요…"],
	"closing":["Closing the port…","포트를 닫고 있어요…"],
	"router":["No UPnP gateway found. Local invites still work.","UPnP 공유기를 찾지 못했어요. 근거리 초대는 계속 사용할 수 있어요."],
	"address":["The router has no public IPv4 address. Try a shared network.","공유기에 공인 IPv4가 없어요. 같은 네트워크에서 시도해 보세요."],
	"refused":["Temporary forwarding was declined. Local invites still work.","공유기가 임시 연결을 거절했어요. 근거리 초대는 계속 사용할 수 있어요."],
	"cleanup":["Removal was not confirmed. Check the temporary UDP rule on your router.","해제가 확인되지 않았어요. 공유기의 임시 UDP 규칙을 확인하세요."],
	"busy":["Connection setup is busy. Please retry.","연결 준비가 지연됐어요. 다시 시도하세요."],
	"steam_host":["Host on Steam","Steam 방 만들기"],
	"steam_send":["Invite Steam friends","Steam 친구 초대"],
	"steam_creating":["Creating a private Steam room…","Steam 비공개 방을 만들고 있어요…"],
	"steam_failed":["Steam room unavailable. Try again or use a direct invite.","Steam 방에 연결하지 못했어요. 다시 시도하거나 직접 초대하세요."],
	"steam_received":["Steam invitation received. Select Join to enter.","Steam 초대가 도착했어요. 참가를 누르세요."],
	"retry":["Retry last room","이전 방 다시 연결"],
}


static func copy(key: String) -> String:
	return LABELS[key][1 if TranslationServer.get_locale().begins_with("ko") else 0]

var state := State.OFF
var message := ""
var address := ""
var port := 0
var _worker: Thread
var _gateway
var _internal := 0
var _wanted := false
var _next_renewal := 0


static func usable_ipv4(ip: String) -> bool:
	if not ip.is_valid_ip_address() or ip.contains(":"):
		return false
	var octets := ip.split(".")
	var a := octets[0].to_int()
	var b := octets[1].to_int()
	var c := octets[2].to_int()
	# No LAN, carrier NAT, documentation, link-local or multicast invites.
	return a not in [0,10,127] and a < 224 and not (
		(a == 100 and b >= 64 and b <= 127) or (a == 169 and b == 254)
		or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168)
		or (a == 192 and b == 0 and c in [0,2]) or (a == 198 and b in [18,19])
		or (a == 198 and b == 51 and c == 100) or (a == 203 and b == 0 and c == 113))


static func _discover():
	var router := UPNP.new()
	if router.discover(1800,2) != UPNP.UPNP_RESULT_SUCCESS:
		return null
	return router.get_gateway()


static func _map(internal: int, external: int, gateway, discover: Callable) -> Dictionary:
	var device = gateway if gateway != null else discover.call()
	if device == null or not device.is_valid_gateway():
		return {"error":"router"}
	var ip: String = device.query_external_address()
	if not usable_ipv4(ip):
		return {"error":"address"}
	# Call the device directly. UPNP.add_port_mapping may first delete a
	# conflicting entry. Never fall back to an unlimited lease.
	if device.add_port_mapping(external,internal,"Totally Earthling","UDP",SECONDS) != 0:
		return {"error":"refused"}
	return {"device":device, "ip":ip}


static func _remove(device, external: int) -> Dictionary:
	return {"removed":device.delete_port_mapping(external,"UDP") == 0}


func _launch(task: Callable) -> Error:
	_worker = Thread.new()
	var result := _worker.start(task)
	if result != OK:
		_worker = null
		state = State.FAILED
		message = "busy"
		_wanted = false
	return result


func request(internal: int, discover: Callable = _discover) -> Error:
	if _worker != null or _gateway != null:
		return ERR_BUSY
	if internal < 1 or internal > 65534:
		return ERR_INVALID_PARAMETER
	_internal = internal
	port = 49152 + Crypto.new().generate_random_bytes(2).decode_u16(0) % 16383
	message = ""
	_wanted = true
	state = State.REQUESTING
	return _launch(_map.bind(_internal,port,null,discover))


func close() -> void:
	_wanted = false
	address = ""
	message = ""
	if _gateway == null and _worker == null:
		state = State.OFF
		return
	state = State.CLOSING
	if _worker == null and _launch(_remove.bind(_gateway,port)) != OK:
		_remove(_gateway,port)
		_gateway = null


func poll() -> bool:
	if _worker == null:
		if state == State.READY and Time.get_ticks_msec() >= _next_renewal:
			if _launch(_map.bind(_internal,port,_gateway,Callable())) != OK:
				close()
				return true
		return false
	if _worker.is_alive():
		return false
	var result: Dictionary = _worker.wait_to_finish()
	_worker = null
	if result.has("removed"):
		_gateway = null
		if not result.removed:
			message = "cleanup"
		state = State.OFF if message.is_empty() else State.FAILED
	elif result.has("error"):
		if _gateway != null:
			close()
			message = result.error
		elif _wanted:
			state = State.FAILED
			message = result.error
		else:
			state = State.OFF
	else:
		_gateway = result.device
		if _wanted:
			address = result.ip
			_next_renewal = Time.get_ticks_msec() + RENEW_AFTER * 1000
			state = State.READY
		else:
			# The user left or cancelled during discovery.
			close()
	return true


func finish() -> void:
	# Only called at application shutdown. Leaving a room never waits on I/O.
	close()
	while _worker != null:
		if not poll():
			OS.delay_msec(8)
