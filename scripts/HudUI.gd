extends CanvasLayer

signal restart_requested
signal run_requested
signal encore_requested
signal continue_requested
signal regroup_requested
signal team_input(code: int)
signal lobby_requested
signal face_fix_clicked(glitch_kind: String)

const UI = preload("res://scripts/Sticker.gd")
const Relay = preload("res://scripts/CrewRelay.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const RankScore = preload("res://scripts/RankScore.gd")
const Feedback = preload("res://scripts/ActionFeedback.gd")
const Dialogue = preload("res://scripts/StoryDialogue.gd")
var story: Dialogue
const Review = preload("res://scripts/RobotReview.gd")
var review: Review
const SonarDial = preload("res://scripts/SonarDial.gd")
const ResultDiorama = preload("res://scripts/ResultDiorama.gd")
const Mart = preload("res://scripts/MartBuilder.gd")
const PLUM := Color("#271934f5")

var _layer: Control
var _peep: ColorRect
var _peep_mat: ShaderMaterial
var _mirror: PanelContainer
var _reflection: Camera3D
var _glass: TextureRect
var _headset: PanelContainer
var _role: PanelContainer
var _clues: HBoxContainer
var _tool: VBoxContainer
var _meter: ProgressBar
var _danger: HBoxContainer
var _repairs: HBoxContainer
var _face: Array[Button] = []
var _handling: PanelContainer
var _duo_bar: PanelContainer
var _duo_bar_row: HBoxContainer
var _duo_bar_key := ""
var _duo_temp_target := ""
var _bottom: VBoxContainer
var _coach := preload("res://scripts/GloveCoach.gd").new()
var _actions: HBoxContainer
var _holding := false
var _controls_language := ""
var _go_checkout: HBoxContainer
var _hide_hands: PanelContainer
var _staff: HBoxContainer
var _distance: Label
var _progress: PanelContainer
var _clock: Label
var _stage: Label
var _step: TextureRect
var _rehearsal: PanelContainer
var _rehearsal_row: HBoxContainer
var _rehearsal_mode := ""
var _guide: PanelContainer
var _guide_row: HBoxContainer
var _guide_mode := ""
var _bot: PanelContainer
var _bot_icon: TextureRect
var _bot_name: Label
var _bot_line: Label
var _bot_speaker := -1
var _toast: PanelContainer
var _speech: Label
var _eye: TextureRect
var _result: Control
var _time := 0.0
var _speech_left := 0.0

var _current := -1
var _watch := 0
var _target := ""
var _crosshair: Panel
var _task: PanelContainer
var _task_row: VBoxContainer
var _task_key := ""
var _bearing_label: Label
var _needle: Control
var _dial: SonarDial
var _height_bars: Array[PanelContainer] = []
var _previous_tier := ""
var _ping_left := 0.
var _field_message := ""
var _callout: PanelContainer
var _caller: TextureRect
var _message: Label
var _feedback: Feedback
const PackInspection = preload("res://scripts/PackInspection.gd")
var inspection := PackInspection.new()
var _listed: Array = []
var _right: PanelContainer
var _poses: HBoxContainer
var _phase := -1
var _field := preload("res://scripts/EncorePanel.gd").new()


func _ready() -> void:
	layer = 3
	_layer = _full(self)
	_layer.theme = GameProfile.ui_theme
	_peep = ColorRect.new()
	_layer.add_child(_peep)
	_peep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_peep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peep_mat = ShaderMaterial.new()
	_peep_mat.shader = VisualAssets.get_shader("res://shaders/coat_peephole.gdshader")
	_peep_mat.set_shader_parameter("fabric_tex",VisualAssets.get_texture("res://assets/textures/trenchcoat_lining.png"))
	_peep.material = _peep_mat
	if DisplayServer.get_name() != "headless":
		_build_mirror()
	_feedback = Feedback.new()
	_layer.add_child(_feedback)
	# Render the held mesh below the timer, live clues and suspicion tools.
	_layer.add_child(inspection)
	inspection.visibility_changed.connect(_sync_inspection_focus)
	GameProfile.graphics_changed.connect(_apply_graphics)
	_apply_graphics()
	_callout = _card(_layer,UI.SKY,9)
	_pin(_callout,0,.5,22,0)
	var talk := UI.row(_callout,9)
	_caller = UI.image(talk,"role_head",37)
	_message = UI.label(talk,"",19,UI.INK)
	_callout.hide()
	_dial = SonarDial.new()
	_layer.add_child(_dial)
	_dial.setup(Mart.SONAR_OBSTACLES,_use_action.bind(-3))
	_dial.connect_boots(get_parent().rig)
	_pin(_dial,1.,.5,-29,16)
	_dial.hide()
	_headset = _card(_layer,PLUM,0)
	_headset.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_pin(_headset,0,0,19,17)
	var col := UI.row(_headset,7)
	_role = _card(col,UI.YELLOW,3)
	_role.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_clues = UI.row(col,5)
	_clues.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# A container keeps the right edge pinned when role panels change width.
	var tray := UI.row(_layer)
	tray.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tray.offset_top = 18
	tray.offset_right = -19
	tray.alignment = BoxContainer.ALIGNMENT_END
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right = _card(tray,UI.PAPER,6)
	_right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_tool = UI.column(_right,3)
	_progress = _card(_layer,PLUM,8)
	_progress.add_theme_stylebox_override("panel",UI.box(PLUM,22,2,8,2))
	_pin(_progress,.5,0,0,18)
	var bar := UI.row(_progress,10)
	_step = UI.image(bar,"mission_checkout",31)
	_stage = UI.label(bar,"",19,UI.MINT,true)
	_clock = UI.label(bar,"",22,UI.YELLOW,true)
	_clock.custom_minimum_size.x = 64

	_rehearsal = _card(_layer,PLUM,6)
	_rehearsal.add_theme_stylebox_override("panel",UI.box(Color("26183be8"),16,2,10,4))
	_rehearsal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(_rehearsal,.5,0,0,56)
	_rehearsal_row = UI.row(_rehearsal,8)
	_rehearsal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_rehearsal.hide()

	_crosshair = Panel.new()
	_layer.add_child(_crosshair)
	_crosshair.add_theme_stylebox_override("panel",UI.box(UI.PAPER,7,2,0))
	_crosshair.custom_minimum_size = Vector2(12,12)
	_pin(_crosshair,.5,.5,0,0)

	_eye = UI.image(_layer,"alert_eye",69)
	_eye.pivot_offset = Vector2(34.5,34.5)
	_eye.hide()

	_task = _card(_layer,UI.PAPER,10)
	_pin(_task,.5,0,0,84)
	_task_row = UI.column(_task,6)
	_task.hide()

	_bottom = UI.column(_layer,8)
	_bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	_pin(_bottom,.5,1,0,-19)
	_toast = _card(_bottom,UI.YELLOW,11)
	_toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_speech = UI.label(_toast,"",25,UI.INK,true)
	_toast.hide()
	_guide = _card(_bottom,UI.INK,11)
	_guide.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_guide_row = UI.row(_guide,16)
	_guide.hide()
	_handling = _card(_bottom,UI.INK,12)
	_handling.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_handling.add_child(_coach)
	_actions = UI.row(_coach,22)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	get_parent().rig._touch.gesture.connect(_coach.gesture)
	_handling.hide()
	_duo_bar = _card(_bottom,UI.INK,10)
	_duo_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_duo_bar_row = UI.row(_duo_bar,14)
	_duo_bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_duo_bar.hide()
	_bot = _card(_bottom,UI.INK,9)
	_bot.name = "BotCall"
	_bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var radio := UI.row(_bot,13)
	_bot_icon = UI.image(radio,"talk_head",43)
	_bot_name = UI.label(radio,"",22)
	_bot_line = UI.label(radio,"",25,UI.PAPER)
	_bot_line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_pass_input(_bottom)
	_bot.hide()
	_layer.add_child(_field)
	_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.hide()
	review = Review.new()
	_layer.add_child(review)
	_result = _full(self)
	_result.theme = GameProfile.ui_theme
	_result.hide()
	story = Dialogue.new()
	add_child(story)
	visible = false


func _full(parent: Node) -> Control:
	var c := Control.new()
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _pin(node: Control, x: float, y: float, dx: float, dy: float) -> void:
	node.anchor_left = x
	node.anchor_right = x
	node.anchor_top = y
	node.anchor_bottom = y
	node.offset_left = dx
	node.offset_right = dx
	node.offset_top = dy
	node.offset_bottom = dy
	node.grow_horizontal = Control.GROW_DIRECTION_BOTH if x == .5 else (Control.GROW_DIRECTION_BEGIN if x == 1 else Control.GROW_DIRECTION_END)
	node.grow_vertical = Control.GROW_DIRECTION_BOTH if y == .5 else (Control.GROW_DIRECTION_BEGIN if y == 1 else Control.GROW_DIRECTION_END)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _card(parent: Node, fill: Color, pad: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel",UI.box(fill,17,3,pad,3))
	parent.add_child(p)
	return p


func _show_order(spec: Dictionary) -> void:
	var body := UI.column(_card(_clues,PLUM,6),3)
	UI.label(body,"주문한 상품",18,UI.YELLOW,true)
	var line := UI.row(body,4)
	for k in Relay.FEEL:
		var tile := _card(line,UI.PAPER,4)
		tile.custom_minimum_size.x = 108
		var contents := UI.row(tile,3)
		contents.alignment = BoxContainer.ALIGNMENT_CENTER
		var value: String = spec[k]
		UI.image(contents,"feel_"+value,32)
		UI.label(contents,UI.FEEL_WORDS[value],18)


func _show_feel_card(parent: Control, title_text: String, values: Array[String]) -> void:
	var body := UI.column(_card(parent,PLUM,6),3)
	UI.label(body,title_text,16,UI.YELLOW,true)
	var line := UI.row(body,4)
	for value in values:
		var tile := _card(line,UI.PAPER,4)
		tile.custom_minimum_size.x = 102
		var contents := UI.row(tile,3)
		contents.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.image(contents,"feel_"+value,28)
		UI.label(contents,UI.FEEL_WORDS[value],17)


func _pass_input(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control:
			_pass_input(child)


func _sync_inspection_focus() -> void:
	_feedback.visible = not inspection.visible
	var dim := 0.36 if inspection.visible else 1.0
	for panel in [_headset, _right, _progress, _dial]:
		if is_instance_valid(panel):
			panel.modulate.a = dim


func _apply_graphics() -> void:
	if _mirror and not GameProfile.mirror_enabled:
		_mirror.hide()
	if _glass and _glass.get_child_count() > 0:
		var vp := _glass.get_child(0) as SubViewport
		if vp != null:
			match GameProfile.graphics_preset:
				"low": vp.msaa_3d = Viewport.MSAA_DISABLED
				"medium": vp.msaa_3d = Viewport.MSAA_2X
				_: vp.msaa_3d = Viewport.MSAA_4X


func _handling_hints() -> void:
	var drop_k := GameProfile.Controls.key_label("drop_item")
	_controls_language = GameProfile.language + "|" + drop_k
	var en := GameProfile.language == "en"
	UI.clear(_actions)
	_hint(_actions,"Left drag" if en else "왼쪽 드래그","Rub, lift or shake" if en else "쓸기 · 들기 · 흔들기",UI.MINT)
	_hint(_actions,"Right button" if en else "오른쪽 버튼","Tap or squeeze" if en else "톡 치기 · 꾹 쥐기",UI.YELLOW)
	_hint(_actions,"휠","돌리기")
	_hint(_actions,drop_k,"돌려놓기")
	_go_checkout = UI.row(_actions,0)
	_hint(_go_checkout,"휠 클릭","계산대로",UI.MINT)
	_pass_input(_actions)


func _build_mirror() -> void:
	# The last check before walking out. This viewport shares the actual
	# character in the shop world. It can never draw the shop or its items.
	_mirror = _card(_layer,UI.INK,6)
	_pin(_mirror,0.,0.,21,111)
	var mirror := PanelContainer.new()
	mirror.add_theme_stylebox_override("panel",UI.box(Color("79c4d9"),14,0,3))
	_mirror.add_child(mirror)
	var surface := TextureRect.new()
	_glass = surface
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.custom_minimum_size = Vector2(156,201)
	mirror.add_child(surface)
	var view := SubViewport.new()
	view.size = Vector2i(312,402)
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	surface.add_child(view)
	surface.texture = view.get_texture()
	_reflection = Camera3D.new()
	_reflection.projection = Camera3D.PROJECTION_ORTHOGONAL
	_reflection.size = 2.92
	_reflection.cull_mask = get_parent().rig.EXTERIOR_LAYER
	view.add_child(_reflection)
	preload("res://scripts/SceneGrade.gd").portrait(_reflection,"mirror")
	_mirror.hide()


func _set_role(role: int, target: Dictionary) -> void:
	_current = role
	_target = target.name
	_handling.hide()
	_duo_bar.hide()
	_duo_bar_key = ""
	_duo_temp_target = str(target.get("temp_key", ""))
	UI.clear(_role)
	UI.clear(_tool)
	UI.clear(_clues)
	_listed = []
	_face.clear()
	_hide_hands = null
	_role.add_theme_stylebox_override("panel",UI.box(UI.COLORS[role],36,3,4,3))
	UI.image(_role,UI.PORTRAITS[role],55)
	_right.add_theme_stylebox_override("panel",StyleBoxEmpty.new() if role != 2 else UI.box(UI.PAPER,19,3,7,3))
	# The torso lens draws a continuous lining behind the gloves.
	_peep.visible = role == 2
	_crosshair.visible = role == 1
	var is_legs := role == 2
	_dial.visible = is_legs
	_height_bars.clear()
	_previous_tier = ""
	for prop in ["open_x","open_y","roundness","buttons","darkness"]:
		var leg_values := {"open_x":1.01,"open_y":1.02,"roundness":2.7,"buttons":0.0,"darkness":.72}
		_peep_mat.set_shader_parameter(prop,leg_values[prop] if is_legs else null)
	_peep_mat.set_shader_parameter("heat",0.0)
	_peep_mat.set_shader_parameter("frost",0.0)
	_right.show()
	var outfit := Style.selected() if NetworkManager.is_solo else NetworkManager.coat_style
	_peep_mat.set_shader_parameter("custom_dye",outfit > 0)
	_peep_mat.set_shader_parameter("coat",Style.CLOTH[outfit])
	_peep_mat.set_shader_parameter("trim",Style.ACCENT[outfit])
	_peep_mat.set_shader_parameter("hem",Style.HEM[outfit])
	if get_parent().mission.active:
		_progress.hide()
		_task.hide()
		_guide.hide()
		_clues.hide()
		_right.hide()
		_dial.hide()
		_crosshair.hide()
		_feedback.hide()
		_headset.reset_size()
		return
	match role:
		0:
			_show_recipes(target.listed)
			_danger = UI.row(_tool,4)
			_danger.size_flags_horizontal = Control.SIZE_SHRINK_END
			UI.image(_danger,"alert_eye",36)
			_meter = ProgressBar.new()
			_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_meter.show_percentage = false
			_meter.custom_minimum_size = Vector2(122,18)
			_meter.add_theme_stylebox_override("background",UI.box(UI.PAPER,10,3,0,2))
			_meter.add_theme_stylebox_override("fill",UI.box(UI.CORAL,10,3,0))
			_danger.add_child(_meter)
			_repairs = UI.row(_tool,5)
			_repairs.size_flags_horizontal = Control.SIZE_SHRINK_END
			var fix_lbl := ("RMB / " if GameProfile.language == "en" else "우클릭 / ") + GameProfile.Controls.key_label("face_fix")
			for i in 3:
				var kind: String = ["mustache","eyes","mouth"][i]
				var b := UI.btn(_repairs,fix_lbl,face_fix_clicked.emit.bind(kind),UI.CORAL,48,18,"face_"+kind)
				b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				b.custom_minimum_size.x = 112
				b.accessibility_name = tr(["콧수염","눈","입꼬리"][i]) + "  " + fix_lbl
				b.focus_mode = Control.FOCUS_NONE
				_face.append(b)
			if NetworkManager.is_duo():
				var tuck_k := GameProfile.Controls.key_label("defend_tuck")
				_hide_hands = _card(_tool,PLUM,6)
				_hide_hands.size_flags_horizontal = Control.SIZE_SHRINK_END
				_hide_hands.accessibility_name = tuck_k + " " + tr("손 숨기기")
				_hint(UI.row(_hide_hands,6),tuck_k,"손 숨기기")
				_hide_hands.hide()
		1:
			_show_order(target)
			_handling_hints()
			var tuck_k := GameProfile.Controls.key_label("defend_tuck")
			_hide_hands = _card(_tool,PLUM,6)
			_hide_hands.size_flags_horizontal = Control.SIZE_SHRINK_END
			_hide_hands.accessibility_name = tuck_k + " " + tr("손 숨기기")
			_hint(UI.row(_hide_hands,6),tuck_k,"손 숨기기")
		2:
			if target.get("echo_id",-1) >= 0:
				_hint(UI.row(_card(_clues,PLUM,6),0),"우클릭","주문 소리 듣기",UI.SKY)
			if NetworkManager.is_duo() and target.has("weight_key") and target.has("texture_key"):
				var duo_feels: Array[String] = [str(target.weight_key), str(target.texture_key)]
				_show_feel_card(_clues, "주문 촉감", duo_feels)
			var nav := UI.row(_tool,8)
			nav.alignment = BoxContainer.ALIGNMENT_CENTER
			_needle = Control.new()
			_needle.custom_minimum_size = Vector2(32,32)
			nav.add_child(_needle)
			_needle.pivot_offset = Vector2(16,16)
			_needle.draw.connect(_draw_needle)
			_bearing_label = UI.label(nav,"",20,UI.PURPLE,true)
			_poses = UI.row(_tool,4)
			_poses.alignment = BoxContainer.ALIGNMENT_CENTER
			var k_low := GameProfile.Controls.key_label("stance_low")
			var k_high := GameProfile.Controls.key_label("stance_high")
			for i in 3:
				var tile := _card(_poses,UI.PAPER,3)
				tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var pose := UI.row(tile,2)
				pose.alignment = BoxContainer.ALIGNMENT_CENTER
				UI.image(pose,"height_"+["low","mid","high"][i],27)
				UI.label(pose,k_low if i == 0 else ("휠" if i == 1 else k_high),16,UI.INK,true)
				_height_bars.append(tile)
			_staff = UI.row(_tool,4)
			_staff.alignment = BoxContainer.ALIGNMENT_CENTER
			UI.image(_staff,"alert_eye",26)
			_distance = UI.label(_staff,"",19,Color("#aa253b"),true)
	_headset.reset_size()
	UI.pop(_headset)


func _show_recipes(listed: Array) -> void:
	_listed = listed
	UI.clear(_clues)
	if NetworkManager.is_duo() and not _duo_temp_target.is_empty():
		var temp_list: Array[String] = [_duo_temp_target]
		_show_feel_card(_clues, "주문 온도", temp_list)
	if not listed.is_empty():
		PackInspection.draw_list(_clues,listed)
	_clues.visible = _clues.get_child_count() > 0
	_headset.reset_size()


func start_review() -> void:
	if _mirror:
		_mirror.hide()
	inspection.clear()
	_task_key = ""
	_task.hide()
	_speech_left = 0.
	_ping_left = 0.
	_watch = 0
	story.clear()
	for widget in [_toast,_handling,_duo_bar,_bot,_callout,_headset,_guide,_progress,_rehearsal,_crosshair,_dial,_right,_feedback,_eye]:
		widget.hide()
	review.begin()


func review_progress(fraction: float) -> void:
	review.progress(fraction)


func announce_review(mismatch: int) -> void:
	_feedback.show()
	_headset.show()
	_crosshair.visible = _current == 1
	_dial.visible = _current == 2
	review.announce(mismatch,get_parent().training)


func _show_stack(role: int, briefing: bool) -> void:
	if not _mirror:
		return
	if not GameProfile.mirror_enabled:
		_mirror.hide()
		return
	var game = get_parent()
	var incident: bool = game.mishaps.card >= 0 and game.mishaps.cue.visible and not _callout.visible
	_mirror.visible = role == 0 and (briefing or incident) and not game.reviewing and not inspection.visible
	if _mirror.visible:
		var dims := Vector2(156,201) if briefing else Vector2(115,148)
		if _glass.custom_minimum_size != dims:
			_glass.custom_minimum_size = dims
			_mirror.reset_size()
		_mirror.position = Vector2(21,111 if briefing else 252)
		_reflection.global_transform = game.rig.global_transform * Transform3D(Basis(Vector3.UP,PI),Vector3(0.,1.28,-3.4))


func update_field(m) -> void:
	if is_inf(_ping_left) and not m.inside():
		clear_reading()
	var role := NetworkManager.local_role
	if role != _current:
		_set_role(role,{ "name":"field" })
	_show_stack(role,false)
	_field.show()
	_field.refresh(m,role)
	story.bottom_margin = maxf(_bottom_margin(),92. if m.step < 3 else 22.)


func _update_duo_bar(state: Dictionary) -> void:
	var duo := bool(state.get("duo_mode", false))
	var show_bar: bool = duo and state.holding and not state.arms_tucked and not state.near_checkout and not get_parent().input_blocked and state.shelf.choice < 0 and not inspection.visible
	_duo_bar.visible = show_bar
	if not show_bar:
		return
	var role: int = state.role
	var d_temp := str(state.get("duo_temp", ""))
	var d_weight := str(state.get("duo_weight", ""))
	var d_tex := str(state.get("duo_texture", ""))
	var k_drop := GameProfile.Controls.key_label("drop_item")
	var k_tuck := GameProfile.Controls.key_label("defend_tuck")
	var key := str([GameProfile.language, role, d_temp, d_weight, d_tex, k_drop, k_tuck])
	if key == _duo_bar_key:
		return
	_duo_bar_key = key
	UI.clear(_duo_bar_row)
	var en := GameProfile.language == "en"
	if role == 0:
		_hint(_duo_bar_row, "LMB" if en else "좌클릭", "Shake (send feel)" if en else "흔들기 · 하체 전달", UI.MINT)
		_hint(_duo_bar_row, "RMB" if en else "우클릭", "Check temp" if en else "온도 확인", UI.YELLOW)
		_hint(_duo_bar_row, k_tuck, "Hide hands" if en else "손 숨기기")
		_hint(_duo_bar_row, k_drop, "Return" if en else "돌려놓기")
		if not d_temp.is_empty():
			var pill := _card(_duo_bar_row, UI.SKY if d_temp == "cold" else UI.YELLOW, 4)
			var pr := UI.row(pill, 4)
			UI.image(pr, "feel_" + d_temp, 26)
			UI.label(pr, UI.FEEL_WORDS[d_temp], 18, UI.INK, true)
	elif role == 2:
		if not d_weight.is_empty() and not d_tex.is_empty():
			UI.label(_duo_bar_row, "Held feel" if en else "들고 있는 촉감", 18, UI.YELLOW, true)
			for val in [d_weight, d_tex]:
				var pill := _card(_duo_bar_row, UI.PAPER, 4)
				var pr := UI.row(pill, 4)
				UI.image(pr, "feel_" + val, 26)
				UI.label(pr, UI.FEEL_WORDS[val], 18, UI.INK, true)
		else:
			UI.label(_duo_bar_row, "Ask Upper to LMB shake to feel weight, texture & sound" if en else "상체가 좌클릭으로 흔들면 소리 · 무게 · 질감이 전달돼요", 18, UI.PAPER)
	_pass_input(_duo_bar_row)


func update_role_hud(state: Dictionary) -> void:
	var role: int = state.role
	var duo := bool(state.get("duo_mode", false))
	_show_stack(role,not state.departed and not state.training)
	if role != _current or state.target_spec.name != _target:
		_set_role(role,state.target_spec)
	if role == 0 and _listed != state.target_spec.listed:
		_show_recipes(state.target_spec.listed)
	_feedback.refresh(state)
	_clues.visible = not state.item_on_belt and not state.paid and (role != 0 or _clues.get_child_count() > 0)
	_watch = state.watch_dir if role == 0 else 0
	if state.holding and role == 2 and NetworkManager.is_solo:
		_coach.heard_demo()
	if state.holding != _holding:
		_holding = state.holding
		_coach.new_grip()
	_handling.visible = role == 1 and state.holding and not state.arms_tucked and not state.near_checkout and not get_parent().input_blocked and state.shelf.choice < 0
	if role == 1:
		if _controls_language != GameProfile.language + "|" + GameProfile.Controls.key_label("drop_item"):
			_handling_hints()
		_coach.solo_practice = NetworkManager.is_solo and not NetworkManager.bot_test
		_coach.in_training = state.training
		_coach.shake_heard_ping = get_parent().journey.coach.shake_ping_left > 0.
		_go_checkout.visible = state.inspecting_item
	_update_duo_bar(state)
	_update_progress(state)
	_update_rehearsal(state)
	_update_task(state)
	_update_guide(state)
	if role == 0:
		_meter.value = state.suspicion
		_danger.visible = state.suspicion > 0.
		_repairs.visible = not state.face_clear
		var show_tuck: bool = duo and _hide_hands != null and bool(state.holding) and not bool(state.near_checkout) and not bool(state.arms_tucked) and (bool(state.staff_watching) or float(state.balance) > .28)
		if _hide_hands != null:
			_hide_hands.visible = show_tuck
		_right.visible = _danger.visible or _repairs.visible or show_tuck
		for i in 3:
			var b := _face[i]
			b.visible = state[["mustache_glitch","eye_glitch","mouth_glitch"][i]] > .15
			if b.visible and not GameProfile.setting("reduce_motion",false):
				b.pivot_offset = b.size*.5
				b.scale = Vector2.ONE * (1.0 + sin(_time*9)*.045)
	elif role == 1:
		_crosshair.visible = not state.holding and state.focus_uv.x < 0. and not state.arms_tucked
		_hide_hands.visible = state.holding and not state.near_checkout and not state.arms_tucked and (state.staff_watching or state.balance > .28)
		_right.visible = _hide_hands.visible
	else:
		_dial._bounds = Mart.PRACTICE_OBSTACLES if state.training else Mart.SONAR_OBSTACLES
		_dial.refresh(state)
		_peep_mat.set_shader_parameter("pulse",maxf(0.,state.stomp_cooldown/2.85))
		_needle.get_parent().visible = state.shelf.has_guide and (state.paid or not state.near_checkout)
		_needle.rotation = state.bearing.angle() + PI*.5
		_bearing_label.text = "%.1f m" % state.bearing.length()
		_poses.visible = state.shelf.bay >= 0 or state.at_shelf or state.stance != "mid"
		_staff.visible = state.nearest_staff_dist < 4.5
		_right.visible = _poses.visible or _needle.get_parent().visible or _staff.visible
		if _staff.visible:
			_distance.text = "%.1f m" % state.nearest_staff_dist
			_staff.tooltip_text = tr("직원 발소리   %.1f m") % state.nearest_staff_dist
		if _previous_tier != state.stance:
			_previous_tier = state.stance
			for i in 3:
				var selected: bool = state.stance == ["low","mid","high"][i]
				_height_bars[i].add_theme_stylebox_override("panel",UI.box(UI.SKY if selected else Color("#ede2d4"),9,2 if selected else 0,3))
				if selected:
					UI.pop(_height_bars[i])


func _update_progress(s: Dictionary) -> void:
	# No stopwatch or progress bar in untimed play. Only show the next destination.
	var phase := 2 if s.paid else (1 if s.holding and not s.near_checkout and not s.inspecting_item else 0)
	if _phase != phase:
		_phase = phase
		if phase > 0:
			var icon := "mission_exit" if s.paid else "mission_checkout"
			_step.texture = VisualAssets.get_texture("res://assets/icons/"+icon+".svg")
			_step.accessibility_name = tr("초록 자동문으로 탈출" if s.paid else "노란 계산대로 이동")
	_clock.visible = s.limit > 0
	_stage.visible = s.run_stage > 0 or s.training
	if _stage.visible:
		var caption := tr("합동 연습") if s.training else "%d/3" % s.run_stage
		if not s.training and not s.departed:
			caption += "   " + tr(get_parent().journey.NAMES[s.run_stage-1])
		if caption != _stage.text:
			_stage.text = caption
	if _clock.visible:
		var remaining := maxf(0.,s.limit-s.elapsed_sec)
		var time := GameProfile.clock(ceilf(remaining))
		if time != _clock.text:
			_clock.text = time
			_clock.add_theme_color_override("font_color",UI.CORAL if remaining <= 30. else UI.YELLOW)
	_step.visible = phase > 0 and s.role != 2
	_progress.visible = _step.visible or _clock.visible or _stage.visible
	if _progress.visible:
		_progress.reset_size()


func _keycap(parent: Control, key: String, tint := UI.PAPER) -> void:
	var cap := _card(parent,UI.PAPER,3)
	cap.add_theme_stylebox_override("panel",UI.box(tint,7,0,3,1))
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.label(cap,key,20,UI.INK,true).custom_minimum_size.x = 25


func _bottom_margin() -> float:
	# Include every visible row and the actual gaps, even when translated.
	var height := _bottom.get_combined_minimum_size().y
	return 22. if height <= 0. else height+32.


func _update_rehearsal(s: Dictionary) -> void:
	var game = get_parent()
	var show_bar: bool = s.training and not inspection.visible and not game.reviewing and not game.input_blocked
	_rehearsal.visible = show_bar
	if not show_bar:
		return
	var coach = game.journey.coach
	var beat: int = coach.active_beat()
	var mode := str([GameProfile.language,coach.flags,beat,s.role])
	if _rehearsal_mode == mode:
		return
	_rehearsal_mode = mode
	UI.clear(_rehearsal_row)
	var en := GameProfile.language == "en"
	var titles := ["1. Warmup","2. Clues","3. Carry & Space","4. Checkout"] if en else ["1. 역할 점검","2. 오감 대조","3. 운반·돌발","4. 계산대"]
	for i in 4:
		var done: bool = coach.beat_done(i)
		var current := i == beat
		var fill := UI.MINT if done else (UI.YELLOW if current else Color("#4a3860"))
		var ink := UI.INK if (done or current) else Color("#dcd0ec")
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel",UI.box(fill,11,0,9,2))
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rehearsal_row.add_child(chip)
		var title: String = titles[i]
		var text := ("✓ " + title) if done else title
		var lbl := UI.label(chip,text,17,ink,true)
		lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_pass_input(_rehearsal_row)
	var w := _rehearsal.get_combined_minimum_size().x
	_rehearsal.offset_left = -w * .5
	_rehearsal.offset_right = w * .5
	_rehearsal.reset_size()


func _update_guide(s: Dictionary) -> void:
	var cue: String = get_parent().journey.guide(s,_coach.heard)
	var inspect := inspection.visible
	var start: bool = not s.departed and not s.training
	var k_use := GameProfile.Controls.key_label("interact")
	var mode := str([GameProfile.language,s.role,inspect,inspection.seen_side,inspection.seen_back,s.training,start,cue,k_use])
	# HUD diet: suppress the bottom guide strip whenever an active shelf/checkout task card is already showing.
	_guide.visible = (inspect or (not cue.is_empty() and not _task.visible)) and not _handling.visible and not _duo_bar.visible and _speech_left <= 0. and not get_parent().input_blocked
	if _guide_mode != mode:
		_guide_mode = mode
		UI.clear(_guide_row)
		if inspect:
			var en := GameProfile.language == "en"
			var verbs := ["Move mouse to rotate","Scroll to zoom","R reset · RMB fix face"] if en else ["마우스로 돌리기","휠로 확대·축소","R 정면 · 우클릭 표정"]
			for i in 3:
				UI.image(_guide_row,"mouse_"+["rotate","zoom","reset"][i],57,36)
				UI.label(_guide_row,verbs[i],19,UI.PAPER)
			_hint(_guide_row,k_use + " / Esc","Close" if en else "닫기",UI.YELLOW)
			var faces := [
				[true, "Front" if en else "앞면"],
				[inspection.seen_side, "Side · Extra" if en else "옆면·재료"],
				[inspection.seen_back, "Back · LOT" if en else "뒷면·LOT"],
			]
			for f in faces:
				var chip := PanelContainer.new()
				chip.add_theme_stylebox_override("panel",UI.box(UI.MINT if f[0] else UI.YELLOW,10,0,8,2))
				chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_guide_row.add_child(chip)
				var fl := UI.label(chip,("✓ " if f[0] else "") + str(f[1]),17,UI.INK,true)
				fl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_guide.accessibility_name = "   ".join(verbs)
		elif not cue.is_empty():
			UI.image(_guide_row,UI.PORTRAITS[s.role],36)
			UI.label(_guide_row,cue,22,UI.PAPER,true)
			if start:
				_hint(_guide_row,"F1","작전 수첩",UI.YELLOW)
			_guide.accessibility_name = cue
		_pass_input(_guide_row)
	story.bottom_margin = _bottom_margin()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_ping_left = maxf(_ping_left-delta,0.)
	_callout.visible = _ping_left > 0.
	_speech_left -= delta
	_toast.visible = _speech_left > 0
	if not _field.visible and _layer.visible:
		story.bottom_margin = _bottom_margin()
	_eye.visible = _watch != 0
	if _eye.visible:
		var vp := _layer.size
		var point := Vector2(vp.x*.5,230 if _task.visible else 118)
		match _watch:
			-1: point = Vector2(57,maxf(vp.y*.5,_mirror.get_rect().end.y+46.) if _mirror and _mirror.visible else vp.y*.5)
			1: point = Vector2(vp.x-57,vp.y*.5)
			3: point = Vector2(vp.x*.5,vp.y-166)
		_eye.position = point - _eye.pivot_offset
		_eye.scale = Vector2.ONE * (1. + .09 * sin(_time*9))


func clear_reading() -> void:
	_ping_left = 0.
	_callout.hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_phase = -1
		if _ping_left > 0. and not _field_message.is_empty():
			_message.text = get_parent().mission.localize_ping(_field_message)
			_callout.reset_size()


func ping(role: int, message: String, field := false) -> void:
	_caller.texture = VisualAssets.get_texture("res://assets/icons/"+UI.ROLES[role]+".svg")
	_callout.add_theme_stylebox_override("panel",UI.box(UI.COLORS[role],17,3,9,3))
	# Keep the original clue while the team works, even across locale changes.
	_field_message = message if field else ""
	_message.text = get_parent().mission.localize_ping(message) if field else message
	_callout.reset_size()
	_ping_left = INF if field and message.contains("/") else 2.4
	_callout.show()
	UI.pop(_callout)


func show_speech(message: String, duration := 3.2) -> void:
	_fit_line(_speech,tr(message),25)
	_speech.text = message
	_speech_left = duration
	_toast.show()
	UI.pop(_toast)


func bot_call(role: int, message: String) -> void:
	# This channel is independent of short pings, subtitles and the scan result.
	if not NetworkManager.bot_test or message.is_empty() or role < 0 or role >= 3 or get_parent().reviewing:
		_bot.hide()
		return
	if _bot.visible and role == _bot_speaker and _bot_line.text == message:
		return
	_bot_speaker = role
	_bot_icon.texture = VisualAssets.get_texture("res://assets/icons/"+UI.PORTRAITS[role]+".svg")
	_bot_name.text = "AI  " + tr(NetworkManager.ROLE_SHORT[role])
	_bot_name.add_theme_color_override("font_color",UI.COLORS[role])
	_fit_line(_bot_line,message,25)
	_bot_line.text = message
	_bot.show()


func _fit_line(label: Label, message: String, px: int) -> void:
	var measured := GameProfile.font.get_multiline_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var limit := maxf(880.,_layer.size.x-290.)
	var wrap := measured > limit
	label.custom_minimum_size.x = limit if wrap else 0.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF


func show_end_screen(victory: bool, elapsed_sec: float, target_name: String, wrong_count := 0, fixes_count := 0, _errors := 0, reason := "", difficulty := 0, stage := 0, total := 0., drops := 0, personal_best := false, rank_result := {}, reward_result := {}) -> void:
	if _result.visible:
		return
	inspection.clear()
	_layer.hide()
	_result.show()
	UI.clear(_result)
	var bg := ColorRect.new()
	bg.color = Color("#24132cc9")
	_result.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_result.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Dialogue.preference() != 2:
		center.offset_bottom = -114 if Dialogue.preference() == 0 else -64
	story.obstructed(false)
	if stage == 4:
		story.clear()
	else:
		story.finish(stage,victory,not reason.is_empty())

	var field := stage >= 2
	var rank_data: Dictionary = rank_result
	if rank_data.is_empty():
		var events_ref = get_parent().mishaps
		var mission_ref = get_parent().mission
		rank_data = RankScore.evaluate({
			"victory": victory,
			"elapsed": elapsed_sec,
			"stage": stage,
			"difficulty": difficulty,
			"wrong": wrong_count,
			"drops": drops,
			"fixes": fixes_count,
			"peak_suspicion": get_parent().peak_suspicion,
			"impacts": mission_ref.impacts if field else 0,
			"tumbles": events_ref.tumbles,
			"skids": events_ref.skids,
			"saves": events_ref.saves,
		})
	var grade_str := str(rank_data.get("grade", "F"))
	var grade_col := RankScore.color_for(grade_str)
	var score_total := int(rank_data.get("total", 0))

	var stage_row := UI.row(center, 24)
	stage_row.alignment = BoxContainer.ALIGNMENT_CENTER

	# Live 3D Victory / Busted Polaroid snapshot card on the left
	var coat_idx := Style.selected() if NetworkManager.is_solo else NetworkManager.coat_style
	var diorama := ResultDiorama.new()
	stage_row.add_child(diorama)
	diorama.setup(victory, grade_str, not victory and reason.is_empty(), coat_idx, NetworkManager.is_duo(), NetworkManager.is_solo)

	# Compact torn-paper receipt / mission card on the right (guaranteed <= 500px tall at 1366x768)
	var receipt := PanelContainer.new()
	stage_row.add_child(receipt)
	receipt.custom_minimum_size.x = 540
	receipt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	receipt.add_theme_stylebox_override("panel",UI.box(Color.TRANSPARENT,0,0,18))
	receipt.draw.connect(_print_receipt.bind(receipt))
	receipt.resized.connect(receipt.queue_redraw)
	var list := UI.column(receipt,8)
	if field:
		receipt.draw.disconnect(_print_receipt.bind(receipt))
		receipt.add_theme_stylebox_override("panel",UI.box(UI.PAPER,24,4,18,7))

	var score := UI.row(list,12)
	score.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.image(score,("height_high" if stage == 2 else "seal_0") if field else ("judge_yes" if victory else "judge_no"),58)
	var headline := UI.column(score,0)
	headline.alignment = BoxContainer.ALIGNMENT_CENTER
	headline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(headline,("임무 완수!" if field else "잠입 성공!") if victory else (("임무 중단" if field else "정체 발각!") if reason.is_empty() else reason),31)
	var runtime := UI.row(headline,6)
	UI.image(runtime,"receipt_time",20)
	UI.label(runtime,tr("%.1f초") % elapsed_sec,19)
	UI.label(runtime,"·  " + (tr("보너스") if stage == 4 else (tr(get_parent().journey.NAMES[stage-1]) if field else tr(Relay.LEVELS[difficulty]))),17,UI.SOFT)
	var rank_badge := PanelContainer.new()
	rank_badge.custom_minimum_size = Vector2(66,66)
	rank_badge.add_theme_stylebox_override("panel",UI.box(grade_col,18,4,3,4))
	score.add_child(rank_badge)
	var rank_box := UI.column(rank_badge,0)
	rank_box.alignment = BoxContainer.ALIGNMENT_CENTER
	var grade_lbl := UI.label(rank_box,grade_str,36,UI.INK,true)
	grade_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if not GameProfile.setting("reduce_motion",false):
		rank_badge.pivot_offset = Vector2(33,33)
		rank_badge.rotation_degrees = -7.0 if victory else 6.0
		rank_badge.modulate.a = 0.0
		var rtw := rank_badge.create_tween()
		rtw.tween_interval(0.14)
		rtw.tween_property(rank_badge,"modulate:a",1.0,0.08)
		rtw.parallel().tween_property(rank_badge,"scale",Vector2.ONE,0.28).from(Vector2.ONE*1.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if victory:
		var stamp := PanelContainer.new()
		stamp.add_theme_stylebox_override("panel",UI.box(UI.MINT,13,2,4))
		list.add_child(stamp)
		var gift := UI.row(stamp,8)
		gift.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.image(gift,"check_done" if field else "mission_item",26)
		UI.label(gift,target_name,20)

		var score_card := PanelContainer.new()
		score_card.add_theme_stylebox_override("panel",UI.box(Color("#f4ebd7"),14,2,6))
		list.add_child(score_card)
		var score_col := UI.column(score_card,4)
		var top_line := UI.row(score_col,8)
		top_line.alignment = BoxContainer.ALIGNMENT_CENTER
		var pts_lbl := UI.label(top_line,tr("총점  %d점") % score_total,20,UI.INK,true)
		pts_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var sub_lbl := UI.label(top_line,"·  " + RankScore.subtitle(grade_str),17,UI.PURPLE,true)
		sub_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var bd_row := UI.row(score_col,5)
		bd_row.alignment = BoxContainer.ALIGNMENT_CENTER
		for item in rank_data.get("breakdown", []):
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel",UI.box(UI.PAPER,9,2,4))
			bd_row.add_child(chip)
			var cl := UI.label(chip,tr(str(item.label)) + "  " + str(int(item.score)),15,UI.INK,true)
			cl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		if grade_str != "S":
			var next_msg := ""
			if bool(rank_data.get("s_blocked_by_error", false)):
				next_msg = tr("실수 없이 클리어하면 S랭크!")
			else:
				var ng := str(rank_data.get("next_grade", ""))
				var delta := int(rank_data.get("points_to_next", 0))
				if not ng.is_empty() and delta > 0:
					next_msg = tr("%s랭크까지 %d점!") % [ng, delta]
			if not next_msg.is_empty():
				var nl := UI.label(score_col,next_msg,15,Color("#aa253b"),true)
				nl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

		var stamps_earned := int(reward_result.get("stamps_earned", 0))
		var unlocked_skins: Array = reward_result.get("unlocked_skins", [])
		if stamps_earned > 0 or not unlocked_skins.is_empty():
			var rew_card := PanelContainer.new()
			rew_card.add_theme_stylebox_override("panel",UI.box(UI.YELLOW,13,3,5,2))
			list.add_child(rew_card)
			var rew_col := UI.column(rew_card,2)
			if stamps_earned > 0:
				var first_tag := (tr("첫 S랭크 보너스!  ") if bool(reward_result.get("first_s", false)) else "")
				var total_st := int(reward_result.get("total_stamps", GameProfile.s_stamps()))
				var rl := UI.label(rew_col,first_tag + (tr("★ 황금 도장 +%d 획득!  (보유 %d개)") % [stamps_earned, total_st]),17,UI.INK,true)
				rl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			for skin_idx in unlocked_skins:
				var idx := int(skin_idx)
				if idx >= 0 and idx < Style.NAMES.size():
					var sl := UI.label(rew_col,tr("★ 특별 코트 해금!  %s") % tr(Style.NAMES[idx]),17,UI.PURPLE,true)
					sl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	if stage in [1,2,3]:
		var status := tr("연속 작전 완주!") if victory and stage == 3 else tr("연속 작전  %d / 3") % stage
		UI.label(list,status+tr("    ·    누적 %.1f초") % total,19,UI.PURPLE,true)
	# Compact totals with translated stat names available on hover.
	var totals := UI.row(list,8)
	var stats := [["receipt_wrong","가짜 공물",wrong_count],["receipt_drop","놓친 상품",drops],["face_mustache","표정 복구",fixes_count]]
	if field:
		var mission = get_parent().mission
		stats = [["check_done","작업 완료",mission.step],["receipt_code","입력 오류",wrong_count],["foot_skid","장애물 충돌",mission.impacts]]
	var events = get_parent().mishaps
	if events.tumbles+events.skids:
		stats.append(["foot_skid" if not field else "mishap_2","코트가 휘청",events.tumbles+events.skids])
	if events.saves:
		stats.append(["","함께 수습",events.saves])
	for stat in stats:
		var entry := UI.row(totals,6)
		entry.alignment = BoxContainer.ALIGNMENT_CENTER
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.tooltip_text = tr(stat[1])
		entry.accessibility_name = entry.tooltip_text + " " + str(stat[2])
		if stat[0] == "":
			for i in 9:
				if events.earned & (1<<i):
					var icon := UI.image(entry,"mishap_%d" % i,30)
					icon.tooltip_text = events.LABELS[i][int(GameProfile.language=="ko")]
					if not GameProfile.setting("reduce_motion",false):
						_stamp(icon,i%3)
		else:
			UI.image(entry,stat[0],31)
		UI.label(entry,str(stat[2]),22)
	var note := "직원이 볼 때는 표정을 고치고 손을 숨겨 보세요."
	if field:
		note = "Q나 휠클릭으로 신호를 보내고 동료의 응답을 기다려요."
	elif not reason.is_empty():
		note = "다음엔 출발 전에 단서와 이동 순서를 맞춰 보세요."
	if NetworkManager.bot_test:
		note = "테스트 기록은 저장되지 않아요."
	elif victory:
		note = tr("최고 기록 갱신!   ") if personal_best else ""
		if wrong_count+drops == 0 and not field:
			note += tr("완벽한 쇼핑")
		if stage == 3:
			note = tr("연속 작전 개인 최고   %.1f초") % GameProfile.run_best(NetworkManager.is_solo)
		if stage == 4:
			note = tr("세탁소 개인 최고   %.1f초") % GameProfile.encore_best(NetworkManager.is_solo)
		if GameProfile.save_error:
			note = "기록을 저장하지 못했어요. 저장 폴더를 확인하세요."
	if not note.is_empty():
		UI.label(list,note.strip_edges(),17,UI.PURPLE,true)
	var stripe := Control.new()
	stripe.custom_minimum_size.y = 14
	stripe.draw.connect(func():
		var mid := floorf(stripe.size.x*.5)
		for side in [-1,1]:
			stripe.draw_dashed_line(Vector2(mid+side*95,7),Vector2(mid+side*(mid-2),7),Color("#b9a992"),2.,6.)
		var x := mid-81.
		var k := 0
		while x < mid+78.:
			var w := 1. + (k*37%13)%5
			stripe.draw_rect(Rect2(x,0,w,14),UI.INK)
			x += w + 2 + k%3
			k += 1
	)
	list.add_child(stripe)
	stripe.visible = not field
	var buttons := UI.row(list, 8)
	if NetworkManager.is_host_or_solo():
		if stage > 0 and not (victory and stage in [3,4]):
			UI.btn(buttons,"다음 구역" if victory else "이 단계 다시",continue_requested.emit,UI.YELLOW,42,19)
		else:
			if not NetworkManager.bot_test:
				if victory and (stage in [3,4] or GameProfile.encore_unlocked()):
					UI.btn(buttons,"달빛 세탁소",encore_requested.emit,UI.MINT,42,18)
				if stage < 4:
					UI.btn(buttons,"새 지령 받기",restart_requested.emit,UI.YELLOW,42,19)
			UI.btn(buttons,"연속 작전",run_requested.emit,UI.SKY,42,19)
		if not NetworkManager.is_solo:
			UI.btn(buttons,"분장실로",regroup_requested.emit,UI.MINT,42,19)
	else:
		UI.label(buttons,"방장이 다음 작전이나 분장실 복귀를 선택해요.",17,UI.SOFT)
	UI.btn(buttons,"로비로" if NetworkManager.is_solo else "방 나가기",lobby_requested.emit,UI.PAPER,42,19)
	if not GameProfile.setting("reduce_motion",false):
		UI.pop(receipt)


func _stamp(icon: TextureRect, offset: int) -> void:
	icon.pivot_offset = Vector2(15,15)
	icon.rotation_degrees = [-8.,4.,-5.][offset]
	icon.modulate.a = 0.
	var tween := icon.create_tween()
	tween.tween_interval(.24+.11*offset)
	tween.tween_property(icon,"modulate:a",1.,.075)
	tween.parallel().tween_property(icon,"scale",Vector2.ONE,.21).from(Vector2.ONE*1.85).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _print_receipt(receipt: Control) -> void:
	# Keep the paper's torn edges evenly spaced as translations change its width.
	var paper := PackedVector2Array()
	var width := receipt.size.x
	var height := receipt.size.y
	var cuts := maxi(1,roundi(width/19.))
	for i in range(cuts*2+1):
		paper.append(Vector2(width*i/(cuts*2),6.*(i%2)))
	for i in range(cuts*2,-1,-1):
		paper.append(Vector2(width*i/(cuts*2),height-6.*(i%2)))
	receipt.draw_colored_polygon(Transform2D(0.,Vector2(1,7))*paper,UI.INK)
	receipt.draw_colored_polygon(paper,UI.PAPER)
	paper.append(paper[0])
	receipt.draw_polyline(paper,UI.INK,3.,true)


func hide_end_screen() -> void:
	_field.hide()
	inspection.clear()
	_feedback.reset()
	review.hide()
	_headset.show()
	_feedback.show()
	story.bottom_margin = 22.
	_guide_mode = ""
	_coach.reset_lessons()
	_holding = false
	_handling.hide()
	_duo_bar.hide()
	_duo_bar_key = ""
	_guide.hide()
	_bot.hide()
	story.obstructed(false)
	_phase = -1
	_ping_left = 0.
	_callout.hide()
	_task_key = ""
	_task.hide()
	_rehearsal_mode = ""
	_rehearsal.hide()
	_result.hide()
	UI.clear(_result)
	_current = -1
	_watch = 0
	_speech_left = 0

	_layer.show()


func _draw_needle() -> void:
	var p := PackedVector2Array([Vector2(16,2),Vector2(28,28),Vector2(16,22),Vector2(4,28)])
	_needle.draw_colored_polygon(p,UI.SKY)
	p.append(p[0])
	_needle.draw_polyline(p,UI.INK,2.6,true)


func _update_task(s: Dictionary) -> void:
	var actor := NetworkManager.arms_actor_role()
	var checkout: bool = s.item_on_belt and s.belt_scanned and not s.paid
	var at_shelf: bool = s.at_shelf and not s.holding and not s.item_on_belt and not s.paid and not (s.role == actor and s.arms_tucked)
	var hands: bool = s.role == actor and s.holding and s.near_checkout
	if inspection.visible or s.shelf.choice >= 0 or not (checkout or at_shelf or hands):
		_task.hide()
		_task_key = ""
		return
	var k_use := GameProfile.Controls.key_label("interact")
	var k_ping := GameProfile.Controls.key_label("ping_wheel")
	var k_fix := GameProfile.Controls.key_label("face_fix")
	var k_tuck := GameProfile.Controls.key_label("defend_tuck")
	var key := str([GameProfile.language,s.role,s.get("duo_mode",false),s.marks,s.reachable,s.shelf.tag,s.shelf.bay,s.shelf.braced,
		s.shelf.sampled,s.role == 2 and s.stomp_cooldown > 0.,s.revision,
		checkout and s.face_clear,s.tuned,s.solved,s.arms_tucked,s.near_checkout,checkout,hands,s.get("classic_legs",false),
		k_use,k_ping,k_fix,k_tuck])
	if key == _task_key:
		if at_shelf:
			_place_shelf_hint(s)
		return
	_task_key = key
	UI.clear(_task_row)
	_task.accessibility_name = ""
	_task.add_theme_stylebox_override("panel",UI.box(PLUM if at_shelf else UI.PAPER,21,3,7,3))
	if checkout:
		_checkout_display(s)
	elif hands:
		var row := UI.row(_task_row,6)
		UI.image(row,"mission_checkout",34)
		var en := GameProfile.language == "en"
		var lbl := UI.label(row,(k_tuck + (" Release" if en else " 놓기")) if s.arms_tucked else (k_use + ("   Place on belt" if en else "   벨트에 놓기")),22)
		lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	else:
		_shelf_display(s)
	_task.show()
	_task.reset_size()
	if at_shelf:
		_place_shelf_hint(s)
	else:
		_pin(_task,.5,0,0,104 if _rehearsal.visible else (86 if _progress.visible else 23))
	if not GameProfile.setting("reduce_motion",false):
		UI.pop(_task)


func _place_shelf_hint(s: Dictionary) -> void:
	var location := Vector2(_layer.size.x*.5,161.)
	if s.focus_uv.x >= 0. and s.role != 2:
		location = s.focus_uv*_layer.size
		var edge := _task.size.x*.5+18.
		location.x = clampf(location.x,edge,_layer.size.x-edge)
		var below := location.y < .4*_layer.size.y
		location.y += 156. if below else -161.
		location.y = clampf(location.y,151.,_layer.size.y-189.)
		if s.role == 1:
			var middle := _layer.size.y*.5
			var gap := _task.size.y*.5+22.
			location.y = maxf(location.y,middle+gap) if below else minf(location.y,middle-gap)
		var pins := _feedback.pin_rect()
		if pins.has_area() and location.y-_task.size.y*.5 < pins.end.y+8.:
			location.x = maxf(location.x,pins.end.x+edge)
	# Changing offsets instead of the anchors keeps this a stable click target.
	if _task.anchor_top != .5:
		_pin(_task,.5,.5,0,0)
	_task.position = location-_task.size*.5


func _hint(row: HBoxContainer, key: String, action: String, tint := UI.PAPER) -> void:
	var pair := UI.row(row,6)
	_keycap(pair,key,tint)
	UI.label(pair,action,22,UI.PAPER)


func _shelf_button(row: HBoxContainer, key: String, action: String, value: int, shade: Color) -> void:
	var button := UI.btn(row,key+"   "+tr(action),_use_action.bind(value),shade,36,19)
	button.accessibility_name = button.text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _shelf_display(s: Dictionary) -> void:
	var row := UI.row(_task_row,20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var where := UI.row(_task_row,20)
	where.alignment = BoxContainer.ALIGNMENT_CENTER
	var classic := bool(s.get("classic_legs",false))
	var duo := bool(s.get("duo_mode",false))
	var en := GameProfile.language == "en"
	var k_use := GameProfile.Controls.key_label("interact")
	var k_ping := GameProfile.Controls.key_label("ping_wheel")
	UI.label(where,s.shelf.tag,18,Color("#e1d5ef"))
	var ping_key := ("MMB / Z" if en else "휠클릭 / Z") if (s.role == 2 and classic) else (k_ping + (" / MMB" if en else " / 휠클릭"))
	_hint(where,ping_key,"여기 표시" if NetworkManager.bot_test else "위치 공유")
	var practicing: bool = NetworkManager.is_solo and not NetworkManager.bot_test and s.training
	if s.role == 1:
		var hold_key := ("Hold LMB / " + k_use) if en else ("좌클릭 / " + k_use + " 꾹")
		_hint(row,hold_key,"집기",UI.YELLOW)
		_task.accessibility_name = hold_key + "  " + tr("집기")
		for child in _task.find_children("*","Control",true,false):
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	if s.role == 0:
		if duo:
			_hint(row,k_use,"포장 살펴보기",UI.YELLOW)
			_hint(row,"Hold LMB" if en else "좌클릭 꾹","집기",UI.MINT)
		else:
			var head_key := (k_use + " / LMB") if en else (k_use + " / 좌클릭")
			_hint(row,head_key,"포장 살펴보기",UI.YELLOW)
		if practicing:
			_hint(row,"2","Switch to Arms to grab" if en else "몸통으로 바꿔 집기",UI.MINT)
		if NetworkManager.bot_test and not (s.marks & Relay.HEAD):
			_shelf_button(row,"R","이 상품 선택",-1,UI.YELLOW)
	elif not (s.marks & Relay.LEGS):
		var stomp_key := "F" if classic else (("LMB / " + k_use) if en else ("좌클릭 / " + k_use))
		if not s.shelf.sampled:
			if s.shelf.bay >= 0 and s.stomp_cooldown <= 0.:
				_shelf_button(row,stomp_key,"Check your footing" if en else "발을 굴려 위치 확인",-3,UI.SKY)
		elif s.shelf.braced and s.reachable:
			_shelf_button(row,"R","발 고정",-1,UI.SKY)
	if practicing and s.role == 2 and s.shelf.sampled:
		_hint(row,"1","Check the label as Head" if en else "머리로 포장 확인",UI.YELLOW)
	row.visible = row.get_child_count() > 0


func _use_action(value: int) -> void:
	team_input.emit(value)


func _checkout_display(s: Dictionary) -> void:
	if not s.near_checkout:
		UI.label(_task_row,"계산대 앞으로 돌아오세요",20,UI.INK,true)
		return
	var row := UI.row(_task_row,7)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var classic := bool(s.get("classic_legs",false))
	var actor := NetworkManager.arms_actor_role()
	var en := GameProfile.language == "en"
	var k_use := GameProfile.Controls.key_label("interact")
	var k_fix := GameProfile.Controls.key_label("face_fix")
	var k_tuck := GameProfile.Controls.key_label("defend_tuck")
	if s.role == 2 and not s.tuned:
		var steady_lbl := ("F    Steady belt" if en else "F    벨트 고정") if classic else (("LMB / " + k_use + "   Steady belt") if en else ("좌클릭 / " + k_use + "   벨트 고정"))
		var steady := UI.btn(row,steady_lbl,_use_action.bind(-3),UI.YELLOW,46,20,"sonar_wave")
		steady.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		steady.custom_minimum_size.x = 228
		steady.disabled = s.stomp_cooldown > 0.
		steady.focus_mode = Control.FOCUS_NONE
	elif not s.face_clear and (s.role == 0 or s.tuned):
		UI.image(row,"role_head",32)
		if s.role == 0:
			var fix_lbl := UI.label(row,("RMB / " + k_fix + "  Fix disguise") if en else ("우클릭 / " + k_fix + "  표정 수리"),18,UI.INK,true)
			fix_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		else:
			UI.label(row,"상체   표정 복구 대기" if NetworkManager.is_duo() else "머리   표정 복구 대기",18,UI.INK,true)
	elif not s.tuned:
		UI.image(row,"role_legs",32)
		UI.label(row,"하체   벨트 고정 대기" if NetworkManager.is_duo() else "다리   벨트 고정 대기",18,UI.INK,true)
	elif s.role == actor and not s.arms_tucked:
		var submit_lbl := (k_use + " / LMB   Hand to clerk") if en else (k_use + " / 좌클릭   직원에게 맡기기")
		var submit := UI.btn(row,submit_lbl,_use_action.bind(-2),UI.YELLOW,44,19)
		submit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		submit.focus_mode = Control.FOCUS_NONE
	else:
		UI.image(row,UI.ROLES[actor],32)
		if NetworkManager.bot_test and s.role != actor:
			UI.label(row,"AI 동료가 직원에게 맡기는 중",18)
		else:
			var tucked_lbl := UI.label(row,(k_tuck + (" Release" if en else " 놓기")) if s.arms_tucked else k_use,20)
			tucked_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
