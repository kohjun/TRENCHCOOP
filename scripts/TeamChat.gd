extends Control

const UI = preload("res://scripts/Sticker.gd")
signal room_message(sender: String, message: String)
var main: Node
var history := PackedStringArray()
var editing := false
var _entry: LineEdit
var _log: Label
var _remaining := 0.0
var _last := {}


func _ready() -> void:
	theme = GameProfile.ui_theme
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var stack := UI.column(self,6)
	stack.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	stack.grow_vertical = GROW_DIRECTION_BEGIN
	stack.offset_left = 24
	stack.offset_bottom = -106
	stack.custom_minimum_size.x = 424
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	_log = UI.label(stack,"",18,UI.PAPER)
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.add_theme_stylebox_override("normal",UI.box(Color("#21162bdc"),10,0,10))
	_entry = UI.entry(stack,"단서를 입력하고 Enter로 보내세요","",55)
	_entry.text_submitted.connect(_send)
	reset()


func reset() -> void:
	_finish_edit()
	_last.clear()
	_log.hide()
	_remaining = 0
	history.clear()
	_log.text = ""


func _finish_edit() -> void:
	if editing:
		main.input_blocked = false
	editing = false
	_entry.clear()
	_entry.hide()


func _process(dt: float) -> void:
	if main.match_ended or not main.playing:
		if editing or not history.is_empty():
			reset()
		return
	_remaining -= dt
	_log.visible = not history.is_empty() and (editing or _remaining > 0.0)


func _input(event: InputEvent) -> void:
	if not main.playing or main.match_ended or NetworkManager.is_solo:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if editing and event.keycode == KEY_ESCAPE:
		_finish_edit()
		get_viewport().set_input_as_handled()
	elif not editing and not main.input_blocked and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		editing = true
		main.input_blocked = true
		_entry.show()
		_entry.grab_focus()
		get_viewport().set_input_as_handled()


func _send(message: String) -> void:
	_finish_edit()
	if NetworkManager.match_active and not NetworkManager.is_solo and not message.strip_edges().is_empty():
		_submit.rpc_id(1,message.left(55))


func send_room_message(message: String) -> void:
	if not NetworkManager.match_active and not NetworkManager.is_solo and not message.strip_edges().is_empty():
		_submit.rpc_id(1, message.left(55), true)


@rpc("any_peer", "call_local", "reliable")
func _submit(message: String, in_room := false) -> void:
	if not multiplayer.is_server() or NetworkManager.is_solo or in_room == NetworkManager.match_active:
		return
	if not in_room and (not main.playing or main.match_ended):
		return
	var id := multiplayer.get_remote_sender_id()
	var now := Time.get_ticks_msec()
	if not NetworkManager.peer_roles.has(id) or now-int(_last.get(id,-500)) < 350:
		return
	var clean := message.left(55).replace("\n"," ").replace("\r"," ").replace("\t"," ").strip_edges()
	if clean.is_empty():
		return
	_last[id] = now
	_relay.rpc(str(NetworkManager.peer_names[id]),clean,in_room)


@rpc("authority","call_local","reliable")
func _relay(sender: String, message: String, in_room := false) -> void:
	if in_room:
		if not main.playing and not NetworkManager.match_active:
			room_message.emit(sender, message)
		return
	if not main.playing or main.match_ended:
		return
	history.append(sender + "   " + message)
	if history.size() > 4:
		history.remove_at(0)
	_log.text = "\n".join(history)
	_remaining = 7.0
	SoundFX.play_click()
