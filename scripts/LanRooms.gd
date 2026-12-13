extends RefCounted

## Passive responder while hosting. A search sends three small IPv4 datagrams,
## then closes its socket. The invitation itself is never in public listings.
const SEARCH_PORT := 7778
const SIGNATURE := "EARTHLING1"

var _listener: PacketPeerUDP
var _probe: PacketPeerUDP
var _nonce: String
var _query: PackedByteArray
var _target: String
var _next_send := 0
var _deadline := 0
var _port := 0
var _code := ""
var _only_local := false
var _recent: Dictionary = {}


func _init(loopback: bool) -> void:
	_only_local = loopback


func listen(game_port: int, code: String) -> Error:
	close()
	_code = code
	_listener = PacketPeerUDP.new()
	var err := _listener.bind(game_port + 1, "127.0.0.1" if _only_local else "0.0.0.0")
	if err != OK:
		_listener = null
	return err


func search(code: String, port: int = SEARCH_PORT) -> Error:
	close()
	_probe = PacketPeerUDP.new()
	var err := _probe.bind(0, "127.0.0.1" if _only_local else "0.0.0.0")
	if err != OK:
		_probe = null
		return err
	_probe.set_broadcast_enabled(not _only_local)
	_target = "127.0.0.1" if _only_local else "255.255.255.255"
	_port = port
	_nonce = Crypto.new().generate_random_bytes(8).hex_encode()
	var proof := "" if code.is_empty() else (_nonce + code).sha256_text()
	_query = ("%s|find|%s|%s" % [SIGNATURE, _nonce, proof]).to_utf8_buffer()
	_deadline = Time.get_ticks_msec() + 2400
	_next_send = 0
	return OK


func close() -> void:
	for socket in [_listener, _probe]:
		if socket != null:
			socket.close()
	_listener = null
	_probe = null
	_recent.clear()
	_code = ""


func _is_local_address(address: String) -> bool:
	if address.begins_with("127."):
		return true
	if _only_local:
		return false
	if address.begins_with("172."):
		var part := address.get_slice(".", 1).to_int()
		return part >= 16 and part <= 31
	return address.begins_with("10.") or address.begins_with("192.168.") or address.begins_with("169.254.")


func respond(port: int, host_name: String, count: int, difficulty: int) -> void:
	if _listener == null:
		return
	var now := Time.get_ticks_msec()
	for _i in mini(8, _listener.get_available_packet_count()):
		var data := _listener.get_packet()
		var ip := _listener.get_packet_ip()
		var origin := _listener.get_packet_port()
		if data.size() > 128 or not _is_local_address(ip) or int(_recent.get(ip, 0)) > now:
			continue
		var fields := data.get_string_from_ascii().split("|")
		if fields.size() != 4 or fields[0] != SIGNATURE or fields[1] != "find" or fields[2].length() != 16:
			continue
		if fields[3] != "" and fields[3] != (fields[2] + _code).sha256_text():
			continue
		if _recent.size() > 64:
			_recent.clear()
		_recent[ip] = now + 100
		var reply := "%s|room|%s|%d|%d|%d|%s" % [SIGNATURE, fields[2], port, count, difficulty, host_name]
		if _listener.set_dest_address(ip, origin) == OK:
			_listener.put_packet(reply.to_utf8_buffer())


func expired() -> bool:
	return Time.get_ticks_msec() >= _deadline


func find_rooms() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if _probe == null:
		return results
	var now := Time.get_ticks_msec()
	if now >= _next_send and now < _deadline:
		_next_send = now + 820
		if _probe.set_dest_address(_target, _port) == OK:
			_probe.put_packet(_query)
	for _i in mini(16, _probe.get_available_packet_count()):
		var data := _probe.get_packet()
		var ip := _probe.get_packet_ip()
		if data.size() > 192 or not _is_local_address(ip) or _probe.get_packet_port() != _port:
			continue
		var fields := data.get_string_from_utf8().split("|")
		if fields.size() != 7 or fields[0] != SIGNATURE or fields[1] != "room" or fields[2] != _nonce:
			continue
		if fields[3].to_int() != _port - 1:
			continue
		var name := fields[6].strip_escapes().strip_edges().left(12)
		results.append({"name": name, "address": ip, "port": _port - 1,
			"count": clampi(fields[4].to_int(), 1, 3), "difficulty": clampi(fields[5].to_int(), 0, 3)})
	return results
