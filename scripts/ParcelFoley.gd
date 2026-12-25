extends Node

## Private, close-miked sounds of the parcel inside the coat. The listener
## receives a gesture and a shelf ID. All PCM is made locally and reused.
signal triggered(action: String, started: bool)

const Materials = preload("res://scripts/ParcelMaterial.gd")
const RATE := 24000
const RESONANCES := 6
const DELAY_MS := {"rub":87,"lift":106,"press":104,"release":98,"shake":462,"tap":79,"turn":83,"reference":490}
const LEVEL := {"rub":.68,"lift":.68,"press":.77,"release":.62,"shake":1.,"tap":.9,"turn":.58,"reference":1.}
# Fundamental frequency, ringing time, second inharmonic partial.
const SHELL := {
	"foil":[1260.,.049,1.6],"paper":[335.,.067,1.55],"plastic":[522.,.091,1.86],
	"metal":[865.,.234,2.56],"glass":[1120.,.294,2.28],"film":[695.,.04,1.6]
}

var _players: Array[AudioStreamPlayer] = []
var _after_reference := Callable()
var _next := {}
var _cache := {}
var _resonances := {}
var _random := RandomNumberGenerator.new()
var _noise := RandomNumberGenerator.new()
var _mix := PackedFloat32Array()


func _ready() -> void:
	_random.randomize()
	# Three independent decaying tails, never cut one mid-wave for a new hit.
	for i in 3:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	set_process(false)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_PAUSED,NOTIFICATION_EXIT_TREE]:
		stop_all()


func _audible() -> bool:
	return NetworkManager.local_role == NetworkManager.Role.LEGS and is_inside_tree() and can_process() and \
		not SoundFX.muted and SoundFX.master_gain > 0. and SoundFX.fx_gain > 0. and \
		(DisplayServer.get_name() == "headless" or get_window().has_focus())


func _process(_dt: float) -> void:
	if not _audible():
		stop_all()
		return
	if _after_reference.is_valid() and not _players[0].playing:
		var pending := _after_reference
		_after_reference = Callable()
		pending.call()
	var active := false
	for player in _players:
		if player.playing:
			player.volume_linear = float(player.get_meta("gain"))*SoundFX.fx_gain
			active = true
	set_process(active or _after_reference.is_valid())


func stop_all() -> void:
	_after_reference = Callable()
	for player in _players:
		player.stop()
	_next.clear()
	set_process(false)


func play(sku: int, action: String, strength: float, pitch_shift: float = 1., echo_id: int = 0) -> void:
	if sku < 0 or sku >= 72 or action == "reference" or not DELAY_MS.has(action):
		return
	if not is_finite(strength) or strength <= 0. or not is_finite(pitch_shift):
		return
	if action == "shake" and (echo_id < 0 or echo_id >= RESONANCES):
		return
	var force := clampf(strength,0.,1.)
	var pitch := 1.
	if action != "shake":
		pitch = clampf(pitch_shift,.86,1.14)*lerpf(.93,1.04,force)*_random.randf_range(.97,1.03)
	elif _audible() and _players[0].playing and _players[0].get_meta("reference",false):
		# Keep only the first shake during a comparison. Re-enter play() when
		# the sample ends, so the normal gain and cooldown start at playback.
		if not _after_reference.is_valid() and Time.get_ticks_msec() >= int(_next.get(action,0)):
			_after_reference = play.bind(sku,action,force,pitch_shift,echo_id)
			return
	triggered.emit(action,_emit_clip(sku,action,sqrt(force),pitch,echo_id if action == "shake" else 0))


func play_reference(echo_id: int) -> void:
	if echo_id >= 0 and echo_id < RESONANCES:
		triggered.emit("reference",_emit_clip(echo_id,"reference",1.,1.,0))


func _emit_clip(id: int, action: String, gain: float, pitch: float, echo_id: int) -> bool:
	var now := Time.get_ticks_msec()
	if not _audible() or _after_reference.is_valid() or now < int(_next.get(action,0)):
		return false
	# Reserve the first voice so handling noises cannot obscure the clue.
	var listening := action in ["shake","reference"]
	if not listening and _players[0].playing:
		return false
	for slot in _players.size():
		var player := _players[slot]
		if (slot == 0) != listening or player.playing:
			continue
		_next[action] = now + DELAY_MS[action]
		player.stream = _clip(id,action,echo_id)
		player.pitch_scale = pitch
		var volume := gain*float(LEVEL[action])
		player.set_meta("gain",volume)
		player.set_meta("reference",action == "reference")
		player.volume_linear = volume*SoundFX.fx_gain
		player.play()
		if listening:
			SoundFX.score.listen_for_clue(.55)
		set_process(true)
		return player.playing
	return false


func _clip(id: int, action: String, echo_id: int = 0) -> AudioStreamWAV:
	var key := "%s/%d/%d" % [action,id,echo_id]
	if _cache.has(key):
		return _cache[key]
	if action == "reference":
		_mix = _resonance(id)
	else:
		var material := Materials.for_sku(id)
		var echo := _resonance(echo_id) if action == "shake" else PackedFloat32Array()
		_mix = PackedFloat32Array()
		_noise.seed = (action + str(id)).hash()
		if action == "shake":
			_contents(material.timbre,material.viscosity,material.fill)
			# Balance by energy, so loud snack wrappers and quiet liquids
			# both retain their own texture behind the requested resonance.
			var weight := .44*sqrt(_energy(echo)/_energy(_mix))
			_mix.resize(maxi(_mix.size(),echo.size()))
			for i in _mix.size():
				_mix[i] = _mix[i]*weight + (echo[i] if i<echo.size() else 0.)
		else:
			_contact(material,action)
	var peak := .001
	var energy := .000001
	for x in _mix:
		peak = maxf(peak,absf(x))
		energy += x*x
	# Keep audible levels comparable between rattles and soft swishes. Leave
	# headroom for other contact tails, score and team chat.
	var gain := 32767.*minf(.30/peak,.061*sqrt(_mix.size()/energy))
	var pcm := PackedByteArray()
	pcm.resize(_mix.size()*2)
	for i in _mix.size():
		pcm.encode_s16(2*i,roundi(_mix[i]*gain))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	_cache[key] = clip
	return clip


func _energy(samples: PackedFloat32Array) -> float:
	var energy := .000001
	for x in samples:
		energy += x*x
	return energy


func _resonance(id: int) -> PackedFloat32Array:
	if _resonances.has(id):
		return _resonances[id]
	_mix = PackedFloat32Array()
	_noise.seed = 4805+id
	match id:
		0: # Clear glass with bright, stable inharmonic overtones.
			_ring(0.,.394,1411.,1409.,.32)
			_ring(0.,.252,3087.,3082.,.20)
			_ring(0.,.156,4392.,4385.,.12)
			_hiss(0.,.024,3240.,.23)
		1: # A dense padded thump, quickly damped by the wrapper.
			_ring(0.,.226,162.,69.,.43,.004)
			_ring(.003,.141,372.,161.,.20,.006)
			_hiss(0.,.096,455.,.60,.005)
		2: # Small hard fragments tumbling over one another.
			_hiss(0.,.294,750.,.49,.029)
			for i in 36:
				var at := _noise.randf_range(.002,.232)
				var hz := _noise.randf_range(346.,1010.)
				_ring(at,.032,hz,hz*.74,.32)
				_hiss(at,.021,hz*1.8,.52)
		3: # Fine crackling paper, with short high creases in a broad swish.
			_hiss(0.,.338,4280.,.67,.034)
			for i in 46:
				var at := _noise.randf_range(.001,.264)
				_hiss(at,_noise.randf_range(.006,.025),4560.,.53)
		4: # Rubber and plastic squeak as the contact slips free.
			_ring(0.,.341,513.,1578.,.34,.061)
			_ring(0.,.282,1026.,3156.,.14,.054)
			_hiss(0.,.221,1600.,.19,.022)
		5: # A flexing metal strip bends pitch as its tension settles.
			_hiss(0.,.045,2330.,.28)
			var phase := 0.
			var frames := roundi(.415*RATE)
			_mix.resize(frames)
			for i in frames:
				var t := float(i)/(frames-1)
				var bend := (1.-t)*cos(t*TAU*3.4)
				phase += TAU/RATE*(302.+126.*bend)
				var flex := .31*sin(phase)+.16*sin(phase*2.63)+.085*sin(phase*4.21)
				_mix[i] += flex*smoothstep(0.,.009,t)*(1.-t)
	_resonances[id] = _mix
	return _mix


func _contents(timbre: int, viscosity: float, fill: float) -> void:
	var space := 1.-fill
	match timbre:
		0: # A splash and a spray of small, upward-pitched air bubbles.
			_hiss(0.,.169,1350.,.52,.007)
			_hiss(.01+space*.016,.127,860.,.31,.023)
			for i in 14:
				var hz := _noise.randf_range(370.,1210.)*(1.16-.38*viscosity)
				var at := i*.008 + _noise.randf_range(0.,.004)
				_ring(at,.052,hz,hz*1.45,_noise.randf_range(.055,.19))
		1: # Viscous contents pull free in a slower, lower gulp.
			var hz := 171.*(.88+.27*space)
			_ring(0.,.178,hz*.81,hz*1.72,.38,.013)
			_ring(.012,.135,hz*1.64,hz*3.1,.18,.018)
			_hiss(0.,.153,495.,.57,.008+.015*viscosity)
		2: # Loose solids hit the wall in a decelerating cascade.
			for i in 8:
				var at := i*(.006+.003*space+.0014*i)
				var hz := _noise.randf_range(838.,1700.)*(1.1-.29*viscosity)
				_ring(at,.042,hz,hz*.90,.44-.031*i)
				_ring(at,.024,hz*2.42,hz*2.24,.18)
				_hiss(at,.019,2820.,.84)
		3: # An airy rustle without pitched impacts.
			_hiss(0.,.171,2860.+space*1450.,.58,.013)
			_hiss(.019+.016*viscosity,.136,3750.,.42,.019)
			for i in 14:
				_hiss(_noise.randf_range(.009,.116),.022,4150.,.23)


func _contact(m: Dictionary, action: String) -> void:
	var shell: Array = SHELL[m.shell]
	var hz: float = shell[0]*(.75+.41*m.hardness)
	var decay: float = shell[1]*(1.16-.53*m.fill)
	var band: float = 960.+2310.*m.grit
	match action:
		"tap":
			_hiss(0.,.041,band,.48)
			_ring(0.,decay,hz,hz*.989,.22+.2*m.hardness)
			_ring(0.,decay*.51,hz*shell[2],hz*shell[2],.18)
		"rub","turn":
			var length := .116 if action == "rub" else .168
			_hiss(0.,length,band,.55,.018)
			for i in range(1,3+roundi(m.grit*6.)):
				_hiss(_noise.randf_range(0.,length*.75),.019,band*1.4,.08+.34*m.grit)
			_ring(.011,length*.84,hz*.78,hz*(1.13 if action == "rub" else .42),.018+.078*m.adhesion,.015)
		"press","release":
			var press := action == "press"
			var length: float = .17-.08*m.rebound
			var start := hz*.56
			var end: float = start*(.46+.49*m.hardness)
			_ring(0.,length,start if press else end,end if press else start,.24,.01)
			_hiss(0.,length,band,.22,.009)
			if m.shell in ["paper","film","foil"]:
				for i in 6:
					_hiss(_noise.randf_range(.006,length),.023,3880.,.47)
		"lift":
			_hiss(0.,.092,band*.55,.31,.015)
			_ring(.024,.128,238.-77.*m.inertia,147.-71.*m.inertia,.25)
			_ring(.042,decay*.66,hz*.77,hz*.64,.069)


func _ring(at: float, length: float, start: float, end: float, gain: float, attack := .0011) -> void:
	var offset := roundi(at*RATE)
	var frames := roundi(length*RATE)
	_mix.resize(maxi(_mix.size(),offset+frames))
	var phase := 0.
	for i in frames:
		var t := float(i)/(frames-1)
		var envelope := smoothstep(0.,attack,t*length)*(1.-t)*(1.-t)
		_mix[offset+i] += gain*envelope*sin(phase)
		phase += TAU/RATE*lerpf(start,end,t)


func _hiss(at: float, length: float, band: float, gain: float, attack := .001) -> void:
	var offset := roundi(at*RATE)
	var frames := roundi(length*RATE)
	_mix.resize(maxi(_mix.size(),offset+frames))
	var high := 0.
	var low := 0.
	var hi := 1.-exp(-TAU*band*1.7/RATE)
	var lo := 1.-exp(-TAU*band*.47/RATE)
	for i in frames:
		var white := _noise.randf_range(-1.,1.)
		high += (white-high)*hi
		low += (white-low)*lo
		var t := float(i)/(frames-1)
		_mix[offset+i] += (high-low)*gain*smoothstep(0.,attack,t*length)*(1.-t)
