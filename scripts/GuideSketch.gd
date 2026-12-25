extends Control

## Margin illustrations for the field guide. Use the same glyphs the crew
## will see in play and label the input next to its effect.
const UI = preload("res://scripts/Sticker.gd")
var kind := ""


func _ready() -> void:
	if kind == "grip":
		var mouse := preload("res://scripts/GestureMark.gd").new()
		mouse.motion = "grip"
		mouse.on_paper = true
		mouse.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mouse)
		mouse.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		mouse.offset_left = -12
		mouse.offset_top = -30
		mouse.size = Vector2(72,60)


func _icon(key: String, x: float, y: float, width: float) -> void:
	var tex := VisualAssets.get_texture("res://assets/icons/"+key+".svg")
	draw_texture_rect(tex,Rect2(Vector2(x,y)-Vector2.ONE*width*.5,Vector2.ONE*width),false)


func _key(x: float, y: float, label: String, color := UI.YELLOW) -> void:
	var font := GameProfile.font
	var w := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x
	var rect := Rect2(Vector2(x,y)-Vector2(maxf(w+14.,30.),28.)*.5,Vector2(maxf(w+14.,30.),28.))
	draw_style_box(UI.box(color,7,2,0,2),rect)
	draw_string(font, Vector2(x-w*.5,y+(font.get_ascent(19)-font.get_descent(19))*.5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,19,UI.INK)


func _arrow(start: Vector2, end: Vector2) -> void:
	var dir := start.direction_to(end)
	var wing := dir.orthogonal()*6.
	draw_line(start,end,UI.INK,3.5,true)
	draw_polyline(PackedVector2Array([end-dir*8.+wing,end,end-dir*8.-wing]),UI.INK,3.5,true)


func _draw() -> void:
	draw_set_transform(Vector2(0,(size.y-94.)*.5))
	match kind:
		"temperature","weight","surface":
			var words: Array = {"temperature":["cold","warm"],"weight":["light","heavy"],"surface":["smooth","stiff"]}[kind]
			for i in 2:
				var x := 41.+i*94.
				_icon("feel_"+words[i],x,31,56)
				_key(x,74,tr(UI.FEEL_WORDS[words[i]]),Color("#fae7ba"))
		"heights","stage2_1","face":
			var face := kind == "face"
			for i in 3:
				var key: String = ["Q","E","F"][i] if face else ["C","–","Space"][i]
				var glyph: String = ["face_mustache","face_eyes","face_mouth"][i] if face else ["height_low","height_mid","height_high"][i]
				var x := 24.+i*57.
				_icon(glyph,x,32,47)
				_key(x,74,key,UI.CORAL if face else UI.SKY)
		"shake":
			_icon("hand_grab",88,49,75)
			_arrow(Vector2(47,45),Vector2(9,45))
			_arrow(Vector2(129,45),Vector2(167,45))
		"grip":
			var hand := Vector2(111,50)
			for ink in [UI.INK,Color("#e3d9ff")]:
				for p in [Vector2(-17,3),Vector2(16,0),Vector2(0,-10),Vector2(3,9)]:
					draw_circle(hand+p,21. if ink == UI.INK else 18.,ink,true,-1.,true)
			draw_arc(hand+Vector2(0,-10),11.,PI,1.65*PI,16,Color.WHITE,5.,true)
			_icon("hand_grab",131,62,56)
			_arrow(Vector2(48,47),Vector2(64,47))
		"belt","brake":
			_icon("mission_checkout",113,47,82)
			_key(34,46,"G" if kind == "belt" else "F",UI.MINT if kind == "belt" else UI.SKY)
		"listen","ping","stage2_0","stage2_2","stage3_0","stage3_1","stage4_1","stage4_2":
			var target: String = {"listen":"audio_speaker","ping":"shelf_pin","stage2_0":"height_high","stage2_2":"feel_cold",
				"stage3_0":"seal_star","stage3_1":"seal_star","stage4_1":"talk_torso","stage4_2":"talk_legs"}[kind]
			var key: String = {"listen":"X","stage2_2":"G","stage3_1":"F"}.get(kind,"Z")
			_key(29,47,key)
			_arrow(Vector2(53,47),Vector2(85,47))
			_icon(target,130,47,73)
		"stage3_2":
			draw_arc(Vector2(89,67),51,PI,TAU,48,UI.INK,13.,true)
			draw_arc(Vector2(89,67),51,PI*1.38,PI*1.62,24,UI.MINT,9.,true)
			_arrow(Vector2(89,49),Vector2(89,24))
			_key(89,67,"F",UI.SKY)
		"stage4_0":
			_key(33,47,"R")
			var sock := PackedVector2Array([Vector2(126,20),Vector2(126,58),Vector2(100,70)])
			draw_polyline(sock,UI.INK,30.,true)
			draw_polyline(sock,UI.SKY,23.,true)
			draw_line(Vector2(113,28),Vector2(139,28),UI.YELLOW,8.)
			_arrow(Vector2(97,42),Vector2(62,42))
