extends Node

## Tests the live ENet voice path without opening a hardware input.
const SEATS := ["host","one","two"]
var seat: String
var folder: String
var stage := "init"
var block: PackedByteArray
var failed := false
@onready var net := NetworkManager
@onready var voice := VoiceChat


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not OS.has_feature("editor"):
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or args[0] not in SEATS or not args[2].begins_with("voice-") or not args[2].trim_prefix("voice-").is_valid_hex_number():
		get_tree().quit(1)
		return
	seat = args[0]
	folder = "res://.shots/" + args[2] + "/"
	net.session_interrupted.connect(net.leave_session)
	get_tree().create_timer(34.).timeout.connect(func(): _check(false,"deadline"))
	_run.call_deferred(args[1].to_int())


func _check(ok: bool, reason: String) -> void:
	if not ok and not failed:
		failed = true
		push_error("Voice " + seat + " at " + stage + " failed " + reason)
		get_tree().quit(1)


func _mark(key: String, value := "ok") -> void:
	var handle := FileAccess.open(folder + key, FileAccess.WRITE)
	handle.store_string(value)
	handle.close()


func _wait(key: String) -> void:
	while not FileAccess.file_exists(folder + key) or FileAccess.get_file_as_string(folder + key).is_empty():
		await get_tree().process_frame


func _barrier(label: String) -> void:
	stage = label
	_mark(label + seat)
	for s in SEATS:
		await _wait(label + s)
	print(seat, " ", label)


func _codec() -> void:
	for hz in [44100,48000,96000]:
		var source := PackedVector2Array()
		for i in int(hz / 50.):
			var y := .7 * sin(TAU * 500. * i / hz)
			source.append(Vector2(y, y))
		block = voice._encode(source, .9)
		var decoded: PackedVector2Array = voice._decode(block)
		_check(block.size() == 320 and decoded.size() == 320, "20 ms frames")
		var diff := 0.
		for i in decoded.size():
			var center: float = (i + .5) / 16000. - .5 / hz
			diff += absf(decoded[i].x - .63 * sin(TAU * 500. * center))
		_check(diff / 320. < .03, "signal fidelity")
	_check(voice._decode(block.slice(0, 10)).is_empty(), "bad frame")


func _effects() -> void:
	# Inspect synthesis events. The headless mixer has no output stream.
	_check(SoundFX._silent and SoundFX._playback == null, "dummy audio")
	SoundFX._silent = false
	var seat := NetworkManager.local_role
	SoundFX.private_world = true
	for role in 3:
		NetworkManager.local_role = role
		SoundFX.play_stomp()
		_check(SoundFX._voices.size() == (4 if role == 2 else 0), "only Legs hear the positioning pulse")
		SoundFX._voices.clear()
	NetworkManager.local_role = seat
	SoundFX.private_world = false
	SoundFX.play_cart()
	SoundFX.play_skid()
	_check(SoundFX._voices.size() == 12, "cart and skid cues")
	SoundFX._voices.clear()
	SoundFX._silent = true


func _settings() -> void:
	voice._build_chip()
	_check(voice.mode == 0 and not voice._sending, "default off")
	_check(voice.devices().has("Default"), "default device")
	GameProfile.save_path = folder + "profile-" + seat + ".cfg"
	GameProfile.temporary = false
	voice.set_device("missing-mic-test")
	voice.set_mode(44)
	_check(voice.mic_device == "Default" and voice.mode == 0, "invalid options")
	voice.mic_device = "stale-mic-test"
	voice.set_mode(2)
	_check(voice._problem == voice.Problem.UNPLUGGED, "unplugged input")
	voice.set_device("Default")
	voice._error(voice.Problem.DENIED)
	_check(not voice._sending and voice._problem == voice.Problem.DENIED, "permission denial")
	voice.set_device("Default")
	_check(voice._problem == voice.Problem.NONE, "select again")
	voice.set_mic_volume(.4)
	voice.set_voice_volume(.65)
	SoundFX.set_gain("music", .25)
	SoundFX.set_gain("effects", .6)
	SoundFX.set_master_gain(.55)
	var stored := ConfigFile.new()
	_check(stored.load(GameProfile.save_path) == OK, "reopen")
	for pair in [["master",.55],["music",.25],["effects",.6],["mic_volume",.4],["voice_volume",.65],["voice_mode",2]]:
		_check(stored.get_value("options", pair[0]) == pair[1], "persist " + pair[0])
	_check(absf(AudioServer.get_bus_volume_linear(0) - .55) < .001, "master gain")
	voice.set_mode(0)


func _until_subscribed(choices: Dictionary) -> void:
	if seat != "host":
		return
	for name in choices:
		var id: int = net.peer_names.find_key(name)
		while voice._modes.get(id) != choices[name]:
			await get_tree().process_frame


func _send_sequence(label: String, sender: String, listeners: Array) -> void:
	stage = label
	var source: int = net.peer_names.find_key(sender)
	var before: int = voice._active.get(source, -1)
	await _barrier(label + "Begin")
	if seat == sender:
		for i in 8:
			voice._submit_frame(block)
			await get_tree().create_timer(.022).timeout
		_mark(label)
	await _wait(label)
	await get_tree().create_timer(.055).timeout
	if seat in listeners:
		_check(voice._active.get(source,-1) > before and voice.is_speaking(source), "audible remote")
		_check(voice._panel.visible and voice._speakers.text.contains(sender), "speaker shown")
		if not voice._players.has(source):
			return
		_check(absf(voice._players[source].volume_linear - .65) < .0001,"gain")
	else:
		_check(voice._active.get(source,-1) <= before, "no loopback, muted or disabled")
	await _barrier(label + "End")


func _overlap() -> void:
	voice._silence()
	await _barrier("overlapBegin")
	var source := PackedVector2Array()
	for i in 960:
		var frame := .5 * sin(TAU * (SEATS.find(seat)+1) * 200. * i / 48000.)
		source.append(Vector2(frame,frame))
	# Exercise partial capture frames, host forwarding and simultaneous
	# playback on all three peers, without opening a real microphone.
	voice._input_block = source.size()
	for i in 10:
		voice._feed(source.slice(0,400))
		_check(voice._samples.size() == 400, "buffer partial packet")
		voice._feed(source.slice(400))
		_check(voice._samples.is_empty(), "complete packet")
		await get_tree().create_timer(.022).timeout
	voice._stop_input()
	_check(voice._players.size() == 2, "two remote streams")
	for name in SEATS:
		_check(voice._speakers.text.contains(name) == (name != seat), "speaker roster")
	_check(voice._panel.size.x < 300. and voice._panel.size.y < 100., "compact indicator")
	await _barrier("overlapEnd")
	await get_tree().create_timer(.58).timeout
	_check(voice._players.is_empty() and not voice._panel.visible, "inactive streams reclaimed")


func _run(port: int) -> void:
	_codec()
	_effects()
	_settings()
	if seat == "host":
		_check(net.host_game(port, seat) == OK, "create")
		_check(voice._online(), "host online before peer")
		_mark("invite", net.invite_string("127.0.0.1"))
	else:
		await _wait("invite")
		_check(net.join_game(FileAccess.get_file_as_string(folder + "invite"), port, seat) == OK, "join")
	while net.peer_names.size() != 3:
		await get_tree().process_frame
	_check(not net.preparing and not net.match_active and voice._online(), "voice before launch")
	var choices := {"host":0, "one":2, "two":1}
	voice.set_mode(choices[seat])
	await _until_subscribed(choices)
	await _send_sequence("lobby","one",["two"])
	voice._silence()
	await _barrier("guard")
	if seat == "two":
		voice._upstream.rpc_id(1,block)
	elif seat == "one":
		voice._upstream.rpc_id(1,block.slice(0,150))
	await get_tree().create_timer(.22).timeout
	_check(voice._players.is_empty(),"listen-only & malformed upstream rejection")
	voice.set_mode(2)
	await _until_subscribed({"host":2,"one":2,"two":2})
	var field := LineEdit.new()
	add_child(field)
	field.grab_focus()
	_check(voice._typing(), "chat owns keyboard")
	var key := InputEventKey.new()
	key.keycode = KEY_V
	key.pressed = true
	voice._input(key)
	_check(not voice._sending, "typing V leaves microphone inactive")
	field.release_focus()
	field.queue_free()
	if seat == "one":
		voice.set_mic_volume(0.)
	await _send_sequence("micMuted","one",[])
	voice.set_mic_volume(.4)
	if seat == "two":
		SoundFX.toggle_mute()
	await _send_sequence("masterMuted","host",["one"])
	if seat == "two":
		SoundFX.toggle_mute()
		voice.set_voice_volume(0.)
	await _send_sequence("playbackMuted","one",["host"])
	voice.set_voice_volume(.65)
	net.set_ready(true)
	if seat == "host":
		while not net.can_start_match():
			await get_tree().process_frame
		net.start_multiplayer_match()
	while not net.preparing:
		await get_tree().process_frame
	await _send_sequence("prep","two",["one","host"])
	for i in 3:
		if SEATS[i] == seat:
			net.choose_role(net.STACK_ORDER[i])
		while net.role_plan[i] == 0:
			await get_tree().process_frame
	net.confirm_roles()
	while net.stack_ids.size() != 3:
		await get_tree().process_frame
	if seat == "two":
		net.buckle()
	while not net.buckled:
		await get_tree().process_frame
	if seat == "host":
		net.enter_mart()
	while not net.match_active:
		await get_tree().process_frame
	await _send_sequence("mart","host",["one","two"])
	await _overlap()
	if seat == "host":
		net.regroup()
	while not net.preparing:
		await get_tree().process_frame
	_check(net.role_plan == [0,0,0] and net.role_votes.is_empty(), "regroup clears agreement without leaving voice")
	await _send_sequence("retry","one",["host","two"])
	if seat == "host":
		net.leave_session()
	while not net.is_solo:
		await get_tree().process_frame
	_check(voice._players.is_empty() and voice._modes.is_empty() and not voice._sending,"disconnect cleanup")
	print("PASS voice ", seat)
	get_tree().quit()
