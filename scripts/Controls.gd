extends RefCounted

## Semantic InputMap actions & persistent key rebinding for TOTALLY EARTHLING!
const KEY_BINDINGS := {
	"move_forward": [KEY_W],
	"move_back": [KEY_S],
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"interact": [KEY_E],
	"drop_item": [KEY_G],
	"defend_tuck": [KEY_SHIFT],
	"stance_low": [KEY_C],
	"stance_high": [KEY_SPACE],
	"ping_wheel": [KEY_Q],
	"mishap_brace": [KEY_SPACE],
	"face_fix": [KEY_F],
	"legs_stomp": [KEY_E],
	"legs_listen": [KEY_X],
	"voice_ptt": [KEY_V],
	"mute_all": [KEY_M],
}

const ALIAS_KEYS := {
	"stance_low": [KEY_CTRL],
	"ping_wheel": [KEY_Z],
	"mishap_brace": [KEY_B],
	"legs_stomp": [KEY_F],
}

const MOUSE_BINDINGS := {
	"ping_wheel": [MOUSE_BUTTON_MIDDLE],
	"face_fix": [MOUSE_BUTTON_RIGHT],
	"legs_stomp": [MOUSE_BUTTON_LEFT],
	"legs_listen": [MOUSE_BUTTON_RIGHT],
}

const REBINDABLE := [
	["interact", "상호작용 · 검사 · 발구르기"],
	["face_fix", "표정 수리"],
	["drop_item", "상품 반납"],
	["defend_tuck", "손 숨기기 · 방어막"],
	["stance_low", "아래칸 · 버티기"],
	["stance_high", "위칸"],
	["ping_wheel", "핀 · 의견 휠 · 단서"],
	["mishap_brace", "돌발 대처"],
]

const FORBIDDEN := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_1, KEY_2, KEY_3, KEY_F1, KEY_ALT]


static func install() -> void:
	for action in KEY_BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		_sync_action(action, int(KEY_BINDINGS[action][0]))


static func load_saved() -> void:
	for row in REBINDABLE:
		var action: String = row[0]
		var fallback: int = int(KEY_BINDINGS[action][0])
		var saved: int = int(GameProfile.setting("key_" + action, fallback))
		if saved <= 0 or saved in FORBIDDEN:
			saved = fallback
		_sync_action(action, saved)


static func _sync_action(action: String, primary: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	var codes: Array = [primary]
	for extra in ALIAS_KEYS.get(action, []):
		if int(extra) not in codes:
			codes.append(int(extra))
	for code in codes:
		var ev := InputEventKey.new()
		ev.keycode = code
		InputMap.action_add_event(action, ev)
	for btn in MOUSE_BINDINGS.get(action, []):
		var mev := InputEventMouseButton.new()
		mev.button_index = btn
		InputMap.action_add_event(action, mev)


static func key_for(action: String) -> int:
	var fallback: int = int(KEY_BINDINGS.get(action, [KEY_NONE])[0])
	if not InputMap.has_action(action):
		return fallback
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return int(ev.keycode)
	return fallback


static func _claimed_by_other(action: String, code: int) -> bool:
	for row in REBINDABLE:
		var other: String = row[0]
		if other != action and key_for(other) == code:
			return true
	return false


static func matches_key(action: String, code: int) -> bool:
	if code == key_for(action):
		return true
	for alias in ALIAS_KEYS.get(action, []):
		if code == int(alias) and not _claimed_by_other(action, code):
			return true
	return false


static func is_pressed(action: String) -> bool:
	if Input.is_key_pressed(key_for(action)):
		return true
	for alias in ALIAS_KEYS.get(action, []):
		var code := int(alias)
		if not _claimed_by_other(action, code) and Input.is_key_pressed(code):
			return true
	return false


static func rebind(action: String, code: int) -> bool:
	if not KEY_BINDINGS.has(action) or code <= 0 or code in FORBIDDEN:
		return false
	_sync_action(action, code)
	GameProfile.set_option("key_" + action, code)
	return true


static func reset_all() -> void:
	for row in REBINDABLE:
		var action: String = row[0]
		var fallback: int = int(KEY_BINDINGS[action][0])
		_sync_action(action, fallback)
		GameProfile.set_option("key_" + action, fallback)


static func key_label(action: String) -> String:
	var code := key_for(action)
	match code:
		KEY_SPACE: return "Space"
		KEY_SHIFT: return "Shift"
		KEY_CTRL: return "Ctrl"
		KEY_TAB: return "Tab"
		KEY_LEFT: return "←"
		KEY_RIGHT: return "→"
		KEY_UP: return "↑"
		KEY_DOWN: return "↓"
	var text := OS.get_keycode_string(code)
	return text if not text.is_empty() else "?"


static func is_classic_legs() -> bool:
	return bool(GameProfile.setting("classic_legs", false))


static func is_stance_toggle() -> bool:
	return bool(GameProfile.setting("stance_toggle", false))
