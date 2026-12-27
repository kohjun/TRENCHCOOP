extends RefCounted

## Local, camera-independent secondary motion. A pair of coupled oscillators
## keeps the top passenger moving after the carrier has stopped.
var hips := Vector2.ZERO
var top := Vector2.ZERO
var _hip_rate := Vector2.ZERO
var _top_rate := Vector2.ZERO
var _last_stride := Vector2.ZERO
var kind := ""
var age := 0.
var hop := 0.
var squash := 0.
var reach := 0.
var blink := 0.
var scissor := 0.


func start(event: String) -> void:
	kind = event
	age = 0.
	match event:
		"sneeze": _top_rate.y -= 9.
		"splat": _top_rate += Vector2(7.,-11.)
		"slip": _hip_rate += Vector2(-11.,-5.)
		"float": _hip_rate.y -= 6.
		"bump": _top_rate.y += 10.
		"tumble":
			_top_rate += Vector2(11.,-13.)
			_hip_rate += Vector2(-12.,9.)
		"reject":
			_top_rate += Vector2(-8.,12.)
			_hip_rate += Vector2(6.,-6.)
		"caught": _top_rate.x += 7.
		"win": _hip_rate.x += 6.
		"loss": _top_rate.y += 8.
		"brace":
			_hip_rate *= .25
			_top_rate *= .25
	_hip_rate = _hip_rate.limit_length(14.)
	_top_rate = _top_rate.limit_length(15.)


func advance(delta: float, lean: Vector2, stride: Vector2, turn: float) -> void:
	if delta <= 0.:
		return
	# The derivative is an impulse. Network snapshots can bunch up. Cap their
	# effect before following them with a damped spring at 120 Hz.
	var kick := (_last_stride-stride).limit_length(2.6)
	_last_stride = stride
	_hip_rate += kick*.65
	var goal := lean.limit_length(1.) + Vector2(turn*stride.y*.022,0.)
	var t := minf(delta,.08)
	var steps := ceili(t*120.)
	var dt := t/steps
	for i in steps:
		_hip_rate += ((goal-hips)*186. - _hip_rate*14.)*dt
		hips = (hips+_hip_rate*dt).limit_length(1.)
		_top_rate += ((hips-top)*135. - _top_rate*9.)*dt
		top = (top+_top_rate*dt).limit_length(1.)
	if kind.is_empty():
		return
	var previous := age
	age += delta
	var fade := 1. - smoothstep(.4,1.,age)
	var pulse := sin(clampf(age/.36,0.,1.)*PI)
	hop = 0.
	squash = 0.
	blink = 0.
	reach = 0.
	scissor = 0.
	match kind:
		"bow":
			squash = smoothstep(.0,.24,age)*(1.-smoothstep(.38,.89,age))
			blink = squash*squash*.86
			reach = -.63*squash
		"sneeze":
			# Wind up, snap forwards and send the hat sailing after the head.
			if previous < .15 and age >= .15:
				_top_rate.y = 17.
				_hip_rate.y = 8.
			blink = smoothstep(.05,.14,age)*(1.-smoothstep(.23,.34,age))
			squash = blink
			hop = maxf(0.,sin((age-.16)*10.))*fade
			reach = blink
		"splat","bump":
			squash = pulse
			reach = pulse
			blink = pulse*pulse
			hop = maxf(0.,sin(age*13.))*fade*.45
		"tumble":
			squash = pulse * 1.15
			reach = sin(age*17.) * fade
			scissor = sin(age*24.) * fade
			blink = pulse
			hop = maxf(0.,sin(age*16.)) * fade * .68
		"reject":
			var jolt := sin(clampf(age/.42,0.,1.)*TAU) * fade
			squash = .72 * pulse
			reach = -.75 * pulse
			blink = maxf(0.,sin(age*22.)) * fade
			hop = maxf(0.,jolt) * .58
		"slip":
			scissor = sin(age*19.)*fade
			reach = -.8*absf(scissor)
			squash = .48*pulse
		"float":
			hop = sin(age*PI)*fade
			scissor = sin(age*6.)*fade*.65
			reach = -.95*hop
		"caught","brace":
			reach = pulse
			squash = .5*pulse
			blink = pulse*pulse*.55
			hop = .25*pulse if kind == "caught" else 0.
		"win":
			hop = absf(sin(age*PI*2.))*fade
			reach = -hop
			scissor = hop*sin(age*PI*2.)
		"loss":
			squash = smoothstep(0.,.23,age)*fade
			reach = -squash*.34
			blink = squash*.8
	if age >= 1.:
		kind = ""
