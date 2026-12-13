extends CanvasLayer

const UI = preload("res://scripts/Sticker.gd")
const Trio = preload("res://scripts/TrioDisplay.gd")
const Preparation = preload("res://scripts/Preparation.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const Album = preload("res://scripts/GiftAlbum.gd")
const Chat = preload("res://scripts/TeamChat.gd")
const Dialogue = preload("res://scripts/StoryDialogue.gd")
const DEMO_POS := Vector2(948, 380)
const CATALOG = preload("res://scripts/GroceryCatalog.gd").ITEMS
const Relay = preload("res://scripts/CrewRelay.gd")

@onready var main = get_parent()
var _scene: Control
var _stage: Control
var _title: Control
var _sheet: CenterContainer
var _tint: ColorRect
var _notice: Label
var _chat
var _page := ""
var _time := 0.0
var _logo: TextureRect
var _trio: Trio
var _swatches: Array[Button] = []
var _coat_view: Button
var _icon_names := {}
var _status: Label
var _name_field: LineEdit
var _address: LineEdit
var _code: LineEdit
var _last_address := ""
var _last_code := ""
var _opening := false
var _rooms: VBoxContainer
var _roles: VBoxContainer
var _levels: VBoxContainer
var _count: Label
var _ready_btn: Button
var _start_btn: Button
var _log: RichTextLabel
var _entry: LineEdit
var _invite_ip := ""
var _prep: Preparation
var _voice_status: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_scene = Control.new()
	_scene.theme = GameProfile.ui_theme
	add_child(_scene)
	_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	var sm := ShaderMaterial.new()
	sm.shader = VisualAssets.get_shader("res://shaders/lobby.gdshader")
	bg.material = sm
	_scene.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = Control.new()
	_stage.size = Vector2(1366,768)
	_scene.add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	_build_title()
	_tint = ColorRect.new()
	add_child(_tint)
	_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tint.hide()
	_sheet = CenterContainer.new()
	_sheet.theme = GameProfile.ui_theme
	add_child(_sheet)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.hide()
	_chat = Chat.new()
	_chat.name = "TeamChat"
	_chat.main = main
	add_child(_chat)
	_chat.room_message.connect(_room_message)
	NetworkManager.peers_changed.connect(_refresh_room)
	NetworkManager.status_changed.connect(_status_changed)
	NetworkManager.rooms_changed.connect(_render_rooms)
	VoiceChat.status_changed.connect(_refresh_voice_status)


func _build_title() -> void:
	var shade := Control.new()
	shade.draw.connect(func(): shade.draw_circle(Vector2.ZERO,190,Color("#36143366"),true,-1,true))
	shade.scale.y = .153
	shade.position = Vector2(DEMO_POS.x,699)
	_stage.add_child(shade)
	var stars := Control.new()
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars.draw.connect(_sparkles.bind(stars))
	_stage.add_child(stars)
	_trio = Trio.new()
	_trio.name = "TrioDisplay"
	_trio.size = Vector2(676,760)
	_trio.position = DEMO_POS - _trio.size*.5
	_stage.add_child(_trio)
	_title = Control.new()
	_title.size = Vector2(640,768)
	_stage.add_child(_title)
	_logo = UI.image(_title, "res://assets/ui/title.png", 604, 300)
	_logo.position = Vector2(42,39)
	_logo.pivot_offset = Vector2(302,150)
	var list := UI.column(_title,20)
	list.position = Vector2(120,369)
	list.size.x = 446
	var together := UI.btn(list,"친구와 잠입   3인",_room,UI.YELLOW,84,32,"menu_crew")
	var solo := UI.btn(list,"혼자 잠입   연습",_solo,UI.MINT,70,27,"talk_head")
	_menu_style(together,UI.YELLOW,27)
	_menu_style(solo,UI.MINT,24)
	var shortcuts := UI.row(list,24)
	shortcuts.alignment = BoxContainer.ALIGNMENT_CENTER
	_shortcut(shortcuts,"작전 수첩","menu_guide",_guide)
	_shortcut(shortcuts,"수집 기록","menu_album",_records)
	_shortcut(shortcuts,"설정","menu_settings",_settings)
	_shortcut(shortcuts,"게임 종료","menu_power",SoundFX.quit_game)
	_build_wardrobe()
	_notice = UI.label(_stage, "", 20, UI.PAPER, true)
	_notice.add_theme_color_override("font_outline_color",UI.INK)
	_notice.add_theme_constant_override("outline_size",7)
	_notice.position = Vector2(0,724)
	_notice.size = Vector2(1366,32)


func _menu_style(button: Button, color: Color, radius: int) -> void:
	var normal := UI.box(color,radius,4,9,6)
	var hover := UI.box(color.lightened(.24),radius,4,9,7)
	var pressed := UI.box(color.darkened(.08),radius,4,9,1)
	if button.text.is_empty():
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		for style in [normal,hover,pressed]:
			style.content_margin_left = 25
			style.content_margin_right = 36
	button.add_theme_stylebox_override("normal",normal)
	button.add_theme_stylebox_override("hover",hover)
	button.add_theme_stylebox_override("pressed",pressed)
	var ring := UI.box(Color.TRANSPARENT,radius+4,4,0)
	ring.border_color = UI.PAPER
	ring.set_expand_margin_all(5)
	button.add_theme_stylebox_override("focus",ring)


func _shortcut(parent: Container, key: String, icon: String, action: Callable) -> void:
	var b := UI.btn(parent,"",action,UI.PAPER,72,22,icon)
	b.name = icon
	b.custom_minimum_size.x = 72
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu_style(b,UI.PAPER,36)
	_describe(b,key)


func _describe(button: Button, key: String) -> void:
	if not _icon_names.has(button):
		button.draw.connect(_keyboard_caption.bind(button))
	_icon_names[button] = key
	button.tooltip_text = tr(key)
	button.accessibility_name = button.tooltip_text


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for button in _icon_names:
			button.tooltip_text = tr(_icon_names[button])
			button.accessibility_name = button.tooltip_text


func _keyboard_caption(button: Button) -> void:
	# Pointer users get the native tooltip. Give keyboard focus the same label.
	if not button.has_focus() or button.is_hovered():
		return
	var font := button.get_theme_font("font")
	var text := button.tooltip_text
	var pos := Vector2(button.size.x*.5-110,button.size.y+39)
	var align := HORIZONTAL_ALIGNMENT_CENTER
	if button == _coat_view or button in _swatches:
		pos = Vector2(-238,button.size.y*.5+7)
		align = HORIZONTAL_ALIGNMENT_RIGHT
	button.draw_string_outline(font,pos,text,align,220,22,7,UI.INK)
	button.draw_string(font,pos,text,align,220,22,UI.PAPER)


func _build_wardrobe() -> void:
	var col := UI.column(_title,14)
	col.position = Vector2(1236,291)
	_coat_view = UI.btn(col,"",SoundFX.foley.play.bind("coat"),UI.PAPER,60,20,"coat_view")
	_coat_view.pressed.disconnect(SoundFX.play_click)
	_coat_view.name = "CoatView"
	_coat_view.toggle_mode = true
	_coat_view.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coat_view.add_theme_stylebox_override("pressed",UI.box(UI.MINT,16,3,7,1))
	_coat_view.add_theme_stylebox_override("hover_pressed",UI.box(UI.MINT.lightened(.3),16,3,7,1))
	_coat_view.toggled.connect(_toggle_coat_view)
	_describe(_coat_view,"코트 속 보기")
	for i in Style.NAMES.size():
		var button := UI.btn(col,"",_choose_style.bind(i),UI.PAPER,58)
		button.pressed.disconnect(SoundFX.play_click)
		button.name = "Style%d" % i
		button.custom_minimum_size.x = 68
		_describe(button,Style.NAMES[i])
		button.draw.connect(_mini_coat.bind(button,i))
		_swatches.append(button)


func _mini_coat(button: Button, index: int) -> void:
	var active := index == (NetworkManager.coat_style if NetworkManager.preparing else Style.selected())
	var origin := button.size*.5
	button.draw_set_transform(origin)
	if active:
		button.draw_style_box(UI.box(UI.YELLOW,16,3,0),Rect2(-origin,button.size))
	var body := PackedVector2Array([Vector2(-9,-15),Vector2(-19,-11),Vector2(-23,4),
		Vector2(-15,7),Vector2(-12,1),Vector2(-14,16),Vector2(14,16),Vector2(12,1),
		Vector2(15,7),Vector2(23,4),Vector2(19,-11),Vector2(9,-15),Vector2(-9,-15)])
	button.draw_colored_polygon(body,Style.CLOTH[index])
	button.draw_polyline(body,UI.INK,2,true)
	for x in [-1,1]:
		var collar := PackedVector2Array([Vector2(0,4),Vector2(x*11,-9),Vector2(x*8,-16),Vector2(0,-12),Vector2(0,4)])
		button.draw_colored_polygon(collar,Style.ACCENT[index])
		button.draw_polyline(collar,UI.INK,1.6,true)
	button.draw_line(Vector2(-13,5),Vector2(13,5),UI.INK,4)
	button.draw_rect(Rect2(-4,2,8,6),UI.YELLOW)
	if active:
		button.draw_circle(Vector2(22,-16),10,UI.INK,true,-1,true)
		button.draw_polyline(PackedVector2Array([Vector2(17,-16),Vector2(21,-12),Vector2(27,-20)]),UI.PAPER,2.8,true)
	button.draw_set_transform(Vector2.ZERO)


func _toggle_coat_view(uncovered: bool) -> void:
	_trio.set_uncovered(uncovered)
	_describe(_coat_view,"코트 다시 입히기" if uncovered else "코트 속 보기")


func _choose_style(index: int) -> void:
	SoundFX.foley.play("coat")
	_coat_view.button_pressed = false
	GameProfile.set_option("style",index)
	for button in _swatches:
		button.queue_redraw()
	_trio.set_style(index)
	main.rig.set_style(index)
	_notice.text = "코디를 저장할 수 없어요. 저장 폴더를 확인하세요." if GameProfile.save_error else ""


func _sparkles(canvas: Control) -> void:
	for v in [Vector3(743,199,22), Vector3(706,227,11), Vector3(1179,116,16), Vector3(1198,143,8), Vector3(1165,524,18), Vector3(715,592,12)]:
		var points := PackedVector2Array()
		for i in 8:
			var d: Vector2 = Vector2.from_angle(i*PI/4+.15) * v.z * (1.0 if i%2==0 else .31)
			points.append(Vector2(v.x,v.y)+Vector2(d.x,d.y*1.23))
		canvas.draw_colored_polygon(points, UI.YELLOW)
		points.append(points[0])
		canvas.draw_polyline(points,UI.INK,2.6,true)


func _process(delta: float) -> void:
	if _scene.visible and not _trio.reduce_motion:
		_time += delta
		_logo.rotation = -.047 + sin(_time*1.5)*.014
		_logo.position.y = 39 + sin(_time*2.1)*4
	if main.playing and main.match_ended and _page != "":
		_close()


func show_preparation() -> void:
	_close()
	_scene.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page = "prep"
	_prep = Preparation.new()
	_prep.retry = main._after_preparation.is_valid()
	_prep.name = "Preparation"
	_prep.theme = GameProfile.ui_theme
	_prep.mini_coat = _mini_coat
	_prep.leave = main._return_to_lobby
	add_child(_prep)
	_entry = _prep.entry
	if _entry:
		_entry.text_submitted.connect(_send_chat)


func show_lobby() -> void:
	_close()
	_chat.reset()
	_scene.show()
	_notice.text = "기록을 저장할 수 없어요. 저장 폴더를 확인하세요." if GameProfile.save_error else ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func hide_lobby() -> void:
	_close()
	_chat.reset()
	_scene.hide()


func chat_visible() -> bool:
	return _chat.editing or _chat._remaining > 0.


func _close() -> void:
	if is_instance_valid(_prep):
		remove_child(_prep)
		_prep.queue_free()
		_prep = null
	_page = ""
	_notice.show()
	_sheet.hide()
	_tint.hide()
	UI.clear(_sheet)
	_title.show()
	get_tree().paused = false
	main.input_blocked = false


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if main.walking:
		return
	if not event.pressed or event.echo:
		return
	if _chat.editing:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _page == "prep":
			_prep.back()
		elif main.match_ended and main.playing:
			main._return_to_lobby()
		elif _page == "connecting":
			_cancel_join()
		elif _page == "room" and is_instance_valid(_entry) and _entry.has_focus():
			_entry.release_focus()
		elif _page == "room":
			_leave()
		elif _page != "":
			_back()
		elif main.playing:
			_pause()
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and _page in ["room","prep"] and is_instance_valid(_entry) and _entry.is_inside_tree() and not _entry.has_focus():
		_entry.grab_focus()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F1 and main.playing and not main.match_ended:
		get_viewport().set_input_as_handled()
		if _page == "guide":
			_close()
		else:
			_guide()


func _back() -> void:
	if main.playing and _page != "pause":
		_pause()
	else:
		_close()


func _panel(page: String, title: String, width: float, icon: String) -> VBoxContainer:
	UI.clear(_sheet)
	_page = page
	_title.hide()
	_notice.hide()
	_sheet.show()
	if main.playing:
		get_tree().paused = NetworkManager.is_solo
		main.input_blocked = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tint.color = Color("#23172ca6") if main.playing else Color("#23172c70")
	_tint.show()
	var card := PanelContainer.new()
	card.custom_minimum_size.x = width
	card.add_theme_stylebox_override("panel", UI.box(UI.PAPER,27,4,26,8))
	_sheet.add_child(card)
	var list := UI.column(card,15)
	var heading := UI.row(list)
	UI.image(heading,icon,44)
	UI.label(heading,title,36).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not _trio.reduce_motion:
		UI.pop(card)
	return list


func _solo() -> void:
	var list := _panel("solo","혼자 잠입   /   연습",572,"role_head")
	var training := UI.btn(list,"분장실에서 연습하기",NetworkManager.start_solo.bind(0,true),UI.PAPER,58,22,"menu_guide")
	training.name = "PracticeButton"
	if GameProfile.setting("training_done",false):
		training.icon = VisualAssets.get_texture("res://assets/icons/check_done.svg")
		training.tooltip_text = tr("합동 연습 완료")
	_levels = UI.column(list,8)
	_render_levels()
	for i in 3:
		var title: String = ["1    머리     외형 확인", "2    몸통     만져 보고 집기", "3    다리     걷고 발 고정"][i]
		UI.btn(list,title,NetworkManager.start_solo.bind(i),UI.COLORS[i],66,25,UI.PORTRAITS[i])
	UI.btn(list,"돌아가기",_back)


func _render_levels() -> void:
	UI.clear(_levels)
	var solo := _page == "solo"
	var can_choose := solo or multiplayer.is_server()
	var level: int = main.difficulty if solo else NetworkManager.difficulty
	var heading := UI.row(_levels)
	UI.label(heading,"게임 강도" if can_choose else "방장이 고른 강도",21)
	var limit := tr("세 구역 연속 도전  ·  단계별 재시도") if level == 3 else (tr("시간 제한 없음") if level == 0 else tr("%d초") % Relay.SECONDS[level])
	UI.label(heading,limit + (tr("  ·  순찰 강화") if level == 2 else ""),19,UI.PURPLE)
	var row := UI.row(_levels,8)
	for i in Relay.LEVELS.size():
		var color: Color = UI.YELLOW if level == i else UI.PAPER
		var b := UI.btn(row,Relay.LEVELS[i],_choose_level.bind(i),color,44,18)
		b.disabled = not can_choose or i == level
		b.add_theme_stylebox_override("disabled",UI.box(color,16,3,7,1))
		b.add_theme_color_override("font_disabled_color",UI.INK if i == level else UI.SOFT)


func _choose_level(level: int) -> void:
	main.difficulty = level
	if _page == "solo":
		_render_levels()
	elif multiplayer.is_server():
		NetworkManager.set_difficulty(level)


func _field_guide() -> void:
	var cold: bool = main.mission.cold
	var list := _panel("guide","극저온 운송" if cold else "궤도 도킹",844,"mission_item")
	var route := "인양기 → 조절기 → 냉동고   ·   노란 발판에 올라가세요." if cold else "안테나 두 곳 → 접안 관제소   ·   바깥쪽 다리를 건너세요."
	UI.label(list,route,21,UI.PURPLE)
	var roles := [2,1,0] if cold else [1,0,2]
	var instructions := [
		"머리에게 높이를 들어요. C 아래, 기본 가운데, Space 위. F로 멈춰요.\n압력 수치를 Z로 몸통에게 전하세요. 분출구에서는 C로 숙여요.",
		"다리가 알려준 압력까지 J·L로 돌리고 F로 잠가요.\nZ로 머리에게 배관 번호를 전해요. G로 화물을 식히고 냉기를 막아요.",
		"Z로 다리에게 높이를 전해요. 압력이 잠기면 몸통에게 번호를 들어요.\nQ·E로 배관을 골라 R로 가동해요. 압축기가 열리면 알려 주세요."
	] if cold else [
		"머리가 알려준 별을 J·L로 찾아 F로 조준해요.\n다리 위에서 분사 직전에 G를 누르면 3초간 보호막이 생겨요.",
		"Z로 몸통에게 별을 전해요. 조준이 끝나면 계기판을 보세요.\n불빛이 초록 구간을 지날 때 R로 신호를 잡아요.",
		"머리가 신호를 잡으면 반대로 도는 불빛이 초록 구간에 올 때 F로 추진해요.\n다리에서는 C로 자석화를 켜면 분사에도 밀리지 않아요."
	]
	for i in 3:
		var line := UI.row(list,16)
		UI.image(line,UI.ROLES[roles[i]],56)
		UI.label(line,instructions[i],19,UI.INK)
	UI.label(list,"W·S 전후 이동    A·D 회전    Q·E 옆걸음    Shift 가속",19,UI.PURPLE)
	UI.label(list,"혼자라면 1 머리, 2 몸통, 3 다리로 바꿔요. 팀에서는 Z로 단서를 전해요.",18,UI.SOFT)
	UI.btn(list,"확인",_close,UI.YELLOW)


func _guide(page := 0) -> void:
	if main.mission.active:
		_field_guide()
		return
	var list := _panel("guide","작전 수첩",824,"mission_item")
	var tabs := UI.row(list)
	for i in 4:
		UI.btn(tabs,["1   상품 찾기","2   계산과 탈출","3   기호","4   협동"][i],_guide.bind(i),UI.MINT if i == page else UI.PAPER,46,21)
	if page == 2:
		_legend(list)
		UI.btn(list,"확인",_close,UI.YELLOW)
		return
	var checkout := page == 1
	var data: Array
	if page == 3:
		UI.label(list,"두 발판에 상품이 24개 있어요. 세 단서가 모두 맞는 물건을 찾아요." if main.training else "72개 상품 중 단서가 모두 맞는 건 단 하나예요. 서로 다른 단서를 합쳐 보세요.",19,UI.PURPLE)
		data = [
			["다리   /   균형 잡기","카트가 지나갈 때는 멈춰요. 미끄러지면 W를 놓고 Q·E로 쏠림을 바로잡아요.\n진동판 중앙에 서서 F로 진동을 읽고 주문의 리듬과 비교해요."],
			["머리   /   길 안내","머리만 앞을 볼 수 있어요. 다음 회전과 장애물을 한발 먼저 알려 주세요.\nZ로 상품을 짚고, 길게 눌러 A·D 또는 ←·→로 의견을 고른 뒤 Z를 놓아요."],
			["몸통   /   촉감 공유","후보 · 재확인 · 제외 중 하나를 골라요. 선택은 언제든 바꿀 수 있어요.\n동료들과 의견이 갈리면 어느 단서가 다른지 이야기해 보세요."]
		]
		UI.label(list,"Enter로 채팅, Esc로 입력 종료. 음성 채팅을 켜고 V를 누르며 말해요.",19)
	elif not checkout:
		UI.label(list,"Z로 짧은 신호를 보내세요. 각자 가진 단서는 Enter 채팅이나 목소리로 알려 주세요.",18,UI.PURPLE)
		data = [
			["다리   /   발을 굴려 길 찾기", "W·S 전후 이동   A·D 회전   Q·E 옆걸음   Shift 가속   F 진동 탐색\nC 아래칸 · 기본 중간칸 · Space 위칸. 진동판에서 멈추고 F로 읽은 뒤 R로 고정해요."],
			["머리   /   포장 살펴보기", "X를 누른 채 왼쪽 드래그로 돌려요. 앞의 로고, 옆의 추가 재료, 뒤의 LOT 번호를 대조해요.\n휠로 확대하고 우클릭으로 정면을 봐요. X를 놓고 R로 확인해요. Q·E·F는 변장 수리예요."],
			["몸통   /   온도 · 질감 · 무게", "코트 틈으로 보이는 구름을 만져 봐요. 도장 두 개가 찍히면 F로 집어요.\nShift로 손을 숨기고 G로 반납해요. 반납하거나 다른 상품을 확인하면 도장이 사라져요."]
		]
		UI.label(list,"몸통이 손을 뻗으면 머리와 다리는 같은 상품에 R로 도장을 찍어요.",20)
	else:
		UI.label(list,"급회전과 충돌에 주의! 몸통은 Shift로 꼭 잡고, 계산대에서는 손을 꺼내 G로 놓아요.",18,UI.PURPLE)
		data = [
			["머리   /   표정 복구", "직원이 바코드를 읽으면 문양 세 개가 보여요.\nQ 콧수염 · E 눈 · F 입으로 빨간 표정을 전부 고쳐요."],
			["다리와 머리   /   암호 교환", "다리가 계산대 앞에서 F로 진동을 읽고 두 번호를 머리에게 알려줘요.\n3 · 1이면 머리는 세 번째, 첫 번째 문양 순으로 몸통에게 말해요."],
			["몸통   /   최종 제출", "J 별 · K 달 · L 해 중 들은 문양 두 개를 순서대로 누르고 F로 맡겨요.\n암호 실수는 의심 +15%예요. 상품은 로봇이 판정을 발표할 때까지 기다려요."]
		]
		var route := "승인되면 자동 결제 후 초록 출구로! 반려되면 의심 +18%, 선반에서 다시 골라요."
		if main.training:
			data[2][1] = "듣고 J 별 · K 달 · L 해 중 두 개를 누른 뒤 F로 맡겨요.\n틀려도 의심은 오르지 않아요. 다리가 F로 새 번호를 읽어요."
			route = "승인 후 초록 문으로 가면 1단계로 출발해요. 반려되면 다시 골라요."
		UI.label(list,route,19)
	var role_order := [0,2,1] if checkout else [2,0,1]
	for i in 3:
		var line := UI.row(list,16)
		UI.image(line,UI.ROLES[role_order[i]],54)
		var col := UI.column(line,4)
		UI.label(col,data[i][0],23)
		UI.label(col,data[i][1],18,UI.SOFT)
	UI.label(list,"혼자 연습할 땐 1 · 2 · 3으로 역할을 바꿔 도장을 모두 찍어요. Tab으로 다리 전용 이동을 켜고 꺼요.",17,UI.SOFT)
	UI.btn(list,"확인",_close,UI.YELLOW)


func _legend(list: Control) -> void:
	UI.label(list,"왼쪽은 주문이에요. 선반 앞에서 같은 그림을 찾아보세요.",21,UI.PURPLE,true)
	var top := UI.row(list,17)
	UI.image(top,"role_head",54)
	preload("res://scripts/PackInspection.gd").draw_list(top,[56])
	UI.label(top,"로고는 앞면, 추가 재료는 옆면, LOT 번호는 뒷면에서 찾아요.\nX를 누른 채 드래그하면 손에서 상품을 돌릴 수 있어요.",19)
	var hands := UI.row(list,17)
	UI.image(hands,"role_torso",54)
	var pairs := UI.column(hands,4)
	for pair in [[["cold","차가움"],["smooth","매끈함"],["light","가벼움"]],
				 [["warm","따뜻함"],["stiff","빳빳함"],["heavy","묵직함"]]]:
		var row := UI.row(pairs,6)
		for clue in pair:
			UI.image(row,"feel_"+clue[0],39)
			UI.label(row,clue[1],18).custom_minimum_size.x = 93
	var match_row := UI.column(hands,6)
	UI.label(match_row,"주문   ↔   촉감",19,UI.PURPLE,true)
	var feet := UI.row(list,17)
	UI.image(feet,"role_legs",54)
	for i in 3:
		UI.image(feet,"height_"+["low","mid","high"][i],43)
		UI.label(feet,["C","기본","Space"][i],19)
	UI.label(feet,"선반 높이와 진동 리듬을 맞춰요.",19)
	var note := UI.row(list,10)
	note.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.image(note,"role_head",35)
	UI.label(note,"R",22)
	UI.image(note,"role_legs",35)
	UI.label(note,"F → R",22)
	UI.image(note,"check_done",35)
	UI.image(note,"check_done",35)
	UI.label(note,"→",24)
	UI.image(note,"role_torso",35)
	UI.label(note,"F",22)
	UI.label(list,"몸통이 촉감 그림 세 개를 직접 비교하고, 두 도장이 모이면 집어요.",18,UI.SOFT,true)


func _records() -> void:
	var list := _panel("records","공물 수집 기록",1100,"crown_overlord")
	Album.new().setup(list,CATALOG,_back)


func _pause() -> void:
	var list := _panel("pause","작전 일시정지" if NetworkManager.is_solo else "작전 메뉴",466,"role_head")
	if not NetworkManager.is_solo:
		UI.label(list,"친구들과 함께하는 작전은 계속 진행돼요.",19,UI.SOFT,true)
	UI.btn(list,"계속하기",_close,UI.YELLOW)
	UI.btn(list,"작전 수첩",_guide)
	UI.btn(list,"설정",_settings)
	UI.btn(list,"로비로 나가기",_confirm_leave,UI.CORAL)


func _confirm_leave() -> void:
	var list := _panel("leave","작전을 끝낼까요?",454,"mission_exit")
	UI.label(list,"이번 작전 기록은 저장되지 않아요." if NetworkManager.is_solo else "동료들의 작전도 함께 종료돼요.",21,UI.SOFT,true)
	var r := UI.row(list)
	UI.btn(r,"계속하기",_close,UI.YELLOW)
	UI.btn(r,"나가기",main._return_to_lobby,UI.CORAL)


func _settings() -> void:
	var list := _panel("settings","설정",930,"audio_speaker")
	var cols := UI.row(list,32)
	var sound := UI.column(cols,8)
	sound.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(sound,"소리",23,UI.PURPLE)
	_slider(sound,"배경 음악","music",SoundFX.music_gain)
	_slider(sound,"효과음","effects",SoundFX.fx_gain)
	_slider(sound,"전체 음량","master",SoundFX.master_gain)
	UI.btn(sound,"소리 켜기" if SoundFX.muted else "모두 음소거",func():
		SoundFX.toggle_mute()
		_settings()
	,UI.CORAL if SoundFX.muted else UI.PAPER,43,20)
	_voice_modes(sound)
	_slider(sound,"통화 음량","voice_volume",VoiceChat.voice_volume)
	_slider(sound,"마이크 감도","mic_volume",VoiceChat.mic_volume)
	_microphone(sound)
	var display := UI.column(cols,11)
	display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(display,"화면과 언어",23,UI.PURPLE)
	var languages := UI.row(display)
	for code in GameProfile.LANGUAGES:
		var language := UI.btn(languages,"English" if code == "en" else "한국어",
			_change_language.bind(code),UI.MINT if code == GameProfile.language else UI.PAPER,43,20)
		language.name = "Language" + code.capitalize()
		language.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	UI.btn(display,"창 모드로 전환" if full else "전체 화면으로 전환",func():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		GameProfile.set_option("fullscreen",not full)
		_settings.call_deferred()
	,UI.PAPER,43,20)
	var sync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	var vsync := UI.btn(display,tr("수직 동기화") + "    " + tr("켜짐" if sync else "꺼짐"),func():
		GameProfile.apply_vsync(not sync)
		GameProfile.set_option("vsync",not sync)
		_settings.call_deferred()
	,UI.MINT if sync else UI.PAPER,43,20)
	vsync.name = "VSync"
	vsync.disabled = OS.get_cmdline_args().has("--disable-vsync")
	var reduce := _trio.reduce_motion
	UI.btn(display,tr("화면 흔들림 줄이기") + "    " + tr("켜짐" if reduce else "꺼짐"),func():
		GameProfile.set_option("reduce_motion",not reduce)
		_trio.reduce_motion = not reduce
		main.rig.set_reduce_motion(not reduce)
		_settings()
	,UI.MINT if reduce else UI.PAPER,43,20)
	var mode := Dialogue.preference()
	UI.btn(display,tr("대사 표시") + "    " + tr(Dialogue.MODES[mode]),func():
		GameProfile.set_option("dialogue",(mode+1) % Dialogue.MODES.size())
		_settings()
	,UI.PAPER,43,20,"talk_head")
	UI.label(display,"시점 조작",23,UI.PURPLE)
	_slider(display,"시점 감도","look_speed",main.rig.look_speed,25,200)
	var invert: bool = main.rig.invert_y
	UI.btn(display,tr("상하 반전") + "    " + tr("켜짐" if invert else "꺼짐"),func():
		GameProfile.set_option("invert_y",not invert)
		main.rig.load_look_options()
		_settings()
	,UI.MINT if invert else UI.PAPER,43,20).name = "InvertY"
	UI.btn(list,"돌아가기",_back,UI.YELLOW)


func _microphone(sound: Control) -> void:
	UI.label(sound,"입력 장치",23,UI.PURPLE)
	var devices := VoiceChat.devices()
	var input := OptionButton.new()
	input.name = "InputDevice"
	input.custom_minimum_size = Vector2(370,44)
	input.fit_to_longest_item = false
	input.clip_text = true
	input.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	input.add_theme_font_size_override("font_size",18)
	input.add_theme_stylebox_override("normal",UI.box(UI.INK,12,0,9))
	input.add_theme_stylebox_override("hover",UI.box(UI.PURPLE,12,0,9))
	input.add_theme_stylebox_override("pressed",UI.box(UI.PURPLE,12,0,9))
	input.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sound.add_child(input)
	for device in devices:
		input.add_item(tr("기본 장치") if device == "Default" else device)
	input.select(devices.find(VoiceChat.mic_device))
	if input.selected < 0:
		input.text = VoiceChat.mic_device
	input.item_selected.connect(func(i: int):
		VoiceChat.set_device(devices[i])
		_refresh_voice_status()
	)
	var privacy := UI.label(sound,"마이크 입력은 V를 누르는 동안에만 팀에 전송돼요.",18,UI.SOFT)
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _change_language(code: String) -> void:
	GameProfile.set_language(code)
	_settings.call_deferred()


func _slider(parent: Control, title: String, key: String, gain: float, low := 0, high := 100) -> void:
	var row := UI.row(parent,8)
	UI.label(row,title,20).custom_minimum_size.x = 123
	var slider := HSlider.new()
	slider.name = key
	slider.custom_minimum_size = Vector2(160,34)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.step = 5
	slider.value = gain * 100.
	slider.add_theme_stylebox_override("slider",UI.box(Color("#c6bbaa"),7,2,7))
	slider.add_theme_stylebox_override("grabber_area",UI.box(UI.MINT,7,2,7))
	slider.add_theme_stylebox_override("grabber_area_highlight",UI.box(UI.YELLOW,7,2,7))
	row.add_child(slider)
	var amount := UI.label(row,"%d%%" % slider.value,19)
	amount.custom_minimum_size.x = 52
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float):
		match key:
			"look_speed":
				GameProfile.set_option(key,v/100.)
				main.rig.load_look_options()
			"voice_volume": VoiceChat.set_voice_volume(v/100.)
			"mic_volume": VoiceChat.set_mic_volume(v/100.)
			_: SoundFX.set_gain(key,v/100.)
		amount.text = "%d%%" % v
		_refresh_voice_status()
	)


func _voice_modes(parent: Control) -> void:
	var heading := UI.row(parent,8)
	UI.label(heading,"음성 채팅",21,UI.PURPLE)
	_voice_status = UI.label(heading,"",16,UI.SOFT)
	_voice_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_voice_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var choices := UI.row(parent,8)
	for i in 3:
		var caption: String = ["꺼짐","듣기 전용","V를 누르고 말하기"][i]
		var b := UI.btn(choices,caption,_choose_voice.bind(i,choices),UI.MINT if i == VoiceChat.mode else UI.PAPER,40,17)
		b.name = "VoiceMode%d" % i
	_refresh_voice_status()


func _choose_voice(mode: int, choices: HBoxContainer) -> void:
	VoiceChat.set_mode(mode)
	for option in choices.get_children():
		var color := UI.MINT if option.get_index() == VoiceChat.mode else UI.PAPER
		option.add_theme_stylebox_override("normal",UI.box(color,16,3,7,4))
		option.add_theme_stylebox_override("hover",UI.box(color.lightened(.27),16,3,7,5))
		option.add_theme_stylebox_override("pressed",UI.box(color.darkened(.08),16,3,7,1))
	_refresh_voice_status()


func _refresh_voice_status() -> void:
	if is_instance_valid(_voice_status) and _voice_status.is_inside_tree():
		_voice_status.text = VoiceChat.status_text()

func _room(joining := false) -> void:
	if NetworkManager.is_solo and not joining:
		_join_form()
	elif NetworkManager.peer_roles.is_empty():
		var list := _panel("connecting","친구의 방에 연결 중",526,"role_torso")
		_status_line(list)
		UI.btn(list,"연결 취소",_cancel_join,UI.YELLOW)
	else:
		_waiting_room()


func _join_form() -> void:
	var list := _panel("room","친구와 잠입   /   3인",670,"menu_crew")
	var host := UI.row(list)
	_name_field = UI.entry(host,"내 이름",GameProfile.setting("name",""),12)
	_name_field.custom_minimum_size.x = 316
	UI.btn(host,"방 만들기",_connect_room.bind(true),UI.MINT)
	UI.label(list,"초대받았다면",23)
	var direct := UI.row(list)
	_address = UI.entry(direct,"초대 문구 전체 또는 방장 IP",_last_address,128)
	_address.custom_minimum_size.x = 303
	_address.text_submitted.connect(func(_text: String): _connect_room(false))
	UI.btn(direct,"붙여넣기",_paste_invite,UI.PAPER,48,19).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_code = UI.entry(direct,"코드 6자리",_last_code,6)
	_code.custom_minimum_size.x = 140
	_code.text_submitted.connect(func(_text: String): _connect_room(false))
	UI.label(list,"같은 네트워크에서는 코드만, IP로 연결할 때는 코드도 입력해요.",18,UI.SOFT)
	var actions := UI.row(list)
	UI.btn(actions,"주변 방 찾기",_search,UI.SKY,50,21)
	UI.btn(actions,"참가",_connect_room.bind(false),UI.YELLOW)
	_rooms = UI.column(list,8)
	_rooms.hide()
	_status_line(list)
	UI.btn(list,"돌아가기",_leave)


func _paste_invite() -> void:
	var copied := DisplayServer.clipboard_get().strip_edges()
	if NetworkManager._valid_code(copied.to_upper()):
		_code.text = copied
		_address.clear()
	elif copied.begins_with("TC1|") or copied.get_slice(":",0).is_valid_ip_address():
		_address.text = copied
		if copied.begins_with("TC1|"):
			_code.clear()
	else:
		_status.text = "복사한 초대 문구나 코드 6자리를 확인해 주세요."
		return
	_status.text = "참가를 눌러 연결하세요."


func _search() -> void:
	_rooms.hide()
	NetworkManager.search_rooms()


func _render_rooms() -> void:
	if _page == "connecting" and NetworkManager.is_solo and not NetworkManager.searching:
		_room()
		return
	if _page != "room" or not NetworkManager.is_solo or not is_instance_valid(_rooms) or not _rooms.is_inside_tree():
		return
	UI.clear(_rooms)
	_rooms.show()
	if NetworkManager.rooms.is_empty():
		_rooms.hide()
		return
	_status.text = "방을 고른 뒤 방장이 알려 준 코드를 입력하세요."
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 51 if NetworkManager.rooms.size() == 1 else 104
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rooms.add_child(scroll)
	var rows := UI.column(scroll,8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for room in NetworkManager.rooms:
		var desc := tr("%s의 방    ·    %s    ·    %s    ·    %d / 3") % [room.name,room.address,tr(Relay.LEVELS[clampi(room.difficulty,0,3)]),room.count]
		var b := UI.btn(rows,desc,_pick_room.bind(room.address,room.port),UI.PAPER,43,18)
		b.clip_text = true
		b.disabled = room.count >= 3


func _pick_room(address: String, port: int) -> void:
	NetworkManager.stop_search()
	_rooms.hide()
	_address.text = "%s:%d" % [address,port]
	_code.grab_focus()
	_code.select_all()
	_status.text = "코드 6자리를 입력하고 참가하세요."


func _connect_room(host: bool) -> void:
	var nickname := _name_field.text.strip_edges()
	GameProfile.set_option("name",nickname)
	_last_address = _address.text.strip_edges()
	_last_code = _code.text.strip_edges()
	_opening = true
	NetworkManager.stop_search()
	_rooms.hide()
	_notice.text = ""
	var err: Error
	if host:
		err = NetworkManager.host_game(NetworkManager.DEFAULT_PORT,nickname,main.difficulty)
	else:
		err = NetworkManager.join_game(_last_address,NetworkManager.DEFAULT_PORT,nickname,_last_code)
	_opening = false
	if err == OK:
		_room(not host)


func _cancel_join() -> void:
	_notice.text = ""
	NetworkManager.leave_session()
	if _page == "connecting":
		_room()


func _waiting_room() -> void:
	var host := multiplayer.is_server()
	var list := _panel("room","잠입 대기실",974,"menu_crew")
	UI.image(list.get_child(0),"check_done",31)
	_count = UI.label(list.get_child(0),"",24,UI.PURPLE)
	if host:
		var invite := UI.row(list)
		UI.label(invite,"초대 코드",20,UI.SOFT)
		UI.label(invite,NetworkManager.room_code,31,UI.PURPLE).custom_minimum_size.x = 155
		var ips := NetworkManager.local_addresses()
		_invite_ip = ips[0] if not ips.is_empty() else "127.0.0.1"
		if ips.size() > 1:
			var choices := OptionButton.new()
			for ip in ips:
				choices.add_item(ip)
			choices.item_selected.connect(func(i: int): _invite_ip = ips[i])
			choices.add_theme_stylebox_override("normal",UI.box(UI.INK,12,0,10))
			invite.add_child(choices)
		else:
			UI.label(invite,_invite_ip,19,UI.SOFT)
		UI.btn(invite,"초대 문구 복사",_copy_invite,UI.MINT,48,21)
	var cols := UI.row(list,24)
	var controls := UI.column(cols,14)
	controls.custom_minimum_size.x = 502
	_roles = UI.column(controls,12)
	_levels = UI.column(controls,8)
	_build_room_chat(cols)
	_status_line(list)
	var bottom := UI.row(list)
	UI.btn(bottom,"방 나가기",_leave)
	_ready_btn = UI.btn(bottom,"준비 완료",_toggle_ready,UI.MINT)
	_ready_btn.pressed.disconnect(SoundFX.play_click)
	if host:
		_start_btn = UI.btn(bottom,"작전 시작",NetworkManager.start_multiplayer_match,UI.YELLOW)
	_update_roster()
	if host and not _notice.text.is_empty():
		_status.text = _notice.text


func _copy_invite() -> void:
	DisplayServer.clipboard_set(NetworkManager.invite_string(_invite_ip))
	_status.text = "초대 문구를 복사했어요. 친구 두 명에게 보내 주세요."


func _update_roster() -> void:
	var mine := multiplayer.get_unique_id()
	UI.clear(_roles)
	var ids: Array = NetworkManager.peer_names.keys()
	ids.sort()
	var ready := 0
	for i in 3:
		var id: int = ids[i] if i < ids.size() else 0
		var slot := PanelContainer.new()
		_roles.add_child(slot)
		var color := Color("#d1f5e6") if mine == id else (Color("#ffe7a6") if id else Color("#f2e5d3"))
		slot.add_theme_stylebox_override("panel",UI.box(color,15,2 if id else 0,9))
		var row := UI.row(slot,8)
		if not id:
			UI.label(row,"+",28,UI.SOFT,true).custom_minimum_size = Vector2(37,37)
			UI.label(row,"빈자리",20,UI.SOFT)
			continue
		var icon := UI.image(row,"crown_overlord" if id == 1 else "menu_crew",37)
		icon.accessibility_name = tr("방장" if id == 1 else "동료")
		var who := str(NetworkManager.peer_names[id])
		var nick := UI.label(row,(tr("나  ·  ") if id == mine else "") + who,21)
		nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var done: bool = NetworkManager.peer_ready.get(id,false)
		ready += int(done)
		var status := UI.image(row,"check_done" if done else "check_todo",33)
		status.accessibility_name = tr("준비 완료" if done else "대기 중")
	_count.text = "%d / 3" % ready
	_count.accessibility_name = tr("입장   %d / 3      준비   %d / 3") % [ids.size(),ready]
	_ready_btn.text = "준비 취소" if NetworkManager.peer_ready.get(mine,false) else "준비 완료"
	if multiplayer.is_server():
		_start_btn.disabled = not NetworkManager.can_start_match()
	_render_levels()
	_status.text = "역할은 분장실에서 어깨에 올라타는 순서로 정해져요." if ready < 3 else "준비 끝! 방장이 작전을 시작할 수 있어요."


func _toggle_ready() -> void:
	var ready := not bool(NetworkManager.peer_ready.get(multiplayer.get_unique_id(),false))
	SoundFX.foley.play("ready",int(ready))
	NetworkManager.set_ready(ready)


func _build_room_chat(parent: Control) -> void:
	var chat := UI.column(parent,12)
	chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_modes(chat)
	UI.label(chat,"팀 채팅",22)
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_stylebox_override("normal",UI.box(Color("#f4e9d4"),15,2,14))
	_log.add_theme_color_override("default_color",UI.INK)
	_log.add_theme_font_size_override("normal_font_size",18)
	_log.add_theme_constant_override("line_separation",4)
	_log.scroll_following = true
	_log.selection_enabled = true
	chat.add_child(_log)
	_log.add_text(tr("Enter로 채팅하고 Esc로 입력을 마쳐요.\n"))
	var row := UI.row(chat,8)
	_entry = UI.entry(row,"메시지 입력","",55)
	_entry.text_submitted.connect(_send_chat)
	UI.btn(row,"보내기",func(): _send_chat(_entry.text),UI.SKY,48,19).size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _send_chat(message: String) -> void:
	_chat.send_room_message(message)
	_entry.clear()
	if _page == "prep":
		_entry.release_focus()
	else:
		_entry.grab_focus()


func _room_message(sender: String, message: String) -> void:
	if _page == "prep":
		_prep.say(sender,message)
		return
	if _page != "room" or not is_instance_valid(_log) or not _log.is_inside_tree():
		return
	if _log.get_paragraph_count() > 64:
		_log.remove_paragraph(0)
	_log.push_color(UI.PURPLE)
	_log.add_text(sender + "   ")
	_log.pop()
	_log.add_text(message + "\n")
	SoundFX.play_click()


func _status_line(list: Control) -> void:
	_status = UI.label(list,_notice.text,18,UI.PURPLE,true)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 26


func _status_changed(msg: String) -> void:
	_notice.text = msg
	if _page in ["room","connecting"] and is_instance_valid(_status):
		_status.text = msg


func _refresh_room() -> void:
	if _page not in ["room","connecting"] or _opening or NetworkManager.match_active:
		return
	if _page == "connecting" and NetworkManager.is_solo:
		# A successful code search closes the discovery socket before creating ENet.
		_refresh_after_join.call_deferred()
	elif not NetworkManager.is_solo and not NetworkManager.peer_roles.is_empty() and is_instance_valid(_roles) and _roles.is_inside_tree():
		_update_roster()
	else:
		_room()


func _refresh_after_join() -> void:
	if _page == "connecting" and NetworkManager.is_solo:
		_room()


func _leave() -> void:
	_close()
	NetworkManager.leave_session()
	_last_code = ""
	_last_address = ""
	_notice.text = ""
