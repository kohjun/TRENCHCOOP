extends Control

## One mouse silhouette for both the notebook and the in-game hints.
const UI = preload("res://scripts/Sticker.gd")
var motion := "":
	set(value):
		if motion != value:
			motion = value
			queue_redraw()
var on_paper := false


func _arrow(a: Vector2, b: Vector2, line: Color) -> void:
	var dir := a.direction_to(b)
	var corner := dir.orthogonal()*4.5
	draw_line(a,b,line,3.,true)
	draw_polyline(PackedVector2Array([b-dir*6.+corner,b,b-dir*6.-corner]),line,3.,true)


func _draw() -> void:
	var scale_factor := minf(size.x/72.,size.y/60.)
	draw_set_transform(size*.5,0.,Vector2.ONE*scale_factor)
	var ink := UI.INK if on_paper else UI.MINT
	var button := UI.YELLOW if motion in ["press","temperature"] else UI.MINT
	var y := 8. if motion in ["weight","lift"] else 0.
	var center := Vector2(0,y)
	draw_style_box(UI.box(UI.PAPER,16,3,0),Rect2(center+Vector2(-16,-21),Vector2(32,42)))
	var left := motion not in ["press","temperature"]
	var half := UI.box(button,0,0,0)
	half.corner_radius_top_left = 13 if left else 0
	half.corner_radius_top_right = 0 if left else 13
	draw_style_box(half,Rect2(center+Vector2(-13 if left else 0,-18),Vector2(13,16)))
	draw_line(center+Vector2(-14,-2),center+Vector2(14,-2),UI.INK,2.5,true)
	draw_line(center+Vector2(0,-19),center+Vector2(0,-2),UI.INK,2.5,true)
	draw_style_box(UI.box(UI.PAPER,3,2,0),Rect2(center+Vector2(-3.5,-15),Vector2(7,10)))
	match motion:
		"lift","weight":
			_arrow(Vector2(0,-14),Vector2(0,-28),ink)
		"rub","surface","shake":
			for d in [-1,1]:
				_arrow(Vector2(19*d,0),Vector2(34*d,0),ink)
				if motion == "shake":
					draw_line(Vector2(18*d,7),Vector2(24*d,12),ink,2.,true)
					draw_line(Vector2(18*d,-7),Vector2(24*d,-12),ink,2.,true)
		_:
			var sign := -1 if left else 1
			for i in 3:
				var dir := Vector2(sign,-.1).rotated(-sign*.49*i)
				var spot := Vector2(sign*9,-12)
				draw_line(spot+dir*12.,spot+dir*22.,ink,3.,true)
