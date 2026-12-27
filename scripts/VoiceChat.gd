extends Node

## Room-only voice. Nothing is recorded or stored on disk.
signal status_changed

enum Mode { OFF, LISTEN, PTT }
enum Problem { NONE, UNPLUGGED, DENIED }
const UI = preload("res://scripts/Sticker.gd")
const RATE := 16000
const BLOCK := 320 # 20 ms per independent mono datagram
const FRAME_MS := 20
const BURST := 6

var mode := 0
var voice_volume := .8
var mic_volume := .85
var mic_device := "Default"
var coat_filter := true
var _problem := Problem.NONE
var _sending := false
var _samples := PackedVector2Array()
var _input_block := 0
var _last_input := 0
var _next_device_check := 0
var _error_until := 0

# Only the host knows which peers to forward to. Participants never supply
# a speaker ID in an upstream packet.
var _modes := {}
var _budget := {}
var _players := {}
var _active := {}
var _dsp := {}
var _panel: PanelContainer
var _speakers: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var stored: int = GameProfile.setting("voice_mode", Mode.OFF)
	mode = stored if stored in Mode.values() else Mode.OFF
	voice_volume = clampf(GameProfile.setting("voice_volume", .8), 0., 1.)
	mic_volume = clampf(GameProfile.setting("mic_volume", .85), 0., 1.)
	mic_device = GameProfile.setting("mic_device", "Default")
	coat_filter = bool(GameProfile.setting("coat_filter", true))
	NetworkManager.peers_changed.connect(_roster)
	SoundFX.mute_changed.connect(_mute)
	if DisplayServer.get_name() != "headless":
		get_window().focus_exited.connect(_stop_input)
		get_window().close_requested.connect(_stop_input)
		_build_chip()
	if mode == Mode.PTT and not devices().has(mic_device):
		_problem = Problem.UNPLUGGED


func _exit_tree() -> void:
	_stop_input()


func set_mode(index: int) -> void:
	if index not in Mode.values():
		return
	mode = index
	_stop_input()
	if mode == Mode.OFF:
		_silence()
	elif mode == Mode.PTT and not devices().has(mic_device):
		_problem = Problem.UNPLUGGED
	_roster()
	_error_until = 0
	GameProfile.set_option("voice_mode", mode)
	status_changed.emit()


func set_voice_volume(value: float) -> void:
	voice_volume = clampf(value, 0., 1.)
	if voice_volume == 0.:
		_silence()
	else:
		for player: AudioStreamPlayer in _players.values():
			player.volume_linear = voice_volume
	GameProfile.set_option("voice_volume", voice_volume)


func set_mic_volume(value: float) -> void:
	mic_volume = clampf(value, 0., 1.)
	if mic_volume == 0.:
		_stop_input()
	GameProfile.set_option("mic_volume", mic_volume)
	status_changed.emit()


func set_device(value: String) -> void:
	if not devices().has(value):
		return
	_stop_input()
	_error_until = 0
	_problem = Problem.NONE
	mic_device = value
	GameProfile.set_option("mic_device", mic_device)
	status_changed.emit()


func set_coat_filter(enabled: bool) -> void:
	coat_filter = enabled
	if not enabled:
		_dsp.clear()
	GameProfile.set_option("coat_filter", coat_filter)
	status_changed.emit()


func devices() -> PackedStringArray:
	var found := AudioServer.get_input_device_list()
	if not found.has("Default"):
		found.insert(0,"Default")
	return found


func status_text() -> String:
	if mode == Mode.OFF:
		return tr("음성 채팅 꺼짐")
	if mode == Mode.LISTEN:
		return tr("듣기 전용")
	if mic_volume <= 0. or SoundFX.muted:
		return tr("입력 음소거")
	if _problem == Problem.UNPLUGGED:
		return tr("마이크를 연결하고 다시 시도하세요")
	if _problem == Problem.DENIED:
		return tr("마이크를 사용할 수 없어요. 입력 장치와 권한을 확인하세요.")
	if _sending:
		return tr("마이크 사용 중")
	return tr("V를 누르고 말하기")


func _online() -> bool:
	return not NetworkManager.is_solo and multiplayer.has_multiplayer_peer() \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED \
		and NetworkManager.peer_names.has(multiplayer.get_unique_id())


func is_speaking(id: int) -> bool:
	if not _online():
		return false
	if id == multiplayer.get_unique_id():
		return _sending
	return _active.has(id) and Time.get_ticks_msec() - int(_active[id]) < 270


func _roster() -> void:
	if not _online():
		_stop_input()
		_silence()
		_modes.clear()
		_budget.clear()
		_error_until = 0
		return
	for id in _players.keys():
		if not NetworkManager.peer_names.has(id):
			_forget(id)
	if multiplayer.is_server():
		for id in _modes.keys():
			if not NetworkManager.peer_names.has(id):
				_modes.erase(id)
				_budget.erase(id)
		_modes[1] = mode
	else:
		_subscribe.rpc_id(1, mode)


func _mute(quiet: bool) -> void:
	if quiet:
		_stop_input()
		_silence()
	status_changed.emit()


func _typing() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo or event.keycode != KEY_V:
		return
	if not event.pressed:
		_stop_input()
	elif not event.is_command_or_control_pressed() and not event.alt_pressed and not _typing():
		_begin_input()


func _begin_input() -> void:
	if _sending or mode != Mode.PTT or mic_volume == 0. or SoundFX.muted or not _online():
		return
	if DisplayServer.get_name() == "headless" or not get_window().has_focus():
		return
	if not devices().has(mic_device):
		_error(Problem.UNPLUGGED)
		return
	AudioServer.input_device = mic_device
	if AudioServer.set_input_device_active(true) != OK:
		_error(Problem.DENIED)
		return
	_sending = true
	_problem = Problem.NONE
	_error_until = 0
	_last_input = Time.get_ticks_msec()
	_next_device_check = _last_input + 1000
	_input_block = 0
	status_changed.emit()


func _stop_input() -> void:
	_input_block = 0
	_samples.clear()
	if _sending:
		_sending = false
		AudioServer.set_input_device_active(false)
		status_changed.emit()


func _error(reason: Problem) -> void:
	_problem = reason
	_error_until = Time.get_ticks_msec() + 3500
	_stop_input()
	status_changed.emit()


func _poll_input(now: int) -> void:
	if not _online() or _typing() or not Input.is_key_pressed(KEY_V) or not get_window().has_focus():
		_stop_input()
		return
	# WASAPI may apply a device change on the next audio thread tick.
	# Never forward samples until the selected input is confirmed.
	if AudioServer.input_device != mic_device:
		if _input_block > 0 or now - _last_input > 1250:
			_error(Problem.UNPLUGGED)
		return
	if _input_block == 0:
		_input_block = maxi(1, roundi(AudioServer.get_input_mix_rate() * .02))
		var old := AudioServer.get_input_frames_available()
		if old > 0:
			AudioServer.get_input_frames(old)
		return
	if now >= _next_device_check:
		_next_device_check = now + 1000
		if not devices().has(mic_device):
			_error(Problem.UNPLUGGED)
			return
	var count := AudioServer.get_input_frames_available()
	if count <= 0:
		if now - _last_input > 1250:
			_error(Problem.DENIED)
		return
	_last_input = now
	_feed(AudioServer.get_input_frames(count))


func _feed(input: PackedVector2Array) -> void:
	if _input_block <= 0:
		return
	_samples.append_array(input)
	# Bound catch-up after a frame stall. Old speech should never lag behind
	# a rapidly changing callout.
	var n := _samples.size() / _input_block
	for index in range(maxi(0, n - 4), n):
		var samples := _samples.slice(index * _input_block, (index + 1) * _input_block)
		_submit_frame(_encode(samples, mic_volume))
	if n:
		_samples = _samples.slice(n * _input_block)


# Average each source interval to downsample 44.1/48/96 kHz. Compand with a
# square root to give soft speech more precision in the 8-bit payload.
static func _encode(samples: PackedVector2Array, gain: float) -> PackedByteArray:
	var block := PackedByteArray()
	if samples.is_empty():
		return block
	block.resize(BLOCK)
	var step := samples.size() / float(BLOCK)
	for i in BLOCK:
		var begin := floori(i * step)
		var end := maxi(begin + 1, floori((i + 1) * step))
		var sum := 0.
		for j in range(begin, end):
			sum += samples[j].x + samples[j].y
		var x := clampf(sum * gain * .5 / (end - begin), -1., 1.)
		block[i] = 128 + roundi(signf(x) * sqrt(absf(x)) * 127.)
	return block


static func _decode(block: PackedByteArray) -> PackedVector2Array:
	var frames := PackedVector2Array()
	if block.size() != BLOCK:
		return frames
	frames.resize(BLOCK)
	for i in BLOCK:
		var x := (maxi(1, block[i]) - 128) / 127.
		var y := x * absf(x)
		frames[i] = Vector2(y, y)
	return frames


# Role-aware trenchcoat fabric muffling (16 kHz mono -> stereo).
# Head speaks clearly outside the collar; Arms sounds muffled through wool;
# Legs sounds deeper through the hem with a playful subtle alien warble.
static func filter_frames(frames: PackedVector2Array, role: int, state: Array) -> PackedVector2Array:
	if frames.is_empty() or role <= 0 or role > 2:
		return frames
	if state.size() < 3:
		state.assign([0., 0., 0.])
	var alpha := .36 if role == 1 else .25
	var makeup := 1.16 if role == 1 else 1.24
	var warble := .0 if role == 1 else .045
	var phase_step := TAU * 190. / float(RATE)
	var y1: float = state[0]
	var y2: float = state[1]
	var phase: float = state[2]
	var out := PackedVector2Array()
	out.resize(frames.size())
	for i in frames.size():
		var x: float = frames[i].x
		y1 += alpha * (x - y1)
		y2 += alpha * (y1 - y2)
		var sample := y2 * makeup
		if warble > 0.:
			phase = fmod(phase + phase_step, TAU)
			sample = sample * (1. - warble) + (sample * sin(phase)) * warble
		sample = clampf(sample, -1., 1.)
		out[i] = Vector2(sample, sample)
	state[0] = y1
	state[1] = y2
	state[2] = phase
	return out


func _apply_coat_filter(id: int, frames: PackedVector2Array) -> PackedVector2Array:
	if not coat_filter or not NetworkManager.match_active or NetworkManager.preparing:
		return frames
	var role := int(NetworkManager.peer_roles.get(id, -1))
	if role != 1 and role != 2:
		return frames
	if not _dsp.has(id):
		_dsp[id] = [0., 0., 0.]
	return filter_frames(frames, role, _dsp[id])


@rpc("any_peer","call_remote","reliable")
func _subscribe(choice: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if _online() and multiplayer.is_server() and NetworkManager.peer_names.has(id) and choice in Mode.values():
		_modes[id] = choice


func _submit_frame(data: PackedByteArray) -> void:
	if not _online() or mode != Mode.PTT or SoundFX.muted or mic_volume <= 0. or data.size() != BLOCK:
		return
	if multiplayer.is_server():
		_route(1, data)
	else:
		_upstream.rpc_id(1, data)


@rpc("any_peer","call_remote","unreliable_ordered",1)
func _upstream(data: PackedByteArray) -> void:
	_route(multiplayer.get_remote_sender_id(), data)


func _route(id: int, data: PackedByteArray) -> void:
	if not _online() or not multiplayer.is_server() or data.size() != BLOCK:
		return
	if not NetworkManager.peer_names.has(id) or _modes.get(id) != Mode.PTT:
		return
	# Token bucket allows one small burst on a slow render frame.
	var now := Time.get_ticks_msec()
	var credit := mini(BURST * FRAME_MS, now - int(_budget.get(id, now - BURST * FRAME_MS)))
	if credit < FRAME_MS:
		return
	_budget[id] = now - credit + FRAME_MS
	for receiver in _modes:
		if receiver == id or _modes[receiver] == Mode.OFF:
			continue
		if receiver == 1:
			_play(id, data)
		else:
			_downstream.rpc_id(receiver, id, data)


@rpc("authority","call_remote","unreliable_ordered",1)
func _downstream(id: int, data: PackedByteArray) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_play(id, data)


func _play(id: int, data: PackedByteArray) -> void:
	if not _online() or mode == Mode.OFF or SoundFX.muted or voice_volume == 0. or data.size() != BLOCK:
		return
	if not NetworkManager.peer_names.has(id) or id == multiplayer.get_unique_id():
		return
	var now := Time.get_ticks_msec()
	if not _players.has(id):
		var output := AudioStreamPlayer.new()
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = RATE
		generator.buffer_length = .16
		output.stream = generator
		output.volume_linear = voice_volume
		add_child(output)
		output.play()
		_players[id] = output
	var player: AudioStreamPlayer = _players[id]
	var queue := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if queue == null:
		return
	if not _active.has(id) or now - _active[id] > 250:
		var lead := PackedVector2Array()
		lead.resize(BLOCK * 2)
		queue.push_buffer(lead)
	if queue.push_buffer(_apply_coat_filter(id, _decode(data))):
		_active[id] = now


func _forget(id: int) -> void:
	var output: AudioStreamPlayer = _players[id]
	output.stop()
	output.queue_free()
	_players.erase(id)
	_active.erase(id)
	_dsp.erase(id)


func _silence() -> void:
	for id in _players.keys():
		_forget(id)
	_dsp.clear()


func _build_chip() -> void:
	var hud := CanvasLayer.new()
	hud.layer = 13
	add_child(hud)
	_panel = PanelContainer.new()
	_panel.theme = GameProfile.ui_theme
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel",UI.box(Color("#241631eb"),14,2,7))
	hud.add_child(_panel)
	var row := UI.row(_panel, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.image(row,"audio_speaker",26)
	_speakers = UI.label(row,"",18,UI.MINT)
	_speakers.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_panel.hide()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _sending:
		_poll_input(now)
	if not _sending and _players.is_empty() and _error_until <= now:
		if _panel:
			_panel.hide()
		return
	var names := PackedStringArray()
	if _sending:
		names.append("V  " + str(NetworkManager.peer_names.get(multiplayer.get_unique_id(), "")))
	for id in _players.keys():
		var age := now - int(_active.get(id, 0))
		if age > 500:
			_forget(id)
		elif age < 270 and NetworkManager.peer_names.has(id):
			names.append(NetworkManager.peer_names[id])
	if _panel:
		# In the mart the bottom center is reserved for the task and controls.
		# Stack names at the edge even if all three players talk at once.
		var stack := NetworkManager.match_active and not NetworkManager.preparing
		var separator := "\n" if stack else "   ·   "
		var caption := status_text() if now < _error_until else separator.join(names)
		if _speakers.text != caption:
			_speakers.text = caption
			_panel.reset_size()
		_panel.visible = not _speakers.text.is_empty()
		var y := 100. if NetworkManager.preparing else get_viewport().get_visible_rect().size.y - _panel.size.y - 20.
		_panel.position = Vector2(20, y)
