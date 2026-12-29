extends Control

## Cards are displayed top-down. Network state is indexed from the boots up.
const UI = preload("res://scripts/Sticker.gd")
var _cards: Array[Button] = []
var _titles: Array[Label] = []
var _names: Array[Label] = []
var _shuffle: Button
var _reset: Button
var _agree: Button
var _last_plan := []
var _last_votes := []
var _mine := -1
var _consent_armed := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	position = Vector2(30,452)
	size = Vector2(305,282)
	_mine = multiplayer.get_unique_id()
	_shuffle = UI.btn(self,"역할 섞기",NetworkManager.shuffle_roles,UI.YELLOW,52,21,"role_shuffle")
	_shuffle.name = "RoleShuffle"
	_shuffle.size = Vector2(180,52)
	_reset = UI.btn(self,"직접 선택",NetworkManager.reset_roles,UI.PAPER,52,19)
	_reset.name = "RoleReset"
	_reset.position.x = 190.
	_reset.size = Vector2(115,52)
	for role in 3:
		var card := UI.btn(self,"",NetworkManager.choose_role.bind(role),UI.PAPER,61)
		card.name = "Role%d"%role
		card.position.y = 74+role*72
		card.size.x = 305.
		var line := UI.row(card,7)
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.position = Vector2(8,5)
		line.size = Vector2(250,51)
		UI.image(line,UI.PORTRAITS[role],47)
		var title := UI.label(line,NetworkManager.ROLE_SHORT[role],20,UI.INK)
		title.custom_minimum_size.x = 56
		var who := UI.label(line,"",18)
		who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.size_flags_horizontal = SIZE_EXPAND_FILL
		_cards.append(card)
		_titles.append(title)
		_names.append(who)
		card.draw.connect(_mark.bind(card,2-role))
	_agree = UI.btn(self,"",_consent,UI.MINT,64,24)
	_agree.name = "RoleConfirm"
	_agree.button_down.connect(func(): _consent_armed = true)
	_agree.position = Vector2(522,216)
	_agree.size = Vector2(262,64)


func _consent() -> void:
	if _consent_armed:
		_consent_armed = false
		NetworkManager.confirm_roles(not NetworkManager.role_votes.has(_mine))


func _mark(card: Button, slot: int) -> void:
	var owner_id: int = NetworkManager.role_plan[slot]
	var c := Vector2(277,30)
	if NetworkManager.role_votes.has(owner_id):
		var tex := VisualAssets.get_texture("res://assets/icons/check_done.svg")
		card.draw_texture_rect(tex,Rect2(c-Vector2.ONE*18.,Vector2(36,36)),false)
	elif owner_id == 0 or owner_id == _mine:
		card.draw_circle(c,14.,UI.INK,true,-1.,true)
		card.draw_line(c-Vector2(7,0),c+Vector2(7,0),UI.PAPER,3.5,true)
		if owner_id == 0:
			card.draw_line(c-Vector2(0,7),c+Vector2(0,7),UI.PAPER,3.5,true)
	else:
		for x in [-8,0,8]:
			card.draw_circle(c+Vector2(x,0),2.5,UI.SOFT,true,-1.,true)


func refresh(reduced: bool) -> void:
	var plan := NetworkManager.role_plan
	var votes := NetworkManager.role_votes
	var picking := NetworkManager.stack_ids.is_empty()
	var rolled := NetworkManager.role_shuffled
	var duo := NetworkManager.is_duo()
	var needed := NetworkManager.team_size()
	var changed := _last_plan != plan
	# A reroll between button-down and release needs a fresh click.
	if changed:
		_consent_armed = false
	_shuffle.visible = picking and multiplayer.is_server()
	_reset.visible = _shuffle.visible and rolled
	_agree.visible = picking and not plan.has(0)
	var signed := votes.has(_mine)
	_agree.text = (tr("동의 취소") if signed else tr("동의하기"))+"     %d / %d" % [votes.size(), needed]
	_agree.add_theme_stylebox_override("normal",UI.box(UI.PAPER if signed else UI.MINT,18,3,7,4))
	_agree.add_theme_stylebox_override("hover",UI.box(Color("ffcfad") if signed else Color("9af5cb"),18,3,7,4))
	if changed and rolled and picking:
		SoundFX.play_wobble()
	for role in 3:
		var card := _cards[role]
		if duo and role == NetworkManager.Role.ARMS:
			card.hide()
			continue
		card.show()
		card.position.y = (74 if role == 0 else 156) if duo else (74 + role * 72)
		var short_label: String = NetworkManager.DUO_ROLE_SHORT[role] if duo else NetworkManager.ROLE_SHORT[role]
		var full_label: String = NetworkManager.DUO_ROLE_NAMES[role] if duo else NetworkManager.ROLE_NAMES[role]
		_titles[role].text = short_label
		var id: int = plan[2-role]
		var mine := id == _mine
		var accepted := votes.has(id)
		var who := _names[role]
		var player := str(NetworkManager.peer_names.get(id,""))
		who.text = tr("빈자리") if not id else (tr("나  ·  ") if mine else "")+player
		who.add_theme_color_override("font_color",UI.PURPLE if mine else (UI.INK if id else UI.SOFT))
		card.tooltip_text = tr(full_label) if not id else (tr("다시 눌러 선택 해제") if mine and picking else player)
		card.accessibility_name = tr(short_label)+"  "+who.text
		card.disabled = not picking or (id != 0 and not mine)
		card.mouse_default_cursor_shape = CURSOR_ARROW if card.disabled else CURSOR_POINTING_HAND
		var tint: Color = UI.COLORS[role]
		var face := tint.lightened(.22) if mine else UI.PAPER
		var box := UI.box(face,19,3,0,4)
		box.border_color = UI.INK if not mine else Color("54228d")
		card.add_theme_stylebox_override("normal",box)
		card.add_theme_stylebox_override("disabled",box)
		card.add_theme_stylebox_override("hover",UI.box(tint.lightened(.42),19,3,0,5))
		card.add_theme_stylebox_override("pressed",UI.box(tint,19,3,0,1))
		card.queue_redraw()
		var approved := accepted and not _last_votes.has(id)
		if approved:
			SoundFX.play_call(role)
		if not reduced and not _last_plan.is_empty() and (approved or (changed and (rolled or _last_plan[2-role] != id))):
			UI.pop(card)
	_last_plan = plan.duplicate()
	_last_votes = votes.duplicate()
