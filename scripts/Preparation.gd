extends Control

## The agreed role plan drives the three Blender actors. Local animation
## cannot claim a place, seal the coat or start the round.
const UI = preload("res://scripts/Sticker.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const Alien = preload("res://scripts/AlienStyle.gd")
const BODIES := ["ScoutBody","PickerBody","CaptainBody"]
const FACES := ["Scout","Picker","Captain"]
const FLOOR_X := [0.,-1.58,1.58]
const RISE := [0.,.71,1.50]
const PLAYER_Z := .32

var mini_coat: Callable
var leave: Callable
var retry := false
var entry: LineEdit
var _page: Control
var _room: SubViewport
var _disguise: Node3D
var _people: Array[Node3D] = []
var _faces: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _glints: Control
var _reveal := 0.
var _wrist: Node3D
var _shadows: Array[Node3D] = []
var _swatches: Array[Button] = []
var _skin_btns: Array[Button] = []
var _eye_btns: Array[Button] = []
var _roles := preload("res://scripts/RoleBoard.gd").new()
var _sequence: Tween
var _target := -1
var _depart: Button
var _laundry: Button
var _actions: HBoxContainer
var _banner: CenterContainer
var _prompt: Label
var _chat: Label
var _confirm: PanelContainer
var _step := -1
var _last_style := -1
var _sealed := false
var _t := 0.
var _climbing: Array[Tween] = [null,null,null]
var _shoulders: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _origins: Array[Vector3] = []
var _lift := [0.,0.,0.]
var _landing := 2.
var _jumper := 0
var _reduced := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.INK
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page = Control.new()
	add_child(_page)
	_page.size = Vector2(1366,768)
	_page.set_anchors_and_offsets_preset(PRESET_CENTER,PRESET_MODE_KEEP_SIZE)
	_reduced = GameProfile.setting("reduce_motion",false)
	if DisplayServer.get_name() != "headless":
		_stage()
	_controls()
	NetworkManager.preparation_changed.connect(_refresh)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _fit_stage() -> void:
	_room.size = VisualAssets.stage_pixels()


func _stage() -> void:
	var view := TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.size = _page.size
	view.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(view)
	_room = SubViewport.new()
	_room.own_world_3d = true
	_fit_stage()
	get_window().size_changed.connect(_fit_stage)
	_room.msaa_3d = Viewport.MSAA_4X
	view.add_child(_room)
	view.texture = _room.get_texture()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.35
	_room.add_child(cam)
	preload("res://scripts/SceneGrade.gd").portrait(cam,"prep")
	preload("res://scripts/LocationDetails.gd").new().install(_room,"prep")
	cam.position = Vector3(0,4,12)
	cam.look_at(Vector3(0,1.57,0))
	var room := VisualAssets.instantiate_glb("res://assets/models/dressing_room.glb")
	_room.add_child(room)
	VisualAssets.cartoon_cast(room)
	var trio := VisualAssets.instantiate_glb("res://assets/models/trench_trio.glb")
	_room.add_child(trio)
	VisualAssets.cartoon_cast(trio)
	trio.find_child("Fedora",true,false).hide()
	# Detach from the nested support hierarchy, leaving every sole at y=0.
	for i in 3:
		var body := trio.find_child(BODIES[i],true,false) as Node3D
		_people.append(body)
		if i < 2:
			for side in ["R","L"]:
				var shoulder := body.find_child(FACES[i]+"Shoulder"+side,true,false) as Node3D
				_shoulders.append(shoulder)
				_origins.append(shoulder.position)
				_elbows.append(shoulder.find_child(FACES[i]+"Elbow"+side,true,false))
		_faces.append(body.find_child(FACES[i],true,false))
		_eyes.append(body.find_child(FACES[i]+"Eyes",true,false))
		var shadow := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.height = .002
		disc.top_radius = .63
		disc.bottom_radius = .63
		shadow.mesh = disc
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("142239a0")
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shadow.material_override = mat
		shadow.scale.z = .71
		shadow.position = Vector3(FLOOR_X[i],.012,PLAYER_Z)
		_room.add_child(shadow)
		_shadows.append(shadow)
	for i in 3:
		_people[i].reparent(_room,false)
		_people[i].position = Vector3(FLOOR_X[i],0.,PLAYER_Z)
		_people[i].rotation.y = -FLOOR_X[i]*.14
	trio.queue_free()
	_disguise = VisualAssets.instantiate_glb("res://assets/models/disguise.glb")
	if _disguise:
		_room.add_child(_disguise)
		_disguise.position.z = PLAYER_Z
		VisualAssets.cartoon_cast(_disguise)
		_wrist = _disguise.find_child("Wave",true,false)
		_disguise.hide()
	_glints = Control.new()
	_glints.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(_glints)
	_glints.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_glints.draw.connect(_sparkle)


func _sparkle() -> void:
	if _reveal <= 0. or not _sealed:
		return
	var t := 1.-_reveal
	var center := Vector2(683,410)
	for i in 13:
		var a := i*TAU/13+.14
		var p := center+Vector2(cos(a)*212.,sin(a)*266.)*(.33+.75*(1.-_reveal*_reveal))
		var r := (12.+4.*cos(float(i)*1.6))*sin(PI*t)
		if r < .85:
			continue
		var star := PackedVector2Array()
		for j in 8:
			star.append(p+Vector2.RIGHT.rotated(j*PI*.25+.32*t)*r*(.27 if j%2 else 1.))
		_glints.draw_colored_polygon(star,UI.YELLOW if i%2 else UI.PAPER)
		_glints.draw_circle(p+Vector2(-12,17),r*.18,UI.MINT)


func _card(x: int,y: int,w: int,h: int,bg := UI.PAPER) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",UI.box(bg,21,3,13,5))
	card.position = Vector2(x,y)
	card.size = Vector2(w,h)
	_page.add_child(card)
	return card


func _controls() -> void:
	var host := multiplayer.is_server()
	_banner = CenterContainer.new()
	_banner.position = Vector2(343,19)
	_banner.size = Vector2(680,64)
	_page.add_child(_banner)
	var bubble := PanelContainer.new()
	var pill := UI.box(UI.INK,28,0,10)
	pill.content_margin_left = 22
	pill.content_margin_right = 22
	bubble.add_theme_stylebox_override("panel",pill)
	_banner.add_child(bubble)
	_prompt = UI.label(bubble,"",23,UI.PAPER,true)
	if host:
		var regroup := UI.btn(_page,"대기실로",NetworkManager.regroup,UI.PAPER,48,20)
		regroup.custom_minimum_size.x = 154
		regroup.position = Vector2(30,28)
	var exit := UI.btn(_page,"방 나가기",_ask_exit,UI.CORAL,48,20)
	exit.custom_minimum_size.x = 154
	exit.position = Vector2(1182,28)

	_page.add_child(_roles)

	var alien_card := _card(1018, 310, 318, 128, Color("#fff8e5f2"))
	var acol := UI.column(alien_card, 6)
	UI.label(acol, "내 외계인 꾸미기", 17, UI.PURPLE, true)
	var s_row := UI.row(acol, 4)
	s_row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(s_row, "피부", 14, UI.SOFT).custom_minimum_size.x = 32
	for si in Alien.SKIN_COLORS.size():
		var sb := Button.new()
		sb.custom_minimum_size = Vector2(24, 24)
		sb.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		sb.tooltip_text = tr(Alien.SKIN_NAMES[si])
		sb.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT, 12, 0, 0))
		sb.add_theme_stylebox_override("hover", UI.box(Color.TRANSPARENT, 12, 0, 0))
		sb.add_theme_stylebox_override("pressed", UI.box(Color.TRANSPARENT, 12, 0, 0))
		sb.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 12, 2, 0))
		sb.pressed.connect(_pick_my_skin.bind(si))
		sb.draw.connect(_draw_skin_dot.bind(sb, si))
		s_row.add_child(sb)
		_skin_btns.append(sb)
	var e_row := UI.row(acol, 4)
	e_row.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(e_row, "눈빛", 14, UI.SOFT).custom_minimum_size.x = 32
	for ei in Alien.EYE_COLORS.size():
		var eb := Button.new()
		eb.custom_minimum_size = Vector2(24, 24)
		eb.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		eb.tooltip_text = tr(Alien.EYE_NAMES[ei])
		eb.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT, 12, 0, 0))
		eb.add_theme_stylebox_override("hover", UI.box(Color.TRANSPARENT, 12, 0, 0))
		eb.add_theme_stylebox_override("pressed", UI.box(Color.TRANSPARENT, 12, 0, 0))
		eb.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 12, 2, 0))
		eb.pressed.connect(_pick_my_eye.bind(ei))
		eb.draw.connect(_draw_eye_dot.bind(eb, ei))
		e_row.add_child(eb)
		_eye_btns.append(eb)

	var dock := UI.column(_page,12)
	dock.position = Vector2(1018,452)
	dock.size = Vector2(318,281)
	dock.alignment = BoxContainer.ALIGNMENT_END
	# The first incoming message must not move a swatch out from under the cursor.
	var message := PanelContainer.new()
	message.add_theme_stylebox_override("panel",UI.box(UI.INK,16,0,12))
	dock.add_child(message)
	message.hide()
	_chat = UI.label(message,"",18,UI.PAPER)
	_chat.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_chat.mouse_filter = MOUSE_FILTER_PASS
	_chat.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var palette := GridContainer.new()
	palette.columns = 5
	palette.add_theme_constant_override("h_separation",8)
	palette.add_theme_constant_override("v_separation",8)
	palette.size_flags_horizontal = Control.SIZE_SHRINK_END
	dock.add_child(palette)
	for i in Style.NAMES.size():
		var b := UI.btn(palette,"",NetworkManager.choose_coat.bind(i),UI.PAPER,48)
		b.pressed.disconnect(SoundFX.play_click)
		b.name = "Coat%d" % i
		b.custom_minimum_size = Vector2(56,48)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.disabled = not host or not Style.is_unlocked(i)
		if b.disabled:
			b.mouse_default_cursor_shape = CURSOR_ARROW
		b.draw.connect(mini_coat.bind(b,i))
		_swatches.append(b)
	entry = UI.entry(dock,"Enter  ·  팀 대화","",55)
	entry.custom_minimum_size.y = 54
	_actions = UI.row(_page,16)
	_actions.position = Vector2(438,668)
	_actions.size = Vector2(490,65)
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm = _card(462,299,442,166)
	var col := UI.column(_confirm,13)
	UI.label(col,"작전을 떠나시겠어요?",26,UI.INK,true)
	var buttons := UI.row(col)
	UI.btn(buttons,"계속 준비",_confirm.hide,UI.MINT)
	UI.btn(buttons,"나가기",leave,UI.CORAL)
	_confirm.hide()
	if host and not retry and GameProfile.encore_unlocked():
		_laundry = UI.btn(_page,"달빛 세탁소",NetworkManager.enter_mart.bind(NetworkManager.Entry.LAUNDRY),UI.SKY,48,21,"mishap_7")
		_laundry.position = Vector2(30,389)
		_laundry.size = Vector2(215,52)
		_laundry.hide()
	if host and not retry and GameProfile.setting("training_done",false):
		_depart = UI.btn(_page,"바로 출발",NetworkManager.enter_mart.bind(NetworkManager.Entry.DEPART),UI.MINT,48,21,"check_done")
		_depart.position = Vector2(30,452)
		_depart.size = Vector2(202,52)
		_depart.hide()


func _pick_my_skin(skin_idx: int) -> void:
	SoundFX.play_click()
	NetworkManager.set_my_alien(skin_idx, Alien.my_eye())


func _pick_my_eye(eye_idx: int) -> void:
	SoundFX.play_click()
	NetworkManager.set_my_alien(Alien.my_skin(), eye_idx)


func _draw_skin_dot(btn: Button, idx: int) -> void:
	var c := btn.size * 0.5
	var active := (Alien.my_skin() == idx)
	if active:
		btn.draw_circle(c, 12.0, UI.INK)
		btn.draw_circle(c, 10.3, UI.YELLOW)
	btn.draw_circle(c, 8.6 if active else 9.6, UI.INK)
	btn.draw_circle(c, 6.6 if active else 7.5, Alien.SKIN_COLORS[idx])
	btn.draw_circle(c + Vector2(-2.2, -2.2), 1.9, Color(1, 1, 1, 0.72))


func _draw_eye_dot(btn: Button, idx: int) -> void:
	var c := btn.size * 0.5
	var active := (Alien.my_eye() == idx)
	if active:
		btn.draw_circle(c, 12.0, UI.INK)
		btn.draw_circle(c, 10.3, UI.YELLOW)
	btn.draw_circle(c, 8.6 if active else 9.6, Color("18102b"))
	btn.draw_arc(c + Vector2(0, 0.9), 5.2, 0.15 * PI, 0.85 * PI, 14, Alien.EYE_COLORS[idx], 3.0, true)
	btn.draw_circle(c + Vector2(-2.4, -2.4), 2.0, UI.PAPER)


func _apply_room_aliens() -> void:
	for b in _skin_btns:
		b.queue_redraw()
	for b in _eye_btns:
		b.queue_redraw()
	if _people.size() < 3:
		return
	# Map chosen role_plan peers first; assign any unseated peers to remaining open mannequins for live preview!
	var unseated: Array = NetworkManager.peer_names.keys()
	unseated.sort()
	for pid in NetworkManager.role_plan:
		if int(pid) > 0:
			unseated.erase(int(pid))
	var dis_skins := [0, 1, 2]
	for slot in 3:
		var role_idx: int = NetworkManager.STACK_ORDER[slot]
		var pid := int(NetworkManager.role_plan[slot]) if slot < NetworkManager.role_plan.size() else 0
		if pid == 0 and not unseated.is_empty():
			pid = int(unseated.pop_front())
		var look := NetworkManager.peer_alien(pid, role_idx) if pid > 0 else Vector2i(role_idx, role_idx)
		Alien.dress_role_subtree(_people[slot], role_idx, look.x, look.y)
		dis_skins[role_idx] = look.x
	if _disguise != null:
		Alien.dress_disguise(_disguise, dis_skins)


func _action(caption: String,cb: Callable,color: Color) -> void:
	var b := UI.btn(_actions,caption,cb,color,64,26)
	if color != UI.YELLOW:
		b.pressed.disconnect(SoundFX.play_click)
	b.custom_minimum_size.x = 222
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _rise_y(i: int) -> float:
	if NetworkManager.is_duo() and i == 2:
		return 0.78
	return RISE[i]


func _refresh() -> void:
	if not NetworkManager.preparing or not is_inside_tree() or not _roles.is_node_ready():
		return
	var ids := NetworkManager.stack_ids
	var n := ids.size()
	var duo := NetworkManager.is_duo()
	var mine := multiplayer.get_unique_id()
	var slot := ids.find(mine)
	var style := NetworkManager.coat_style
	if style != _last_style and _last_style != -1:
		SoundFX.foley.play("coat")
	_last_style = style
	var closed := NetworkManager.buckled
	var host := multiplayer.is_server()
	for i in _swatches.size():
		var button := _swatches[i]
		var unlocked := Style.is_unlocked(i)
		button.visible = (host and unlocked) or i == style
		button.disabled = not host or not unlocked
		button.tooltip_text = ("" if host else tr("방장 선택   ·   ")) + tr(Style.NAMES[i])
		button.accessibility_name = button.tooltip_text
		button.queue_redraw()
	_roles.refresh(_reduced)
	if _disguise:
		Style.dress_trio(_disguise,style)
	_apply_room_aliens()
	if _target != n or _sealed != closed:
		_target = n
		_animate_stack(n,closed)
		_sealed = closed
	var assembling := _sequence != null
	if closed:
		_prompt.text = "" if host else "변장 완료!   방장이 문을 열면 입장해요"
	elif assembling:
		_prompt.text = "전원 동의! 합체 중…"
	elif n == 3:
		_prompt.text = "" if slot == 2 else ("상체 담당이 코트를 조일 차례예요" if duo else "머리 담당이 코트를 조일 차례예요")
	elif not NetworkManager.role_plan.has(0):
		if NetworkManager.role_votes.has(mine):
			_prompt.text = "동료의 동의를 기다려요" if duo else "동료들의 동의를 기다려요"
		else:
			_prompt.text = "섞인 역할을 확인하고 동의해요" if NetworkManager.role_shuffled else ("둘이 모두 동의하면 합체해요" if duo else "셋이 모두 동의하면 합체해요")
	elif NetworkManager.role_plan.has(mine):
		_prompt.text = "다시 누르면 자리를 비울 수 있어요"
	else:
		_prompt.text = "서로 의논하고 왼쪽에서 역할을 골라요"
	_banner.visible = not _prompt.text.is_empty()
	UI.clear(_actions)
	_actions.visible = n == 3 and not assembling
	if _laundry:
		_laundry.visible = closed
	if _depart:
		_depart.visible = closed
	if not _actions.visible:
		return
	if slot >= 0:
		_action("내려오기",NetworkManager.step_down,UI.PAPER)
	if closed and host:
		var route := NetworkManager.Entry.QUICK if retry else NetworkManager.Entry.REHEARSE
		_action("작전 재개" if retry else "합동 연습",NetworkManager.enter_mart.bind(route),UI.YELLOW)
	elif not closed and slot == 2:
		_action("코트 조이기",NetworkManager.buckle,UI.YELLOW)


func _animate_stack(n: int, closed: bool) -> void:
	if _sequence:
		_sequence.kill()
		_sequence = null
	if n == 3 and _step == 0 and not closed and not _reduced and not _people.is_empty():
		# One unanimous snapshot, distinct landings. Coat or language
		# changes must not replay the sequence while the tower is rising.
		_show_step(1,false)
		_sequence = create_tween()
		if NetworkManager.is_duo():
			_sequence.tween_interval(.26)
			_sequence.tween_callback(_show_step.bind(3,false))
			_sequence.tween_interval(.56)
			_sequence.tween_callback(_assembled)
		else:
			_sequence.tween_interval(.22)
			_sequence.tween_callback(_show_step.bind(2,false))
			_sequence.tween_interval(.46)
			_sequence.tween_callback(_show_step.bind(3,false))
			_sequence.tween_interval(.55)
			_sequence.tween_callback(_assembled)
	else:
		_show_step(n,closed)


func _show_step(n: int, closed: bool) -> void:
	_pose(n,closed)
	_step = n


func _assembled() -> void:
	_sequence = null
	_refresh()


func _pose(n: int,closed: bool) -> void:
	var duo := NetworkManager.is_duo()
	if closed:
		SoundFX.foley.play("buckle")
	elif _step >= 0:
		SoundFX.foley.play("climb" if n > _step else "down",n-1)
	if _disguise:
		_disguise.visible = closed
		if closed and not _reduced:
			_reveal = 1.
			_disguise.scale = Vector3(1.1,.65,1.1)
			_disguise.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(_disguise,"scale",Vector3.ONE,.36)
	for i in _people.size():
		var body := _people[i]
		if duo and i == 1:
			body.visible = false
			_shadows[i].visible = false
			continue
		body.visible = not closed
		_shadows[i].visible = i == 0 or i >= n
		# The next player can click before the previous landing completes.
		if _step >= 0 and not closed and not _sealed and (i < n) == (i < _step):
			continue
		if _climbing[i]:
			_climbing[i].kill()
		var target := Vector3(0.,_rise_y(i),PLAYER_Z) if i < n else Vector3(FLOOR_X[i],0.,PLAYER_Z)
		body.rotation.y = 0. if i < n else -FLOOR_X[i]*.14
		if _reduced or _step < 0 or closed:
			body.position = target
			_lift[i] = 1. if i < n else 0.
			if i > 0:
				var carrier := 0 if (duo and i == 2) else i - 1
				_support(carrier,_lift[i])
		elif target != body.position or (n == 1 and _step == 0 and i == 0):
			var t := body.create_tween()
			_climbing[i] = t
			if i == 0:
				t.tween_method(_hop,0.,1.,.42)
			else:
				var goal := 1. if i < n else 0.
				t.tween_method(_arc.bind(i),float(_lift[i]),goal,.54*absf(goal-_lift[i]))
			if i < n:
				t.tween_callback(_land.bind(i))


func _land(i: int) -> void:
	_jumper = i
	_landing = 0.


func _hop(weight: float) -> void:
	_people[0].position.y = .28*sin(PI*weight)


func _arc(weight: float, i: int) -> void:
	_lift[i] = weight
	# Clear the antennae first, then cross behind the head. Reversing the
	# same path lets the carrier release both boots even mid-jump.
	var arch := sin(PI*weight)
	_people[i].position = Vector3(
		FLOOR_X[i]*(1.-smoothstep(.26,.86,weight)),
		_rise_y(i)*smoothstep(0.,.48,weight)+.32*arch,
		PLAYER_Z-.34*arch)
	var carrier := 0 if (NetworkManager.is_duo() and i == 2) else i - 1
	_support(carrier,smoothstep(.48,.98,weight))


func _support(carrier: int, grip: float) -> void:
	# GLB rest pose cradles both boots. Retract the pads and fold both
	# forearms forward and down as soon as their passenger steps off.
	var free := 1.-grip
	for side in 2:
		var k := carrier*2+side
		var sign_x := -1. if side == 0 else 1.
		var shoulder := _shoulders[k]
		shoulder.position = _origins[k]+Vector3(-sign_x*.105,.072,.033)*free
		shoulder.rotation.z = -sign_x*(.265 if carrier == 0 else .32)*free
		var curl := 1.61 if carrier == 0 else 2.15
		_elbows[k].basis = Basis(Vector3.BACK,sign_x*.22*free)*Basis(Vector3.RIGHT,curl*free)


func _process(delta: float) -> void:
	if _reduced:
		return
	_t += delta
	_landing = minf(2.,_landing+delta)
	if _reveal > 0.:
		_reveal = maxf(0.,_reveal-delta*1.46)
		_glints.queue_redraw()
	if _sealed and _disguise:
		_disguise.rotation.y = .25 * sin(1.4*_t)
		_wrist.rotation.z = .13 * sin(5.*_t)
		return
	var duo := NetworkManager.is_duo()
	var compression := 0.
	for i in _faces.size():
		if duo and i == 1:
			continue
		# A soft landing sends a wave down the tower. Move the next sole
		# with its support rather than leaving the upper passenger hovering.
		var supported := i < _step and i <= _jumper
		var beat := maxf(0.,_landing-.049*(_jumper-i))
		var bounce := sin(beat*23.)*exp(-beat*6.) if supported else 0.
		var person := _people[i]
		person.scale = Vector3(1.+bounce*.064,1.-bounce*.12,1.+bounce*.064)
		if i < _step and not (_climbing[i] and _climbing[i].is_running()):
			person.position.y = _rise_y(i) - compression
		if i < 2:
			var next_rise := _rise_y(2 if duo else i + 1)
			compression += (next_rise-_rise_y(i))*bounce*.12
		var glance := maxf(0.,bounce) if i < _jumper else 0.
		_faces[i].rotation.z = .061*sin(_t*2.3+i*2.1) + bounce*(.21 if i == 1 else -.21)
		_faces[i].rotation.x = -.32*glance
		_faces[i].rotation.y = .103*cos(_t*1.73+i*3.) - glance*FLOOR_X[_jumper]*.23
		_eyes[i].scale.y = clampf(absf(fmod(_t+.91*i,3.7)-2.63)*13.,.11,1.)*(1.-.86*glance)


func say(sender: String,message: String) -> void:
	_chat.text = sender + "  " + message
	_chat.tooltip_text = _chat.text
	_chat.get_parent().show()
	SoundFX.play_click()


func _ask_exit() -> void:
	entry.release_focus()
	_confirm.show()


func back() -> void:
	if entry.has_focus():
		entry.release_focus()
	elif _confirm.visible:
		_confirm.hide()
	else:
		_ask_exit()
