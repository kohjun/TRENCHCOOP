extends Control

# A temporary three-sticker strip. No item identities, map or remote private data.
const UI = preload("res://scripts/Sticker.gd")
var director
var _frame := UI.box(Color("2c1c41f5"),22,3,0,4)
var _key := UI.box(UI.YELLOW,10,2,0,2)
var _short := UI.box(Color("21142ff0"),19,3,0,2)


func setup(state) -> void:
	director = state
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(19,119)
	size = Vector2(283,124)
	hide()


func _text(at: Vector2, message: String, px: int, color := UI.PAPER) -> void:
	var font := GameProfile.font
	var dims := font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px)
	draw_string(font,at+Vector2(-dims.x/2.,(font.get_ascent(px)-font.get_descent(px))*.5),message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)


func _icon(at: Vector2, key: String, width: float) -> void:
	var tex := VisualAssets.get_texture("res://assets/icons/"+key+".svg")
	draw_texture_rect(tex,Rect2(at-Vector2.ONE*width*.5,Vector2.ONE*width),false)


func _draw() -> void:
	var d = director
	var ko := GameProfile.language == "ko"
	if d.card < 0:
		if d.banner_left <= 0.:
			return
		var word := "휘청!" if ko else "Whoops!"
		if d.game != null and d.game.training:
			word = ("돌발 리허설 완료!" if ko else "Drill cleared!") if d.banner == "save" else ("연습! 본편에선 Space" if ko else "Practice! Press Space")
		elif d.banner == "save":
			word = ("새 스티커!" if ko else "New sticker!") if d._fresh else ("합이 척척!" if ko else "Nice catch!")
		elif d.banner == "dodge":
			word = "아슬아슬!" if ko else "Close one!"
		draw_style_box(_short,Rect2(0,0,214,52))
		_icon(Vector2(27,25),"mishap_%d"%d.last_result,43.)
		_text(Vector2(127,26),word,20,UI.CORAL if d.banner=="miss" else UI.MINT)
		return
	var role := NetworkManager.local_role
	var relay: bool = d.card%3 == d.RELAY
	var lit: bool = d.can_press(role)
	var fill := Color(d.COLORS[d.card])
	var progress: float = clampf(d.age/d.duration,0.,1.)
	var panel := Rect2(0,0,size.x,121)
	draw_style_box(_frame,panel)
	draw_circle(Vector2(36,33),26.,UI.PAPER,true,-1.,true)
	_icon(Vector2(36,33),"mishap_%d"%d.card,50.)
	_text(Vector2(138,23),d.LABELS[d.card][int(ko)],20,fill)
	var job := ["Pass it on","Dodge or block","Pull together"][d.card%3] as String
	if d.game != null and d.game.training:
		job = "연습 돌발 · 순서대로 Space" if ko else "Practice drill · Space"
	elif ko:
		job = ["차례대로 버텨요","피하거나 막아요","함께 당겨요"][d.card%3]
	_text(Vector2(138,47),job,16)
	if lit:
		draw_style_box(_key,Rect2(208,14,66,36))
		_text(Vector2(241,32),"Space",18,UI.INK)
	elif d.mask & (1<<role):
		_icon(Vector2(250,32),"check_done",30.)
	var seats: int = d.seat_count()
	var base_x := 88. if seats == 2 else 56.
	var step_x := 106. if seats == 2 else 85.
	for i in seats:
		var id: int = d.seat_order[i] if relay else ([0, 2][i] if seats == 2 else i)
		var p := Vector2(base_x+step_x*i,81.)
		var ready: bool = d.can_press(id)
		var done: bool = d.mask & (1<<id) != 0
		if i < seats - 1:
			var span := step_x - 23.
			draw_line(p,p+Vector2(span,0),UI.MINT if done else UI.SOFT,4.)
			if relay:
				var arrow_x := span * .56
				draw_polyline(PackedVector2Array([p+Vector2(arrow_x-7,-6),p+Vector2(arrow_x,0),p+Vector2(arrow_x-7,6)]),UI.PAPER,3.,true)
		var ring: Color = UI.MINT if done else (UI.COLORS[id] if ready else UI.SOFT)
		if role == id:
			draw_circle(p,23.,UI.PAPER,true,-1.,true)
		draw_circle(p,20.,ring,true,-1.,true)
		_icon(p,"check_done" if done else UI.PORTRAITS[id],32.)
		if NetworkManager.is_solo and not NetworkManager.bot_test:
			_text(p+Vector2(-30,0),str(id+1),16,UI.PAPER if ready else UI.SOFT)
	var start := Vector2(17,111)
	draw_line(start,start+Vector2(249,0),UI.SOFT,5.)
	draw_line(start,start+Vector2((1.-progress)*249,0),UI.CORAL if progress>.72 else fill,5.)
	if d.card%3 == d.CROSSING:
		draw_circle(start+Vector2(249*.38,0),4.,UI.PAPER)
