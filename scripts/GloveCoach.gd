extends VBoxContainer

## Keep a local memory of gestures, never of sensory results. Any order works.
## Neither a grip nor a click is a demonstration of temperature or weight.
const UI = preload("res://scripts/Sticker.gd")
const Mark = preload("res://scripts/GestureMark.gd")
const LESSONS := ["press","lift","rub","shake"]
var _tried := {}
var _recent := ""
var _linger := 0.
var _row: HBoxContainer
var _line: Label
var _mouse: Mark
var _mode := ""
var solo_practice := false
var _shaken := false
var heard := false


func _ready() -> void:
	add_theme_constant_override("separation",4)
	_row = UI.row(self,12)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_mouse = Mark.new()
	_mouse.custom_minimum_size = Vector2(58,48)
	_row.add_child(_mouse)
	_line = UI.label(_row,"",26,UI.PAPER,true)
	_line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_row.hide()


func reset_lessons() -> void:
	_tried.clear()
	new_grip()


func new_grip() -> void:
	heard = false
	_recent = ""
	_shaken = false
	_linger = 0.
	_mode = ""


func heard_demo() -> void:
	# ParcelRelay plays the last shake only once on switching to Legs.
	if not _shaken:
		return
	heard = true
	_shaken = false
	if _recent == "shake":
		_linger = 0.


func gesture(action: String, _strength: float, pitch: float) -> void:
	if not is_visible_in_tree() or not action in LESSONS:
		return
	# GloveSense reports downward pressure at a lower pitch. Only a pull
	# upwards demonstrates weight.
	if action == "lift" and pitch < 1.:
		return
	if action == "shake":
		_shaken = true
	if not _tried.has(action) or (action == "shake" and solo_practice):
		_recent = action
		_linger = 1.65
	_tried[action] = true


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_linger = maxf(0.,_linger-delta)
	var motion := _recent if _linger > 0. else ""
	var demonstrating := not motion.is_empty()
	if not demonstrating:
		for step in LESSONS:
			if not _tried.has(step):
				motion = step
				break
		if motion.is_empty() and solo_practice and _shaken:
			motion = "listen"
	var mode := motion + str(demonstrating) + GameProfile.language
	if _mode == mode:
		return
	_mode = mode
	_row.visible = not motion.is_empty()
	if _row.visible:
		_mouse.motion = motion
		_mouse.visible = motion != "listen"
		_line.text = _tip(motion,demonstrating,GameProfile.language == "en")
		_row.accessibility_name = _line.text


func _tip(motion: String, response: bool, en: bool) -> String:
	match motion:
		"press":
			if response:
				return "Cold makes your fingertips shiver. Warmth pulses slowly." if en else "차가우면 손끝이 잘게 떨려요. 따뜻하면 주황빛이 천천히 뛰어요."
			return "Hold the right button. Watch your fingertips." if en else "오른쪽 버튼을 꾹 누르고 손끝을 봐요."
		"lift":
			if response:
				return "Light things float up. Heavy ones pull your wrists down." if en else "가벼우면 쑥 올라가고, 무거우면 손목이 처져요."
			return "Drag up with the left button. How heavy is it?" if en else "왼쪽 버튼으로 위로 끌어 봐요. 얼마나 무거울까요?"
		"rub":
			if response:
				return "Smooth glides under your fingers. Stiff catches." if en else "매끈하면 쓱 미끄러지고, 빳빳하면 손끝이 걸려요."
			return "Drag sideways with the left button. Does it catch?" if en else "왼쪽 버튼으로 옆으로 쓸어 봐요. 손끝에 걸리나요?"
		"shake":
			if not response:
				return "Hold left and shake it quickly so Legs can listen." if en else "왼쪽 버튼을 누르고 빠르게 흔들어 다리에게 들려줘요."
			if NetworkManager.bot_test:
				return "Like this one? Click the wheel to head to checkout." if en else "이걸로 할까요? 휠을 누르면 계산대로 출발해요."
			if not solo_practice:
				return "Only Legs can hear that. Ask what it sounded like!" if en else "다리만 들을 수 있어요. 어떤 소리가 났는지 물어봐요!"
	return "Keep holding it. Press 3 to hear the shake as Legs." if en else "물건을 든 채 3을 누르면 다리로 방금 흔든 소리를 들어요."
