extends Control

## Story cues are purely local. There is no RPC for skipping a line, and no
## product, target or cipher data crosses into the script.
const UI = preload("res://scripts/Sticker.gd")
const SPEAKERS := ["누리","모아","두리","마왕님"]
const ICONS := UI.PORTRAITS + ["crown_overlord"]
const COLORS := [UI.YELLOW,UI.MINT,UI.SKY,Color("#d9acff")]
const MODES := ["대화창 + 자막","자막만","꺼짐"]
const OPENINGS := [
	[[0,"오늘은 마왕님의 첫 지구 생일이야. 공물은 우리가 맡았어."],
	 [1,"근데 초대장에 우리 셋 이름도 있던데?"],
	 [2,"쉿! 지구인은 무릎에서 목소리가 안 난다고."]],
	[[0,"마왕님은 백 년째 생일상을 혼자 차리셨대."],
	 [1,"올해는 우리가 차려 드리자. 장보기는 한 번에 끝내고!"],
	 [2,"좋아. 대신 이번엔 코트 안에서 먹지 말자."]],
	[[2,"냉동 물류센터라니… 발가락이 꽁꽁 얼겠어!"],
	 [1,"냉동고까지 내가 식힐게. 발끝에서 압력 좀 읽어 줘."],
	 [0,"저 곰이 화물을 들어 줄 거야. 높이는 내가 볼게!"]],
	[[0,"두 안테나를 맞추면 생일상까지 우주선으로 갈 수 있어!"],
	 [3,"도킹하면 코트는 문 앞에 걸어 두렴. 의자는 넷이란다."],
	 [1,"설마… 우리 셋 다 초대받은 거야?"]]
]
const ENDINGS := [
	[[1,"마왕님, 저희는 공물만 놓고 갈게요."],
	 [3,"어딜 가니? 너희 기다리느라 초도 안 불었는데."],
	 [2,"누리야, 코트 벗자. 오늘은 셋이서 앉아도 돼!"]],
	[[2,"계산 끝! 그런데 이거… 우주까지 가면 녹지 않을까?"],
	 [0,"옆 건물에 급속 냉동고가 있어. 거기로 가자!"]],
	[[0,"냉동 완료! 이제 우주항으로 가자."],
	 [2,"잠깐만. 내 양말도 바닥에 얼어붙었어."]],
	[[3,"어서 오렴, 누리야. 모아야. 두리야."],
	 [1,"정말 우리 자리였어. 내 의자엔 방석도 있잖아!"],
	 [0,"그날 우린 처음으로 코트를 벗고 한 식탁에 앉았다."]]
]
const BANTER := {
	"take":[[1,"내가 안고 갈게. 이번엔 천천히 걸어 줘."],[2,"발끝으로 갈까? 발끝이 어디더라…"]],
	"drop":[[2,"미안! 내 발이 나보다 먼저 갔어."]],
	"wrong":[[0,"잠깐. 우리 셋이 같은 걸 보고 있었던 거 맞아?"]],
	"scan":[[0,"자연스럽게. 계산원한텐 딱 한 명만 웃는 거야."]],
	"paid":[[1,"영수증도 챙겼어. 생일 카드로 쓰자!"],[2,"이번엔 내가 문 열게. 어? 문이 날 알아봐!"]],
	"alarm":[[2,"다들 숨 참아! 코트가 세 번씩 들썩여."]]
}

var _box: PanelContainer
var _badge: PanelContainer
var _icon: TextureRect
var _words: VBoxContainer
var _name_tag: Label
var _line: Label
var _next: Button
var _subtitle: PanelContainer
var _speaker: Label
var _caption: Label
var _entries: Array = []
var _seen := {}
var _index := 0
var _seed := 0
var _time := 0.
var _mode := 0
var _scene := false
var _ending := false
var _blocked := false
var bottom_margin := 22.
var _active := false
var _voice := ""
var _until_letter := 0.


func _ready() -> void:
	theme = GameProfile.ui_theme
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box = PanelContainer.new()
	add_child(_box)
	var frame := UI.box(Color("#21172f"),25,3,12,4)
	frame.border_color = UI.PAPER
	frame.content_margin_left = 14
	frame.content_margin_right = 18
	_box.add_theme_stylebox_override("panel",frame)
	var row := UI.row(_box,18)
	_badge = PanelContainer.new()
	_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_badge)
	_icon = UI.image(_badge,ICONS[0],80)
	_words = UI.column(row,4)
	_words.alignment = BoxContainer.ALIGNMENT_CENTER
	_name_tag = UI.label(_words,"",22,UI.YELLOW)
	_line = UI.label(_words,"",29,UI.PAPER)
	_line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_line.add_theme_constant_override("line_spacing",3)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Shape the entire translation before revealing characters, so words never
	# jump between rows as the end of the sentence appears.
	_line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_line.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_next = UI.btn(row,"Space  ▶",advance,UI.PAPER,46,21)
	_next.custom_minimum_size.x = 112
	_next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next.focus_mode = Control.FOCUS_NONE
	_subtitle = PanelContainer.new()
	add_child(_subtitle)
	var strip := UI.box(Color("#1d142dfb"),14,0,11)
	strip.content_margin_left = 18
	strip.content_margin_right = 18
	_subtitle.add_theme_stylebox_override("panel",strip)
	var line := UI.row(_subtitle,14)
	_speaker = UI.label(line,"",24)
	var divider := ColorRect.new()
	divider.color = Color("#fff8e567")
	divider.custom_minimum_size = Vector2(2,22)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(divider)
	_caption = UI.label(line,"",28,UI.PAPER)
	_caption.add_theme_constant_override("line_spacing",3)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resized.connect(_fit_lines)
	for part in find_children("*","Control",true,false):
		if part != _next:
			part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear()


func _fit_lines() -> void:
	# Keep the portrait and advance button fixed as the line types out. On
	# overflow, leave enough words for a second line instead of a lone tail.
	var column := clampf(size.x - 272.,240.,760.)
	_words.custom_minimum_size.x = column
	for label: Label in [_line,_caption]:
		var limit := column if label == _line else clampf(size.x - 260.,240.,840.)
		var font := label.get_theme_font("font")
		var px := label.get_theme_font_size("font_size")
		var width := ceilf(font.get_string_size(_line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x) + 8.
		label.custom_minimum_size.x = width if width <= limit else minf(limit,ceilf(width * .62))


static func preference() -> int:
	return clampi(GameProfile.setting("dialogue",0),0,MODES.size()-1)


func begin(stage: int, seed_id: int) -> void:
	_seed = seed_id
	_seen.clear()
	_start(OPENINGS[stage],true,false)


func finish(stage: int, victory: bool, timeout: bool) -> void:
	var failure := [[2,"늦었어. 생일 초가 다 녹았으면 어떡하지?"],[1,"다시 가자. 내 주머니에 새 초가 있어."]] if timeout else [
		[0,"누가 재채기를 세 번이나 했어?"],
		[2,"각자 한 번씩. 다음엔 내가 참을게."]]
	_start(ENDINGS[stage] if victory else failure,true,true)


func cue(key: String) -> void:
	if _seen.has(key) or _ending:
		return
	_seen[key] = true
	var variants: Array = BANTER[key]
	_start([variants[_seed % variants.size()]],false,false)


func _start(entries: Array, scene: bool, ending: bool) -> void:
	_entries = entries
	_scene = scene
	_ending = ending
	_index = 0
	_mode = preference()
	if _mode == 2:
		clear()
	else:
		_present()


func _present(progress := 0.) -> void:
	var who: int = _entries[_index][0]
	var line: String = _entries[_index][1]
	var seconds_per_char := .054 if GameProfile.language == "en" else .093
	SoundFX.blip.reset_line()
	_voice = SPEAKERS[who]
	_line.text = tr(line)
	_time = clampf(1.75+_line.text.length()*seconds_per_char,3.15,5.6)
	_line.visible_characters = roundi(progress*_line.text.length())
	_until_letter = .08
	_name_tag.text = tr(SPEAKERS[who]) + ("   ·   " + tr(NetworkManager.ROLE_SHORT[who]) if who < 3 else "")
	_name_tag.add_theme_color_override("font_color",COLORS[who])
	_badge.add_theme_stylebox_override("panel",UI.box(COLORS[who],42,0,2))
	_icon.texture = VisualAssets.get_texture("res://assets/icons/"+ICONS[who]+".svg")
	_speaker.text = SPEAKERS[who]
	_speaker.add_theme_color_override("font_color",COLORS[who])
	_caption.text = line
	_next.accessibility_name = tr("다음 대사")
	_fit_lines()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and not _entries.is_empty():
		var remaining := _time
		_present(_line.visible_ratio)
		_time = remaining


func advance() -> void:
	if _entries.is_empty() or _blocked:
		return
	_index += 1
	if _index == _entries.size():
		clear()
	else:
		_present()


func clear() -> void:
	_entries = []
	_time = 0.
	SoundFX.blip.reset_line()
	_refresh()


func obstructed(blocked: bool) -> void:
	if _blocked != blocked:
		_blocked = blocked
		_refresh()


func _refresh() -> void:
	var show_box := _scene and _mode == 0
	_active = not _blocked and not _entries.is_empty()
	_box.visible = _active and show_box
	_subtitle.visible = _active and not show_box
	if not show_box or GameProfile.setting("reduce_motion",false):
		_line.visible_characters = _line.text.length()
		SoundFX.blip.stop()
	SoundFX.set_dialogue(_active,show_box and _line.visible_characters < _line.text.length())


func _type_line(delta: float) -> void:
	if not _box.visible or _line.visible_characters >= _line.text.length():
		return
	_until_letter -= delta
	while _until_letter <= 0. and _line.visible_characters < _line.text.length():
		var character := _line.text[_line.visible_characters]
		_line.visible_characters += 1
		SoundFX.speak_letter(_voice,character)
		if character in ".!?…~。！？":
			_until_letter += .16
		elif character in ",，、:;—":
			_until_letter += .085
		elif character.strip_edges().is_empty():
			_until_letter += .018
		else:
			_until_letter += .031 if GameProfile.language == "en" else .052
	if _line.visible_characters == _line.text.length():
		SoundFX.set_dialogue(true,false)


func _process(delta: float) -> void:
	if _entries.is_empty():
		return
	if _mode != preference():
		_mode = preference()
		if _mode == 2:
			clear()
			return
		_refresh()
	if _blocked:
		return
	var panel := _box if _box.visible else _subtitle
	panel.reset_size()
	var gap := 16. if _ending else bottom_margin
	panel.position = Vector2(roundf((size.x-panel.size.x)*.5),size.y-panel.size.y-gap)
	_time -= delta
	if _time <= 0.:
		advance()
	else:
		_type_line(delta)
