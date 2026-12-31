extends PanelContainer

## Live 3D Polaroid snapshot diorama shown alongside the mission receipt on the end screen.
## Features Victory / S-Rank celebration, Busted (coat-blown!) panic, and Timeout slump poses.

const UI = preload("res://scripts/Sticker.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const COVER := ["Overcoat", "Wave", "Carry"]

var _viewport: SubViewport
var _model: Node3D
var _parts := {}
var _photo_bg: Control
var _photo_fx: Control
var _photo_rect: TextureRect
var _victory := true
var _busted := false
var _grade := "A"
var _uncovered := false
var _reduce_motion := false
var _time := 0.0
var _jump := 0.0


func setup(victory: bool, grade: String, busted: bool, coat_idx: int, duo_mode: bool, solo_mode: bool) -> void:
	_victory = victory
	_grade = grade
	_busted = busted
	_uncovered = (not victory and busted)
	_reduce_motion = bool(GameProfile.setting("reduce_motion", false))
	_jump = 1.0

	custom_minimum_size = Vector2(316, 408)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_theme_stylebox_override("panel", UI.box(UI.PAPER, 14, 4, 12, 7))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = tr("클릭해서 코트 속 구경하기")

	var col := UI.column(self, 8)

	# Photo window frame
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(292, 316)
	frame.add_theme_stylebox_override("panel", UI.box(Color("#271934"), 10, 3, 0))
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(frame)

	_photo_bg = Control.new()
	_photo_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_photo_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_bg.draw.connect(_draw_backdrop)
	frame.add_child(_photo_bg)

	if DisplayServer.get_name() != "headless":
		_build_3d_stage(frame, coat_idx)
	else:
		var fallback := CenterContainer.new()
		fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(fallback)
		UI.image(fallback, "judge_yes" if victory else "judge_no", 120)

	_photo_fx = Control.new()
	_photo_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_photo_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_fx.draw.connect(_draw_photo_fx)
	frame.add_child(_photo_fx)

	# Corner rubber stamp inside photo (parented to plain Control _photo_fx so PanelContainer doesn't stretch it)
	var stamp_text := "S-RANK!" if (victory and grade == "S") else ("CLEAR!" if victory else ("BUSTED!" if busted else "TIME UP!"))
	var stamp_col := UI.YELLOW if (victory and grade == "S") else (UI.MINT if victory else UI.CORAL)
	var stamp_box := PanelContainer.new()
	stamp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp_box.add_theme_stylebox_override("panel", UI.box(stamp_col, 10, 3, 5, 2))
	stamp_box.position = Vector2(12, 12)
	stamp_box.rotation_degrees = -7.0
	_photo_fx.add_child(stamp_box)
	var st_lbl := UI.label(stamp_box, stamp_text, 16, UI.INK, true)
	st_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	# Polaroid bottom caption strip
	var cap_col := UI.column(col, 1)
	cap_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cap_col.custom_minimum_size.y = 54
	cap_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caption := "완벽한 지구인 전설!" if (victory and grade == "S") else (
		"지구인 위장 대성공!" if victory else (
			"들켜버렸다…!" if busted else "아슬아슬 시간 초과!"
		)
	)
	UI.label(cap_col, caption, 21, UI.INK, true)

	var safe_coat := clampi(coat_idx, 0, Style.NAMES.size() - 1)
	var crew_tag := "솔로 작전" if solo_mode else ("2인 콤비" if duo_mode else "3인 1조")
	var sub := UI.label(cap_col, tr(Style.NAMES[safe_coat]) + "  ·  " + tr(crew_tag), 15, UI.SOFT, true)
	sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	# Polaroid tape accent strip drawn across top edge
	var tape := Control.new()
	tape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tape.draw.connect(_draw_tape.bind(tape))
	add_child(tape)

	if not _reduce_motion:
		pivot_offset = Vector2(158, 204)
		rotation_degrees = -2.4 if victory else 2.2
		scale = Vector2.ONE * 0.86
		modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 1.0, 0.14)
		tw.parallel().tween_property(self, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_3d_stage(frame: Control, coat_idx: int) -> void:
	_photo_rect = TextureRect.new()
	_photo_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_photo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_photo_rect)

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(440, 476)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X if GameProfile.graphics_preset != "low" else Viewport.MSAA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_photo_rect.add_child(_viewport)
	_photo_rect.texture = _viewport.get_texture()

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.05
	cam.far = 12.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	cam.environment = env
	_viewport.add_child(cam)
	preload("res://scripts/SceneGrade.gd").portrait(cam, "lobby")
	preload("res://scripts/LocationDetails.gd").new().install(_viewport, "lobby")
	cam.position = Vector3(0.0, 2.24, 7.0)
	cam.look_at(Vector3(0.0, 1.72, 0.0))
	if GameProfile.outline_enabled:
		VisualAssets.attach_outline_postprocess(cam, 1, true)

	_model = VisualAssets.instantiate_glb("res://assets/models/trench_trio.glb")
	if _model == null:
		return
	_viewport.add_child(_model)
	VisualAssets.cartoon_cast(_model)
	Style.dress_trio(_model, clampi(coat_idx, 0, Style.NAMES.size() - 1))
	preload("res://scripts/AlienStyle.gd").dress_trio(_model)
	for key in ["Coat", "Wave", "Carry", "Captain", "Picker", "Scout", "CaptainEyes", "PickerEyes", "ScoutEyes", "Fedora", "Overcoat"]:
		_parts[key] = _model.find_child(key, true, false)
	_apply_cover_visibility()


func _apply_cover_visibility() -> void:
	for key in COVER:
		var node: Node3D = _parts.get(key)
		if node != null:
			node.visible = not _uncovered


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_uncovered = not _uncovered
		_apply_cover_visibility()
		_jump = 1.0
		SoundFX.play_wobble()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_jump = maxf(0.0, _jump - delta * 2.1)
	if not _reduce_motion:
		if _photo_bg != null:
			_photo_bg.queue_redraw()
		if _photo_fx != null:
			_photo_fx.queue_redraw()
	if _model == null:
		return
	var motion := 0.0 if _reduce_motion else 1.0
	var hop := sin(_jump * PI) * motion
	var coat: Node3D = _parts.get("Coat")
	var cap: Node3D = _parts.get("Captain")
	var pick: Node3D = _parts.get("Picker")
	var scout: Node3D = _parts.get("Scout")
	var wave: Node3D = _parts.get("Wave")
	var carry: Node3D = _parts.get("Carry")
	var hat: Node3D = _parts.get("Fedora")

	if _victory:
		var joy_freq := 5.6 if _grade == "S" else 4.2
		var bounce := absf(sin(_time * joy_freq)) * (0.16 if _grade == "S" else 0.10) * motion
		var total_hop := bounce + hop * 0.14
		_model.position.y = 0.02 + total_hop
		_model.scale = Vector3(1.0 + total_hop * 0.16, 1.0 - total_hop * 0.10, 1.0 + total_hop * 0.16)
		_model.rotation.y = -0.14 + sin(_time * 1.9) * 0.24 * motion
		if coat != null:
			coat.rotation.z = sin(_time * joy_freq) * 0.07 * motion
		if cap != null:
			cap.rotation.z = sin(_time * joy_freq + 0.4) * 0.14 * motion
		if pick != null:
			pick.rotation.z = -sin(_time * joy_freq + 0.8) * 0.13 * motion
		if scout != null:
			scout.rotation.z = sin(_time * joy_freq + 1.2) * 0.12 * motion
		if wave != null:
			wave.rotation.z = 0.34 + sin(_time * 9.5) * 0.34 * motion
		if carry != null:
			carry.rotation.x = -0.18 + cos(_time * joy_freq) * 0.16 * motion
		if hat != null:
			hat.position.y = 0.292 + total_hop * 0.48
			hat.rotation.z = sin(_time * joy_freq) * 0.14 * motion
	elif _busted:
		var panic := sin(_time * 18.0) * motion
		var panic2 := cos(_time * 14.5) * motion
		_model.position.y = 0.02 + hop * 0.14
		_model.scale = Vector3(1.0 + absf(panic) * 0.03, 1.0 - absf(panic) * 0.025, 1.0)
		_model.rotation.y = -0.06 + panic2 * 0.20
		if coat != null:
			coat.rotation.z = panic * 0.12
		if cap != null:
			cap.rotation.z = 0.14 + panic * 0.19
		if pick != null:
			pick.rotation.z = -0.16 - panic * 0.22
		if scout != null:
			scout.rotation.z = 0.15 + panic2 * 0.18
		if wave != null:
			wave.rotation.z = 0.48 + panic * 0.38
		if carry != null:
			carry.rotation.x = 0.26 + panic2 * 0.20
		if hat != null:
			# Shocked fedora hovering above Captain's head!
			hat.position.y = 0.46 + sin(_time * 10.0) * 0.045 * motion
			hat.rotation.z = 0.24 + panic * 0.16
	else:
		# Timeout slump
		var sigh := sin(_time * 2.1) * motion
		_model.position.y = -0.02 + hop * 0.10
		_model.scale = Vector3(1.03, 0.95 + sigh * 0.02, 1.03)
		_model.rotation.y = -0.22 + sigh * 0.06
		if coat != null:
			coat.rotation.z = -0.09 + sigh * 0.03
		if cap != null:
			cap.rotation.z = -0.14 + sigh * 0.05
		if pick != null:
			pick.rotation.z = 0.08
		if scout != null:
			scout.rotation.z = -0.06
		if wave != null:
			wave.rotation.z = -0.18 + sigh * 0.05
		if hat != null:
			hat.position.y = 0.275
			hat.rotation.z = -0.16

	for i in 3:
		var eyes: Node3D = _parts.get(["CaptainEyes", "PickerEyes", "ScoutEyes"][i])
		if eyes != null:
			if _busted:
				eyes.scale.y = 1.24
			else:
				var blink := fmod(_time + i * 0.41, 3.6)
				eyes.scale.y = clampf(absf(blink - 0.15) * 12.0, 0.10, 1.0)


func _draw_backdrop() -> void:
	var s := _photo_bg.size
	var center := Vector2(s.x * 0.5, s.y * 0.52)
	var base := Color("#ffe98a") if (_victory and _grade == "S") else (
		Color("#c2f0f2") if _victory else (
			Color("#ffc4ba") if _busted else Color("#dfd4ec")
		)
	)
	var ray_col := Color("#fff8d2") if (_victory and _grade == "S") else (
		Color("#e8fcff") if _victory else (
			Color("#ff9d90") if _busted else Color("#efe8f8")
		)
	)
	_photo_bg.draw_rect(Rect2(Vector2.ZERO, s), base)

	var ray_count := 12 if _victory else 14
	var spin := 0.0 if _reduce_motion else (_time * (0.28 if _victory else -0.42))
	var outer := s.length() * 0.72
	for i in ray_count:
		var a0 := spin + TAU * float(i) / float(ray_count)
		var a1 := a0 + TAU / float(ray_count) * 0.44
		var tri := PackedVector2Array([
			center,
			center + Vector2(cos(a0), sin(a0)) * outer,
			center + Vector2(cos(a1), sin(a1)) * outer,
		])
		_photo_bg.draw_colored_polygon(tri, ray_col)

	# Ground studio shadow oval beneath boots
	var shadow_center := Vector2(s.x * 0.5, s.y * 0.89)
	var oval := PackedVector2Array()
	for k in 20:
		var ang := TAU * float(k) / 20.0
		oval.append(shadow_center + Vector2(cos(ang) * 74.0, sin(ang) * 16.0))
	_photo_bg.draw_colored_polygon(oval, Color(0.15, 0.10, 0.20, 0.22))


func _draw_photo_fx() -> void:
	var s := _photo_fx.size
	var motion := 0.0 if _reduce_motion else 1.0
	if _victory:
		var palette := [UI.YELLOW, UI.MINT, UI.CORAL, UI.SKY, UI.PAPER]
		for i in 14:
			var seed_x := fmod(float(i * 73 + 29), 268.0) + 12.0
			var fall := fmod(float(i * 53 + 17) + _time * (48.0 + float(i % 4) * 14.0) * motion, s.y + 24.0) - 12.0
			var sway := sin(_time * 2.8 + float(i)) * 8.0 * motion
			var pos := Vector2(seed_x + sway, fall)
			var col: Color = palette[i % palette.size()]
			if _grade == "S" and i % 3 == 0:
				_draw_sparkle(_photo_fx, pos, 9.0 + sin(_time * 5.0 + float(i)) * 2.0 * motion, UI.YELLOW)
			else:
				_photo_fx.draw_circle(pos, 4.5, UI.INK)
				_photo_fx.draw_circle(pos, 3.0, col)
	elif _busted:
		# Comic blue sweat drops & red shock lines around upper corners
		for side: float in [-1.0, 1.0]:
			var bx: float = s.x * 0.5 + side * 96.0
			var by: float = 82.0 + sin(_time * 10.0 + side) * 6.0 * motion
			var drop := PackedVector2Array([
				Vector2(bx, by - 14.0),
				Vector2(bx + 8.0, by + 2.0),
				Vector2(bx, by + 11.0),
				Vector2(bx - 8.0, by + 2.0),
			])
			_photo_fx.draw_colored_polygon(drop, UI.SKY)
			drop.append(drop[0])
			_photo_fx.draw_polyline(drop, UI.INK, 2.5, true)
			# Alarm zig tick
			var lx: float = s.x * 0.5 + side * 78.0
			_photo_fx.draw_line(Vector2(lx, 50.0), Vector2(lx + side * 16.0, 36.0), UI.CORAL, 4.5, true)
			_photo_fx.draw_line(Vector2(lx + side * 4.0, 62.0), Vector2(lx + side * 22.0, 56.0), UI.CORAL, 4.0, true)


func _draw_sparkle(canvas: Control, center: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var rad := r if i % 2 == 0 else r * 0.34
		pts.append(center + Vector2(cos(ang), sin(ang)) * rad)
	canvas.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	canvas.draw_polyline(pts, UI.INK, 2.0, true)


func _draw_tape(canvas: Control) -> void:
	var w := canvas.size.x
	var tape := PackedVector2Array([
		Vector2(w * 0.5 - 42.0, -18.0),
		Vector2(w * 0.5 + 44.0, -21.0),
		Vector2(w * 0.5 + 40.0, -1.0),
		Vector2(w * 0.5 - 46.0, 2.0),
	])
	canvas.draw_colored_polygon(tape, Color(0.37, 0.88, 0.69, 0.72))
	tape.append(tape[0])
	canvas.draw_polyline(tape, Color(0.15, 0.10, 0.20, 0.55), 1.8, true)
