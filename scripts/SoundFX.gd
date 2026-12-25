extends Node

## Synchronized score, generated foley, dialogue and legacy recorded accents.
## Keep the music, effects and incoming team voice on independent controls.

const MIX_RATE: float = 22050.0
const AUDIO_DIR: String = "res://assets/audio/"
const DIALOGUE_DUCK_DB := -3.5
const SPEAKING_DUCK_DB := -6.
const BLIP_DB := -11.
var _silent := false
var _quitting := false

const CLIP_FILES := {
	"wobble": "sfx_wobble.mp3",
	"slip": "sfx_slip.mp3",
	"alert": "sfx_alert.mp3",
	"ping": "sfx_ping.mp3",
	"collapse": "sfx_collapse.mp3",
	"victory": "sfx_victory.mp3",
	"overlord": "sfx_overlord.mp3",
	"scan": "sfx_barcode.mp3",
	"spill": "sfx_spill.mp3",
}

var muted: bool = false
var private_world := false
# Filter only physical cues. UI, squad calls, dialogue and music share the
# same output devices, and must remain available to everyone in the mart.
const WORLD_CUES := [
	"mishap","spill","stomp","skid","cart","wobble","slip","review_tick","scan",
]
var bgm_enabled: bool = true:
	set(value):
		bgm_enabled = value
		if is_node_ready():
			_mix_music()
var music_gain: float
var fx_gain: float
var master_gain: float
signal mute_changed(enabled: bool)

var _mp3_clips: Dictionary = {} # key -> AudioStreamMP3
var score := preload("res://scripts/AdaptiveScore.gd").new()
var foley := preload("res://scripts/InteractionSounds.gd").new()
var _dialogue := false
var _speaking := false
var blip := preload("res://scripts/AlienBlip.gd").new()
var _duck_db := 0.0
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _fx_rng := RandomNumberGenerator.new()
var _clip_due := {}
var _counts := {}

# Procedural synth fallback + procedural sneaky bassline BGM fallback
var _synth_player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _voices: Array[Dictionary] = []
var _frames := PackedVector2Array()
var _mono := PackedFloat32Array()

const SNEAKY_BASS_NOTES := [
	130.81, 0.0, 155.56, 164.81, 196.00, 0.0, 185.00, 164.81,
	130.81, 0.0, 196.00, 185.00, 155.56, 146.83, 130.81, 98.00,
]
const SNEAKY_CHORD_NOTES := [
	0.0, 523.25, 0.0, 0.0, 0.0, 622.25, 0.0, 587.33,
	0.0, 523.25, 0.0, 0.0, 659.25, 0.0, 587.33, 0.0,
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fx_rng.randomize()
	_silent = DisplayServer.get_name() == "headless"
	muted = GameProfile.setting("mute", false)
	master_gain = clampf(GameProfile.setting("master", 1.), 0., 1.)
	music_gain = clampf(GameProfile.setting("music", 0.8), 0, 1)
	fx_gain = clampf(GameProfile.setting("effects", 0.9), 0, 1)
	_setup_players()
	_mix()
	reload_audio_assets()
	if not _silent:
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(quit_game)


func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	if not _silent:
		_silent = true
		_stop_audio()
		# Let the audio mixer release active playbacks before the window closes.
		await get_tree().create_timer(.12,true,false,true).timeout
	get_tree().quit()


func _exit_tree() -> void:
	_stop_audio()


func _stop_audio() -> void:
	blip.reset_line()
	_voices.clear()
	score.shutdown()
	foley.clear()
	for p in _sfx_pool:
		p.stop()
		p.stream = null
	_synth_player.stop()
	_playback = null
	_synth_player.stream = null


func _setup_players() -> void:
	add_child(blip)
	add_child(score)
	add_child(foley)
	foley.triggered.connect(_foley_event)

	for _i in range(8):
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.5
		add_child(p)
		_sfx_pool.append(p)

	_synth_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	# Keep the ring below the 2,048-frame boundary for prompt contact sounds.
	gen.buffer_length = .073
	_synth_player.stream = gen
	_synth_player.volume_db = -7.0
	add_child(_synth_player)
	if not _silent:
		_synth_player.play()
		_playback = _synth_player.get_stream_playback() as AudioStreamGeneratorPlayback


func reload_audio_assets() -> void:
	_mp3_clips.clear()
	for key in CLIP_FILES.keys():
		var path: String = AUDIO_DIR + str(CLIP_FILES[key])
		var stream := _load_mp3_buffer(path, false)
		if stream != null:
			_mp3_clips[key] = stream
	if not _silent:
		score.load_parts(_backup_loop)
		_mix_music()


func _load_mp3_buffer(res_path: String, should_loop: bool) -> AudioStreamMP3:
	if not FileAccess.file_exists(res_path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
	if bytes.size() < 256:
		return null
	# Reject accidental JSON error payloads
	if bytes[0] == 123: # '{'
		return null
	var mp3 := AudioStreamMP3.new()
	mp3.data = bytes
	if mp3.get_length() <= 0.0:
		return null
	mp3.loop = should_loop
	return mp3


func has_elevenlabs_audio() -> bool:
	return _mp3_clips.size() >= 4


func get_loaded_clip_count() -> int:
	return _mp3_clips.size()


func _fallback_music() -> AudioStreamWAV:
	# Render the original 16-step loop once so it uses the same music gain,
	# dialogue ducking and pause controls as the MP3s, independent of effects.
	var frames_per_step := int(MIX_RATE * 0.24)
	var frames := frames_per_step * SNEAKY_BASS_NOTES.size()
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	for step in SNEAKY_BASS_NOTES.size():
		var bass: float = SNEAKY_BASS_NOTES[step]
		var chord: float = SNEAKY_CHORD_NOTES[step]
		for i in frames_per_step:
			var t: float = i / MIX_RATE
			var sample := 0.0
			if bass > 0.0 and t < 0.19:
				var phase := fposmod(bass * t * (1.0 - 0.01 * t / 0.19), 1.0)
				sample += (1.0 - 4.0 * absf(phase - 0.5)) * (1.0 - t / 0.19) * 0.14
			if chord > 0.0 and t < 0.09:
				sample += sin(TAU * chord * t) * (1.0 - t / 0.09) * 0.08
			pcm.encode_s16(2 * (step * frames_per_step + i), roundi(32767.0 * sample * minf(1.0, t / 0.008)))
	var loop := AudioStreamWAV.new()
	loop.format = AudioStreamWAV.FORMAT_16_BITS
	loop.mix_rate = int(MIX_RATE)
	loop.data = pcm
	loop.loop_end = frames
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return loop


func _backup_loop() -> AudioStream:
	for key in ["bgm_orbit","bgm_mart"]:
		var backup := _load_mp3_buffer(AUDIO_DIR + key + ".mp3",true)
		if backup:
			return backup
	return _fallback_music()


func set_dialogue(active: bool, typing := false) -> void:
	_dialogue = active
	_speaking = active and typing
	if not active:
		blip.stop()


func speak_letter(speaker: String, character: String) -> void:
	var cue := _request("blip")
	if blip.reveal(speaker,character,_speaking and _audible()) and blip.playing:
		_started(cue)


func _update_music(delta: float) -> void:
	var duck_target := DIALOGUE_DUCK_DB if _dialogue else 0.0
	if _speaking and fx_gain > 0.:
		duck_target = SPEAKING_DUCK_DB
	var duck_time := .12 if _speaking else (.2 if _dialogue else .45)
	_duck_db = move_toward(_duck_db, duck_target, delta * absf(SPEAKING_DUCK_DB) / duck_time)
	var talking := false
	if not NetworkManager.is_solo:
		for id in NetworkManager.peer_names:
			if VoiceChat.is_speaking(id):
				talking = true
				break
	score.tick(delta,_duck_db,talking)


func _mix_music() -> void:
	score.mix_gain(music_gain,bgm_enabled and not muted and not _silent)


func set_suspicion_tension(suspicion_pct: float) -> void:
	score.suspicion(suspicion_pct)


func reset_effects() -> void:
	# Do not carry delayed sonar notes or gameplay warnings into another run.
	_voices.clear()
	_clip_due.clear()
	_focus_time = -1000
	foley.clear()
	for player in _sfx_pool:
		player.stop()


func toggle_mute() -> bool:
	muted = not muted
	GameProfile.set_option("mute", muted)
	_mix()
	mute_changed.emit(muted)
	return muted


func set_master_gain(value: float) -> void:
	set_gain("master", value)


func set_gain(key: String, value: float) -> void:
	value = clampf(value, 0., 1.)
	match key:
		"master":
			master_gain = value
		"music":
			music_gain = value
		"effects":
			fx_gain = value
		_:
			return
	_mix()
	GameProfile.set_option(key, value)


func _mix() -> void:
	# All output players including incoming voice use the game's master bus.
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_gain, .0001)))
	AudioServer.set_bus_mute(0, muted or master_gain == 0.)
	_mix_music()
	foley.set_mix(0. if muted or master_gain <= 0. or _silent else fx_gain)
	if muted or fx_gain <= 0. or master_gain <= 0.:
		blip.stop()
		reset_effects()
	blip.volume_db = BLIP_DB + linear_to_db(fx_gain) if fx_gain > 0. else -80.
	_synth_player.volume_db = -80.0 if muted or fx_gain <= 0 else -6.0 + linear_to_db(fx_gain)
	for p in _sfx_pool:
		p.volume_db = -80.0 if muted or fx_gain <= 0 else float(p.get_meta("gain", -4.5)) + linear_to_db(fx_gain)


# Counts are bounded by the fixed set of event names. Each accepted layer
# increments layers, but only the first turns a request into a played event.
func event_stats() -> Dictionary:
	var result := _counts.duplicate(true)
	for row in result.values():
		row.erase("last")
	return result


func clear_event_stats() -> void:
	_counts.clear()


func _audible() -> bool:
	return not (_silent or muted) and fx_gain > 0. and master_gain > 0.


func hears_world() -> bool:
	return not private_world or NetworkManager.local_role == NetworkManager.Role.LEGS


func _request(key: String) -> Dictionary:
	if key in WORLD_CUES and not hears_world():
		return {}
	if not _counts.has(key):
		_counts[key] = {"requested":0,"played":0,"layers":0,"muted":0,"suppressed":0,"last":0}
	var cue: Dictionary = _counts[key]
	cue.requested += 1
	if _audible():
		cue.suppressed += 1
	else:
		cue.muted += 1
	return cue


func _started(cue: Dictionary) -> void:
	if cue.last != cue.requested:
		cue.last = cue.requested
		cue.played += 1
		cue.suppressed -= 1
	cue.layers += 1


func _foley_event(event: String, started: bool) -> void:
	var cue := _request("foley:"+event)
	if started:
		_started(cue)


func play_click() -> void:
	var cue := _request("click")
	_add_voice(cue,480, 770, 0.068, "sine", 0.27)
	_add_voice(cue,855, 1240, 0.09, "triangle", 0.15, 0.04)


func _play_clip(cue: Dictionary, key: String, vol_db: float = -4.5, pitch_min: float = 0.96, pitch_max: float = 1.04) -> bool:
	if cue.is_empty() or not _audible():
		return true
	if not _mp3_clips.has(key):
		return false

	# Simultaneous face glitches and repeated warnings should play once.
	var now := Time.get_ticks_msec()
	if now < int(_clip_due.get(key,0)):
		return true
	_clip_due[key] = now + (650 if key in ["alert","slip","wobble"] else 85)
	var p: AudioStreamPlayer = _sfx_pool[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _sfx_pool.size()
	p.stop()
	p.stream = _mp3_clips[key]
	p.set_meta("gain", vol_db)
	p.volume_db = vol_db + linear_to_db(fx_gain)
	p.pitch_scale = _fx_rng.randf_range(pitch_min,pitch_max)
	p.play()
	if p.playing:
		_started(cue)
		# Match the sample cooldown so a second contact cannot stack tails.
		if key == "wobble" and score.scene_name() != "lobby":
			_add_voice(cue,147.,53.,.12,"sine",.20)
			_add_voice(cue,410.,234.,.06,"noise",.052,.018)
		elif key == "alert":
			_add_voice(cue,174.,97.,.21,"sine",.16)
			_add_voice(cue,174.,97.,.13,"sine",.085,.24)
		elif key == "spill":
			_add_voice(cue,207.,64.,.16,"triangle",.12,.19)
	return true


func _process(delta: float) -> void:
	_update_music(delta)
	if _playback == null:
		return
	var frames_available := _playback.get_frames_available()
	if frames_available <= 0:
		return

	# Mix each oscillator in one block, then submit one stereo buffer.
	# Unused voices cost no per-sample work during quiet scenes.
	_frames.resize(frames_available)
	if _voices.is_empty():
		_frames.fill(Vector2.ZERO)
	else:
		_mono.resize(frames_available)
		_mono.fill(0.)
		for i in range(_voices.size()-1,-1,-1):
			if _render_voice(_voices[i],frames_available):
				_voices.remove_at(i)
		for i in frames_available:
			var sample := clampf(_mono[i],-.85,.85)
			_frames[i] = Vector2(sample,sample)
	_playback.push_buffer(_frames)


func _render_voice(voice: Dictionary, frames: int) -> bool:
	var start := mini(roundi(voice.delay * MIX_RATE), frames)
	voice.delay -= start / MIX_RATE
	if start == frames:
		return false
	var frame: int = voice.frame
	var duration := ceili(voice.dur * MIX_RATE)
	var end := mini(frames,start + duration - frame)
	var phase: float = voice.phase
	var a: float = voice.f0
	var b: float = voice.f1
	var amplitude: float = voice.amp
	var wave: String = voice.wave
	for i in range(start,end):
		var p := float(frame) / duration
		phase = fmod(phase + lerpf(a,b,p)/MIX_RATE,1.)
		var raw := 0.
		match wave:
			"square": raw = 1. if phase < .5 else -1.
			"triangle": raw = 1. - 4. * absf(phase - .5)
			"noise": raw = _fx_rng.randf_range(-1.,1.)
			_: raw = sin(phase * TAU)
		var env := minf(1.,frame/(MIX_RATE*.008)) * (1.-p)
		_mono[i] += raw * env * amplitude
		frame += 1
	voice.frame = frame
	voice.phase = phase
	return frame >= duration


func _add_voice(cue: Dictionary, f0: float, f1: float, dur: float, wave: String = "triangle", amp: float = 0.22, delay: float = 0.0) -> void:
	if cue.is_empty() or not _audible():
		return
	if _playback:
		_started(cue)
	if _voices.size() > 18:
		_voices.pop_front()
	_voices.append({
		"f0": f0,
		"f1": f1,
		"dur": maxf(.02,dur),
		"wave": wave,
		"amp": amp,
		"delay": delay,
		"frame": 0,
		"phase": 0.0,
	})


var _focus_time := -1000


func play_focus() -> void:
	var cue := _request("focus")
	var now := Time.get_ticks_msec()
	if now - _focus_time < 220:
		return
	_focus_time = now
	_add_voice(cue,518.,617.,.063,"sine",.14)
	_add_voice(cue,1234.,1046.,.042,"sine",.052,.016)


func play_call(role: int) -> void:
	var cue := _request("call")
	var note: float = [830.61,622.25,415.30][role]
	_add_voice(cue,note*.75,note,.072,"sine",.24)
	_add_voice(cue,note,note*1.335,.135,"triangle",.20,.073)


func play_unsteady() -> void:
	var cue := _request("unsteady")
	_add_voice(cue,485.,290.,.17,"triangle",.20)
	_add_voice(cue,490.,262.,.20,"triangle",.19,.19)


func play_mishap(card: int) -> void:
	# Match Mishaps.LABELS. Leave the first beat of each relay (0, 3, 6)
	# clear for the simultaneous role call, then accent the action.
	if card < 0 or card > 8:
		return
	var cue := _request("mishap")
	match card:
		0: # Pepper sneeze: breath in, squeak, puff.
			_add_voice(cue,0.,0.,.12,"noise",.045)
			_add_voice(cue,260.,525.,.10,"triangle",.13,.125)
			_add_voice(cue,650.,145.,.17,"triangle",.22,.212)
			_add_voice(cue,0.,0.,.155,"noise",.13,.22)
		1: # A hollow melon bounces faster and softer.
			for i in 3:
				var t: float = [0.,.17,.285][i]
				_add_voice(cue,212.,82.,.132,"sine",.29-.055*i,t)
				_add_voice(cue,395.,318.,.07,"triangle",.11-.02*i,t)
		2: # Stuttering tape peel and a sharp snap.
			for i in 4:
				_add_voice(cue,305.+87.*i,576.+105.*i,.067,"triangle",.16,i*.051)
			_add_voice(cue,0.,0.,.24,"noise",.078)
			_add_voice(cue,714.,132.,.072,"triangle",.24,.25)
		3: # Chattering teeth with an icy overtone.
			for t: float in [.065,.129,.211,.275]:
				_add_voice(cue,1410.,1260.,.041,"triangle",.16,t)
			_add_voice(cue,2220.,2360.,.24,"sine",.075,.185)
		4: # Cooler latch clanks twice, then the lid slams.
			for t: float in [0.,.09]:
				_add_voice(cue,676.,654.,.095,"triangle",.14,t)
				_add_voice(cue,971.,967.,.105,"sine",.085,t)
			_add_voice(cue,148.,62.,.19,"triangle",.30,.19)
			_add_voice(cue,0.,0.,.09,"noise",.085,.19)
		5: # The hose whistles past in a rush of air.
			_add_voice(cue,0.,0.,.38,"noise",.12)
			_add_voice(cue,462.,1490.,.155,"sine",.145)
			_add_voice(cue,1490.,235.,.24,"sine",.155,.14)
		6: # Space hiccup with a little delayed weightless echo.
			_add_voice(cue,135.,105.,.095,"sine",.23,.056)
			_add_voice(cue,291.,1084.,.107,"sine",.175,.136)
			_add_voice(cue,436.,1626.,.105,"sine",.093,.273)
		7: # Two nasal quacks, the second lower and shorter.
			for i in 2:
				var pitch := 462.-69.*i
				var length := .169-.035*i
				_add_voice(cue,pitch,pitch*.56,length,"triangle",.17,i*.2)
				_add_voice(cue,pitch*2.,pitch*1.12,length,"sine",.10,i*.2)
				_add_voice(cue,pitch*3.,pitch*1.68,length*.8,"square",.045,i*.2)
		8: # A pair of detuned rays sweep upward together.
			_add_voice(cue,109.,611.,.425,"sine",.145)
			_add_voice(cue,115.,634.,.425,"triangle",.12)
			_add_voice(cue,358.,1222.,.30,"sine",.085,.125)


func play_spill() -> void:
	var cue := _request("spill")
	if _play_clip(cue,"spill",-9.,.97,1.03):
		return
	_add_voice(cue,910.,130.,.26,"sine",.35)
	_add_voice(cue,290.,55.,.15,"triangle",.41,.23)
	_add_voice(cue,400.,100.,.13,"noise",.12,.23)


func play_stomp() -> void:
	var cue := _request("stomp")
	_add_voice(cue,172.,42.,.23,"sine",.42)
	_add_voice(cue,440.,68.,.06,"noise",.11)
	_add_voice(cue,510.,300.,.32,"sine",.12,.12)
	_add_voice(cue,510.,300.,.35,"sine",.06,.36)


func play_skid() -> void:
	var cue := _request("skid")
	score.encounter(.68)
	# Stage-specific shoe contact below the existing whistle.
	match score.scene_name():
		"depot":
			_add_voice(cue,310.,71.,.155,"sine",.18)
			_add_voice(cue,2218.,2360.,.12,"sine",.052,.049)
		"orbit":
			_add_voice(cue,84.,52.,.32,"sine",.24)
			_add_voice(cue,334.,668.,.16,"triangle",.11,.12)
	_add_voice(cue,1300., 660., .16, "noise", .13)
	_add_voice(cue,740., 1450., .13, "sine", .19)
	_add_voice(cue,1280., 530., .19, "triangle", .18, .105)


func play_cart() -> void:
	var cue := _request("cart")
	# Two pairs of wheels roll across the seam, followed by a loose caster.
	for t: float in [0., .072, .31, .379]:
		_add_voice(cue,196., 82., .078, "triangle", .29, t)
		_add_voice(cue,720., 560., .049, "noise", .11, t)
	_add_voice(cue,1046., 772., .14, "sine", .16, .385)


func play_stamp(mask: int) -> void:
	var cue := _request("stamp")
	var base := 392. if mask == 1 else 523.25
	_add_voice(cue,base, base*1.1, .13, "triangle", .25)
	if mask == 5:
		_add_voice(cue,784.,784.,.24,"sine",.24,.07)


func play_countdown(left: int) -> void:
	var cue := _request("countdown")
	_add_voice(cue,880. if left <= 5 else 660.,520.,.12,"sine",.24)


func play_step(heavy := false) -> void:
	var cue := _request("step")
	if foley.play("step",int(heavy)):
		_started(cue)


func play_wobble() -> void:
	var cue := _request("wobble")
	score.encounter(.48)
	if _play_clip(cue,"wobble", -10., 0.94, 1.08):
		return
	_add_voice(cue,260.0, 175.0, 0.14, "sine", 0.16)
	_add_voice(cue,175.0, 310.0, 0.12, "sine", 0.12, 0.08)


func play_slip() -> void:
	var cue := _request("slip")
	if _play_clip(cue,"slip", -12., 0.95, 1.06):
		return
	_add_voice(cue,520.0, 1180.0, 0.11, "sine", 0.22)
	_add_voice(cue,1180.0, 180.0, 0.16, "triangle", 0.20, 0.09)


func play_denied() -> void:
	var cue := _request("denied")
	if foley.play("locked"):
		_started(cue)


func play_suspicion_alert() -> void:
	var cue := _request("suspicion_alert")
	score.encounter(.79)
	if _play_clip(cue,"alert", -12.5, 0.98, 1.04):
		return
	_add_voice(cue,680.0, 980.0, 0.09, "square", 0.15, 0.0)
	_add_voice(cue,980.0, 1240.0, 0.14, "square", 0.14, 0.09)


func play_verdict(accepted: bool) -> void:
	var cue := _request("verdict")
	if foley.play("approve" if accepted else "reject"):
		_started(cue)


func play_review_tick(step: int) -> void:
	var cue := _request("review_tick")
	# One neutral pulse pattern for all orders. Only the verdict has a cadence.
	var note := 178.0 + step * 12.0
	_add_voice(cue,note,note * .74,.15,"triangle",.24)
	_add_voice(cue,note * 2.,note * 2.07,.085,"sine",.15,.035)


func play_control(cold: bool, index: int) -> void:
	var cue := _request("control")
	var tone := (162. if cold else 362.) * pow(2.,index/12.)
	_add_voice(cue,tone*.93,tone,.11,"triangle",.22)
	_add_voice(cue,tone*2.,tone*2.,.07,"sine",.14,.04)


func play_valve(cold: bool) -> void:
	var cue := _request("valve")
	# A latch click sits in front of the slower air or force-field envelope.
	_add_voice(cue,630.,184.,.037,"triangle",.12)
	if cold:
		_add_voice(cue,385.,89.,.42,"triangle",.19)
		if foley.play("rustle"):
			_started(cue)
	else:
		_add_voice(cue,240.,960.,.36,"sine",.20)
		_add_voice(cue,482.,690.,.56,"triangle",.14,.12)


func play_dispatch(launch: bool) -> void:
	var cue := _request("dispatch")
	if launch:
		_add_voice(cue,85.,630.,.72,"triangle",.21)
		_add_voice(cue,184.,1120.,.58,"sine",.11,.14)
	else:
		if foley.play("belt"):
			_started(cue)
		_add_voice(cue,172.,82.,.30,"triangle",.21)
	_add_voice(cue,523.25,523.25,.18,"sine",.20,.39)
	_add_voice(cue,784.,784.,.32,"sine",.19,.54)


func play_scan() -> void:
	var cue := _request("scan")
	if not _play_clip(cue,"scan", -10., 1.0, 1.0):
		_add_voice(cue,880.,880.,.06,"sine",.18)
		_add_voice(cue,1318.5,1318.5,.10,"sine",.18,.06)


func play_ping() -> void:
	var cue := _request("ping")
	if _play_clip(cue,"ping", -4.5, 0.98, 1.03):
		return
	_add_voice(cue,880.0, 880.0, 0.06, "sine", 0.18, 0.0)
	_add_voice(cue,1318.5, 1318.5, 0.10, "sine", 0.18, 0.06)


func play_collapse() -> void:
	var cue := _request("collapse")
	if _play_clip(cue,"collapse", -6.5 if _speaking else -2.5, 0.96, 1.04):
		return
	_add_voice(cue,420.0, 95.0, 0.32, "square", 0.18, 0.0)
	_add_voice(cue,220.0, 60.0, 0.28, "noise", 0.16, 0.04)


func play_victory() -> void:
	var cue := _request("victory")
	if _play_clip(cue,"victory", -11. if _speaking else -2.0, 1.0, 1.0):
		return
	var notes: Array = [523.25, 659.25, 783.99, 1046.5, 1318.51]
	for i in range(notes.size()):
		_add_voice(cue,notes[i], notes[i], 0.22 if i == 4 else 0.10, "triangle", 0.22, i * 0.09)


func play_overlord_decree() -> void:
	var cue := _request("overlord_decree")
	# Leave the first line clear of the existing 1.6-second vocal sting.
	if _speaking:
		_add_voice(cue,658.,659.,.068,"sine",.1)
		_add_voice(cue,985.,988.,.084,"sine",.075,.045)
		return
	if _play_clip(cue,"overlord", -11., 0.98, 1.02):
		return
	_add_voice(cue,220.0, 330.0, 0.14, "square", 0.16, 0.0)
	_add_voice(cue,330.0, 260.0, 0.14, "triangle", 0.18, 0.12)
	_add_voice(cue,440.0, 587.33, 0.22, "triangle", 0.20, 0.24)

