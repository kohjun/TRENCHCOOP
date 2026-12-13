extends Control

## Actors are the actual three Blender body pivots. Network state only describes
## who has climbed on. No local animation can claim a place or start the round.
const UI = preload("res://scripts/Sticker.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const BODIES := ["ScoutBody","PickerBody","CaptainBody"]
const FACES := ["Scout","Picker","Captain"]
const FLOOR_X := [0.,-1.58,1.58]
const RISE := [0.,.71,1.50]
const ROLE := ["다리","몸통","머리"]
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
var _names: Array[Label] = []
var _seats: Array[PanelContainer] = []
var _depart: Button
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


func _stage() -> void:
	var view := SubViewportContainer.new()
	view.size = _page.size
	view.mouse_filter = MOUSE_FILTER_IGNORE
	_page.add_child(view)
	_room = SubViewport.new()
	_room.own_world_3d = true
	_room.size = Vector2i(1632,918)
	view.stretch = true
	_room.msaa_3d = Viewport.MSAA_4X
	view.add_child(_room)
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

	# Keep the seating chart in the same vertical order as the stack.
	var rail := UI.column(_page,10)
	rail.position = Vector2(30,526)
	rail.size.x = 305
	for i in 3:
		var seat := PanelContainer.new()
		rail.add_child(seat)
		_seats.push_front(seat)
		var row := UI.row(seat,8)
		UI.image(row,UI.PORTRAITS[i],48)
		UI.label(row,ROLE[2-i],19,UI.PURPLE).custom_minimum_size.x = 57
		var who := UI.label(row,"",18)
		who.mouse_filter = MOUSE_FILTER_PASS
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_names.push_front(who)

	var dock := UI.column(_page,16)
	dock.position = Vector2(1018,504)
	dock.size = Vector2(318,229)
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
	var palette := UI.row(dock,14)
	palette.alignment = BoxContainer.ALIGNMENT_END
	for i in Style.NAMES.size():
		var b := UI.btn(palette,"",NetworkManager.choose_coat.bind(i),UI.PAPER,58)
		b.pressed.disconnect(SoundFX.play_click)
		b.name = "Coat%d" % i
		b.custom_minimum_size.x = 69
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.disabled = not host
		if not host:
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
	if host and not retry and GameProfile.setting("training_done",false):
		_depart = UI.btn(_page,"바로 출발",NetworkManager.enter_mart.bind(NetworkManager.Entry.DEPART),UI.MINT,48,21,"check_done")
		_depart.position = Vector2(30,452)
		_depart.size = Vector2(202,52)
		_depart.hide()


func _action(caption: String,cb: Callable,color: Color) -> void:
	var b := UI.btn(_actions,caption,cb,color,64,26)
	if color != UI.YELLOW:
		b.pressed.disconnect(SoundFX.play_click)
	b.custom_minimum_size.x = 222
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _refresh() -> void:
	if not NetworkManager.preparing or not is_inside_tree():
		return
	var ids := NetworkManager.stack_ids
	var n := ids.size()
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
		button.visible = host or i == style
		button.tooltip_text = ("" if host else tr("방장 선택   ·   ")) + tr(Style.NAMES[i])
		button.accessibility_name = button.tooltip_text
		button.queue_redraw()
	for i in 3:
		var who := _names[i]
		who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		who.text = "—" if i >= n else (tr("나  ·  ") if slot == i else "") + str(NetworkManager.peer_names[ids[i]])
		who.tooltip_text = tr("빈자리") if i >= n else who.text
		who.add_theme_color_override("font_color",UI.PURPLE if slot == i else (UI.INK if i < n else UI.SOFT))
		var panel := UI.box(UI.YELLOW if i == n else UI.PAPER,20,3,6,3)
		panel.content_margin_right = 12
		_seats[i].add_theme_stylebox_override("panel",panel)
		_seats[i].modulate.a = .72 if i > n else 1.
	# Once the action button itself says what to do, only the waiting peers need a prompt.
	if closed:
		_prompt.text = "" if host else "변장 완료!   방장이 문을 열면 입장해요"
	elif n == 3:
		_prompt.text = "" if slot == 2 else "머리 담당이 코트를 조일 차례예요"
	elif slot >= 0:
		_prompt.text = tr("%s   ·   %s 대기 중") % [tr(ROLE[slot]),tr(ROLE[n])]
	else:
		_prompt.text = ["먼저 자리를 잡으면 다리를 맡아요","다리 위에 올라가 몸통을 맡아요","맨 위에 올라가 머리를 맡아요"][n]
	_banner.visible = not _prompt.text.is_empty()
	if _disguise:
		Style.dress_trio(_disguise,style)
	if n == _step and closed == _sealed:
		return
	_pose(n,closed)
	UI.clear(_actions)
	if slot >= 0:
		_action("내려오기",NetworkManager.step_down,UI.PAPER)
	elif n < 3:
		_action("자리 잡기" if n == 0 else "올라가기",NetworkManager.climb,UI.COLORS[2-n])
	if _depart:
		_depart.visible = closed
	if closed and host:
		var route := NetworkManager.Entry.QUICK if retry else NetworkManager.Entry.REHEARSE
		_action("작전 재개" if retry else "합동 연습",NetworkManager.enter_mart.bind(route),UI.YELLOW)
	elif not closed and slot == 2:
		_action("코트 조이기",NetworkManager.buckle,UI.YELLOW)
	_step = n
	_sealed = closed


func _pose(n: int,closed: bool) -> void:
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
		body.visible = not closed
		_shadows[i].visible = i == 0 or i >= n
		if _climbing[i]:
			_climbing[i].kill()
		var target := Vector3(0.,RISE[i],PLAYER_Z) if i < n else Vector3(FLOOR_X[i],0.,PLAYER_Z)
		body.rotation.y = 0. if i < n else -FLOOR_X[i]*.14
		if _reduced or _step < 0 or closed:
			body.position = target
		elif target != body.position or (n == 1 and _step == 0 and i == 0):
			var t := body.create_tween()
			_climbing[i] = t
			t.tween_method(_arc.bind(i,body.position,target),0.,1.,.42)


func _arc(weight: float,i: int,start: Vector3,finish: Vector3) -> void:
	_people[i].position = start.lerp(finish,weight) + Vector3.UP * (.28 + .36*absf(finish.y-start.y))*sin(PI*weight)


func _process(delta: float) -> void:
	if _reduced:
		return
	_t += delta
	if _reveal > 0.:
		_reveal = maxf(0.,_reveal-delta*1.46)
		_glints.queue_redraw()
	if _sealed and _disguise:
		_disguise.rotation.y = .25 * sin(1.4*_t)
		_wrist.rotation.z = .13 * sin(5.*_t)
		return
	for i in _faces.size():
		_faces[i].rotation.z = .061*sin(_t*2.3+i*2.1)
		_faces[i].rotation.y = .103*cos(_t*1.73+i*3.)
		_eyes[i].scale.y = clampf(absf(fmod(_t+.91*i,3.7)-2.63)*13.,.11,1.)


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
