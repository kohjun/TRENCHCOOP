extends RefCounted

## Local hand mechanics. There is no passive scan. The held proxy is the same
## for all packs, and a response starts only after a deliberate gesture.
signal gesture(action: String, strength: float, pitch: float)

const MaterialData = preload("res://scripts/ParcelMaterial.gd")
const HOLD_TIME := .09
const DRAG_SLOP := 5.
const BREAKAWAY := .27
var dragging := false
var pressing := false
var turn := 0.
var lift := 0.
# The palms first try to lift the load, then the wrists yield under it.
var strain := 0.
var _load_time := 0.
# Only actual contact drives the glove finish and wrist reflex.
var contact_heat := 0.
var wrist_beat := 0.
var slide := 0.
var squeeze := 0.
var pulse := 0.
var _smooth := false
var _heavy := false
var _cold := false
var _stroke := Vector2.ZERO
var _offset := 0.
var _roll := 0.
var _stick := 0.
var _vertical_speed := 0.
var _pressure_time := 0.
# Local displacement of the neutral proxy. The renderer only sees these
# responses, never the item id, package mesh, properties or order.
var squash := 0.
var sweep := 0.
var friction := 0.
var trail := 0.
var sway := Vector2.ZERO
var flutter := 0.
var _skin := {}
var _force := 0.
var _compression_speed := 0.
var _fluid_speed := Vector2.ZERO
var _direction := Vector2.ZERO
var _travel := 0.
var _stroke_age := 0.
var _reversal := Vector2.ZERO
var _shake_lock := 0.
var _brush_lock := 0.
var _motor := -1
var _refresh := 0.


func equip(spec: Dictionary) -> void:
	reset()
	_skin = MaterialData.for_sku(spec.sku) if spec.get("echo_id",-1) >= 0 else {}
	_smooth = spec.get("texture_key") == "smooth"
	_heavy = spec.get("weight_key") == "heavy"
	_cold = spec.get("temp_key") == "cold"


func reset() -> void:
	dragging = false
	pressing = false
	turn = 0.
	lift = 0.
	strain = 0.
	_load_time = 0.
	contact_heat = 0.
	wrist_beat = 0.
	slide = 0.
	squeeze = 0.
	_stroke = Vector2.ZERO
	_offset = 0.
	_roll = 0.
	_stick = 0.
	_vertical_speed = 0.
	_pressure_time = 0.
	squash = 0.
	sweep = 0.
	friction = 0.
	trail = 0.
	sway = Vector2.ZERO
	flutter = 0.
	_force = 0.
	_compression_speed = 0.
	_fluid_speed = Vector2.ZERO
	_direction = Vector2.ZERO
	_reversal = Vector2.ZERO
	_travel = 0.
	_stroke_age = 0.
	_shake_lock = 0.
	_brush_lock = 0.
	_silence()


func button(index: int, down: bool) -> void:
	if index == MOUSE_BUTTON_LEFT:
		dragging = down
		_stroke = Vector2.ZERO
		_direction = Vector2.ZERO
		_reversal = Vector2.ZERO
		_travel = 0.
		if down or _offset <= .016:
			_offset = 0.
			_load_time = 0.
		if not down:
			_stick = 0.
	elif index == MOUSE_BUTTON_RIGHT:
		if pressing and not down and not _skin.is_empty():
			if _pressure_time < HOLD_TIME:
				# A quick tap carries no thermal clue.
				flutter = .40
				gesture.emit("tap",.62,1.)
			else:
				gesture.emit("release",.35+.6*_force,1.)
		pressing = down
		_force = .78 if down else 0.
		_pressure_time = 0.
	elif down and not _skin.is_empty() and index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var spin := 1. if index == MOUSE_BUTTON_WHEEL_UP else -1.
		_roll = spin * (6.5-3.*_skin.inertia)
		slide = spin*.52
		_sound("turn",.53,1.+spin*.045)
	if not down:
		_silence()


func move(relative: Vector2) -> void:
	if not relative.is_finite():
		return
	if pressing and not _skin.is_empty():
		_force = clampf(_force-relative.y*.004,.18,1.)
		return
	if not dragging or pressing:
		return
	_stroke += relative
	# Ignore clicks and stop small diagonal hand jitter giving a second clue.
	if maxf(absf(_stroke.x),absf(_stroke.y)) < DRAG_SLOP:
		return
	if not _skin.is_empty():
		_test_motion(_stroke.limit_length(200.))
	if absf(_stroke.x) > absf(_stroke.y):
		var travel := clampf(_stroke.x,-220.,220.)*.014
		var grip := 1.
		if not _skin.is_empty():
			grip = 1.-.28*_skin.adhesion-.11*_skin.grit
			sweep = clampf(sweep+travel*.42,-1.,1.)
			friction = minf(1.,friction+absf(travel)*(.18+_skin.grit))
			trail = clampf(trail+travel*_skin.adhesion*1.9,-1.,1.)
			_sound("rub",clampf(absf(travel)*1.2,.26,1.),.93+.09*signf(travel))
			travel *= grip
		if _smooth:
			# Share the stroke between instant travel and a little free spin.
			turn += travel*.55
			_roll = clampf(_roll+travel*2.7,-10.,10.)
			slide = clampf(slide+travel,-1.,1.)
			_rumble(.16,.0,.06)
		else:
			# Static friction builds in the wrist before the grip slips.
			_stick += travel
			var steps := int(_stick/BREAKAWAY)
			if steps:
				turn += BREAKAWAY*steps*.58
				_stick -= BREAKAWAY*steps
				_rumble(.52,.33,.06)
			slide = clampf(_stick/BREAKAWAY,-1.,1.)
	else:
		_offset = clampf(_offset-_stroke.y*.0026,-.105,.245)
		if not _skin.is_empty():
			_sound("lift",clampf(absf(_stroke.y)*.026,.26,1.),1. if _stroke.y<0. else .91)
		if _offset > .018:
			_rumble(.04,.72 if _heavy else .13,.085)
	_stroke = Vector2.ZERO


func _sound(action: String, strength: float, pitch: float) -> void:
	if _shake_lock > 0. or _brush_lock > 0.:
		return
	_brush_lock = .12
	gesture.emit(action,strength,pitch)


# A single fast sweep is still a rub. Require a substantial return stroke
# within a short window, independent of how many motion events the OS sends.
func _test_motion(step: Vector2) -> void:
	if _direction == Vector2.ZERO or _stroke_age > .28:
		_direction = step.normalized()
		_travel = 0.
		_reversal = Vector2.ZERO
		_stroke_age = 0.
	var forward := _direction.dot(step)
	if forward > 0.:
		_travel += forward
		_reversal = Vector2.ZERO
	elif forward < -step.length()*.6 and _travel >= 34.:
		_reversal += step
		if _reversal.length() < 30.:
			return
		var strength := clampf((_travel+_reversal.length())/160.,.52,1.)
		_direction = _reversal.normalized()
		_travel = _reversal.length()
		_reversal = Vector2.ZERO
		_stroke_age = 0.
		flutter = strength
		_fluid_speed = -Vector2(_direction.x,-_direction.y)*strength*(21.-10.*_skin.fill)
		if _shake_lock <= 0.:
			_shake_lock = .54
			gesture.emit("shake",strength,1.)
	else:
		_direction = step.normalized()
		_reversal = Vector2.ZERO
		_travel = step.length()
		_stroke_age = 0.


func _step_parcel(dt: float, quiet: bool) -> void:
	_stroke_age += dt
	_brush_lock = maxf(0.,_brush_lock-dt)
	_shake_lock = maxf(0.,_shake_lock-dt)
	flutter *= exp(-dt*(6. if quiet else 3.8))
	friction *= exp(-dt*7.)
	trail *= exp(-dt*(15.-12.*_skin.adhesion))
	if not dragging:
		sweep *= exp(-dt*10.)
	var indent := 0.
	if pressing and _pressure_time+dt >= HOLD_TIME:
		if _pressure_time < HOLD_TIME:
			gesture.emit("press",_force,1.)
		indent = _force*(1.-.95*_skin.hardness)
	var spring := 14.+12.*float(_skin.rebound)
	var damping := 2.*spring*(1.15-.86*float(_skin.rebound))
	# Short substeps keep spring recovery and the lag of the contents stable
	# at low frame rates. Reduced motion damps bounce but retains the dent.
	var seconds := minf(dt,.10)
	while seconds > 0.:
		var h := minf(.008,seconds)
		_compression_speed += h*((indent-squash)*spring*spring-_compression_speed*(2.*spring if quiet else damping))
		squash = clampf(squash+h*_compression_speed,-.18,1.)
		_fluid_speed -= h*(sway*(149.-55.*_skin.inertia)+_fluid_speed*(4.+16.*_skin.viscosity))
		sway = (sway+h*_fluid_speed).limit_length(.48 if quiet else 1.)
		seconds -= h


func _weigh(dt: float) -> void:
	# Keep even the fullest light pack well above the lightest heavy one.
	# Build resistance after the initial tug, not when the mouse goes down.
	# Finish a short upward flick even if press, motion and release all
	# arrived in one frame. A new gesture cancels this follow-through.
	if not dragging and _load_time >= .42:
		_offset = 0.
	_load_time = _load_time+dt if _offset > .016 else 0.
	var pull := smoothstep(.016,.154,_offset) if _heavy else 0.
	var resistance := pull*smoothstep(.12,.39,_load_time)
	if dragging and pull > 0. and _load_time >= .26 and _load_time-dt < .26:
		_rumble(.10,.94*pull,.135)
	strain = lerpf(strain,resistance,1.-exp(-dt*18.))
	if strain < .0001:
		strain = 0.

	# Quick lift and a floating descent for light packs. Heavy ones settle
	# into the palms promptly. Letting go of the button never drops a pack.
	var target := _offset*(.31 if _heavy else 1.)
	var rate := 17. if _heavy else (29. if _offset != 0. else 7.8)
	if not _skin.is_empty():
		target *= 1.06-.22*_skin.inertia
		rate *= 1.14-.31*_skin.inertia
	var velocity := _vertical_speed + rate*(lift-target)
	var damp := exp(-rate*dt)
	lift = target+(lift-target+velocity*dt)*damp
	_vertical_speed = (_vertical_speed-rate*velocity*dt)*damp


func update(dt: float, quiet: bool) -> void:
	_refresh = maxf(0.,_refresh-dt)
	if _refresh == 0.:
		pulse = 0.
	var decay := exp(-6.*dt)
	turn += _roll*(1.-decay)/6.
	_roll *= decay
	slide *= exp(-7.*dt)
	_weigh(dt)
	if not _skin.is_empty():
		_step_parcel(dt,quiet)
	wrist_beat = 0.
	if not pressing or _pressure_time+dt < HOLD_TIME:
		contact_heat = move_toward(contact_heat,0.,dt*3.4)
	if not pressing:
		squeeze *= exp(-16.*dt)
		return
	_pressure_time += dt
	squeeze = .45*smoothstep(0.,HOLD_TIME,_pressure_time)
	if _pressure_time < HOLD_TIME:
		return
	# Temperature is felt only through the glove after sustained contact.
	var dwell := _pressure_time-HOLD_TIME
	var spread := smoothstep(0.,.22,dwell)
	contact_heat = (-1. if _cold else 1.) * maxf(spread,absf(contact_heat))
	var phase := dwell*TAU*(5.0 if _cold else 1.05)
	var wave := sin(phase) if _cold else .5-.5*cos(phase)
	if not quiet:
		wrist_beat = wave*spread
	var response := maxf(0.,wave)
	squeeze += response*(.24 if quiet else .55)
	if response > .08:
		if _cold:
			_rumble(.9,.05,.052)
		else:
			_rumble(.0,.55*response,.066)


func _rumble(weak: float, strong: float, seconds: float) -> void:
	if _refresh > 0.:
		return
	pulse = maxf(weak,strong)
	_refresh = seconds
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		_motor = pads[0]
		Input.start_joy_vibration(_motor,weak,strong,seconds)


func _silence() -> void:
	pulse = 0.
	_refresh = 0.
	if _motor >= 0:
		if _motor in Input.get_connected_joypads():
			Input.stop_joy_vibration(_motor)
		_motor = -1
