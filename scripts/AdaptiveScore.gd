extends Node

## All arrangements share a sample clock. Changing a mix never seeks or
## restarts an instrument, including when a transition is interrupted.
const PARTS := ["lounge","tailor","sneak","till","jury","depot","orbit","pulse","chase"]
const SCENES := {
	"lobby": "lounge", "tailor": "tailor", "sneak": "sneak", "till": "till",
	"depot": "depot", "orbit": "orbit", "jury": "jury", "escape": "tailor", "win": "lounge", "loss": "sneak"
}
const LEVEL_DB := -10.
const RATE := 24000
const FRAMES := 921600 # Sixteen bars at 100 BPM
const FLOOR_DB := -80.

var player := AudioStreamPlayer.new()
var _music: AudioStreamSynchronized
var _scene := "lobby"
var _fade := 1.
var _fade_seconds := 1.
var _from := PackedFloat32Array([1.,0.,0.,0.,0.,0.,0.])
var _base := _from.duplicate()
var _levels := PackedFloat32Array([1.,0.,0.,0.,0.,0.,0.,0.,0.])
var _danger := 0.
var _tension := 0.
var _accent := 0.
var _progress := 0.
var _key_time := 0.
var _duck := 0.
var _gain := 0.
var _enabled := false


func _ready() -> void:
	player.volume_db = FLOOR_DB
	add_child(player)


func load_parts(fallback: Callable) -> void:
	var bank := AudioStreamSynchronized.new()
	bank.stream_count = PARTS.size()
	for i in PARTS.size():
		var path := "res://assets/audio/score/%s.wav" % PARTS[i]
		var layer: AudioStreamWAV
		if FileAccess.file_exists(path):
			layer = AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(path))
		if not layer or layer.mix_rate != RATE or not layer.stereo or layer.format != AudioStreamWAV.FORMAT_16_BITS or absf(layer.get_length()-float(FRAMES)/RATE) > .0001:
			push_warning("Invalid score part %s. Using the backup loop." % path)
			_music = null
			player.stream = fallback.call()
			return
		layer.loop_begin = 0
		layer.loop_end = FRAMES
		layer.loop_mode = AudioStreamWAV.LOOP_FORWARD
		bank.set_sync_stream(i,layer)
		bank.set_sync_stream_volume(i,_db(_levels[i]))
	_music = bank
	player.stream = bank


func shutdown() -> void:
	player.stop()
	player.stream = null
	_music = null


func scene_name() -> String:
	return _scene


func weight(part: String) -> float:
	var index := PARTS.find(part)
	return _levels[index] if index >= 0 else 0.


func enter(scene: String) -> void:
	if scene == _scene or not SCENES.has(scene):
		return
	_from = _base.duplicate()
	# Begin the next fade at the attenuated tail, not at full review volume.
	if _scene == "jury":
		_from[4] = _levels[4]
	_fade_seconds = .24 if scene == "jury" else (.52 if _scene == "jury" else 1.)
	_scene = scene
	_accent = 0.
	_fade = 0.
	_progress = 0.
	_key_time = 0.
	if _scene in ["lobby","tailor","depot","orbit","win","loss"]:
		_danger = 0.


func suspicion(value: float) -> void:
	_danger = clampf(value * .01,0.,1.)


func encounter(strength: float) -> void:
	# Momentary reactions are independent of the shared suspicion meter.
	# Never accept these events while a robot is deciding the verdict.
	if _scene in ["sneak","till","escape","depot","orbit"]:
		_accent = maxf(_accent,clampf(strength,0.,1.))


func judge(fraction: float) -> void:
	# Never take SKU, clue, or verdict data. A slow host can keep clients
	# suspended here until the authoritative announcement actually arrives.
	if _scene == "jury":
		_progress = clampf(fraction,0.,1.)


func listen_for_clue(seconds: float) -> void:
	_key_time = maxf(seconds,_key_time)


func _db(level: float) -> float:
	return maxf(FLOOR_DB,linear_to_db(level)) if level > .0001 else FLOOR_DB


func mix_gain(linear: float, enabled: bool) -> void:
	_gain = linear
	_enabled = enabled
	if not player.stream:
		return
	if not enabled:
		player.volume_db = FLOOR_DB
		if player.playing:
			player.stream_paused = true
		return
	player.volume_db = maxf(FLOOR_DB,LEVEL_DB + _db(_gain) + _duck)
	if player.stream_paused:
		player.stream_paused = false
	if not player.playing:
		player.play()


func _level(i: int, level: float) -> void:
	if is_equal_approx(_levels[i],level):
		return
	_levels[i] = level
	if _music:
		_music.set_sync_stream_volume(i,_db(level))


func tick(delta: float, dialogue_db: float, talking: bool) -> void:
	_key_time = maxf(0.,_key_time-delta)
	var attenuation := minf(dialogue_db,-4.5 if talking else 0.)
	if _key_time > 0.:
		attenuation = minf(attenuation,-8.)
	_duck = move_toward(_duck,attenuation,delta*(90. if attenuation < _duck else 17.))
	if player.stream and _enabled:
		player.volume_db = maxf(FLOOR_DB,LEVEL_DB+_db(_gain)+_duck)

	# Equal-power interpolation from the current mix even on rapid retries.
	if _fade < 1.:
		_fade = minf(1.,_fade+delta/_fade_seconds)
		var t := smoothstep(0.,1.,_fade)
		var destination := PARTS.find(SCENES[_scene])
		var level := .34 if _scene == "loss" else (.68 if _scene == "win" else 1.)
		for i in _base.size():
			var end := level if i == destination else 0.
			_base[i] = sqrt(lerpf(_from[i]*_from[i],end*end,t))
	# Smooth the 10 Hz network meter. Both danger parts release gradually.
	var in_play := _scene in ["sneak","till","escape","depot","orbit"]
	# The syncopation peaks on impact, then resolves over two beats at 100 BPM.
	var target := maxf(_danger,_accent) if in_play else 0.
	_accent = move_toward(_accent,0.,delta/1.2)
	_tension = move_toward(_tension,target,delta*(4. if _scene=="jury" else (1.65 if _tension < target else .84)))
	var pulse := smoothstep(.10,.68,_tension)*.94
	var chase := smoothstep(.51,.97,_tension)*.87
	var room := 1.-.10*pulse-.08*chase
	for i in _base.size():
		# A breath before the result gives the last scanner ticks room.
		var breath := 1.-.73*smoothstep(.81,1.,_progress) if i == 4 and _scene == "jury" else 1.
		_level(i,_base[i]*room*breath)
	_level(PARTS.find("pulse"),pulse)
	_level(PARTS.find("chase"),chase)
