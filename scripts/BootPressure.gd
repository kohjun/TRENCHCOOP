extends Control

## An interior view of the soles. Only movement, impacts, footing and the
## checkout belt affect this overlay.
const UI = preload("res://scripts/Sticker.gd")
const CYAN := Color("5be9ff")
const FOAM := Color("b8fff6")
var _rig
var _round := -1
var _field := false
var _quiet := false
var _plate := false
var _planted := false
var _belt_steady := false
var _age := 9.
var _movement := Vector2.ZERO
var _previous := Vector3.ZERO
var _time := 0.
var _wave := 0.
var _landed := [1.,1.]
var _hit := 1.
var _side := Vector2.ZERO
var _sprint := false
var _prev_yaw := 0.
var _yaw_vel := 0.


func setup(rig) -> void:
	name = "BootPressure"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rig = rig
	_rig.footstep_vibration.connect(_step)
	_rig.bump_vibration.connect(_bump)
	hide()


func _reset() -> void:
	_plate = false
	_planted = false
	_belt_steady = false
	_age = 9.
	_movement = Vector2.ZERO
	_previous = _rig.global_position
	_prev_yaw = _rig.rotation.y
	_yaw_vel = 0.
	_landed.fill(1.)
	_hit = 1.
	_sprint = false
	_round = _rig.round_id


func _can_see() -> bool:
	return _rig.active and _rig.active_role_view == 2 and NetworkManager.local_role == 2


func read_sole(s: Dictionary) -> void:
	if s.role != 2 or not _can_see():
		return
	if _round != _rig.round_id:
		_reset()
	_plate = s.shelf.bay >= 0
	_planted = _plate and s.shelf.sampled
	var steady: bool = s.item_on_belt and s.tuned and not s.solved and not s.paid
	if steady and not _belt_steady:
		_age = 0.
	_belt_steady = steady


func _step(_at: Vector3, loud: bool, _yaw: float, side: float) -> void:
	if _can_see():
		_landed[int(side>0.)] = 0.
		_sprint = loud or _movement.length() > 4.65


func _bump(at: Vector3) -> void:
	if not _can_see():
		return
	var v: Vector3 = _rig.to_local(at)
	_side = Vector2(v.x,v.z).normalized()
	_hit = 0.


func _process(dt: float) -> void:
	if not _can_see():
		if visible:
			hide()
			_reset()
		return
	if _round != _rig.round_id:
		_reset()
	show()
	_quiet = _rig.reduce_motion
	_field = _rig.get_parent().mission.active
	_time += dt
	_wave += dt*(1.8+clampf(_movement.length()/5.5,0.,1.)*7.)
	var dyaw := wrapf(_rig.rotation.y - _prev_yaw, -PI, PI)
	_prev_yaw = _rig.rotation.y
	var inst_yaw := dyaw / maxf(dt, 0.001)
	_yaw_vel = lerpf(_yaw_vel, clampf(inst_yaw, -8., 8.), 1. - exp(-dt * 14.))
	if _belt_steady:
		_age += dt
	_hit += dt
	for i in 2:
		_landed[i] += dt
	queue_redraw()


func _physics_process(dt: float) -> void:
	if not _can_see() or _round != _rig.round_id:
		return
	# Use actual displacement, including slides, remote strides and impulses.
	# Read it on motor ticks so a fast screen cannot dilute a sprint.
	var d: Vector3 = _rig.global_basis.transposed()*(_rig.global_position-_previous)
	_previous = _rig.global_position
	var speed := Vector2(d.x,d.z)/maxf(dt,.0001)
	if d.length_squared() > 1.:
		speed = Vector2.ZERO
	_movement = _movement.lerp(speed.limit_length(7.),1.-exp(-dt*14.))


func _toe(i: int) -> Vector2:
	# Project the shoe's own front pivot using the canvas height. Screen
	# pixels and canvas units differ under window stretch.
	var shoe: Node3D = _rig._left_foot if i==0 else _rig._right_foot
	var cam: Camera3D = _rig.cam_legs
	var local := cam.to_local(shoe.to_global(Vector3(0,.18,-.23)))
	var scale_px := size.y/(-2.*local.z*tan(deg_to_rad(cam.fov)*.5))
	return size*.5+Vector2(local.x,-local.y)*scale_px


func _draw() -> void:
	if not _can_see() or size.y < 1.:
		return
	var k := minf(size.x/1366.,size.y/768.)
	var center := Vector2(size.x*.5,size.y*.618)
	var load := clampf(_movement.length()/5.5,0.,1.)
	var color := UI.MINT if _plate and not _field else CYAN
	if _sprint and load>.79:
		color = UI.YELLOW
	_heading_ring(center,k,color)
	_stage_boot_fx(k,load)
	for i in 2:
		_sole(i,k,load,color)
	if not _field:
		draw_set_transform(center,0.,Vector2.ONE*k)
		if _belt_steady:
			_checkout()
		elif not _plate or load >= .08:
			_drift(load,color)
		draw_set_transform(Vector2.ZERO)
	if _hit < .36:
		var weight := 1.-smoothstep(.08,.36,_hit)
		var n := _side if not _side.is_zero_approx() else Vector2.UP
		var pos := size*.5+Vector2(n.x*size.x*.29,n.y*size.y*.28)
		draw_set_transform(pos,n.angle()+PI*.5,Vector2.ONE*k)
		_burst(UI.CORAL,weight,0. if _quiet else _hit*80.)
		draw_set_transform(Vector2.ZERO)


func _stage_boot_fx(k: float, load: float) -> void:
	# Purely decorative interior boot-level atmosphere per stage — zero navigation info.
	var game = _rig.get_parent()
	if game == null:
		return
	var stage: int = int(game.run_stage)
	var motion := 0.0 if _quiet else 1.0
	for i in 2:
		var toe := _toe(i)
		var step_age: float = _landed[i]
		var step_pop := clampf(1.0 - step_age / 0.55, 0.0, 1.0)
		if stage == 2:
			# Frost Depot: delicate drifting icy crystals & cold frost puff on heel strike
			for f in 5:
				var ph := fposmod(_time * (0.45 + 0.12 * f) * motion + i * 1.9 + f * 0.73, 1.0)
				var ang := float(f) * 1.28 + float(i) * 2.1 + sin(_time + f) * 0.25 * motion
				var rad := (42.0 + ph * 86.0) * k
				var pt := toe + Vector2(cos(ang) * rad, sin(ang) * rad * 0.52 - ph * 34.0 * k)
				var alpha := sin(ph * PI) * (0.28 + 0.36 * load)
				var r := (4.5 + (f % 2) * 2.5) * k
				draw_line(pt - Vector2(r, 0), pt + Vector2(r, 0), Color("b8f4ff", alpha), 2.0 * k, true)
				draw_line(pt - Vector2(0, r), pt + Vector2(0, r), Color("b8f4ff", alpha), 2.0 * k, true)
			if step_pop > 0.02 and not _quiet:
				draw_arc(toe, (58.0 + (1.0 - step_pop) * 44.0) * k, PI, TAU, 24, Color("c4f6ff", step_pop * 0.45), 3.0 * k, true)
		elif stage == 3:
			# Orbit Dock: electric magnetic-boot sole pulses & crackling gold-cyan sparks
			var pulse_a := 0.22 + 0.18 * sin(_time * 4.5 + i * PI) * motion + 0.38 * step_pop
			draw_set_transform(toe, 0.0, Vector2(k, k * 0.56))
			draw_arc(Vector2.ZERO, 92.0 + step_pop * 12.0, 0.0, TAU, 6, Color("56fbfd", pulse_a), 2.5, true)
			if step_pop > 0.05 and not _quiet:
				for sp in 4:
					var a := float(sp) * PI * 0.5 + 0.4 + float(i) * 0.7
					var d0 := Vector2.from_angle(a) * (76.0 + (1.0 - step_pop) * 32.0)
					var d1 := Vector2.from_angle(a) * (94.0 + (1.0 - step_pop) * 44.0)
					draw_line(d0, d1, Color(UI.YELLOW, step_pop * 0.85), 3.2, true)
			draw_set_transform(Vector2.ZERO)
		elif stage == 4:
			# Lunar Laundry: buoyant iridescent pastel soap bubbles drifting up from footsteps
			for b in 6:
				var ph := fposmod(_time * (0.36 + 0.09 * b) * motion + i * 0.5 + b * 0.41, 1.0)
				var bx := sin(ph * TAU + b * 1.7 + i * 2.0) * 54.0 * k
				var by := -ph * (115.0 + load * 45.0) * k
				var pt := toe + Vector2(bx, by)
				var rad := (5.0 + float(b % 3) * 3.5 + step_pop * 2.5) * k
				var col := Color("8ff7ff") if b % 2 == 0 else Color("ffa6d6")
				var a := sin(ph * PI) * (0.45 + 0.25 * load)
				draw_circle(pt, rad, Color(col, a * 0.22), true, -1.0, true)
				draw_arc(pt, rad, 0.0, TAU, 18, Color(col, a), 1.8 * k, true)
				draw_circle(pt + Vector2(-rad * 0.34, -rad * 0.34), rad * 0.22, Color(UI.PAPER, a * 0.9), true, -1.0, true)
		elif step_pop > 0.05 and not _quiet:
			# Stage 1 Earth Mart: subtle warm sole dust puffs on footsteps
			for d in 3:
				var a := -PI * (0.25 + 0.25 * float(d)) + float(i) * 0.2
				var pt := toe + Vector2(cos(a), sin(a) * 0.5) * (66.0 + (1.0 - step_pop) * 34.0) * k
				draw_circle(pt, (4.0 + (1.0 - step_pop) * 4.5) * k, Color(UI.PAPER, step_pop * 0.24), true, -1.0, true)


func _heading_ring(center: Vector2,k: float,tone: Color) -> void:
	# Pure body-orientation ticks give instant 1:1 optical flow while turning blind,
	# without revealing any shelf, landmark or waypoint.
	var turn_glow := clampf(absf(_yaw_vel) * .24, 0., .45)
	draw_set_transform(center,0.,Vector2(k,k*.54))
	var r := 248.
	draw_arc(Vector2.ZERO,r,0.,TAU,64,Color(tone,.07 + turn_glow*.14),2.,true)
	var yaw: float = _rig.rotation.y
	for i in 24:
		var ang := TAU*float(i)/24. + yaw - PI*.5
		var major := (i % 6) == 0
		var mid := (i % 3) == 0
		var len_px := 18. if major else (11. if mid else 6.)
		var alpha := (.34 if major else (.20 if mid else .11)) + turn_glow * (.35 if major else .20)
		var dir := Vector2.from_angle(ang)
		draw_line(dir*(r-len_px),dir*r,Color(tone,alpha),3. if major else 2.,true)
	# Fixed forward nose pip at top of the ring
	draw_colored_polygon(PackedVector2Array([Vector2(0,-r-11.),Vector2(-6.,-r-2.),Vector2(6.,-r-2.)]),Color(FOAM,.55+turn_glow*.35))
	if turn_glow > .08 and not _quiet:
		var side_sign := -1. if _yaw_vel > 0. else 1.
		var arc_mid := -PI*.5 + side_sign * .52
		draw_arc(Vector2.ZERO,r+14.,arc_mid-.28,arc_mid+.28,18,Color(UI.YELLOW,turn_glow*.9),4.,true)
	draw_set_transform(Vector2.ZERO)


func _sole(i: int,k: float,load: float,color: Color) -> void:
	var p := _toe(i)
	var phase: float = _landed[i]
	var stamp: bool = _rig._stomp_side==(1. if i==1 else -1.) and _rig._stomp_time<.66
	if stamp:
		phase = maxf(0.,_rig._stomp_time-.16)
	var touch := 1.-smoothstep(.01,.43 if stamp else .22,phase)
	var pressure := maxf(touch,float(_rig._impact_weight))
	var tone := color.lerp(UI.CORAL,clampf(_rig._impact_weight,0.,1.))
	# Elliptical contact shadows hug the projected toes. Leave a notch for
	# the sneakers; only the front edge and their outer flanks are painted.
	draw_set_transform(p,0.,Vector2(k,k*.60))
	var r := 112. if _quiet else 112.+load*7.+pressure*9.
	draw_arc(Vector2.ZERO,r,3.1,6.32,42,Color(tone,.08+.13*pressure),24.,true)
	draw_arc(Vector2.ZERO,r,3.17,6.25,42,Color(tone,.4+.5*pressure),4.,true)
	draw_arc(Vector2.ZERO,r+11.,3.65,5.78,32,Color(tone,.2+.5*pressure),3.,true)
	if _planted and not _field and load < .08:
		draw_arc(Vector2.ZERO,112.,3.65,5.78,32,Color(FOAM,.85),5.,true)
	if pressure>.01 and not _quiet:
		draw_arc(Vector2.ZERO,r+20.+26.*(1.-pressure),3.24,6.18,34,Color(FOAM,pressure*.75),4.,true)
	if stamp and _rig._stomp_time>=.16 and not _quiet:
		_burst(tone,touch,40.*(1.-touch))
	draw_set_transform(Vector2.ZERO)


func _burst(tone: Color,alpha: float,dist: float) -> void:
	for i in range(-3,4):
		var n := Vector2.UP.rotated(i*.33)
		var p := n*(92.+dist)
		draw_line(p,p+n*(23. if i%2 else 44.),Color(tone,alpha),8.,true)
		draw_circle(p+n*58.,4.,Color(UI.PAPER,alpha),true,-1.,true)


func _drift(load: float,tone: Color) -> void:
	# A tactile velocity trace, not a waypoint. No graphic points towards
	# a shelf or gives away a safe route. It settles to a low hum at rest.
	var path := PackedVector2Array()
	var travel := 0. if _quiet else _wave
	for i in range(-42,43):
		var u := i/42.
		var envelope := (1.-u*u)*(1.-u*u)
		var v := sin(u*19.+travel)*sin(u*9.-travel*.35)
		path.append(Vector2(u*164.,(7.+34.*load)*envelope*v))
	draw_polyline(path,Color(tone,.09),12.,true)
	draw_polyline(path,Color(tone,.36+.4*load),3.,true)
	if load<.08:
		return
	var n := _movement.normalized()
	draw_set_transform(Vector2(size.x*.5,size.y*.618),n.angle()+PI*.5,Vector2.ONE*minf(size.x/1366.,size.y/768.))
	for i in 3:
		var u := float(i) if _quiet else fposmod(i+_time*3.,3.)
		var c := Vector2(0.,-46.-u*25.)
		var alpha := load*(.78 if _quiet else sin(u*PI/3.))
		var points := PackedVector2Array([c+Vector2(-24,8),c+Vector2(0,-6),c+Vector2(24,8)])
		draw_polyline(points,Color(tone,alpha),7.,true)


func _checkout() -> void:
	# The roller hum settles between two planted boots. A later sonar
	# pulse must not look like the belt has started moving again.
	var motion := 0. if _quiet else 1.-smoothstep(.04,.54,_age)
	var path := PackedVector2Array()
	for i in range(-36,37):
		var u := i/36.
		path.append(Vector2(u*124.,motion*20.*(1.-u*u)*sin(u*20.-_wave*2.)))
	draw_polyline(path,Color(CYAN,.15),13.,true)
	draw_polyline(path,CYAN,3.,true)
	for side in [-1,1]:
		var pos := Vector2(side*124.,0.)
		draw_circle(pos,16.,Color("304165"),true,-1.,true)
		draw_circle(pos,10.,UI.SKY,false,4.,true)
		draw_circle(pos,3.,FOAM,true,-1.,true)
