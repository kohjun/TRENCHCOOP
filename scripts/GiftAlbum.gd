extends VBoxContainer

## Two families per spread. Each row keeps all four flavors side by side.
## Save keys stay locale-independent even when a different language is chosen.
const UI = preload("res://scripts/Sticker.gd")
const PAGE := 8
const DEPARTMENT := 24
const TABS := ["냉장고", "간식", "음료", "이전 기록"]
const LEGACY := [
	["특대 지구 우유", "blue_carton"], ["딸기 미니 우유", "red_carton"],
	["치즈 냉동 피자", "red_flatbox"], ["허브 크래커 상자", "green_flatbox"],
	["얼음 에너지 캔", "green_can"], ["블루 소다 미니캔", "blue_can"],
]

var _catalog: Array
var _tabs: Array[Button] = []
var _page := 0
var _pages := 0
var _grid: GridContainer
var _folio: Label
var _prev: Button
var _next: Button
var _totals := [0,0,0,0]
var _zoom: CanvasLayer
var _source: Button


func setup(list: VBoxContainer, items: Array, back: Callable, scrapbook := Callable()) -> void:
	name = "GiftAlbum"
	_catalog = items
	list.add_child(self)
	add_theme_constant_override("separation",15)
	var last: Variant = GameProfile.file.get_value("career","last_gift","")
	var count := 0
	for index in items.size():
		var key: String = items[index].name
		if _earned(key):
			count += 1
			_totals[index / DEPARTMENT] += 1
			if key == last:
				_page = index / PAGE
	for gift in LEGACY:
		if _earned(gift[0]):
			_totals[3] += 1
	_pages = items.size() / PAGE + int(_totals[3] > 0)
	var heading := list.get_child(0)
	var progress := ProgressBar.new()
	progress.name = "Collected"
	progress.custom_minimum_size = Vector2(178,18)
	progress.size_flags_vertical = SIZE_SHRINK_CENTER
	progress.add_theme_stylebox_override("background", UI.box(Color("#e2d6c2"),10,2,0))
	progress.add_theme_stylebox_override("fill",UI.box(UI.MINT,10,2,0))
	progress.show_percentage = false
	progress.max_value = items.size()
	progress.value = count
	heading.add_child(progress)
	UI.label(heading,"%d / %d" % [count,items.size()],24,UI.PURPLE)
	UI.label(heading,"   "+tr("탈출 %d회") % GameProfile.wins(),21,UI.SOFT)
	var tabs := UI.row(self)
	for i in (4 if _totals[3] > 0 else 3):
		var total := LEGACY.size() if i == 3 else DEPARTMENT
		var caption := "%s    %d / %d" % [tr(TABS[i]),_totals[i],total]
		var tab := UI.btn(tabs,caption,_show_page.bind(i*3),UI.PAPER,44,22)
		tab.name = "Department%d" % i
		_tabs.append(tab)
	_grid = GridContainer.new()
	_grid.name = "Stickers"
	_grid.custom_minimum_size.y = 396
	_grid.add_theme_constant_override("h_separation",14)
	_grid.add_theme_constant_override("v_separation",14)
	add_child(_grid)
	var summary := UI.row(self,8)
	UI.image(summary,"crown_overlord",27)
	UI.label(summary,"실수 없이 탈출하면 왕관을 받아요.",18,UI.SOFT).size_flags_horizontal = SIZE_EXPAND_FILL
	var solo := GameProfile.run_best(true)
	var team := GameProfile.run_best(false)
	UI.label(summary,tr("연속 작전 최고   ·   혼자 %s     협동 %s") % [tr("%.1f초") % solo if solo else "—",tr("%.1f초") % team if team else "—"],19,UI.PURPLE)
	var nav := UI.row(self)
	_prev = UI.btn(nav,"이전",_turn.bind(-1),UI.PAPER,48,22)
	_prev.name = "PreviousPage"
	_folio = UI.label(nav,"",23,UI.PURPLE,true)
	_folio.custom_minimum_size.x = 112
	_next = UI.btn(nav,"다음",_turn.bind(1),UI.PAPER,48,22)
	_next.name = "NextPage"
	if scrapbook.is_valid():
		var book := UI.btn(nav,"돌발 스티커",scrapbook,UI.MINT,48,21,"mishap_7")
		book.name = "MishapBook"
		book.size_flags_stretch_ratio = 1.55
	var done := UI.btn(nav,"돌아가기",back,UI.YELLOW,48,22)
	done.name = "CloseAlbum"
	done.size_flags_stretch_ratio = 1.45
	_show_page(_page)


static func _earned(key: String) -> bool:
	return GameProfile.best(key,true) > 0. or GameProfile.best(key,false) > 0.


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _zoom != null:
		get_viewport().set_input_as_handled()
		if event.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			_close_zoom()
		return
	if event.keycode in [KEY_LEFT,KEY_PAGEUP,KEY_RIGHT,KEY_PAGEDOWN]:
		get_viewport().set_input_as_handled()
		_turn(-1 if event.keycode in [KEY_LEFT,KEY_PAGEUP] else 1)


func _turn(delta: int) -> void:
	if _page + delta >= 0 and _page + delta < _pages:
		_show_page(_page+delta)


func _show_page(index: int) -> void:
	_page = index
	_prev.disabled = index == 0
	_next.disabled = index == _pages-1
	_folio.text = "%02d / %02d" % [index+1,_pages]
	var section := index / 3
	for i in _tabs.size():
		var tint: Color = [UI.SKY,UI.YELLOW,UI.MINT,UI.CORAL][i] if section == i else UI.PAPER
		_tabs[i].add_theme_stylebox_override("normal", UI.box(tint,16,3,7,4))
		_tabs[i].add_theme_stylebox_override("hover", UI.box(tint.lightened(.18),16,3,7,4))
	UI.clear(_grid)
	if section == 3:
		_grid.columns = 3
		for i in LEGACY.size():
			_card(i,LEGACY[i][0],"look_"+LEGACY[i][1],UI.YELLOW,true)
	else:
		_grid.columns = 4
		for i in range(index*PAGE,(index+1)*PAGE):
			var product: Dictionary = _catalog[i]
			_card(i,product.name,"res://assets/labels/sku_%02d.png" % i,Color(product.body),false)


func _center_in_board(node: Control, offset := Vector2.ZERO) -> void:
	var origin := offset - node.custom_minimum_size*.5
	node.set_anchors_preset(PRESET_CENTER)
	node.offset_left = origin.x
	node.offset_top = origin.y
	node.offset_right = origin.x + node.custom_minimum_size.x
	node.offset_bottom = origin.y + node.custom_minimum_size.y


func _card(index: int, key: String, art: String, color: Color, legacy: bool) -> void:
	var found := _earned(key)
	var perfect: bool = found and GameProfile.file.get_value("perfect",key,false) == true
	var card := PanelContainer.new()
	card.name = ("Archive" if legacy else "Gift") + "%02d" % index
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.size_flags_vertical = SIZE_EXPAND_FILL
	var tint := UI.PAPER.lerp(color,.33 if found else .13)
	var style := UI.box(tint,20,3 if found else 2,11,3 if found else 0)
	if not found:
		style.border_color = UI.SOFT.lerp(tint,.64)
	card.add_theme_stylebox_override("panel",style)
	_grid.add_child(card)
	var contents := UI.column(card,1)
	var artboard := Control.new()
	artboard.size_flags_vertical = SIZE_EXPAND_FILL
	contents.add_child(artboard)
	var number := UI.label(artboard,"#%02d" % (index+1),19,UI.INK if found else UI.SOFT)
	number.position = Vector2(3,0)
	if found:
		var badge := UI.image(artboard,"crown_overlord" if perfect else "check_done",34)
		badge.set_anchors_preset(PRESET_TOP_RIGHT)
		badge.offset_left = -34
		badge.offset_right = 0
		badge.offset_top = 0
		badge.offset_bottom = 34
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel",UI.box(Color.WHITE,9,0,5,2 if found else 0))
	artboard.add_child(frame)
	var print_art := UI.image(frame,art,1)
	print_art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# A butter wrapper and a cereal box shouldn't both look like square cards.
	var ratio := print_art.texture.get_size().aspect() if print_art.texture else 1.
	var height := minf(91. if found else 108., 130. / ratio)
	frame.custom_minimum_size = Vector2(roundf(height*ratio),roundf(height)) + Vector2.ONE * 10.
	if not found:
		print_art.modulate.a = .36
	_center_in_board(frame)
	frame.pivot_offset = frame.custom_minimum_size*.5
	frame.rotation = -.055 if index%2 == 0 else .055
	if not found:
		var seal := Label.new()
		seal.text = "?"
		seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		seal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		seal.add_theme_font_size_override("font_size",26)
		seal.add_theme_color_override("font_color",UI.INK)
		seal.add_theme_stylebox_override("normal", UI.box(UI.PAPER,20,2,1))
		seal.custom_minimum_size = Vector2(39,39)
		artboard.add_child(seal)
		_center_in_board(seal,frame.custom_minimum_size*.5-Vector2(1,4))
		card.accessibility_name = "%02d  %s" % [index+1,tr("미발견")]
		return
	var title := UI.label(contents,tr(key),22,UI.INK,true)
	title.name = "Title"
	var px := 22
	var font := title.get_theme_font("font")
	while px > 16 and font.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > 223:
		px -= 1
	title.add_theme_font_size_override("font_size",px)
	title.clip_text = true
	title.tooltip_text = title.text
	var scores := UI.row(contents,10)
	scores.alignment = BoxContainer.ALIGNMENT_CENTER
	for solo in [true,false]:
		var best := GameProfile.best(key,solo)
		UI.label(scores,"%s %s" % [tr("혼자" if solo else "협동"),GameProfile.clock(best) if best else "—"],17,UI.SOFT)
	if not legacy:
		var inspect := Button.new()
		inspect.name = "Inspect%02d" % index
		inspect.accessibility_name = title.text
		inspect.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		inspect.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
		var hover := UI.box(Color("#ffffff16"),14,2,0)
		hover.border_color = UI.PURPLE
		for state in ["hover","pressed","focus"]:
			inspect.add_theme_stylebox_override(state,hover)
		card.add_child(inspect)
		inspect.pressed.connect(_open_zoom.bind(index,inspect))


func _open_zoom(index: int, source: Button) -> void:
	if _zoom != null:
		return
	_source = source
	SoundFX.play_click()
	_zoom = CanvasLayer.new()
	_zoom.layer = 11
	add_child(_zoom)
	var curtain := Button.new()
	curtain.name = "DismissSticker"
	curtain.theme = GameProfile.ui_theme
	curtain.accessibility_name = tr("돌아가기")
	curtain.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var shade := UI.box(Color("#1d1033cc"),0,0,0)
	for state in ["normal","hover","focus","pressed","hover_pressed"]:
		curtain.add_theme_stylebox_override(state,shade)
	_zoom.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	curtain.pressed.connect(_close_zoom)
	curtain.grab_focus()
	var center := CenterContainer.new()
	curtain.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var gift: Dictionary = _catalog[index]
	var panel := PanelContainer.new()
	panel.name = "StickerCloseup"
	var tint := UI.PAPER.lerp(Color(gift.body),.37)
	panel.add_theme_stylebox_override("panel",UI.box(tint,26,4,22,7))
	center.add_child(panel)
	var stack := UI.column(panel,18)
	var heading := UI.row(stack)
	UI.label(heading,"#%02d" % (index+1),23,UI.SOFT)
	UI.label(heading,gift.name,31,UI.INK,true).size_flags_horizontal = SIZE_EXPAND_FILL
	UI.label(heading,"Esc",20,UI.SOFT,true)
	var sticker := PanelContainer.new()
	sticker.size_flags_horizontal = SIZE_SHRINK_CENTER
	sticker.add_theme_stylebox_override("panel",UI.box(Color.WHITE,13,0,8,3))
	stack.add_child(sticker)
	var art := UI.image(sticker,"res://assets/labels/sku_%02d.png" % index,1)
	if art.texture:
		var ratio := art.texture.get_size().aspect()
		var height := minf(427.,566./ratio)
		art.custom_minimum_size = Vector2(height*ratio,height)
	var row := UI.row(stack,28)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	if GameProfile.file.get_value("perfect",gift.name,false) == true:
		UI.image(row,"crown_overlord",34)
	for solo in [true,false]:
		var best := GameProfile.best(gift.name,solo)
		UI.label(row,"%s  %s" % [tr("혼자" if solo else "협동"),GameProfile.clock(best) if best else "—"],23)
	# The entire modal is one dismiss target. Transparent areas also close it.
	center.mouse_filter = MOUSE_FILTER_IGNORE
	for child in center.find_children("*","Control",true,false):
		child.mouse_filter = MOUSE_FILTER_IGNORE
	if not GameProfile.setting("reduce_motion",false):
		UI.pop(panel)


func _close_zoom() -> void:
	if _zoom == null:
		return
	SoundFX.play_click()
	_zoom.queue_free()
	_zoom = null
	if is_instance_valid(_source):
		_source.grab_focus()
	_source = null
