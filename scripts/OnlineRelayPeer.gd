extends MultiplayerPeerExtension

## Zero-config online room-code transport implemented in pure GDScript over
## MQTT 3.1.1-over-TLS-WebSockets (RFC 6455 binary frames, subprotocol "mqtt").
## Works across different homes / NATs / firewalls without port forwarding,
## Steam, or firewall exceptions. Includes automatic broker failover and an
## end-to-end sequence/ACK/retransmit layer for TRANSFER_MODE_RELIABLE packets
## so clustered public MQTT brokers can never silently drop or reorder RPCs.

signal relay_ready(endpoint: String)
signal relay_failed(reason: String)

const DEFAULT_RELAYS := [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
]

const MAGIC_0 := 0x54 # 'T'
const MAGIC_1 := 0x43 # 'C'
const HEADER_SIZE := 16

const FT_HELLO := 1
const FT_WELCOME := 2
const FT_DATA := 3
const FT_PING := 4
const FT_PONG := 5
const FT_BYE := 6
const FT_REJECT := 7
const FT_ACK := 8

const MAX_PACKET_SIZE := 65536
const MAX_TRANSPORT_PEERS := 5
const MAX_OUTBOUND_BUFFER := 49152
const BROKER_CONNECT_TIMEOUT_MS := 4500
const GUEST_WELCOME_TIMEOUT_MS := 4500
const HELLO_RETRY_MS := 600
const RELIABLE_RETRY_MS := 350
const KEEPALIVE_MQTT_MS := 15000
const KEEPALIVE_PEER_MS := 2500
const PEER_TIMEOUT_MS := 11000

var relay_connected := false
var current_endpoint := ""

var _is_host := false
var _unique_id := 1
var _status: MultiplayerPeer.ConnectionStatus = MultiplayerPeer.CONNECTION_DISCONNECTED
var _transfer_channel := 0
var _transfer_mode: MultiplayerPeer.TransferMode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _target_peer := 0
var _refuse_new := false

var _room_code := ""
var _room_hash := ""
var _host_topic := ""
var _session_token := 0

var _relays: PackedStringArray = PackedStringArray()
var _relay_idx := 0
var _ws: WebSocketPeer
var _ws_opened := false
var _mqtt_connect_sent := false
var _mqtt_sub_sent := false
var _mqtt_ready := false
var _rx_buf := PackedByteArray()
var _sub_packet_id := 1

var _attempt_start_ms := 0
var _last_mqtt_tx_ms := 0
var _last_hello_ms := 0
var _last_peer_ping_ms := 0
var _last_host_rx_ms := 0

# Host: peer_id -> last_rx_ms. Client: {1: last_rx_ms}
var _peers: Dictionary = {}
# Per-remote-peer reliable delivery state: peer_id -> {tx_seq, unacked, rx_next, rx_buf}
var _rel: Dictionary = {}
var _incoming: Array[Dictionary] = []


static func configured_relays() -> PackedStringArray:
	var custom := PackedStringArray()
	var env_val := OS.get_environment("TRENCHCOOP_RELAY").strip_edges()
	if not env_val.is_empty():
		for item in env_val.split(",", false):
			var url := item.strip_edges()
			if _valid_ws_url(url) and not custom.has(url):
				custom.append(url)
	var exe_dir := OS.get_executable_path().get_base_dir()
	if not exe_dir.is_empty():
		var cfg_path := exe_dir.path_join("relay.txt")
		if FileAccess.file_exists(cfg_path):
			var text := FileAccess.get_file_as_string(cfg_path)
			for raw_line in text.split("\n", false):
				var line := raw_line.strip_edges()
				if line.is_empty() or line.begins_with("#"):
					continue
				if _valid_ws_url(line) and not custom.has(line):
					custom.append(line)
	return custom


static func relay_candidates() -> PackedStringArray:
	var custom := configured_relays()
	if not custom.is_empty():
		return custom
	return PackedStringArray(DEFAULT_RELAYS)


static func _valid_ws_url(url: String) -> bool:
	return url.begins_with("wss://") or url.begins_with("ws://")


func _ensure_rel(pid: int) -> Dictionary:
	if not _rel.has(pid):
		_rel[pid] = {
			"tx_seq": 0,
			"unacked": {},
			"rx_next": 1,
			"rx_buf": {},
		}
	return _rel[pid]


func create_host(code: String) -> Error:
	_close_internal(false)
	code = code.strip_edges().to_upper()
	if code.length() != 6:
		return ERR_INVALID_PARAMETER
	_is_host = true
	_unique_id = 1
	_room_code = code
	_init_topics(code)
	var rnd := Crypto.new().generate_random_bytes(4)
	_session_token = maxi(1, int(rnd.decode_u32(0) & 0x7FFFFFFF))
	_relays = relay_candidates()
	if _relays.is_empty():
		return ERR_UNAVAILABLE
	_relay_idx = 0
	# Host enters CONNECTION_CONNECTED immediately so NetworkManager & LobbyUI
	# treat the session as authoritative while the online relay handshake finishes.
	_status = MultiplayerPeer.CONNECTION_CONNECTED
	return _connect_broker(0)


func create_client(code: String) -> Error:
	_close_internal(false)
	code = code.strip_edges().to_upper()
	if code.length() != 6:
		return ERR_INVALID_PARAMETER
	_is_host = false
	_unique_id = generate_unique_id()
	if _unique_id <= 1:
		_unique_id = 2 + (Crypto.new().generate_random_bytes(4).decode_u32(0) & 0x3FFFFFFF)
	_room_code = code
	_init_topics(code)
	_session_token = 0
	_relays = relay_candidates()
	if _relays.is_empty():
		return ERR_UNAVAILABLE
	_relay_idx = 0
	_status = MultiplayerPeer.CONNECTION_CONNECTING
	return _connect_broker(0)


func _init_topics(code: String) -> void:
	_room_hash = ("TRENCHCOOP_ROOM_V1:" + code).sha256_text().left(24)
	_host_topic = "tc1/%s/h" % _room_hash


func _peer_topic(pid: int) -> String:
	return "tc1/%s/p/%d" % [_room_hash, pid]


func _connect_broker(index: int) -> Error:
	_drop_socket()
	if index < 0 or index >= _relays.size():
		_fail_relay("offline")
		return ERR_CANT_CONNECT
	_relay_idx = index
	current_endpoint = _relays[index]
	_ws = WebSocketPeer.new()
	_ws.supported_protocols = PackedStringArray(["mqtt"])
	_ws.inbound_buffer_size = 524288
	_ws.outbound_buffer_size = 524288
	_ws.max_queued_packets = 4096
	_ws_opened = false
	_mqtt_connect_sent = false
	_mqtt_sub_sent = false
	_mqtt_ready = false
	relay_connected = false
	_rx_buf.clear()
	_attempt_start_ms = Time.get_ticks_msec()
	_last_mqtt_tx_ms = _attempt_start_ms
	_last_hello_ms = 0
	var err := _ws.connect_to_url(current_endpoint)
	if err != OK:
		return _advance_broker("connect_error")
	return OK


func _advance_broker(reason: String) -> Error:
	if _relay_idx + 1 < _relays.size():
		return _connect_broker(_relay_idx + 1)
	_fail_relay(reason)
	return ERR_CANT_CONNECT


func _fail_relay(reason: String) -> void:
	_drop_socket()
	relay_connected = false
	_mqtt_ready = false
	var was_active := _status != MultiplayerPeer.CONNECTION_DISCONNECTED
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	if was_active:
		relay_failed.emit(reason)


func _drop_socket() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.close(1000, "bye")
		_ws = null
	_ws_opened = false
	_mqtt_connect_sent = false
	_mqtt_sub_sent = false
	_mqtt_ready = false
	_rx_buf.clear()


func _close_internal(send_bye: bool) -> void:
	if send_bye and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _mqtt_ready:
		if _is_host:
			for pid in _peers.keys():
				_send_frame(_peer_topic(int(pid)), FT_BYE, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
		elif _status == MultiplayerPeer.CONNECTION_CONNECTED:
			_send_frame(_host_topic, FT_BYE, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
		# MQTT DISCONNECT
		_ws.put_packet(PackedByteArray([0xE0, 0x00]))
		_ws.poll()
	_drop_socket()
	relay_connected = false
	_peers.clear()
	_rel.clear()
	_incoming.clear()
	_session_token = 0
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED


# --- MultiplayerPeerExtension overrides ---

func _get_packet_script() -> PackedByteArray:
	if _incoming.is_empty():
		return PackedByteArray()
	var item: Dictionary = _incoming.pop_front()
	return item["data"]


func _send_data_to(dest_peer: int, topic: String, buffer: PackedByteArray) -> Error:
	if _transfer_mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE:
		var st := _ensure_rel(dest_peer)
		var seq: int = int(st["tx_seq"]) + 1
		st["tx_seq"] = seq
		var unacked: Dictionary = st["unacked"]
		unacked[seq] = {
			"topic": topic,
			"channel": _transfer_channel,
			"data": buffer.duplicate(),
			"next_retry_ms": Time.get_ticks_msec() + RELIABLE_RETRY_MS,
		}
		return _send_frame(topic, FT_DATA, _transfer_channel, _transfer_mode, seq, buffer)
	return _send_frame(topic, FT_DATA, _transfer_channel, _transfer_mode, 0, buffer)


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED or _ws == null or not _mqtt_ready:
		return ERR_UNCONFIGURED
	if buffer.is_empty():
		return OK
	if buffer.size() > MAX_PACKET_SIZE:
		return ERR_INVALID_PARAMETER
	# Drop excess unreliable traffic under heavy TCP backpressure so reliable RPCs never stall.
	if _transfer_mode != MultiplayerPeer.TRANSFER_MODE_RELIABLE:
		if _ws.get_current_outbound_buffered_amount() > MAX_OUTBOUND_BUFFER:
			return OK
	if _is_host:
		if _target_peer > 0:
			if not _peers.has(_target_peer):
				return ERR_DOES_NOT_EXIST
			return _send_data_to(_target_peer, _peer_topic(_target_peer), buffer)
		var exclude := -_target_peer if _target_peer < 0 else 0
		var err := OK
		for pid in _peers.keys():
			var id := int(pid)
			if exclude != 0 and id == exclude:
				continue
			var send_err := _send_data_to(id, _peer_topic(id), buffer)
			if send_err != OK:
				err = send_err
		return err
	else:
		return _send_data_to(1, _host_topic, buffer)


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_max_packet_size() -> int:
	return MAX_PACKET_SIZE


func _get_packet_channel() -> int:
	return int(_incoming[0]["channel"]) if not _incoming.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	if _incoming.is_empty():
		return MultiplayerPeer.TRANSFER_MODE_RELIABLE
	return _incoming[0]["mode"] as MultiplayerPeer.TransferMode


func _get_packet_peer() -> int:
	return int(_incoming[0]["peer"]) if not _incoming.is_empty() else 0


func _set_transfer_channel(channel: int) -> void:
	_transfer_channel = clampi(channel, 0, 63)


func _get_transfer_channel() -> int:
	return _transfer_channel


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_transfer_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _transfer_mode


func _set_target_peer(peer: int) -> void:
	_target_peer = peer


func _is_server() -> bool:
	return _is_host


func _is_server_relay_supported() -> bool:
	return true


func _get_unique_id() -> int:
	return _unique_id


func _set_refuse_new_connections(enable: bool) -> void:
	_refuse_new = enable


func _is_refusing_new_connections() -> bool:
	return _refuse_new


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _close() -> void:
	_close_internal(true)


func _disconnect_peer(peer: int, _force: bool) -> void:
	if not _is_host or not _peers.has(peer):
		return
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _mqtt_ready:
		_send_frame(_peer_topic(peer), FT_BYE, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
	_peers.erase(peer)
	_rel.erase(peer)


func _poll() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED or _ws == null:
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	var now := Time.get_ticks_msec()

	if state == WebSocketPeer.STATE_CONNECTING:
		if now - _attempt_start_ms >= BROKER_CONNECT_TIMEOUT_MS:
			_advance_broker("timeout")
		return

	if state == WebSocketPeer.STATE_CLOSING or state == WebSocketPeer.STATE_CLOSED:
		if not _mqtt_ready and _relay_idx + 1 < _relays.size():
			_advance_broker("closed")
		elif not _is_host and _status == MultiplayerPeer.CONNECTION_CONNECTING and _relay_idx + 1 < _relays.size():
			_advance_broker("closed")
		else:
			_fail_relay("disconnected")
		return

	# STATE_OPEN
	if not _ws_opened:
		_ws_opened = true
		_send_mqtt_connect()
		_mqtt_connect_sent = true

	while _ws != null and _ws.get_available_packet_count() > 0:
		var chunk := _ws.get_packet()
		if not chunk.is_empty():
			_rx_buf.append_array(chunk)
	if not _rx_buf.is_empty():
		_drain_mqtt_buffer(now)
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED or _ws == null:
		return

	if not _mqtt_ready:
		if now - _attempt_start_ms >= BROKER_CONNECT_TIMEOUT_MS:
			_advance_broker("handshake_timeout")
		return

	# Keep the MQTT broker connection alive when idle in the waiting room.
	if now - _last_mqtt_tx_ms >= KEEPALIVE_MQTT_MS:
		_ws_put(PackedByteArray([0xC0, 0x00]))

	# Retransmit any unacknowledged RELIABLE packets.
	_poll_retransmits(now)

	if _is_host:
		_poll_host_timeouts(now)
	else:
		_poll_guest(now)


func _poll_retransmits(now: int) -> void:
	for pid in _rel.keys():
		var st: Dictionary = _rel[pid]
		var unacked: Dictionary = st["unacked"]
		if unacked.is_empty():
			continue
		var seqs: Array = unacked.keys()
		seqs.sort()
		for s in seqs:
			var entry: Dictionary = unacked[s]
			if now >= int(entry["next_retry_ms"]):
				entry["next_retry_ms"] = now + RELIABLE_RETRY_MS
				_send_frame(str(entry["topic"]), FT_DATA, int(entry["channel"]), MultiplayerPeer.TRANSFER_MODE_RELIABLE, int(s), entry["data"])


func _poll_host_timeouts(now: int) -> void:
	var stale: Array[int] = []
	for pid in _peers.keys():
		if now - int(_peers[pid]) > PEER_TIMEOUT_MS:
			stale.append(int(pid))
	for pid in stale:
		_peers.erase(pid)
		_rel.erase(pid)
		peer_disconnected.emit(pid)


func _poll_guest(now: int) -> void:
	if _status == MultiplayerPeer.CONNECTION_CONNECTING:
		if _last_hello_ms == 0 or now - _last_hello_ms >= HELLO_RETRY_MS:
			_last_hello_ms = now
			_send_frame(_host_topic, FT_HELLO, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
		if now - _attempt_start_ms >= GUEST_WELCOME_TIMEOUT_MS:
			if _relay_idx + 1 < _relays.size():
				_advance_broker("no_host")
			else:
				_fail_relay("no_room")
	elif _status == MultiplayerPeer.CONNECTION_CONNECTED:
		if now - _last_peer_ping_ms >= KEEPALIVE_PEER_MS:
			_last_peer_ping_ms = now
			_send_frame(_host_topic, FT_PING, 0, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, 0, PackedByteArray())
		if _last_host_rx_ms > 0 and now - _last_host_rx_ms > PEER_TIMEOUT_MS:
			_fail_relay("host_timeout")


# --- Application framing ---

func _send_frame(topic: String, ftype: int, channel: int, mode: MultiplayerPeer.TransferMode, seq: int, payload: PackedByteArray) -> Error:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_UNCONFIGURED
	var frame := PackedByteArray()
	frame.resize(HEADER_SIZE)
	frame[0] = MAGIC_0
	frame[1] = MAGIC_1
	frame[2] = ftype & 0xFF
	var mode_bits := int(mode) & 0x03
	frame[3] = mode_bits | ((channel & 0x3F) << 2)
	frame.encode_u32(4, _unique_id)
	frame.encode_u32(8, _session_token)
	frame.encode_u32(12, seq)
	if not payload.is_empty():
		frame.append_array(payload)
	return _send_mqtt_publish(topic, frame)


func _deliver_data(sender_id: int, ack_topic: String, channel: int, mode: MultiplayerPeer.TransferMode, seq: int, payload: PackedByteArray) -> void:
	if payload.is_empty():
		return
	if mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE and seq > 0:
		# Acknowledge immediately even if duplicate so sender stops retrying.
		_send_frame(ack_topic, FT_ACK, 0, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, seq, PackedByteArray())
		var st := _ensure_rel(sender_id)
		var expected: int = int(st["rx_next"])
		if seq < expected:
			return
		var rx_buf: Dictionary = st["rx_buf"]
		if not rx_buf.has(seq):
			rx_buf[seq] = {
				"peer": sender_id,
				"channel": channel,
				"mode": mode,
				"data": payload,
			}
		while rx_buf.has(expected):
			_incoming.append(rx_buf[expected])
			rx_buf.erase(expected)
			expected += 1
		st["rx_next"] = expected
	else:
		_incoming.append({
			"peer": sender_id,
			"channel": channel,
			"mode": mode,
			"data": payload,
		})


func _handle_publish_payload(data: PackedByteArray, now: int) -> void:
	if data.size() < HEADER_SIZE or data[0] != MAGIC_0 or data[1] != MAGIC_1:
		return
	var ftype := data[2]
	var flags := data[3]
	var mode_val := flags & 0x03
	var channel := (flags >> 2) & 0x3F
	var sender_id := int(data.decode_u32(4))
	var token := int(data.decode_u32(8))
	var seq := int(data.decode_u32(12))
	if sender_id == _unique_id or sender_id <= 0:
		return

	if _is_host:
		if sender_id < 2:
			return
		match ftype:
			FT_HELLO:
				if _peers.has(sender_id):
					_peers[sender_id] = now
					_send_frame(_peer_topic(sender_id), FT_WELCOME, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
				elif _refuse_new or _peers.size() >= MAX_TRANSPORT_PEERS:
					_send_frame(_peer_topic(sender_id), FT_REJECT, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
				else:
					_peers[sender_id] = now
					_rel.erase(sender_id)
					_ensure_rel(sender_id)
					_send_frame(_peer_topic(sender_id), FT_WELCOME, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
					peer_connected.emit(sender_id)
			FT_DATA:
				if not _peers.has(sender_id) or token != _session_token:
					return
				_peers[sender_id] = now
				_deliver_data(sender_id, _peer_topic(sender_id), channel, _decode_mode(mode_val), seq, data.slice(HEADER_SIZE))
			FT_ACK:
				if _peers.has(sender_id) and token == _session_token and _rel.has(sender_id):
					_peers[sender_id] = now
					var unacked: Dictionary = _rel[sender_id]["unacked"]
					unacked.erase(seq)
			FT_PING:
				if _peers.has(sender_id) and token == _session_token:
					_peers[sender_id] = now
					_send_frame(_peer_topic(sender_id), FT_PONG, 0, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, 0, PackedByteArray())
			FT_BYE:
				if _peers.has(sender_id) and (token == _session_token or token == 0):
					_peers.erase(sender_id)
					_rel.erase(sender_id)
					peer_disconnected.emit(sender_id)
	else:
		if sender_id != 1:
			return
		match ftype:
			FT_WELCOME:
				if _status == MultiplayerPeer.CONNECTION_CONNECTING and token != 0:
					_session_token = token
					_last_host_rx_ms = now
					_last_peer_ping_ms = now
					_rel.erase(1)
					_ensure_rel(1)
					# Mark CONNECTED before emitting peer_connected(1) so SceneMultiplayer's
					# peer_authenticating callback can immediately call send_auth().
					_status = MultiplayerPeer.CONNECTION_CONNECTED
					relay_ready.emit(current_endpoint)
					peer_connected.emit(1)
			FT_REJECT:
				if _status == MultiplayerPeer.CONNECTION_CONNECTING:
					_fail_relay("rejected")
			FT_DATA:
				if _status != MultiplayerPeer.CONNECTION_CONNECTED or token != _session_token:
					return
				_last_host_rx_ms = now
				_deliver_data(1, _host_topic, channel, _decode_mode(mode_val), seq, data.slice(HEADER_SIZE))
			FT_ACK:
				if _status == MultiplayerPeer.CONNECTION_CONNECTED and token == _session_token and _rel.has(1):
					_last_host_rx_ms = now
					var unacked: Dictionary = _rel[1]["unacked"]
					unacked.erase(seq)
			FT_PONG:
				if _status == MultiplayerPeer.CONNECTION_CONNECTED and token == _session_token:
					_last_host_rx_ms = now
			FT_BYE:
				if _status == MultiplayerPeer.CONNECTION_CONNECTED and (token == _session_token or token == 0):
					_close_internal(false)


static func _decode_mode(val: int) -> MultiplayerPeer.TransferMode:
	match val:
		0:
			return MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		1:
			return MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
		_:
			return MultiplayerPeer.TRANSFER_MODE_RELIABLE


# --- Minimal MQTT 3.1.1 over WebSocket binary codec ---

func _ws_put(pkt: PackedByteArray) -> Error:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_UNCONFIGURED
	_last_mqtt_tx_ms = Time.get_ticks_msec()
	return _ws.put_packet(pkt)


static func _append_varint(buf: PackedByteArray, length: int) -> void:
	var x := length
	while true:
		var b := x & 0x7F
		x >>= 7
		if x > 0:
			b |= 0x80
		buf.append(b)
		if x == 0:
			break


static func _append_utf8(buf: PackedByteArray, text: String) -> void:
	var raw := text.to_utf8_buffer()
	var n := raw.size()
	buf.append((n >> 8) & 0xFF)
	buf.append(n & 0xFF)
	buf.append_array(raw)


func _send_mqtt_connect() -> Error:
	var client_id := "tc-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var body := PackedByteArray()
	_append_utf8(body, "MQTT")
	body.append(0x04) # Protocol Level 4 = MQTT 3.1.1
	body.append(0x02) # Clean Session = 1
	body.append(0x00) # Keep Alive MSB
	body.append(0x1E) # Keep Alive LSB (30s)
	_append_utf8(body, client_id)
	var pkt := PackedByteArray([0x10])
	_append_varint(pkt, body.size())
	pkt.append_array(body)
	return _ws_put(pkt)


func _send_mqtt_subscribe(topic: String) -> Error:
	var body := PackedByteArray()
	var pid := _sub_packet_id
	_sub_packet_id = (_sub_packet_id % 65000) + 1
	body.append((pid >> 8) & 0xFF)
	body.append(pid & 0xFF)
	_append_utf8(body, topic)
	body.append(0x00) # Requested QoS 0
	var pkt := PackedByteArray([0x82])
	_append_varint(pkt, body.size())
	pkt.append_array(body)
	return _ws_put(pkt)


func _send_mqtt_publish(topic: String, payload: PackedByteArray) -> Error:
	var topic_raw := topic.to_utf8_buffer()
	var rem := 2 + topic_raw.size() + payload.size()
	var pkt := PackedByteArray([0x30]) # PUBLISH, QoS 0, Retain 0
	_append_varint(pkt, rem)
	pkt.append((topic_raw.size() >> 8) & 0xFF)
	pkt.append(topic_raw.size() & 0xFF)
	pkt.append_array(topic_raw)
	pkt.append_array(payload)
	return _ws_put(pkt)


func _drain_mqtt_buffer(now: int) -> void:
	var offset := 0
	var total_size := _rx_buf.size()
	while offset + 2 <= total_size:
		var header := _rx_buf[offset]
		var ptype := (header >> 4) & 0x0F
		var flags := header & 0x0F
		var pos := offset + 1
		var multiplier := 1
		var rem_len := 0
		var complete := false
		var malformed := false
		for _i in 4:
			if pos >= total_size:
				break
			var b := _rx_buf[pos]
			pos += 1
			rem_len += (b & 0x7F) * multiplier
			if (b & 0x80) == 0:
				complete = true
				break
			multiplier *= 128
			if multiplier > 2097152:
				malformed = true
				break
		if malformed:
			_advance_broker("protocol_error")
			return
		if not complete or pos + rem_len > total_size:
			break
		var body_start := pos
		var body_end := pos + rem_len
		offset = body_end

		match ptype:
			2: # CONNACK
				if rem_len >= 2 and _rx_buf[body_start + 1] == 0:
					if not _mqtt_sub_sent:
						_mqtt_sub_sent = true
						var sub_topic := _host_topic if _is_host else _peer_topic(_unique_id)
						_send_mqtt_subscribe(sub_topic)
				else:
					_advance_broker("connack_refused")
					return
			9: # SUBACK
				if rem_len >= 3 and _rx_buf[body_start + 2] != 0x80:
					_mqtt_ready = true
					relay_connected = true
					if _is_host:
						relay_ready.emit(current_endpoint)
					else:
						_last_hello_ms = now
						_send_frame(_host_topic, FT_HELLO, 0, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 0, PackedByteArray())
				else:
					_advance_broker("suback_refused")
					return
			3: # PUBLISH
				if rem_len >= 2:
					var tlen := (_rx_buf[body_start] << 8) | _rx_buf[body_start + 1]
					var p_idx := body_start + 2 + tlen
					var qos := (flags >> 1) & 0x03
					if qos > 0:
						p_idx += 2
					if p_idx <= body_end:
						_handle_publish_payload(_rx_buf.slice(p_idx, body_end), now)
			13: # PINGRESP
				pass
			_:
				pass
		if _status == MultiplayerPeer.CONNECTION_DISCONNECTED or _ws == null:
			return
	if offset > 0:
		if offset >= total_size:
			_rx_buf.clear()
		else:
			_rx_buf = _rx_buf.slice(offset)
