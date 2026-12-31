extends CanvasLayer

const UI = preload("res://scripts/Sticker.gd")
const Trio = preload("res://scripts/TrioDisplay.gd")
const Preparation = preload("res://scripts/Preparation.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const Alien = preload("res://scripts/AlienStyle.gd")
const Album = preload("res://scripts/GiftAlbum.gd")
const Chat = preload("res://scripts/TeamChat.gd")
const Dialogue = preload("res://scripts/StoryDialogue.gd")
const DEMO_POS := Vector2(948, 380)
const CATALOG = preload("res://scripts/GroceryCatalog.gd").ITEMS
const Relay = preload("res://scripts/CrewRelay.gd")
const Internet = preload("res://scripts/InternetInvite.gd")

@onready var main = get_parent()
var _scene: Control
var _stage: Control
var _title: Control
var _sheet: CenterContainer
var _book_page := 0
var _tint: ColorRect
var _notice: Label
var _chat
var _page := ""
var _listening_action := ""
var _time := 0.0
var _logo: TextureRect
var _trio: Trio
var _swatches: Array[Button] = []
var _coat_view: Button
var _stamp_label: Label
var _wardrobe_tab := 0
var _edit_alien_role := 0
var _coat_grid: GridContainer
var _alien_panel: PanelContainer
var _tab_coat_btn: Button
var _tab_alien_btn: Button
var _alien_role_btns: Array[Button] = []
var _lobby_skin_btns: Array[Button] = []
var _lobby_eye_btns: Array[Button] = []
var _room_skin_btns: Array[Button] = []
var _room_eye_btns: Array[Button] = []
var _icon_names := {}
var _title_languages := {}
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
var _relay_pill: PanelContainer
var _relay_pill_lbl: Label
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
	NetworkManager.invitation_changed.connect(_refresh_invite)
	NetworkManager.steam_requested.connect(_steam_invite)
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
	var demo_tag := PanelContainer.new()
	demo_tag.name = "DemoBadge"
	demo_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	demo_tag.add_theme_stylebox_override("panel", UI.box(UI.CORAL, 14, 3, 6, 3))
	demo_tag.position = Vector2(546, 26)
	demo_tag.rotation_degrees = 5.0
	_title.add_child(demo_tag)
	var demo_lbl := UI.label(demo_tag, "DEMO v0.9", 16, UI.PAPER, true)
	demo_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var list := UI.column(_title,18)
	list.position = Vector2(120,356)
	list.size.x = 446
	var together := UI.btn(list,"친구와 잠입   2~3인",_room,UI.YELLOW,84,32,"menu_crew")
	var solo := UI.btn(list,"혼자 잠입   연습",_solo,UI.MINT,70,27,"talk_head")
	_menu_style(together,UI.YELLOW,27)
	_menu_style(solo,UI.MINT,24)
	var shortcuts := UI.row(list,22)
	shortcuts.alignment = BoxContainer.ALIGNMENT_CENTER
	_shortcut(shortcuts,"작전 수첩","menu_guide",_guide)
	_shortcut(shortcuts,"수집 기록","menu_album",_records)
	_shortcut(shortcuts,"설정","menu_settings",_settings)
	_shortcut(shortcuts,"게임 종료","menu_power",SoundFX.quit_game)
	var cta_row := UI.row(_title, 10)
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.position = Vector2(120, 668)
	cta_row.size = Vector2(446, 40)
	var wish_btn := UI.btn(cta_row, "찜하기 · 피드백 보내기", _open_demo_page, UI.SKY, 38, 17, "seal_0")
	wish_btn.name = "DemoWishlistBtn"
	_menu_style(wish_btn, UI.SKY, 18)
	_build_wardrobe()
	var languages := PanelContainer.new()
	languages.name = "TitleLanguages"
	languages.position = Vector2(1130,28)
	languages.add_theme_stylebox_override("panel",UI.box(UI.INK,24,0,4,3))
	_title.add_child(languages)
	_language_buttons(languages,true)
	_notice = UI.label(_stage, "", 20, UI.PAPER, true)
	_notice.add_theme_color_override("font_outline_color",UI.INK)
	_notice.add_theme_constant_override("outline_size",7)
	_notice.position = Vector2(0,724)
	_notice.size = Vector2(1366,32)


func _open_demo_page() -> void:
	# Replace with your Steam Store / itch.io URL once the store page is live.
	const DEMO_STORE_URL := "https://github.com/kohjun/TRENCHCOOP"
	if DisplayServer.get_name() != "headless":
		OS.shell_open(DEMO_STORE_URL)
	_notice.text = tr("브라우저에서 데모 페이지를 열었어요!")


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
	var cell := UI.column(parent,5)
	cell.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.custom_minimum_size.x = 86
	var b := UI.btn(cell,"",action,UI.PAPER,72,22,icon)
	b.name = icon
	b.custom_minimum_size.x = 72
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu_style(b,UI.PAPER,36)
	_describe(b,key,false)
	var cap := UI.label(cell,key,15,UI.PAPER,true)
	cap.add_theme_color_override("font_outline_color",UI.INK)
	cap.add_theme_constant_override("outline_size",5)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _describe(button: Button, key: String, focus_caption := true) -> void:
	if focus_caption and not _icon_names.has(button):
		button.draw.connect(_keyboard_caption.bind(button))
	_icon_names[button] = key
	button.tooltip_text = tr(key)
	button.accessibility_name = button.tooltip_text


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for code in _title_languages:
			_title_languages[code].set_pressed_no_signal(code == GameProfile.language)
		for button in _icon_names:
			button.tooltip_text = tr(_icon_names[button])
			button.accessibility_name = button.tooltip_text
		refresh_wardrobe()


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
	var dock := UI.column(_title, 8)
	dock.position = Vector2(1166, 138)
	dock.custom_minimum_size.x = 170
	var top_bar := UI.row(dock, 8)
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UI.box(UI.INK, 16, 3, 7, 3))
	badge.custom_minimum_size = Vector2(74, 46)
	top_bar.add_child(badge)
	var b_row := UI.row(badge, 4)
	b_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stamp_label = UI.label(b_row, "★ 0", 19, UI.YELLOW, true)
	_stamp_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	badge.tooltip_text = tr("황금 도장 · S랭크 달성 시 획득")
	_coat_view = UI.btn(top_bar, "", SoundFX.foley.play.bind("coat"), UI.PAPER, 46, 20, "coat_view")
	_coat_view.pressed.disconnect(SoundFX.play_click)
	_coat_view.name = "CoatView"
	_coat_view.custom_minimum_size = Vector2(54, 46)
	_coat_view.toggle_mode = true
	_coat_view.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coat_view.add_theme_stylebox_override("pressed", UI.box(UI.MINT, 16, 3, 7, 1))
	_coat_view.add_theme_stylebox_override("hover_pressed", UI.box(UI.MINT.lightened(.3), 16, 3, 7, 1))
	_coat_view.toggled.connect(_toggle_coat_view)
	_describe(_coat_view, "코트 속 보기")

	var tabs := UI.row(dock, 6)
	tabs.alignment = BoxContainer.ALIGNMENT_END
	_tab_coat_btn = UI.btn(tabs, "코트", _set_wardrobe_tab.bind(0), UI.YELLOW, 36, 16)
	_tab_coat_btn.custom_minimum_size.x = 80
	_tab_alien_btn = UI.btn(tabs, "외계인", _set_wardrobe_tab.bind(1), UI.PAPER, 36, 16)
	_tab_alien_btn.custom_minimum_size.x = 84

	_coat_grid = GridContainer.new()
	_coat_grid.columns = 2
	_coat_grid.add_theme_constant_override("h_separation", 10)
	_coat_grid.add_theme_constant_override("v_separation", 10)
	_coat_grid.size_flags_horizontal = Control.SIZE_SHRINK_END
	dock.add_child(_coat_grid)
	for i in Style.NAMES.size():
		var button := UI.btn(_coat_grid, "", _choose_style.bind(i), UI.PAPER, 54)
		button.pressed.disconnect(SoundFX.play_click)
		button.name = "Style%d" % i
		button.custom_minimum_size = Vector2(64, 54)
		_describe(button, Style.NAMES[i])
		button.draw.connect(_mini_coat.bind(button, i))
		_swatches.append(button)

	_alien_panel = PanelContainer.new()
	_alien_panel.add_theme_stylebox_override("panel", UI.box(Color("#fff8e5f2"), 18, 3, 9, 5))
	_alien_panel.custom_minimum_size.x = 170
	_alien_panel.hide()
	dock.add_child(_alien_panel)
	var acol := UI.column(_alien_panel, 7)

	var role_row := UI.row(acol, 4)
	role_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var who_names := ["누리", "모아", "두리"]
	for r in 3:
		var rb := UI.btn(role_row, who_names[r], _select_edit_alien.bind(r), UI.YELLOW if r == 0 else UI.PAPER, 32, 14)
		rb.custom_minimum_size.x = 46
		_alien_role_btns.append(rb)

	UI.label(acol, "피부색", 14, UI.PURPLE, true)
	var s_grid := GridContainer.new()
	s_grid.columns = 4
	s_grid.add_theme_constant_override("h_separation", 5)
	s_grid.add_theme_constant_override("v_separation", 5)
	s_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	acol.add_child(s_grid)
	for si in Alien.SKIN_COLORS.size():
		var sb := _make_swatch_dot(Alien.SKIN_NAMES[si], _pick_lobby_skin.bind(si))
		sb.draw.connect(_draw_lobby_skin_dot.bind(sb, si))
		s_grid.add_child(sb)
		_lobby_skin_btns.append(sb)

	UI.label(acol, "눈동자", 14, UI.PURPLE, true)
	var e_grid := GridContainer.new()
	e_grid.columns = 4
	e_grid.add_theme_constant_override("h_separation", 5)
	e_grid.add_theme_constant_override("v_separation", 5)
	e_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	acol.add_child(e_grid)
	for ei in Alien.EYE_COLORS.size():
		var eb := _make_swatch_dot(Alien.EYE_NAMES[ei], _pick_lobby_eye.bind(ei))
		eb.draw.connect(_draw_lobby_eye_dot.bind(eb, ei))
		e_grid.add_child(eb)
		_lobby_eye_btns.append(eb)

	UI.btn(acol, "기본 외형", _reset_lobby_aliens, UI.PAPER, 30, 14)
	refresh_wardrobe()


func _make_swatch_dot(tip_key: String, cb: Callable, px := 31) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(px, px)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_describe(b, tip_key, false)
	var empty := UI.box(Color.TRANSPARENT, 15, 0, 0)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 15, 2, 0))
	b.pressed.connect(SoundFX.play_click)
	b.pressed.connect(cb)
	return b


func _set_wardrobe_tab(tab: int) -> void:
	_wardrobe_tab = tab
	if _coat_grid != null:
		_coat_grid.visible = (tab == 0)
	if _alien_panel != null:
		_alien_panel.visible = (tab == 1)
	if tab == 1 and _coat_view != null and not _coat_view.button_pressed:
		_coat_view.button_pressed = true
	refresh_wardrobe()


func _select_edit_alien(role_idx: int) -> void:
	_edit_alien_role = clampi(role_idx, 0, 2)
	refresh_wardrobe()


func _pick_lobby_skin(skin_idx: int) -> void:
	var eyes := Alien.solo_eyes()
	Alien.set_solo_alien(_edit_alien_role, skin_idx, eyes[_edit_alien_role])
	_trio.refresh_aliens(true)
	main.rig.refresh_alien_styles()
	refresh_wardrobe()


func _pick_lobby_eye(eye_idx: int) -> void:
	var skins := Alien.solo_skins()
	Alien.set_solo_alien(_edit_alien_role, skins[_edit_alien_role], eye_idx)
	_trio.refresh_aliens(true)
	main.rig.refresh_alien_styles()
	refresh_wardrobe()


func _reset_lobby_aliens() -> void:
	for r in 3:
		Alien.set_solo_alien(r, r, r)
	Alien.set_my_alien(0, 0)
	_trio.refresh_aliens(true)
	main.rig.refresh_alien_styles()
	refresh_wardrobe()


func _draw_lobby_skin_dot(btn: Button, idx: int) -> void:
	var active := (Alien.solo_skins()[_edit_alien_role] == idx)
	_paint_skin_circle(btn, idx, active)


func _draw_lobby_eye_dot(btn: Button, idx: int) -> void:
	var active := (Alien.solo_eyes()[_edit_alien_role] == idx)
	_paint_eye_circle(btn, idx, active)


func _paint_skin_circle(btn: Button, idx: int, active: bool) -> void:
	var c := btn.size * 0.5
	var r := minf(c.x, c.y) - 1.0
	if active:
		btn.draw_circle(c, r, UI.INK)
		btn.draw_circle(c, r - 1.8, UI.YELLOW)
	btn.draw_circle(c, r - (3.4 if active else 2.0), UI.INK)
	btn.draw_circle(c, r - (5.6 if active else 4.2), Alien.SKIN_COLORS[idx])
	btn.draw_circle(c + Vector2(-2.6, -2.6), 2.2, Color(1, 1, 1, 0.75))


func _paint_eye_circle(btn: Button, idx: int, active: bool) -> void:
	var c := btn.size * 0.5
	var r := minf(c.x, c.y) - 1.0
	if active:
		btn.draw_circle(c, r, UI.INK)
		btn.draw_circle(c, r - 1.8, UI.YELLOW)
	btn.draw_circle(c, r - (3.4 if active else 2.0), Color("18102b"))
	btn.draw_arc(c + Vector2(0, 1.0), r - 7.4, 0.15 * PI, 0.85 * PI, 14, Alien.EYE_COLORS[idx], 3.2, true)
	btn.draw_circle(c + Vector2(-2.8, -2.8), 2.2, UI.PAPER)


func refresh_wardrobe() -> void:
	if is_instance_valid(_stamp_label):
		var stamps := GameProfile.s_stamps()
		_stamp_label.text = "★ %d" % stamps
		var badge := _stamp_label.get_parent().get_parent() as Control
		if badge != null:
			badge.tooltip_text = tr("황금 도장 %d개 · S랭크 달성 시 획득") % stamps
	if is_instance_valid(_tab_coat_btn) and is_instance_valid(_tab_alien_btn):
		var c_col := UI.YELLOW if _wardrobe_tab == 0 else UI.PAPER
		var a_col := UI.MINT if _wardrobe_tab == 1 else UI.PAPER
		_tab_coat_btn.add_theme_stylebox_override("normal", UI.box(c_col, 14, 3, 5, 3))
		_tab_coat_btn.add_theme_stylebox_override("hover", UI.box(c_col.lightened(.22), 14, 3, 5, 3))
		_tab_alien_btn.add_theme_stylebox_override("normal", UI.box(a_col, 14, 3, 5, 3))
		_tab_alien_btn.add_theme_stylebox_override("hover", UI.box(a_col.lightened(.22), 14, 3, 5, 3))
	for r in _alien_role_btns.size():
		var rb := _alien_role_btns[r]
		if is_instance_valid(rb):
			var r_col: Color = UI.COLORS[r] if _edit_alien_role == r else UI.PAPER
			rb.add_theme_stylebox_override("normal", UI.box(r_col, 12, 2, 4, 2 if _edit_alien_role == r else 0))
			rb.add_theme_stylebox_override("hover", UI.box(r_col.lightened(.2), 12, 2, 4, 2))
	for sb in _lobby_skin_btns:
		if is_instance_valid(sb):
			sb.queue_redraw()
	for eb in _lobby_eye_btns:
		if is_instance_valid(eb):
			eb.queue_redraw()
	for i in _swatches.size():
		var button := _swatches[i]
		if not is_instance_valid(button):
			continue
		var label := tr(Style.NAMES[i])
		if not Style.is_unlocked(i):
			label += "  ·  " + tr(Style.unlock_hint(i))
		button.tooltip_text = label
		button.accessibility_name = label
		button.queue_redraw()


func _mini_coat(button: Button, index: int) -> void:
	var active := index == (NetworkManager.coat_style if NetworkManager.preparing else Style.selected())
	var unlocked := Style.is_unlocked(index)
	var origin := button.size*.5
	var sc := 0.84 if button.size.y <= 50.0 else 0.94
	button.draw_set_transform(origin, 0.0, Vector2.ONE * sc)
	if active:
		button.draw_style_box(UI.box(UI.YELLOW,16,3,0),Rect2(-origin / sc, button.size / sc))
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
	if not unlocked and not NetworkManager.preparing:
		button.draw_style_box(UI.box(Color("221432a8"),13,0,0),Rect2(Vector2(2,2),button.size-Vector2(4,4)))
		var price := Style.cost(index)
		var affordable := price > 0 and GameProfile.s_stamps() >= price
		var tag := "★S" if Style.is_achievement(index) else ("★%d" % price)
		var pill_fill := UI.YELLOW if affordable else UI.INK
		var text_col := UI.INK if affordable else UI.YELLOW
		var pill := Rect2(Vector2(button.size.x * .5 - 20.0, button.size.y - 22.0), Vector2(40.0, 18.0))
		button.draw_style_box(UI.box(pill_fill, 8, 1, 0), pill)
		var font := GameProfile.font
		var tw := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		button.draw_string(font, Vector2(pill.position.x + (pill.size.x - tw) * .5, pill.position.y + 13.5), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, text_col)


func _toggle_coat_view(uncovered: bool) -> void:
	_trio.set_uncovered(uncovered)
	_describe(_coat_view,"코트 다시 입히기" if uncovered else "코트 속 보기")


func _choose_style(index: int) -> void:
	var unlocked_now := false
	if not Style.is_unlocked(index):
		if Style.is_achievement(index):
			SoundFX.play_denied()
			_notice.text = tr("잠긴 코트   ·   ") + tr(Style.unlock_hint(index))
			return
		var price := Style.cost(index)
		if GameProfile.buy_skin(index, price):
			unlocked_now = true
			SoundFX.play_victory()
		else:
			SoundFX.play_denied()
			_notice.text = tr("황금 도장 %d개가 필요해요   (보유 %d개 · S랭크 보상)") % [price, GameProfile.s_stamps()]
			return
	if not unlocked_now:
		SoundFX.foley.play("coat")
	_coat_view.button_pressed = false
	GameProfile.set_option("style",index)
	refresh_wardrobe()
	_trio.set_style(index)
	main.rig.set_style(index)
	if GameProfile.save_error:
		_notice.text = "코디를 저장할 수 없어요. 저장 폴더를 확인하세요."
	elif unlocked_now:
		_notice.text = tr("새 코트 해금!   %s") % tr(Style.NAMES[index])
	else:
		_notice.text = ""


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
	if _trio != null:
		_trio.refresh_aliens(false)
	refresh_wardrobe()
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
	_listening_action = ""
	_notice.show()
	_sheet.hide()
	_tint.hide()
	UI.clear(_sheet)
	_title.show()
	get_tree().paused = false
	main.input_blocked = false


func _input(event: InputEvent) -> void:
	if main.walking or _chat.editing:
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START:
			get_viewport().set_input_as_handled()
			if _page == "pause":
				_close()
			elif _page != "":
				_back()
			elif main.playing and not main.match_ended:
				_pause()
			return
		if event.button_index == JOY_BUTTON_B and _page != "":
			get_viewport().set_input_as_handled()
			if _page == "keybinds" and not _listening_action.is_empty():
				_listening_action = ""
				_keybinds()
			elif _page == "keybinds":
				_settings()
			elif _page == "stickers":
				_records()
			elif _page == "connecting":
				_cancel_join()
			elif _page == "internet":
				_room()
			elif _page == "room":
				_leave()
			elif _page == "prep":
				_prep.back()
			else:
				_back()
			return
	if not event is InputEventKey:
		return
	if not event.pressed or event.echo:
		return
	if _page == "keybinds" and not _listening_action.is_empty():
		get_viewport().set_input_as_handled()
		if event.keycode == KEY_ESCAPE:
			_listening_action = ""
			_keybinds()
			return
		if GameProfile.Controls.rebind(_listening_action, event.keycode):
			_listening_action = ""
			_keybinds()
		return
	if _page == "guide" and not main.mission.active and event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_LEFT,KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		var target: int = event.keycode - KEY_1
		if event.keycode in [KEY_LEFT,KEY_RIGHT]:
			target = posmod(_book_page + (1 if event.keycode == KEY_RIGHT else -1),4)
		_guide(target)
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _page == "prep":
			_prep.back()
		elif main.match_ended and main.playing:
			main._return_to_lobby()
		elif _page == "connecting":
			_cancel_join()
		elif _page == "stickers":
			_records()
		elif _page == "keybinds":
			_settings()
		elif _page == "internet":
			_room()
		elif _page == "room" and is_instance_valid(_entry) and _entry.has_focus():
			_entry.release_focus()
		elif _page == "room":
			_leave()
		elif _page != "":
			_back()
		elif main.playing and main.hud.inspection.visible:
			main.hud.inspection.clear(true)
			main._inspect_hold_x = false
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
	if _page == "bots":
		_solo()
	elif main.playing and _page != "pause":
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
	if page == "guide":
		card.add_theme_stylebox_override("panel",UI.box(UI.INK,23,3,18,7))
		return list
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
	UI.btn(list,"AI 동료와 테스트",show_bot_test,UI.YELLOW,58,22,"judge_wait").name = "BotTestButton"
	if GameProfile.encore_unlocked():
		UI.btn(list,"달빛 세탁소",NetworkManager.start_solo.bind(0,false,true),UI.MINT,48,22,"mishap_7").name = "EncoreButton"
	_levels = UI.column(list,8)
	_render_levels()
	for i in 3:
		var title: String = ["1    머리     외형 확인", "2    몸통     집어서 만져 보기", "3    다리     걷고 소리 듣기"][i]
		UI.btn(list,title,NetworkManager.start_solo.bind(i),UI.COLORS[i],66,25,UI.PORTRAITS[i])
	UI.btn(list,"돌아가기",_back)


func show_bot_test() -> void:
	if main.playing or main.walking or not NetworkManager.is_solo:
		return
	var list := _panel("bots","AI 동료와 테스트",912,"judge_wait")
	UI.label(list,"맡을 역할을 골라 시작하세요. 나머지 두 역할은 AI가 맡아요.",23)
	var cards := UI.row(list,18)
	var hints := [
		[["X","포장 살피기"],["R","상품 확인"],["Q E F","변장 고치기"]],
		[["좌클릭 꾹","집기"],["G","내려놓기"],["휠 클릭","계산대로"]],
		[["W S","앞뒤 이동"],["A D","회전하기"],["F","위치 파악"],["X","주문 소리 듣기"]]
	]
	for role in 3:
		var button := UI.btn(cards,"",NetworkManager.start_bot_test.bind(role),UI.COLORS[role],302)
		button.name = "BotRole%d" % role
		button.accessibility_name = tr(NetworkManager.ROLE_SHORT[role])
		_menu_style(button,UI.COLORS[role],24)
		var content := UI.column(button,6)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.image(content,UI.PORTRAITS[role],100)
		UI.label(content,NetworkManager.ROLE_SHORT[role],31,UI.INK,true)
		var controls := UI.column(content,5)
		controls.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		for hint in hints[role]:
			var row := UI.row(controls,10)
			var key := PanelContainer.new()
			key.add_theme_stylebox_override("panel",UI.box(UI.INK,10,0,3))
			key.custom_minimum_size.x = 67
			row.add_child(key)
			UI.label(key,hint[0],18,UI.PAPER,true)
			UI.label(row,hint[1],19)
			button.accessibility_description += "%s  %s  " % [tr(hint[0]),tr(hint[1])]
		# Keep the whole card clickable, including its keycaps and portrait.
		for child in button.find_children("*","Control",true,false):
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var footer := UI.row(list,16)
	UI.label(footer,"지구마트에서 시작해요. 테스트 기록은 저장되지 않아요.",19,UI.SOFT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := UI.btn(footer,"돌아가기",_back)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.custom_minimum_size.x = 145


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


func _guide(page := -1) -> void:
	var stage: int = main.run_stage if main.mission.active else 1
	if page < 0:
		page = 0
		if main.playing and stage == 1:
			if main.item_on_belt or main.paid or (main.held_item_node and main._near_checkout()):
				page = 1
			elif main.held_item_node and NetworkManager.local_role == 1:
				page = 2
	_book_page = page
	var book := _panel("guide","",1030,"")
	preload("res://scripts/CrewNotebook.gd").fill(book,page,stage,main.training,main.playing,_guide,_close)


func _records() -> void:
	var list := _panel("records","공물 수집 기록",1100,"crown_overlord")
	Album.new().setup(list,CATALOG,_back,_stickers)


func _stickers() -> void:
	var list := _panel("stickers","돌발 스티커",938,"mishap_7")
	var bits := GameProfile.mishap_stickers()
	var total := 0
	var ko := int(GameProfile.language=="ko")
	for stage in 3:
		var row := UI.row(list,12)
		var tint: Color = UI.COLORS[stage]
		var tab := UI.column(row,2)
		tab.custom_minimum_size.x = 168.
		tab.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.label(tab,"0%d" % (stage+1),30,UI.PURPLE)
		UI.label(tab,main.journey.NAMES[stage],22)
		for column in 3:
			var i := 3*stage+column
			var won := (bits & (1<<i)) != 0
			total += int(won)
			var slot := PanelContainer.new()
			slot.name = "Sticker%d" % i
			slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slot.add_theme_stylebox_override("panel",UI.box(tint.lightened(.56) if won else Color("ede3d2"),20,2,10,3 if won else 0))
			row.add_child(slot)
			var cell := UI.column(slot,3)
			var badge := UI.image(cell,"mishap_%d" % i,78)
			badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			badge.rotation_degrees = -6. if i%2 else 6.
			badge.pivot_offset = Vector2(39,39)
			if not won:
				badge.modulate = Color(0,0,0,.16)
			UI.label(cell,main.mishaps.LABELS[i][ko] if won else "?",20,UI.INK if won else UI.SOFT,true)
	UI.label(list.get_child(0),"%d / 9" % total,28,UI.PURPLE)
	UI.label(list,"세 명이 함께 위기를 넘기면 새 스티커를 붙여요.",20,UI.SOFT,true)
	if GameProfile.encore_unlocked():
		var solo := GameProfile.encore_best(true)
		var team := GameProfile.encore_best(false)
		UI.label(list,tr("달빛 세탁소 최고   ·   혼자 %s     협동 %s") % [tr("%.1f초") % solo if solo else "—",tr("%.1f초") % team if team else "—"],19,UI.PURPLE,true)
	UI.btn(list,"돌아가기",_records,UI.YELLOW)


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
	var display := UI.column(cols,8)
	display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(display,"화면과 언어",22,UI.PURPLE)
	_language_buttons(display)
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	UI.btn(display,"창 모드로 전환" if full else "전체 화면으로 전환",func():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		GameProfile.set_option("fullscreen",not full)
		_settings.call_deferred()
	,UI.PAPER,38,19)
	var sync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	_frame_limit_buttons(display,sync)
	_graphics_preset_buttons(display)
	var gfx_row := UI.row(display,6)
	var out_on := GameProfile.outline_enabled
	var out_btn := UI.btn(gfx_row,tr("외곽선") + " " + tr("켜짐" if out_on else "꺼짐"),func():
		GameProfile.set_outline_enabled(not out_on)
		_settings()
	,UI.MINT if out_on else UI.PAPER,38,16)
	out_btn.name = "OutlineToggle"
	out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mir_on := GameProfile.mirror_enabled
	var mir_btn := UI.btn(gfx_row,tr("3D 거울") + " " + tr("켜짐" if mir_on else "꺼짐"),func():
		GameProfile.set_mirror_enabled(not mir_on)
		_settings()
	,UI.MINT if mir_on else UI.PAPER,38,16)
	mir_btn.name = "MirrorToggle"
	mir_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rum_on := GameProfile.rumble_enabled
	var rum_btn := UI.btn(gfx_row,tr("패드 진동") + " " + tr("켜짐" if rum_on else "꺼짐"),func():
		GameProfile.set_rumble_enabled(not rum_on)
		if GameProfile.rumble_enabled:
			GameProfile.rumble(0.25, 0.25, 0.10)
		_settings()
	,UI.MINT if rum_on else UI.PAPER,38,16)
	rum_btn.name = "RumbleToggle"
	rum_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vsync_row := UI.row(display,6)
	var vsync := UI.btn(vsync_row,tr("수직 동기화") + " " + tr("켜짐" if sync else "꺼짐"),func():
		GameProfile.apply_vsync(not sync)
		GameProfile.set_option("vsync",not sync)
		_settings.call_deferred()
	,UI.MINT if sync else UI.PAPER,38,17)
	vsync.name = "VSync"
	vsync.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vsync.disabled = OS.get_cmdline_args().has("--disable-vsync")
	var reduce := _trio.reduce_motion
	var red_btn := UI.btn(vsync_row,tr("화면 흔들림 줄이기") + " " + tr("켜짐" if reduce else "꺼짐"),func():
		GameProfile.set_option("reduce_motion",not reduce)
		_trio.reduce_motion = not reduce
		main.rig.set_reduce_motion(not reduce)
		_settings()
	,UI.MINT if reduce else UI.PAPER,38,17)
	red_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mode := Dialogue.preference()
	UI.btn(display,tr("대사 표시") + "    " + tr(Dialogue.MODES[mode]),func():
		GameProfile.set_option("dialogue",(mode+1) % Dialogue.MODES.size())
		_settings()
	,UI.PAPER,38,18,"talk_head")
	UI.label(display,"시점 조작",22,UI.PURPLE)
	_slider(display,"시점 감도","look_speed",main.rig.look_speed,25,200)
	var look_row := UI.row(display,8)
	var invert: bool = main.rig.invert_y
	var inv_btn := UI.btn(look_row,tr("상하 반전") + "  " + tr("켜짐" if invert else "꺼짐"),func():
		GameProfile.set_option("invert_y",not invert)
		main.rig.load_look_options()
		_settings()
	,UI.MINT if invert else UI.PAPER,38,17)
	inv_btn.name = "InvertY"
	inv_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var classic: bool = main.rig.classic_legs
	var legs_btn := UI.btn(look_row,tr("다리 회전") + "  " + tr("키보드" if classic else "마우스"),func():
		GameProfile.set_option("classic_legs",not classic)
		main.rig.load_look_options()
		_settings()
	,UI.YELLOW if classic else UI.MINT,38,17)
	legs_btn.name = "ClassicLegs"
	legs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legs_btn.tooltip_text = tr("마우스: 마우스로 회전 · A/D 옆걸음 / 키보드: A/D 회전 · Q/E 옆걸음")
	var nav := UI.row(list,12)
	var kb := UI.btn(nav,"키 설정",_keybinds,UI.SKY,46,20)
	kb.name = "Keybinds"
	kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back_btn := UI.btn(nav,"돌아가기",_back,UI.YELLOW,46,20)
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _graphics_preset_buttons(parent: Control) -> void:
	var row := UI.row(parent,6)
	UI.label(row,"그래픽 품질",19).custom_minimum_size.x = 114
	var group := ButtonGroup.new()
	var names := {"high":"높음", "medium":"보통", "low":"낮음"}
	for preset in GameProfile.GRAPHICS_PRESETS:
		var active: bool = GameProfile.graphics_preset == preset
		var b := UI.btn(row,str(names[preset]),func():
			GameProfile.apply_graphics(preset)
			_settings()
		,UI.MINT if active else UI.PAPER,38,17)
		b.name = "Gfx" + preset.capitalize()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = active
		b.add_theme_stylebox_override("pressed",UI.box(UI.MINT,16,3,7,2))
		b.add_theme_stylebox_override("hover_pressed",UI.box(UI.MINT.lightened(.15),16,3,7,2))


func _keybinds(keep_listen := false) -> void:
	if not keep_listen:
		_listening_action = ""
	var list := _panel("keybinds","키 설정",880,"menu_settings")
	var modes := UI.row(list,12)
	var classic: bool = main.rig.classic_legs
	var legs_btn := UI.btn(modes,tr("다리 회전") + "    " + tr("키보드" if classic else "마우스"),func():
		GameProfile.set_option("classic_legs",not classic)
		main.rig.load_look_options()
		_keybinds()
	,UI.YELLOW if classic else UI.MINT,44,19)
	legs_btn.name = "KeybindClassicLegs"
	legs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st_toggle: bool = main.rig.stance_toggle
	var st_btn := UI.btn(modes,tr("높이 조작") + "    " + tr("토글" if st_toggle else "홀드"),func():
		GameProfile.set_option("stance_toggle",not st_toggle)
		main.rig.load_look_options()
		_keybinds()
	,UI.MINT if st_toggle else UI.PAPER,44,19)
	st_btn.name = "StanceToggle"
	st_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",22)
	grid.add_theme_constant_override("v_separation",10)
	list.add_child(grid)
	for entry in GameProfile.Controls.REBINDABLE:
		var action: String = entry[0]
		var desc: String = entry[1]
		var row := UI.row(grid,10)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := UI.label(row,desc,19,UI.INK)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var waiting := _listening_action == action
		var cap := tr("키 입력…") if waiting else GameProfile.Controls.key_label(action)
		var btn := UI.btn(row,cap,func():
			_listening_action = "" if waiting else action
			_keybinds(not waiting)
		,UI.CORAL if waiting else UI.PAPER,42,18)
		btn.name = "Rebind_" + action
		btn.custom_minimum_size.x = 128
		if not waiting:
			btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	UI.label(list,"Esc로 취소 · 좌/우클릭과 휠 조작은 기본 유지돼요",16,UI.PURPLE,true)
	UI.label(list,"패드: 좌스틱 이동 · 우스틱 시점/회전 · A 상호작용 · B 낮추기/반납 · X 수리/듣기 · Y 핑",15,UI.SOFT,true)
	var foot := UI.row(list,12)
	var reset_btn := UI.btn(foot,"기본값 복원",func():
		GameProfile.Controls.reset_all()
		_keybinds()
	,UI.PAPER,46,19)
	reset_btn.name = "ResetKeys"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var done_btn := UI.btn(foot,"돌아가기",_settings,UI.YELLOW,46,19)
	done_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _frame_limit_buttons(parent: Control, sync: bool) -> void:
	var row := UI.row(parent,8)
	UI.label(row,"프레임 제한",19).custom_minimum_size.x = 114
	var group := ButtonGroup.new()
	for limit in GameProfile.FPS_LIMITS:
		var button := UI.btn(row,"%d FPS" % limit,GameProfile.apply_fps_limit.bind(limit),UI.PAPER,38,18)
		button.name = "Fps%d" % limit
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = Engine.max_fps == limit
		button.add_theme_stylebox_override("pressed",UI.box(UI.MINT,16,3,7,2))
		button.add_theme_stylebox_override("hover_pressed",UI.box(UI.MINT.lightened(.15),16,3,7,2))
		if sync:
			button.tooltip_text = tr("수직 동기화가 켜져 있으면 모니터 주사율에 따라 프레임이 제한될 수 있어요.")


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
	var coat_on := VoiceChat.coat_filter
	var filt_btn := UI.btn(sound,tr("코트 음성 필터") + "    " + tr("켜짐" if coat_on else "꺼짐"),func():
		VoiceChat.set_coat_filter(not VoiceChat.coat_filter)
		_settings()
	,UI.MINT if coat_on else UI.PAPER,40,19)
	filt_btn.name = "CoatFilterToggle"
	filt_btn.tooltip_text = tr("작전 중 몸통·다리 목소리에 코트 천 너머 먹먹한 효과를 넣어요.")
	var privacy := UI.label(sound,"마이크 입력은 V를 누르는 동안에만 팀에 전송돼요.",18,UI.SOFT)
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _language_buttons(parent: Control, on_title := false) -> void:
	# Always show both native names, even when the current locale is unfamiliar.
	var row := UI.row(parent,4 if on_title else 12)
	var group := ButtonGroup.new()
	for code in GameProfile.LANGUAGES:
		var active: bool = code == GameProfile.language
		var button := UI.btn(row,"English" if code == "en" else "한국어",
			_change_language.bind(code),UI.MINT if active else UI.PAPER,43,20)
		button.name = ("TitleLanguage" if on_title else "Language") + code.capitalize()
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = active
		if on_title:
			_title_languages[code] = button
			button.custom_minimum_size.x = 95
			button.add_theme_stylebox_override("normal",UI.box(UI.INK,20,0,6))
			button.add_theme_stylebox_override("hover",UI.box(UI.PAPER,20,0,6))
			button.add_theme_stylebox_override("pressed",UI.box(UI.MINT,20,0,6))
			button.add_theme_stylebox_override("hover_pressed",UI.box(UI.MINT.lightened(.15),20,0,6))
			button.add_theme_color_override("font_color",UI.PAPER)
			button.add_theme_color_override("font_focus_color",UI.PAPER)
		else:
			button.add_theme_stylebox_override("pressed",UI.box(UI.MINT,16,3,7,2))
			button.add_theme_stylebox_override("hover_pressed",UI.box(UI.MINT.lightened(.15),16,3,7,2))


func _change_language(code: String) -> void:
	if code == GameProfile.language:
		return
	GameProfile.set_language(code)
	if _page == "settings":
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
	var list := _panel("room","친구와 잠입   /   2~3인",704,"menu_crew")
	var host := UI.row(list)
	_name_field = UI.entry(host,"내 이름",GameProfile.setting("name",""),12)
	_name_field.custom_minimum_size.x = 248 if not NetworkManager.steam.available else 188
	var host_btn := UI.btn(host,"방 만들기",_connect_room.bind(true,false,not NetworkManager._loopback),UI.MINT)
	host_btn.tooltip_text = tr("인터넷 방을 열어요. 포트포워딩 없이 6자리 코드로 어디서나 참가할 수 있어요.")
	var lan_btn := UI.btn(host,"LAN 방",_connect_room.bind(true,false,false),UI.PAPER,50,19)
	lan_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lan_btn.tooltip_text = tr("같은 공유기(Wi-Fi)나 한 PC에서 인터넷 없이 직접 연결해요.")
	if NetworkManager.steam.available:
		UI.btn(host,Internet.copy("steam_host"),_connect_room.bind(true,true,false),UI.SKY,50,19)
	UI.label(list,"방 코드로 바로 참가",23)
	var direct := UI.row(list)
	_code = UI.entry(direct,"코드 6자리",_last_code,6)
	_code.custom_minimum_size.x = 166
	_code.text_submitted.connect(func(_text: String): _connect_room(false))
	_address = UI.entry(direct,"직접 IP 또는 초대 문구 (선택)",_last_address,128)
	_address.custom_minimum_size.x = 292
	_address.text_submitted.connect(func(_text: String): _connect_room(false))
	UI.btn(direct,"붙여넣기",_paste_invite,UI.PAPER,48,19).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UI.label(list,"6자리 코드만 입력하면 다른 집·같은 공유기·한 PC 어디서나 바로 참가해요.",18,UI.SOFT)
	var actions := UI.row(list)
	UI.btn(actions,"주변 방 찾기",_search,UI.SKY,50,21)
	if not NetworkManager.retry_invite.is_empty():
		UI.btn(actions,Internet.copy("retry"),_retry_room,UI.MINT,50,18)
	UI.btn(actions,"참가",_connect_room.bind(false),UI.YELLOW)
	_rooms = UI.column(list,8)
	_rooms.hide()
	_status_line(list)
	UI.btn(list,"돌아가기",_leave)


func _paste_invite() -> void:
	var copied := DisplayServer.clipboard_get().strip_edges()
	if NetworkManager._valid_code(copied.to_upper()):
		_code.text = copied.to_upper()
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


func _retry_room() -> void:
	if not NetworkManager.retry_invite.is_empty():
		if NetworkManager._valid_code(NetworkManager.retry_invite.to_upper()):
			_code.text = NetworkManager.retry_invite.to_upper()
			_address.clear()
		else:
			_address.text = NetworkManager.retry_invite
			_code.clear()
		_connect_room(false)


func _steam_invite(id: int) -> void:
	if main.playing or main.walking or not NetworkManager.is_solo:
		return
	NetworkManager.stop_search()
	_last_address = "Steam/" + str(id)
	_last_code = ""
	_room()
	_status_changed(Internet.copy("steam_received"))


func _connect_room(host: bool, use_steam := false, use_relay := false) -> void:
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
		err = NetworkManager.host_game(NetworkManager.DEFAULT_PORT,nickname,main.difficulty,use_steam,use_relay)
	elif _last_address.begins_with("Steam/"):
		var id := NetworkManager.steam.launch_lobby(PackedStringArray(["+connect_lobby",_last_address.trim_prefix("Steam/")]))
		err = NetworkManager.join_steam(id,nickname)
		if err != OK:
			_status_changed(Internet.copy("steam_failed"))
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
	_relay_pill = null
	_relay_pill_lbl = null
	UI.image(list.get_child(0),"check_done",31)
	_count = UI.label(list.get_child(0),"",24,UI.PURPLE)
	if host and NetworkManager.via_steam:
		var action := UI.btn(list,Internet.copy("steam_send"),NetworkManager.steam.invite,UI.MINT,48,21)
		action.disabled = NetworkManager.steam.lobby == 0
	elif host and NetworkManager.via_relay:
		var invite := UI.row(list)
		UI.label(invite,"방 코드",20,UI.SOFT)
		var code_lbl := UI.label(invite,NetworkManager.room_code,33,UI.PURPLE)
		code_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		code_lbl.custom_minimum_size.x = 160
		_relay_pill = PanelContainer.new()
		_relay_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		invite.add_child(_relay_pill)
		_relay_pill_lbl = UI.label(_relay_pill,"",16,UI.INK,true)
		_update_relay_pill()
		UI.btn(invite,"코드 복사",_copy_invite,UI.MINT,48,21)
		var to_lan := UI.btn(invite,"LAN 전환",_switch_to_lan,UI.PAPER,48,18)
		to_lan.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		to_lan.tooltip_text = tr("인터넷 중계 대신 같은 네트워크(LAN) 직접 연결로 방을 다시 열어요.")
	elif host:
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
		var internet := UI.btn(invite,Internet.copy("panel"),_internet_panel,UI.SKY,48,19)
		internet.disabled = NetworkManager._loopback
	var cols := UI.row(list,24)
	var controls := UI.column(cols,10)
	controls.custom_minimum_size.x = 502
	_roles = UI.column(controls,9)
	_levels = UI.column(controls,6)
	_build_room_alien_picker(controls)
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


func _update_relay_pill() -> void:
	if not is_instance_valid(_relay_pill) or not is_instance_valid(_relay_pill_lbl):
		return
	if NetworkManager.relay_ready:
		_relay_pill.add_theme_stylebox_override("panel", UI.box(UI.MINT, 14, 2, 7))
		_relay_pill_lbl.text = tr("온라인 방 열림 · 어디서나 코드 접속")
	elif not NetworkManager.relay_error.is_empty():
		_relay_pill.add_theme_stylebox_override("panel", UI.box(UI.CORAL, 14, 2, 7))
		_relay_pill_lbl.text = tr("중계 연결 실패 · LAN 전환 권장")
	else:
		_relay_pill.add_theme_stylebox_override("panel", UI.box(UI.YELLOW, 14, 2, 7))
		_relay_pill_lbl.text = tr("온라인 방 여는 중…")


func _switch_to_lan() -> void:
	var nickname := str(NetworkManager.peer_names.get(1, GameProfile.setting("name", "")))
	var level := NetworkManager.difficulty
	_opening = true
	var err := NetworkManager.host_game(NetworkManager.DEFAULT_PORT, nickname, level, false, false)
	_opening = false
	if err == OK:
		_waiting_room()


func _build_room_alien_picker(parent: Control) -> void:
	_room_skin_btns.clear()
	_room_eye_btns.clear()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#f4e9d4"), 15, 2, 8))
	parent.add_child(card)
	var col := UI.column(card, 4)
	var r1 := UI.row(col, 6)
	r1.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(r1, "내 외계인", 16, UI.PURPLE, true).custom_minimum_size.x = 84
	UI.label(r1, "피부", 15, UI.SOFT).custom_minimum_size.x = 40
	for si in Alien.SKIN_COLORS.size():
		var sb := _make_swatch_dot(Alien.SKIN_NAMES[si], func(): NetworkManager.set_my_alien(si, Alien.my_eye()), 27)
		sb.draw.connect(func(): _paint_skin_circle(sb, si, Alien.my_skin() == si))
		r1.add_child(sb)
		_room_skin_btns.append(sb)
	var r2 := UI.row(col, 6)
	r2.alignment = BoxContainer.ALIGNMENT_CENTER
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 84
	r2.add_child(spacer)
	UI.label(r2, "눈빛", 15, UI.SOFT).custom_minimum_size.x = 40
	for ei in Alien.EYE_COLORS.size():
		var eb := _make_swatch_dot(Alien.EYE_NAMES[ei], func(): NetworkManager.set_my_alien(Alien.my_skin(), ei), 27)
		eb.draw.connect(func(): _paint_eye_circle(eb, ei, Alien.my_eye() == ei))
		r2.add_child(eb)
		_room_eye_btns.append(eb)


func _draw_peer_alien_badge(canvas: Control, skin_idx: int, eye_idx: int) -> void:
	var c := canvas.size * 0.5
	var sk: Color = Alien.SKIN_COLORS[Alien.clamp_skin(skin_idx)]
	var ey: Color = Alien.EYE_COLORS[Alien.clamp_eye(eye_idx)]
	# Cute mini mochi alien head + dark starry eyes with synced iris color
	canvas.draw_circle(c, 14.0, UI.INK)
	canvas.draw_circle(c, 11.6, sk)
	for side in [-1.0, 1.0]:
		var ep := c + Vector2(side * 4.4, 0.8)
		canvas.draw_circle(ep, 3.6, Color("18102b"))
		canvas.draw_arc(ep + Vector2(0, 0.4), 2.1, 0.1 * PI, 0.9 * PI, 8, ey, 1.6, true)
		canvas.draw_circle(ep + Vector2(-1.1, -1.1), 1.0, UI.PAPER)


func _copy_invite() -> void:
	DisplayServer.clipboard_set(NetworkManager.invite_string(_invite_ip))
	if NetworkManager.via_relay:
		_status.text = tr("방 코드 %s를 복사했어요. 친구에게 보내 주세요.") % NetworkManager.room_code
	else:
		_status.text = "초대 문구를 복사했어요. 친구 두 명에게 보내 주세요."


func _refresh_invite() -> void:
	if _page == "internet":
		_internet_panel()
	elif _page == "room" and NetworkManager.via_relay and multiplayer.is_server():
		_update_relay_pill()
	elif _page == "room" and NetworkManager.via_steam and multiplayer.is_server():
		_notice.text = ""
		_waiting_room()


func _internet_panel() -> void:
	if NetworkManager.is_solo or NetworkManager.via_steam or not multiplayer.is_server():
		_room()
		return
	var route := NetworkManager.internet
	var list := _panel("internet",Internet.copy("panel"),670,"menu_crew")
	for key in ["note","privacy"]:
		var note := UI.label(list,Internet.copy(key),20,UI.INK)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_line(list)
	var actions := UI.row(list)
	UI.btn(actions,"돌아가기",_room)
	_status.text = ""
	match route.state:
		Internet.State.REQUESTING:
			_status.text = Internet.copy("waiting")
			UI.btn(actions,"연결 취소",_close_internet,UI.CORAL)
		Internet.State.CLOSING:
			_status.text = Internet.copy("closing")
		Internet.State.READY:
			_status.text = Internet.copy("ready") % [route.port,NetworkManager._port]
			UI.btn(actions,Internet.copy("close"),_close_internet,UI.CORAL,48,19)
			UI.btn(actions,Internet.copy("copy"),_copy_internet,UI.MINT,48,19)
		_:
			if not route.message.is_empty():
				_status.text = Internet.copy(route.message)
			UI.btn(actions,Internet.copy("open"),_open_internet,UI.YELLOW,48,20)


func _open_internet() -> void:
	if NetworkManager.open_internet() == OK:
		_internet_panel()
	else:
		_status.text = Internet.copy("busy")


func _close_internet() -> void:
	NetworkManager.internet.close()
	_internet_panel()


func _copy_internet() -> void:
	var invite := NetworkManager.internet_invite()
	if not invite.is_empty():
		DisplayServer.clipboard_set(invite)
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
		slot.add_theme_stylebox_override("panel",UI.box(color,15,2 if id else 0,8))
		var row := UI.row(slot,8)
		if not id:
			UI.label(row,"+",28,UI.SOFT,true).custom_minimum_size = Vector2(34,34)
			UI.label(row,"빈자리 (2인 시작 가능)" if i == 2 and ids.size() == 2 else "빈자리",20,UI.SOFT)
			continue
		var icon := UI.image(row,"crown_overlord" if id == 1 else "menu_crew",34)
		icon.accessibility_name = tr("방장" if id == 1 else "동료")
		var look := NetworkManager.peer_alien(id, i)
		var face_badge := Control.new()
		face_badge.custom_minimum_size = Vector2(30, 30)
		face_badge.tooltip_text = tr(Alien.SKIN_NAMES[look.x]) + " · " + tr(Alien.EYE_NAMES[look.y])
		face_badge.draw.connect(_draw_peer_alien_badge.bind(face_badge, look.x, look.y))
		row.add_child(face_badge)
		var who := str(NetworkManager.peer_names[id])
		var nick := UI.label(row,(tr("나  ·  ") if id == mine else "") + who,21)
		nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var done: bool = NetworkManager.peer_ready.get(id,false)
		ready += int(done)
		var status := UI.image(row,"check_done" if done else "check_todo",32)
		status.accessibility_name = tr("준비 완료" if done else "대기 중")
	for sb in _room_skin_btns:
		if is_instance_valid(sb):
			sb.queue_redraw()
	for eb in _room_eye_btns:
		if is_instance_valid(eb):
			eb.queue_redraw()
	var target_count := maxi(2, ids.size())
	_count.text = "%d / %d" % [ready, target_count]
	_count.accessibility_name = tr("입장   %d / 3      준비   %d / %d") % [ids.size(),ready,target_count]
	_ready_btn.text = "준비 취소" if NetworkManager.peer_ready.get(mine,false) else "준비 완료"
	if multiplayer.is_server():
		_start_btn.disabled = not NetworkManager.can_start_match()
	_render_levels()
	if ids.size() == 2 and ready == 2:
		_status.text = "2인 듀오 준비 끝! 방장이 바로 작전을 시작할 수 있어요."
	elif ids.size() == 3 and ready == 3:
		_status.text = "3인 트리오 준비 끝! 방장이 작전을 시작할 수 있어요."
	elif ids.size() == 2:
		_status.text = "2인 듀오로 바로 시작하거나 한 명 더 초대할 수 있어요."
	else:
		_status.text = "분장실에서 역할을 의논하거나 무작위로 섞을 수 있어요."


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
