extends Node

signal triggered(event: String, started: bool)

## Dry one-shots. Local glove sounds describe the touched surface, never
## whether it matches the order or the pending scanner decision.
const RATE := 24000
const VARIANTS := {
	"coat":1,"climb":3,"down":1,"buckle":1,"ready":2,
	"inspect":1,"rustle":1,"zoom":2,"restore":1,"pin":3,"vote":3,
	"grab":1,"return":1,"belt":1,"reject":1,"approve":1,
	"key":3,"locked":1,"repair":3,"step":2,
	"touch":2,"rub":2,"weigh":2,
}
const INTERVAL_MS := {
	"coat":120,"step":105,"rustle":210,"zoom":74,"inspect":100,"restore":100,
	"locked":190,"approve":500,"reject":500,"buckle":300,
}
const EXACT := ["ready","climb","buckle","key","approve","reject","pin","vote"]
const WORLD_SOUNDS := [
	"inspect","rustle","restore","grab","return","belt","reject","approve",
	"repair","step","touch","rub","weigh",
]
var _gain := 1.
var _enabled := DisplayServer.get_name() != "headless"
var _players: Array[AudioStreamPlayer] = []
var _due := {}
var _cache := {}
var _pending: Array[Vector2i] = []
var _rng := RandomNumberGenerator.new()
var _noise := RandomNumberGenerator.new()
var _mix := PackedFloat32Array()


func _ready() -> void:
	_rng.randomize()
	for i in 10:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	if _enabled:
		var counts := VARIANTS.values()
		for i in counts.size():
			for variant in counts[i]:
				_pending.append(Vector2i(i,variant))
	set_process(not _pending.is_empty())


func _process(_delta: float) -> void:
	# Warm one cache entry at a time during the lobby.
	var pair: Vector2i = _pending.pop_back()
	_clip(VARIANTS.keys()[pair.x],pair.y)
	set_process(not _pending.is_empty())


func set_mix(linear_gain: float) -> void:
	_gain = clampf(linear_gain,0.,1.)
	if _gain == 0.:
		clear()
	for player in _players:
		player.volume_db = linear_to_db(_gain) if _gain > 0. else -80.


func clear() -> void:
	for player in _players:
		player.stop()
	_due.clear()


func play(event: String, variant := 0) -> bool:
	if not VARIANTS.has(event) or (event in WORLD_SOUNDS and not SoundFX.hears_world()):
		return false
	var now := Time.get_ticks_msec()
	if not _enabled or _gain <= 0. or now < int(_due.get(event,0)):
		triggered.emit(event,false)
		return false
	_due[event] = now + int(INTERVAL_MS.get(event,38))
	var slot := _players[0]
	for player in _players:
		if not player.playing:
			slot = player
			break
		if player.get_playback_position() > slot.get_playback_position():
			slot = player
	slot.stop()
	slot.stream = _clip(event,clampi(variant,0,VARIANTS[event]-1))
	var change := .085 if event=="step" else .035
	slot.pitch_scale = 1. if event in EXACT else _rng.randf_range(1.-change,1.+change)
	slot.play()
	var started := slot.playing
	triggered.emit(event,started)
	return started


func _clip(event: String, v: int) -> AudioStreamWAV:
	var key := event + str(v)
	if _cache.has(key):
		return _cache[key]
	_mix.clear()
	_noise.seed = key.hash()
	match event:
		"coat":
			_brush(0.,.19,910.,.22,.07)
			_brush(.08,.21,2480.,.12,.04)
			_ring(.12,.1,296.,105.,.079)
		"climb", "down":
			# The landing lines up with the .42 s jump in Preparation.
			var note: float = [293.66,369.99,440.][v]
			if event=="climb":
				_ring(0.,.19,note*.67,note*1.7,.18)
				_ring(.09,.23,note*1.45,note*2.,.10)
			else:
				_ring(0.,.27,556.,141.,.17)
			_brush(.14,.27,1270.,.14,.099)
			_thud(.377,1.,.19)
		"buckle":
			_brush(0.,.16,1390.,.19,.04)
			_snap(.076,1.,.19)
			_snap(.158,.63,.23)
			_thud(.156,1.,.18)
			_ring(.17,.32,1568.,1568.,.068)
			_ring(.238,.29,2093.,2093.,.052)
		"ready":
			_ring(0.,.098,522.,517.,.127)
			var end := 784. if v else 392.
			_ring(.066,.173,end,end,.16)
		"inspect":
			_brush(0.,.19,1320.,.18,.03)
			_ring(.024,.139,186.,456.,.106)
			_brush(.113,.079,3390.,.084)
		"rustle":
			_brush(0.,.112,2790.,.094,.034)
			_brush(.048,.086,1250.,.083,.016)
		"zoom":
			_snap(0.,1.,.062)
			_ring(.006,.045,669.,843. if v else 523.,.074)
		"restore", "return":
			_brush(0.,.111,980.,.13,.021)
			_thud(.065,1.3 if event=="restore" else .89,.17)
			_snap(.114,.51,.076)
		"pin", "vote":
			var note: float = [784.,659.,523.25][v]
			_snap(0.,.92,.09)
			_ring(.013,.13,note*.96,note,.14)
			var reply := note*1.5 if event=="pin" else note*.8
			_ring(.085,.17,reply,reply,.122)
		"grab":
			_brush(0.,.128,1960.,.21,.033)
			_thud(.051,1.22,.215)
			_ring(.081,.118,294.,480.,.13)
			_brush(.144,.089,760.,.124)
		"belt":
			_thud(0.,.9,.27)
			_snap(.035,.53,.12)
			_brush(.066,.42,1450.,.132,.092)
			_ring(.07,.46,89.,178.,.091,.108)
			_ring(.091,.375,195.,358.,.055,.112)
			for i in 5:
				_snap(.119+.069*i,.33,.049)
		"reject":
			_ring(0.,.177,368.,330.,.21)
			_ring(.01,.15,471.,431.,.088)
			_ring(.163,.317,277.,156.,.21)
			_ring(.17,.255,415.,235.,.117)
			_snap(.155,.62,.125)
		"approve":
			_snap(0.,.83,.17)
			for i in 4:
				var note: float = [523.25,659.25,783.99,1046.5][i]
				_ring(.073*i,.33,note,note,.166)
				_ring(.073*i,.162,note*2.01,note*2.,.042)
		"touch":
			_brush(0.,.14,3600. if v==0 else 920.,.07,.02)
			_ring(.01,.115,1220. if v==0 else 360.,990. if v==0 else 215.,.062)
		"rub":
			if v==1:
				_brush(0.,.27,1650.,.12,.07)
				_ring(.014,.19,396.,684.,.046,.046)
			else:
				for i in 2:
					_snap(.122*i,.61,.105)
					_thud(.122*i,1.4,.084)
		"weigh":
			if v==1:
				_thud(0.,.87,.19)
				_thud(.085,.62,.135)
			else:
				_brush(0.,.13,2600.,.065)
				_ring(0.,.118,450.,729.,.074)
		"key":
			_snap(0.,.91,.149)
			_thud(.007,1.85,.083)
			var note: float = [659.25,783.99,987.77][v]
			_ring(.011,.088,note,note,.117)
		"locked":
			for i in 2:
				_snap(i*.085,.49,.119)
				_ring(i*.085,.089,185.,124.,.156)
		"repair":
			_brush(0.,.126,1820.,.164,.03)
			if v==0: # Moustache curling into place
				_ring(.045,.13,217.,396.,.119)
				_snap(.125,.8,.109)
			elif v==1: # Two lenses
				_snap(.045,1.2,.13)
				_snap(.104,1.33,.13)
				_ring(.103,.12,1205.,1211.,.071)
			else: # Rubber smile
				_ring(.04,.092,594.,272.,.105)
				_ring(.103,.113,298.,635.,.123)
		"step":
			_brush(0.,.081,1770.,.086,.014)
			_thud(.018,.78 if v else 1.,.16 if v else .126)
			_brush(.074,.078,1180.,.069,.01)
	# Leave headroom for several events, dialogue and the music stems.
	var bytes := PackedByteArray()
	bytes.resize(_mix.size()*2)
	for i in _mix.size():
		bytes.encode_s16(2*i,roundi(32767.*clampf(_mix[i],-.63,.63)))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.data = bytes
	_cache[key] = wav
	return wav


func _snap(at: float, pitch: float, gain: float) -> void:
	_brush(at,.029,3380.*pitch,gain)
	_ring(at,.034,1520.*pitch,793.*pitch,gain*.6)
	_ring(at+.006,.042,2320.*pitch,2071.*pitch,gain*.32)


func _thud(at: float, pitch: float, gain: float) -> void:
	_brush(at,.078,492.,gain)
	_ring(at,.14,169.*pitch,66.*pitch,gain)
	_ring(at,.069,349.*pitch,162.*pitch,gain*.44)


func _ring(at: float, length: float, hz: float, end_hz: float, gain: float, attack := .003) -> void:
	var first := roundi(at*RATE)
	var n := roundi(length*RATE)
	_mix.resize(maxi(_mix.size(),first+n))
	var phase := 0.
	for i in n:
		var t := float(i)/(n-1)
		var tail := 1.-t
		var env := smoothstep(0.,attack,t*length)*tail*tail
		_mix[first+i] += sin(phase)*env*gain
		phase += TAU/RATE * lerpf(end_hz,hz,tail*tail)


func _brush(at: float, length: float, band: float, gain: float, attack := .002) -> void:
	# A difference of low passes isolates a friction band. A slow random
	# envelope gives cloth and paper a dry, uneven texture.
	var first := roundi(at*RATE)
	var n := roundi(length*RATE)
	_mix.resize(maxi(_mix.size(),first+n))
	var a := 1.-exp(-TAU*band*1.9/RATE)
	var b := 1.-exp(-TAU*band*.27/RATE)
	var lo := 0.
	var hi := 0.
	var grain := 1.
	for i in n:
		if i%99==0:
			grain = _noise.randf_range(.54,1.2)
		var hiss := _noise.randf_range(-1.,1.)
		lo += b*(hiss-lo)
		hi += a*(hiss-hi)
		var t := float(i)/(n-1)
		var env := smoothstep(0.,attack,t*length)*(1.-t)*(1.-t)
		_mix[first+i] += (hi-lo)*env*grain*gain
