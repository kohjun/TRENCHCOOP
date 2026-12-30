extends Control

## Only surfaces reached by a footfall echo appear on the receiver.
## Keep detections in world space so that turning doesn't move a shelf.
const UI = preload("res://scripts/Sticker.gd")
const Boots = preload("res://scripts/BootPressure.gd")
const Plan = preload("res://scripts/StockPlan.gd")
const C := Vector2(100,100)
const R := 81.
const UNIT := R / 8.
const AQUA := Color("#56ffe3")
const LINE := Color("#425180")
var _state: Dictionary
var _bounds: Array
var _button: Button
var _boots: Boots


func connect_boots(rig) -> void:
	_boots = Boots.new()
	get_parent().add_child(_boots)
	# Above the fabric, below all prompts and the field receiver.
	get_parent().move_child(_boots,1)
	_boots.setup(rig)


func setup(obstacles: Array, action: Callable) -> void:
	custom_minimum_size = Vector2(200,230)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bounds = obstacles
	_button = UI.btn(self,"F",action,UI.SKY,44,20,"foot_echo")
	_button.focus_mode = Control.FOCUS_NONE
	_button.position = Vector2(52,186)
	_button.size = Vector2(96,44)
	_button.add_theme_constant_override("h_separation",7)


func refresh(s: Dictionary) -> void:
	_state = s
	if _boots:
		_boots.read_sole(s)
	var pending: bool = s.item_on_belt and s.belt_scanned and not s.paid and not s.tuned
	var reading: bool = pending or s.shelf.bay >= 0
	# The shelf and checkout panels already own the active F button there.
	var shelf_prompt: bool = s.at_shelf and s.shelf.bay >= 0 and not s.shelf.sampled
	_button.visible = s.stomp_cooldown > 0. or not (shelf_prompt or pending)
	_button.disabled = s.stomp_cooldown > 0 or (pending and not s.near_checkout)
	_button.icon = VisualAssets.get_texture("res://assets/icons/foot_plate.svg" if reading else "res://assets/icons/foot_echo.svg")
	var classic := bool(s.get("classic_legs",false))
	var key_text := "F" if classic else GameProfile.Controls.key_label("interact")
	var label := (key_text + "   " + tr("위치 파악")) if reading and not pending else (key_text + "   " + tr("발 구르기"))
	if s.stomp_cooldown > 0:
		var remaining := maxf(.1,s.stomp_cooldown)
		_button.text = "%.1f" % remaining
		label = tr("충전   %.1f초") % remaining
	else:
		_button.text = key_text
	_button.accessibility_name = label
	_button.tooltip_text = label
	queue_redraw()


func _local(point: Vector2) -> Vector2:
	return (point - Vector2(_state.player_pos)).rotated(_state.heading) * UNIT


# Analytic line / circle clipping keeps the floor plan inside the rim.
func _edge(a: Vector2, b: Vector2, color: Color) -> void:
	var dir := (b-a).normalized()
	var t := -a.dot(dir)
	var dist_sq := (a + dir*t).length_squared()
	if dist_sq >= R*R:
		return
	var half_span := sqrt(R*R-dist_sq)
	var lo := maxf(0.,t-half_span)
	var hi := minf(a.distance_to(b),t+half_span)
	if lo < hi:
		draw_line(C+a+dir*lo,C+a+dir*hi,color,3.,true)


func _draw() -> void:
	if _state.is_empty():
		return
	var elapsed: float = 2.85-_state.stomp_cooldown
	var charge := clampf(1.-_state.stomp_cooldown/3.,0.,1.)
	draw_circle(C+Vector2(0,3),98.,UI.INK,true,-1.,true)
	draw_circle(C,96.,Color("#433a68"),true,-1.,true)
	draw_circle(C,89.,Color("#171931"),true,-1.,true)
	if charge > 0.:
		var rim := TAU*charge-PI*.5
		draw_arc(C,92.,-PI*.5,rim,110,AQUA if charge == 1. else UI.YELLOW,5.,true)
		if charge < 1.:
			draw_circle(C+Vector2.RIGHT.rotated(rim)*92.,3.,UI.PAPER,true,-1.,true)
	for i in 8:
		var dir := Vector2.UP.rotated(TAU*i/8.)
		draw_line(C+dir*(81 if i%2==0 else 84),C+dir*87,UI.PAPER if i%2==0 else LINE,2.6,true)
	for radius in [R*.5,R]:
		draw_arc(C,radius,0,TAU,64,LINE,1.2,true)
	draw_line(C+Vector2.LEFT*R,C+Vector2.RIGHT*R,LINE,1.,true)
	draw_line(C+Vector2.UP*R,C+Vector2.DOWN*R,LINE,1.,true)
	var beam := PackedVector2Array([C])
	for i in range(-8,9):
		beam.append(C+Vector2.UP.rotated(i*.078)*R)
	draw_colored_polygon(beam,Color("#77eaff1b"))
	var wave := clampf(elapsed*6.4,0.,8.)
	var origin := _local(_state.echo_origin)
	var fade := 1.-smoothstep(1.25,2.6,elapsed)
	for o: Vector4 in _bounds:
		var center := Vector2(o.x,o.y)
		var half_extent := Vector2(o.z,o.w)
		var diff: Vector2 = _state.echo_origin - center
		var range_m := diff.distance_to(diff.clamp(-half_extent,half_extent))
		if wave < range_m or fade <= 0.:
			continue
		var strength := fade
		var col := Color("#827cce").lerp(AQUA,strength)
		col.a = strength
		var prev := _local(center-half_extent)
		for p in [Vector2(1,-1),Vector2.ONE,Vector2(-1,1),Vector2(-1,-1)]:
			var point := _local(center + half_extent*p)
			_edge(prev,point,col)
			prev = point
	if elapsed > 0. and fade > 0.:
		var start := origin+Vector2.RIGHT*wave*UNIT
		for i in range(1,57):
			var end := origin + Vector2.RIGHT.rotated(i*TAU/56.)*wave*UNIT
			_edge(start,end,Color(AQUA,.5*fade))
			start = end
		for staff: Vector2 in _state.echoes:
			var pt := _local(staff)
			if pt.length() < R and pt.distance_to(origin) <= wave*UNIT:
				draw_circle(C+pt,11.,Color("ff607744"),true,-1.,true)
				draw_circle(C+pt,6.,Color("#ff4b63"),true,-1.,true)
				draw_circle(C+pt,6.,UI.PAPER,false,1.5,true)
	if _state.shelf.has_guide and (_state.paid or not _state.near_checkout):
		var target: Vector2 = (_state.bearing * UNIT).limit_length(R-9.)
		var color := UI.MINT if _state.paid else UI.YELLOW
		var goal := VisualAssets.get_texture("res://assets/icons/mission_exit.svg" if _state.paid else "res://assets/icons/mission_checkout.svg")
		draw_circle(C+target,15.,UI.INK,true,-1.,true)
		draw_circle(C+target,13.,color,true,-1.,true)
		draw_texture_rect(goal,Rect2(C+target-Vector2(13,13),Vector2(26,26)),false)
	elif not _state.shelf.has_guide:
		if NetworkManager.bot_test and _state.bearing.length() > .15:
			# Teammate directions only. The player must still read the plate.
			var route: Vector2 = (_state.bearing * UNIT).limit_length(R-9.)
			if route.length() > 15.:
				draw_dashed_line(C+route.normalized()*13.,C+route,AQUA,2.,4.,true,true)
			draw_circle(C+route,7.,UI.INK,true,-1.,true)
			draw_circle(C+route,5.,AQUA,false,2.5,true)
		for bay in (2 if _state.training else Plan.NUM_BAYS):
			var loc := Plan.plate_center(bay)
			var pt := _local(Vector2(loc.x,loc.z))
			if pt.length() < R-5. and pt.distance_to(origin) <= wave*UNIT:
				draw_circle(C+pt,5.,Color(AQUA,fade),false,2.,true)
		for note in _state.shelf.notes:
			var point: Vector2 = (note.dir*UNIT).limit_length(R-6.)
			if point.length()>12.:
				draw_circle(C+point,7.,UI.INK,true,-1.,true)
				draw_circle(C+point,4.5,UI.COLORS[note.who],false,3.,true)
	var arrow := PackedVector2Array([C+Vector2(0,-12),C+Vector2(9,9),C+Vector2(0,5),C+Vector2(-9,9)])
	draw_colored_polygon(arrow,UI.PAPER)
	arrow.append(arrow[0])
	draw_polyline(arrow,UI.INK,2.2,true)
