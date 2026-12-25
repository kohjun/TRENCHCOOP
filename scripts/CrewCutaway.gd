extends Control

## A private reaction shot. This viewport only contains the three passengers.
const UI = preload("res://scripts/Sticker.gd")
var act
var _trio
var _life := 0.
var _kind := ""
var _frame := UI.box(Color("29193df3"),22,3,0,4)
var _caps := [UI.box(UI.YELLOW,10,2,0,2),UI.box(UI.MINT,10,2,0,2),UI.box(UI.SKY,10,2,0,2)]
var _dim := UI.box(Color("514166"),10,2,0,2)


func setup(controller) -> void:
	act = controller
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear()


func clear() -> void:
	_life = 0.
	hide()
	set_process(false)


func pose(kind: String) -> void:
	_life = 1.24
	_kind = kind
	if DisplayServer.get_name() == "headless":
		return
	if not _trio:
		_trio = preload("res://scripts/TrioDisplay.gd").new()
		add_child(_trio)
		_trio._viewport.size = Vector2i(312,351)
		_trio.set_uncovered(true)
		_trio._inspection_yaw = -.08
		_trio.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_trio.tooltip_text = ""
	_trio.reduce_motion = GameProfile.setting("reduce_motion",false)
	_trio._jump = 0.
	_trio._balance.start(kind)
	_trio._flick = -.96 if kind in ["slip","splat","bump"] else .32
	set_process(true)


func _process(dt: float) -> void:
	_life -= dt
	var game = act.game
	if not act.active and _life <= 0.:
		clear()
		return
	visible = game.playing and not game.match_ended and not game.reviewing and not game.input_blocked \
		and not game.hud.inspection.visible and game.mishaps.card < 0 and game._caught_left <= 0.
	if not visible:
		return
	var banner: bool = game.mishaps.banner_left > 0.
	position = Vector2(19,179 if banner else 119)
	_trio.size = Vector2(154,174)
	_trio.position = Vector2(-20,32 if act.active else 2)
	var beat: float = 0. if _trio.reduce_motion else _trio._balance.squash
	_trio._parts.Captain.rotation.x = .35*beat if _kind == "bow" else -.14*beat
	_trio._parts.Picker.rotation.x = .22*beat
	_trio._parts.Scout.rotation.x = -.12*beat
	queue_redraw()


func _text(x: float, y: float, value: String, px: int, ink: Color) -> void:
	var font := GameProfile.font
	var w := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font,Vector2(x-w*.5,y+(font.get_ascent(px)-font.get_descent(px))*.5),value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)


func _draw() -> void:
	var ko := GameProfile.language == "ko"
	if not act.active:
		var win := _kind in ["caught","bow","brace"]
		var color := UI.MINT if win else UI.CORAL
		draw_circle(Vector2(58,90),59.,UI.INK)
		draw_circle(Vector2(58,90),56.,color)
		draw_circle(Vector2(58,90),51.,Color("403059"))
		if win:
			draw_polyline(PackedVector2Array([Vector2(124,53),Vector2(132,61),Vector2(148,44)]),UI.INK,10.,true)
			draw_polyline(PackedVector2Array([Vector2(124,53),Vector2(132,61),Vector2(148,44)]),color,5.,true)
		else:
			_text(134,55,"!",30,color)
		return
	draw_style_box(_frame,Rect2(0,0,222,218))
	_text(111,21,"자연스럽게 인사!" if ko else "Act natural!",22,UI.PAPER)
	var role := NetworkManager.local_role
	var verbs := ["인사","숨기기","숙이기"] if ko else ["Tip hat","Tuck","Bow"]
	var keys := ["R","Shift","C"]
	if role == 0 and act._tip and act.game.rig.get_face_weirdness() > .15:
		var rig = act.game.rig
		keys[0] = "Q" if rig.mustache_glitch > .35 else ("E" if rig.eye_glitch > .35 else "F")
		verbs[0] = "수선" if ko else "Fix"
	for i in 3:
		var y := 64.+i*53.
		var done: bool = act.mask & (1<<i) != 0
		var focus := i == role
		var color: Color = UI.COLORS[i] if focus or done else Color("baafcb")
		var at := Vector2(120,y)
		draw_style_box(_caps[i] if focus or done else _dim,Rect2(at-Vector2(26,16),Vector2(52,32)))
		if done:
			draw_polyline(PackedVector2Array([at+Vector2(-10,-1),at+Vector2(-3,6),at+Vector2(10,-7)]),UI.INK,4.,true)
		else:
			_text(at.x,at.y,keys[i],16 if i == 1 else 20,UI.INK if focus else UI.PAPER)
		_text(181,y,verbs[i],16,color)
	draw_line(Vector2(119,201),Vector2(206,201),Color("76668a"),6.)
	draw_line(Vector2(119,201),Vector2(119+87*act.left/act.duration,201),UI.CORAL if act.left<1. else UI.YELLOW,6.)
