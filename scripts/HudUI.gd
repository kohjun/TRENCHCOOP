extends CanvasLayer

signal restart_requested
signal run_requested
signal continue_requested
signal regroup_requested
signal team_input(code: int)
signal lobby_requested
signal face_fix_clicked(glitch_kind: String)

const UI = preload("res://scripts/Sticker.gd")
const Relay = preload("res://scripts/CrewRelay.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const Feedback = preload("res://scripts/ActionFeedback.gd")
const Dialogue = preload("res://scripts/StoryDialogue.gd")
var story: Dialogue
const Review = preload("res://scripts/RobotReview.gd")
var review: Review
const SonarDial = preload("res://scripts/SonarDial.gd")
const Mart = preload("res://scripts/MartBuilder.gd")
const PLUM := Color("#271934f5")

var _layer: Control
var _peep: ColorRect
var _peep_mat: ShaderMaterial
var _mirror: PanelContainer
var _reflection: Camera3D
var _headset: PanelContainer
var _role: PanelContainer
var _clues: HBoxContainer
var _tool: VBoxContainer
var _meter: ProgressBar
var _danger: HBoxContainer
var _repairs: HBoxContainer
var _face: Array[Button] = []
var _scan: HBoxContainer
var _hide_hands: PanelContainer
var _tool_title: Label
var _staff: HBoxContainer
var _distance: Label
var _progress: PanelContainer
var _clock: Label
var _stage: Label
var _step: TextureRect
var _guide: PanelContainer
var _guide_row: HBoxContainer
var _guide_mode := ""
var _toast: PanelContainer
var _speech: Label
var _eye: TextureRect
var _result: Control
var _time := 0.0
var _speech_left := 0.0

var _current := -1
var _last_scan := ""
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
var _field := preload("res://scripts/FieldPanel.gd").new()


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
	inspection.visibility_changed.connect(func(): _feedback.visible = not inspection.visible)
	_callout = _card(_layer,UI.SKY,9)
	_pin(_callout,0,.5,22,0)
	var talk := UI.row(_callout,9)
	_caller = UI.image(talk,"role_head",37)
	_message = UI.label(talk,"",19,UI.INK)
	_callout.hide()
	_dial = SonarDial.new()
	_layer.add_child(_dial)
	_dial.setup(Mart.SONAR_OBSTACLES,_use_action.bind(-3))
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

	var bottom := UI.column(_layer,5)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	_pin(bottom,.5,1,0,-14)
	_toast = _card(bottom,UI.YELLOW,8)
	_toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_speech = UI.label(_toast,"",20,UI.INK,true)
	_toast.hide()
	_guide = _card(bottom,PLUM,6)
	_guide.add_theme_stylebox_override("panel",UI.box(PLUM,20,2,6,2))
	_guide.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_guide_row = UI.row(_guide,12)
	_guide.hide()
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


func _badge(line: HBoxContainer, key: String, width := 44) -> void:
	var base := _card(line,UI.PAPER,3)
	base.add_theme_stylebox_override("panel",UI.box(UI.PAPER,14,3,4,3))
	UI.image(base,key,width)


func _feel(line: HBoxContainer, spec: Dictionary) -> void:
	for k in ["temp_key","texture_key","weight_key"]:
		_badge(line,"feel_"+str(spec[k]),40)


func _rhythm(row: HBoxContainer, pattern: int) -> void:
	for beat in 3:
		var long_beat := ((pattern+1) & (4 >> beat)) != 0
		var bar := Panel.new()
		bar.custom_minimum_size = Vector2(34 if long_beat else 15,15)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("panel",UI.box(UI.SKY,10,3,0,2))
		row.add_child(bar)


func _build_mirror() -> void:
	# The last check before walking out. This viewport shares the actual
	# character in the shop world. It can never draw the shop or its items.
	_mirror = _card(_layer,UI.INK,6)
	_pin(_mirror,0.,0.,21,111)
	var mirror := PanelContainer.new()
	mirror.add_theme_stylebox_override("panel",UI.box(Color("79c4d9"),14,0,3))
	_mirror.add_child(mirror)
	var surface := TextureRect.new()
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
	_mirror.hide()


func _set_role(role: int, target: Dictionary) -> void:
	_current = role
	_target = target.name
	_last_scan = ""
	UI.clear(_role)
	UI.clear(_tool)
	UI.clear(_clues)
	_listed = []
	_face.clear()
	_role.add_theme_stylebox_override("panel",UI.box(UI.COLORS[role],36,3,4,3))
	UI.image(_role,UI.PORTRAITS[role],55)
	_right.add_theme_stylebox_override("panel",StyleBoxEmpty.new() if role != 2 else UI.box(UI.PAPER,19,3,7,3))
	_peep.visible = role != 0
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
			for i in 3:
				var kind: String = ["mustache","eyes","mouth"][i]
				var b := UI.btn(_repairs,["Q","E","F"][i],face_fix_clicked.emit.bind(kind),UI.CORAL,48,21,"face_"+kind)
				b.custom_minimum_size.x = 78
				b.accessibility_name = tr(["콧수염","눈","입꼬리"][i]) + "  " + b.text
				b.focus_mode = Control.FOCUS_NONE
				_face.append(b)
		1:
			_feel(_clues,target)
			_tool_title = UI.label(_tool,"다리에게 높이 조절을 부탁하세요",18,UI.PAPER,true)
			_tool_title.add_theme_constant_override("outline_size",6)
			_tool_title.add_theme_color_override("font_outline_color",UI.INK)
			_scan = UI.row(_tool,5)
			_hide_hands = _card(_tool,PLUM,6)
			_hide_hands.size_flags_horizontal = Control.SIZE_SHRINK_END
			_hide_hands.accessibility_name = tr("Shift 손 숨기기")
			_keycap(UI.row(_hide_hands),"Shift","hand_grab")
		2:
			_rhythm(_clues,target.pattern_id)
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
			for i in 3:
				var tile := _card(_poses,UI.PAPER,3)
				tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var pose := UI.row(tile,2)
				pose.alignment = BoxContainer.ALIGNMENT_CENTER
				UI.image(pose,"height_"+["low","mid","high"][i],27)
				if i != 1:
					UI.label(pose,"C" if i == 0 else "Space",16,UI.INK,true)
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
	_clues.visible = not listed.is_empty()
	if _clues.visible:
		PackInspection.draw_list(_clues,listed)
	_headset.reset_size()


func start_review() -> void:
	inspection.clear()
	_task_key = ""
	_task.hide()
	_speech_left = 0.
	_ping_left = 0.
	_watch = 0
	story.clear()
	for widget in [_toast,_callout,_headset,_guide,_progress,_crosshair,_dial,_right,_feedback,_eye]:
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


func update_field(m) -> void:
	if is_inf(_ping_left) and not m.inside():
		clear_reading()
	var role := NetworkManager.local_role
	if role != _current:
		_set_role(role,{ "name":"field" })
	if _mirror:
		_mirror.hide()
	_field.show()
	_field.refresh(m,role)
	story.bottom_margin = 76. if m.step < 3 else 22.


func update_role_hud(state: Dictionary) -> void:
	var role: int = state.role
	if _mirror:
		_mirror.visible = role == 0 and not state.departed and not state.training
		if _mirror.visible:
			_reflection.global_transform = get_parent().rig.global_transform * Transform3D(Basis(Vector3.UP,PI),Vector3(0.,1.28,-3.4))
	if role != _current or state.target_spec.name != _target:
		_set_role(role,state.target_spec)
	if role == 0 and _listed != state.target_spec.listed:
		_show_recipes(state.target_spec.listed)
	_feedback.refresh(state)
	_clues.visible = not state.item_on_belt and not state.paid and (role != 0 or not _listed.is_empty())
	_watch = state.watch_dir if role == 0 else 0
	_update_progress(state)
	_update_guide(state)
	_update_task(state)
	if role == 0:
		_meter.value = state.suspicion
		_danger.visible = state.suspicion > 0.
		_repairs.visible = not state.face_clear
		_right.visible = _danger.visible or _repairs.visible
		for i in 3:
			var b := _face[i]
			b.visible = state[["mustache_glitch","eye_glitch","mouth_glitch"][i]] > .15
			if b.visible and not GameProfile.setting("reduce_motion",false):
				b.pivot_offset = b.size*.5
				b.scale = Vector2.ONE * (1.0 + sin(_time*9)*.045)
	elif role == 1:
		var scan: Dictionary = state.tactile_scan
		_hide_hands.visible = state.holding and not state.near_checkout and not state.arms_tucked and (state.staff_watching or state.balance > .28)
		_right.visible = scan.mode != "empty" or _hide_hands.visible
		_tool_title.visible = scan.mode == "height_mismatch"
		_scan.visible = scan.mode == "feel"
		if _scan.visible:
			var key: String = scan.temp_key + scan.texture_key + scan.weight_key
			if key != _last_scan:
				_last_scan = key
				UI.clear(_scan)
				_feel(_scan,scan)
				UI.pop(_scan)
		for k in ["heat","frost"]:
			var temp := "warm" if k == "heat" else "cold"
			var strength := 1.0 if state.tactile_mode == temp else 0.0
			var old: float = _peep_mat.get_shader_parameter(k)
			_peep_mat.set_shader_parameter(k,lerpf(old,strength,minf(1.,get_process_delta_time()*4)))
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
	var phase := 2 if s.paid else (1 if s.holding and not s.near_checkout else 0)
	if _phase != phase:
		_phase = phase
		if phase > 0:
			var icon := "mission_exit" if s.paid else "mission_checkout"
			_step.texture = VisualAssets.get_texture("res://assets/icons/"+icon+".svg")
			_step.accessibility_name = tr("초록 자동문으로 탈출" if s.paid else "노란 계산대로 이동")
	_clock.visible = s.limit > 0
	_stage.visible = s.run_stage > 0 or s.training
	if _stage.visible:
		_stage.text = tr("합동 연습") if s.training else "%d/3" % s.run_stage
		if not s.training and not s.departed:
			_stage.text += "   " + tr(get_parent().journey.NAMES[s.run_stage-1])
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


func _keycap(parent: Control, key: String, icon: String) -> void:
	var pair := UI.row(parent,3)
	if icon != "":
		UI.image(pair,icon,29)
	var cap := _card(pair,UI.PAPER,3)
	cap.add_theme_stylebox_override("panel",UI.box(UI.PAPER,7,0,3,1))
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UI.label(cap,key,17,UI.INK,true).custom_minimum_size.x = 19


func _update_guide(s: Dictionary) -> void:
	var cue: String = get_parent().journey.guide(s)
	var mode := "inspect" if inspection.visible else ("start" if not s.departed and not s.training else "")
	if not cue.is_empty() and not inspection.visible:
		mode = "%s/%d/%s" % [GameProfile.language,s.role,cue]
	_guide.visible = mode != "" and _speech_left <= 0. and not get_parent().input_blocked
	story.bottom_margin = 72. if _guide.visible else 22.
	if _guide_mode == mode:
		return
	_guide_mode = mode
	UI.clear(_guide_row)
	if mode == "inspect":
		for icon in ["rotate","zoom","reset"]:
			UI.image(_guide_row,"mouse_"+icon,59,34)
		_guide.accessibility_name = tr("왼쪽 드래그  회전     휠  확대·축소     우클릭  정면")
	elif not cue.is_empty():
		if NetworkManager.is_solo and s.training:
			for i in 3:
				_keycap(_guide_row,str(i+1),UI.ROLES[i])
		else:
			UI.image(_guide_row,UI.ROLES[s.role],30)
		UI.label(_guide_row,cue,21,UI.PAPER,true)
		_guide.accessibility_name = tr(cue)
	elif mode == "start":
		if NetworkManager.can_control_role(2):
			_keycap(_guide_row,"W A S D","role_legs")
		if NetworkManager.is_solo:
			for i in 3:
				_keycap(_guide_row,str(i+1),UI.ROLES[i])
		_keycap(_guide_row,"F1","menu_guide")
		_guide.accessibility_name = tr("F1 수첩    Esc 메뉴")


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_ping_left = maxf(_ping_left-delta,0.)
	_callout.visible = _ping_left > 0.
	_speech_left -= delta
	_toast.visible = _speech_left > 0
	_eye.visible = _watch != 0
	if _eye.visible:
		var vp := _layer.size
		var point := Vector2(vp.x*.5,230 if _task.visible else 118)
		match _watch:
			-1: point = Vector2(57,vp.y*.5)
			1: point = Vector2(vp.x-57,vp.y*.5)
			3: point = Vector2(vp.x*.5,vp.y-166)
		_eye.position = point - _eye.pivot_offset
		_eye.scale = Vector2.ONE * (1. + .09 * sin(_time*9))


func clear_reading() -> void:
	_ping_left = 0.
	_callout.hide()


func ping(role: int, message: String, reading := false) -> void:
	_caller.texture = VisualAssets.get_texture("res://assets/icons/"+UI.ROLES[role]+".svg")
	_callout.add_theme_stylebox_override("panel",UI.box(UI.COLORS[role],17,3,9,3))
	_message.text = message
	_callout.reset_size()
	_ping_left = INF if reading else 2.4
	_callout.show()
	UI.pop(_callout)


func show_speech(message: String, duration := 3.2) -> void:
	_speech.text = message
	_speech_left = duration
	_toast.show()
	UI.pop(_toast)


func show_end_screen(victory: bool, elapsed_sec: float, target_name: String, wrong_count := 0, fixes_count := 0, errors := 0, reason := "", difficulty := 0, stage := 0, total := 0., drops := 0) -> void:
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
	story.finish(stage,victory,not reason.is_empty())
	var receipt := PanelContainer.new()
	center.add_child(receipt)
	receipt.custom_minimum_size.x = 520
	receipt.add_theme_stylebox_override("panel",UI.box(Color.TRANSPARENT,0,0,26))
	receipt.draw.connect(_print_receipt.bind(receipt))
	receipt.resized.connect(receipt.queue_redraw)
	var list := UI.column(receipt,14)
	var field := stage >= 2
	if field:
		receipt.draw.disconnect(_print_receipt.bind(receipt))
		receipt.add_theme_stylebox_override("panel",UI.box(UI.PAPER,28,4,26,7))
	var score := UI.row(list,14)
	score.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.image(score,("height_high" if stage == 2 else "seal_0") if field else ("judge_yes" if victory else "judge_no"),78)
	var headline := UI.column(score,1)
	headline.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(headline,("임무 완수!" if field else "잠입 성공!") if victory else (("임무 중단" if field else "정체 발각!") if reason.is_empty() else reason),40)
	var runtime := UI.row(headline,8)
	UI.image(runtime,"receipt_time",25)
	UI.label(runtime,tr("%.1f초") % elapsed_sec,23)
	UI.label(runtime,"·  " + (tr(get_parent().journey.NAMES[stage-1]) if field else tr(Relay.LEVELS[difficulty])),20,UI.SOFT)
	if victory:
		var stamp := PanelContainer.new()
		stamp.add_theme_stylebox_override("panel",UI.box(UI.MINT,15,2,5))
		list.add_child(stamp)
		var gift := UI.row(stamp,9)
		gift.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.image(gift,"check_done" if field else "mission_item",32)
		UI.label(gift,target_name,24)
	if stage:
		var status := tr("연속 작전 완주!") if victory and stage == 3 else tr("연속 작전  %d / 3") % stage
		UI.label(list,status+tr("    ·    누적 %.1f초") % total,22,UI.PURPLE,true)
	# Compact totals with translated stat names available on hover.
	var totals := UI.row(list,10)
	var stats := [["receipt_wrong","가짜 공물",wrong_count],["receipt_drop","놓친 상품",drops],["receipt_code","문양 실수",errors],["face_mustache","표정 복구",fixes_count]]
	if field:
		var mission = get_parent().mission
		stats = [["check_done","작업 완료",mission.step],["receipt_code","입력 오류",wrong_count],["foot_skid","장애물 충돌",mission.impacts]]
	for stat in stats:
		var entry := UI.row(totals,8)
		entry.alignment = BoxContainer.ALIGNMENT_CENTER
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.tooltip_text = tr(stat[1])
		entry.accessibility_name = entry.tooltip_text + " " + str(stat[2])
		UI.image(entry,stat[0],37)
		UI.label(entry,str(stat[2]),26)
	var note := "직원이 볼 때는 표정을 고치고 손을 숨겨 보세요."
	if field:
		note = "Z로 신호를 보내고 동료의 응답을 기다려요."
	elif not reason.is_empty():
		note = "다음엔 출발 전에 단서와 이동 순서를 맞춰 보세요."
	if victory:
		var pb := GameProfile.record_field(stage,elapsed_sec,NetworkManager.is_solo) if field else GameProfile.record(target_name,elapsed_sec,NetworkManager.is_solo,wrong_count+errors+drops)
		note = tr("최고 기록 갱신!   ") if pb else ""
		if wrong_count+errors+drops == 0 and not field:
			note += tr("완벽한 쇼핑")
		if stage == 3:
			note = tr("연속 작전 개인 최고   %.1f초") % GameProfile.run_best(NetworkManager.is_solo)
		if GameProfile.save_error:
			note = "기록을 저장하지 못했어요. 저장 폴더를 확인하세요."
	if not note.is_empty():
		UI.label(list,note.strip_edges(),19,UI.PURPLE,true)
	var stripe := Control.new()
	stripe.custom_minimum_size.y = 18
	stripe.draw.connect(func():
		var mid := floorf(stripe.size.x*.5)
		for side in [-1,1]:
			stripe.draw_dashed_line(Vector2(mid+side*95,9),Vector2(mid+side*(mid-2),9),Color("#b9a992"),2.,6.)
		var x := mid-81.
		var k := 0
		while x < mid+78.:
			var w := 1. + (k*37%13)%5
			stripe.draw_rect(Rect2(x,0,w,18),UI.INK)
			x += w + 2 + k%3
			k += 1
	)
	list.add_child(stripe)
	stripe.visible = not field
	var buttons := UI.row(list)
	if NetworkManager.is_host_or_solo():
		if stage > 0 and not (victory and stage == 3):
			UI.btn(buttons,"다음 구역" if victory else "이 단계 다시",continue_requested.emit,UI.YELLOW)
		else:
			UI.btn(buttons,"새 지령 받기",restart_requested.emit,UI.YELLOW)
			UI.btn(buttons,"연속 작전",run_requested.emit,UI.SKY)
		if not NetworkManager.is_solo:
			UI.btn(buttons,"분장실로",regroup_requested.emit,UI.MINT)
	else:
		UI.label(buttons,"방장이 다음 작전이나 분장실 복귀를 선택해요.",18,UI.SOFT)
	UI.btn(buttons,"로비로" if NetworkManager.is_solo else "방 나가기",lobby_requested.emit)
	if not GameProfile.setting("reduce_motion",false):
		UI.pop(receipt)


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
	_guide.hide()
	story.obstructed(false)
	_phase = -1
	_ping_left = 0.
	_callout.hide()
	_task_key = ""
	_task.hide()
	_result.hide()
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
	var checkout: bool = s.item_on_belt and s.belt_scanned and not s.paid
	var at_shelf: bool = s.at_shelf and not s.holding and not s.item_on_belt and not s.paid and not (s.role == 1 and s.arms_tucked)
	var hands: bool = s.role == 1 and s.holding and s.near_checkout
	if inspection.visible or s.shelf.choice >= 0 or not (checkout or at_shelf or hands):
		_task.hide()
		_task_key = ""
		return
	var key := str([s.role,s.marks,s.reachable,s.shelf.tag,s.shelf.bay,s.shelf.braced,
		s.shelf.sampled,s.role == 2 and s.stomp_cooldown > 0.,s.revision,s.entered,
		checkout and s.face_clear,s.tuned,s.solved,s.arms_tucked,s.near_checkout,checkout,hands])
	if at_shelf:
		_place_shelf_hint(s)
	if key == _task_key:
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
		UI.label(row,"Shift 놓기" if s.arms_tucked else "G",22)
	else:
		_shelf_display(s)
	_task.show()
	_task.reset_size()
	if not at_shelf:
		_pin(_task,.5,0,0,86 if _progress.visible else 23)
	if not GameProfile.setting("reduce_motion",false):
		UI.pop(_task)


func _place_shelf_hint(s: Dictionary) -> void:
	var location := Vector2(_layer.size.x*.5,161.)
	if s.focus_uv.x >= 0. and s.role != 2:
		location = s.focus_uv*_layer.size
		location.x = clampf(location.x,230.,_layer.size.x-230.)
		location.y += 156. if location.y < .4*_layer.size.y else -161.
		location.y = clampf(location.y,151.,_layer.size.y-189.)
	# Changing offsets instead of the anchors keeps this a stable click target.
	if _task.anchor_top != .5:
		_pin(_task,.5,.5,0,0)
	_task.position = location-_task.size*.5


func _shelf_display(s: Dictionary) -> void:
	var row := UI.row(_task_row,9)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(row,s.shelf.tag,20,UI.PAPER,true)
	if s.role == 0:
		_keycap(row,"X","inspect")
	_keycap(row,"Z","shelf_pin")
	# Show only the local player's usable key. A missing stamp is a teammate,
	# not an invitation to press their controls.
	for member in [0,2]:
		var done: bool = (s.marks & (1<<member)) != 0
		var read_plate: bool = member == 2 and not s.shelf.sampled
		var ready: bool = member == 0 or (s.shelf.bay >= 0 and s.stomp_cooldown <= 0. if read_plate else s.shelf.braced and s.reachable)
		if member == s.role and ready and not done:
			var action := -3 if read_plate else -1
			var btn := UI.btn(row,"F" if read_plate else "R",_use_action.bind(action),UI.COLORS[member],41,20,"sonar_wave" if read_plate else UI.ROLES[member])
			btn.accessibility_name = tr("발판 확인" if read_plate else ("외형 확인" if member == 0 else "발 고정"))
			btn.focus_mode = Control.FOCUS_NONE
			btn.custom_minimum_size.x = 74
		elif s.role == 1 or done:
			var stamp := UI.row(row,1)
			UI.image(stamp,UI.ROLES[member],27)
			if done:
				UI.image(stamp,"check_done",21)
			else:
				stamp.modulate.a = .67
	if s.role == 1 and s.marks == Relay.PAIR and s.reachable:
		var grab := UI.btn(row,"F",_use_action.bind(-2),UI.MINT,41,20,"hand_grab")
		grab.accessibility_name = tr("집기")
		grab.focus_mode = Control.FOCUS_NONE
		grab.custom_minimum_size.x = 74


func _use_action(value: int) -> void:
	team_input.emit(value)


func _checkout_display(s: Dictionary) -> void:
	if not s.near_checkout:
		UI.label(_task_row,"계산대 앞으로 돌아오세요",20,UI.INK,true)
		return
	if s.solved:
		var row := UI.row(_task_row,7)
		if not s.face_clear:
			UI.image(row,"role_head",33)
			UI.label(row,"머리   표정 복구 대기",18,UI.INK,true)
		elif s.role == 1 and not s.arms_tucked:
			var submit := UI.btn(row,"F   직원에게 맡기기",_use_action.bind(-2),UI.YELLOW,44,19)
			submit.focus_mode = Control.FOCUS_NONE
		else:
			UI.image(row,"role_torso",32)
			UI.label(row,"Shift 놓기" if s.arms_tucked else "F",20)
		return
	if not s.tuned and s.role != 0:
		if s.role == 2:
			var listen := UI.btn(_task_row,"F    진동 읽기",_use_action.bind(-3),UI.YELLOW,46,21,"sonar_wave")
			listen.custom_minimum_size.x = 192
			listen.disabled = s.stomp_cooldown > 0.
			listen.focus_mode = Control.FOCUS_NONE
		else:
			var wait_row := UI.row(_task_row,6)
			UI.image(wait_row,"role_legs",32)
			UI.image(wait_row,"sonar_wave",30)
		return
	var row := UI.row(_task_row,6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	# The source hands the clue to the next role in the chain.
	_task.accessibility_name = tr(["다리의 번호 순서대로 몸통에게","머리가 부른 순서대로","머리에게 두 번호를 알려 주세요"][s.role])
	if s.role == 1:
		UI.image(row,"role_head",32)
		UI.label(row,"→",21,UI.PURPLE)
	if s.role == 2:
		for i in s.puzzle.size():
			if i:
				UI.label(row,"→",22,UI.SOFT)
			var box := _card(row,UI.SKY,6)
			var beat := UI.row(box,7)
			UI.image(beat,"sonar_wave",32)
			UI.label(beat,str(s.puzzle[i]+1),25)
	elif s.role == 0:
		for i in s.puzzle.size():
			var glyph: int = s.puzzle[i]
			var tile := _card(row,UI.YELLOW,6)
			var cell := UI.row(tile,6)
			UI.label(cell,str(i+1),21)
			UI.image(cell,"seal_"+str(glyph),35)
	if s.role != 1:
		UI.label(row,"→",22,UI.PURPLE)
		UI.image(row,"role_head" if s.role == 2 else "role_torso",34)
	else:
		for glyph in 3:
			var b := UI.btn(row,["J","K","L"][glyph],_use_action.bind(glyph),UI.MINT,47,20,"seal_"+str(glyph))
			b.custom_minimum_size.x = 85
			b.accessibility_name = tr(Relay.GLYPHS[glyph])
			b.focus_mode = Control.FOCUS_NONE
		var entered := UI.row(_task_row,11)
		entered.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in 2:
			if i:
				UI.label(entered,"→",20,UI.PURPLE)
			if i < s.entered.size():
				UI.image(entered,"seal_"+str(s.entered[i]),29)
			else:
				UI.label(entered,"?",22,UI.PURPLE,true).custom_minimum_size.x = 29
