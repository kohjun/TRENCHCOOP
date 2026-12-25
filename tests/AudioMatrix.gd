extends Node

# Real-time AudioServer test. Capture only the game's internal mix. A fixed
# voice packet uses the receiving path without a microphone or remote peers.
const CALLS := {
	"click":[[]], "focus":[[]], "call":[[0],[1],[2]], "unsteady":[[]],
	"mishap":[[0],[1],[2],[3],[4],[5],[6],[7],[8]],
	"spill":[[]], "stomp":[[]],
	"skid":[[]], "cart":[[]], "stamp":[[1],[5]], "countdown":[[7],[3]],
	"step":[[false],[true]], "wobble":[[]], "slip":[[]], "denied":[[]],
	"suspicion_alert":[[]], "verdict":[[false],[true]], "review_tick":[[0],[2]],
	"control":[[true,2],[false,1]], "valve":[[true],[false]], "dispatch":[[false],[true]],
	"scan":[[]], "ping":[[]], "collapse":[[]], "victory":[[]], "overlord_decree":[[]]
}
var capture := AudioEffectCapture.new()
var failed := false
var fx = SoundFX
var score = SoundFX.score
var cases := 0
var variants := 0


func check(value: bool, reason: String) -> void:
	if not value:
		failed = true
		push_error("FAIL AudioMatrix " + reason)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func peak(seconds: float) -> float:
	await wait(seconds)
	var frames := capture.get_buffer(capture.get_frames_available())
	check(frames.size() > 1000,"no audio frames")
	var high := 0.
	for sample in frames:
		high = maxf(high,maxf(absf(sample.x),absf(sample.y)))
	return high


func isolate(seconds := .24) -> void:
	fx.reset_effects()
	# Allow the procedural generator's buffered samples to drain.
	await wait(seconds)
	capture.clear_buffer()


func measure(key: String, args: Array) -> void:
	var direct := key.begins_with("foley:")
	await isolate(.12 if direct else .24)
	var before: int = fx.event_stats().get(key,{}).get("played",0)
	if direct:
		fx.foley.play(key.trim_prefix("foley:"),args[0])
		variants += 1
	else:
		fx.callv("play_"+key,args)
		cases += 1
	var high := await peak(.21 if direct else .36)
	var played: int = fx.event_stats().get(key,{}).get("played",0)
	print("OUTPUT ",key," ",args," peak=",high," played_delta=",played-before)
	check(played == before+1 and high > .0005 and high < 1.,"inaudible, clipping or uncounted "+key)


func interactions() -> void:
	for method in fx.get_script().get_script_method_list():
		var key := String(method.name)
		if key.begins_with("play_"):
			check(CALLS.has(key.trim_prefix("play_")),"missing public API "+key)
	check(fx.get_loaded_clip_count() == fx.CLIP_FILES.size(),"recorded accents")
	fx.clear_event_stats()
	for key in CALLS:
		for args in CALLS[key]:
			await measure(key,args)
	for key in fx.foley.VARIANTS:
		for variant in fx.foley.VARIANTS[key]:
			await measure("foley:"+key,[variant])
	await isolate()
	fx.play_suspicion_alert()
	fx.play_suspicion_alert()
	fx.foley.play("coat")
	fx.foley.play("coat")
	for key in ["suspicion_alert","foley:coat"]:
		check(fx.event_stats()[key].suppressed == 1,"cooldown "+key)
	fx.set_gain("effects",0.)
	await isolate()
	for key in CALLS:
		fx.callv("play_"+key,CALLS[key][0])
	for key in fx.foley.VARIANTS:
		fx.foley.play(key)
	check(await peak(.27)<.0001,"effects slider silence")
	fx.set_gain("effects",1.)
	print("MATRIX methods=",CALLS.size()," cases=",cases," foley=",fx.foley.VARIANTS.size(),
		" variants=",variants," recorded=",fx.get_loaded_clip_count())


func blips() -> void:
	var voice = fx.blip
	fx.set_dialogue(true,true)
	voice.reset_line()
	for letter in " .!?~\n\t,，。…-🙂":
		fx.speak_letter("누리",letter)
	check(not voice.playing and voice._letters == 0,"punctuation")
	var last := 0
	var pitches := {}
	for speaker in voice.VOICES:
		await wait(.065)
		capture.clear_buffer()
		voice.reset_line()
		fx.speak_letter(speaker,"A")
		var first: int = voice._next_usec
		var pitch: float = voice.pitch_scale
		check(voice.playing and voice.stream in voice._bank[speaker],"speaker assignment")
		check(first-last >= 46000 and voice.COOLDOWN_USEC == 46000,"cooldown")
		check(absf(pitch-1.)<=.071 and voice.max_polyphony == 1,"pitch or overlap")
		check(is_equal_approx(voice.stream.get_length(),.04),"40 ms buffer")
		for letter in "BCDEFGHIJK":
			fx.speak_letter(speaker,letter)
		check(voice._next_usec == first,"fast text overlap")
		last = first
		pitches[pitch] = true
		var high := await peak(.116)
		print("BLIP ",speaker," Hz=",voice.VOICES[speaker][0]," ms=",voice.stream.get_length()*1000.,
			" pitch=",pitch," peak=",high," cooldown_us=",voice.COOLDOWN_USEC)
		check(high>.001,"no blip")
	check(pitches.size()>1,"pitch variation")
	fx.set_gain("effects",0.)
	voice.reset_line()
	fx.speak_letter("누리","아")
	check(not voice.playing,"muted blip")
	fx.set_gain("effects",1.)
	fx.set_dialogue(false)
	for key in fx.event_stats():
		var row: Dictionary = fx.event_stats()[key]
		print("EVENT ",key," ",row)
		check(row.requested==row.played+row.muted+row.suppressed and row.played>0 and row.layers>=row.played,
			"event accounting "+key)
		check(row.muted>0,"mute not counted "+key)


func gains() -> void:
	await isolate()
	fx.foley.play("buckle")
	var full := await peak(.21)
	fx.set_gain("effects",.25)
	await isolate()
	fx.foley.play("buckle")
	var quiet := await peak(.21)
	check(full>.001 and absf(quiet/full-.25)<.015,"quarter gain measured on foley")
	fx.set_master_gain(.5)
	check(absf(AudioServer.get_bus_volume_db(0)-linear_to_db(.5))<.01,"master dB")
	print("MIX master_half_db=",AudioServer.get_bus_volume_db(0)," effects_full=",full," effects_quarter=",quiet)
	fx.set_master_gain(0.)
	check(AudioServer.is_bus_mute(0),"zero master")
	fx.set_master_gain(1.)
	check(not AudioServer.is_bus_mute(0),"master restore")
	fx.set_gain("effects",1.)
	fx.set_gain("music",.5)
	fx.bgm_enabled = true
	await wait(.8)
	check(absf(score.player.volume_db-score.LEVEL_DB-linear_to_db(.5))<.02,"music slider")
	fx.set_gain("music",0.)
	await isolate()
	check(await peak(.28)<.0001,"music silent")
	fx.set_gain("music",1.)
	check(await peak(.35)>.001,"music restored")
	fx.toggle_mute()
	check(AudioServer.is_bus_mute(0) and score.player.stream_paused,"mute")
	fx.toggle_mute()
	check(not AudioServer.is_bus_mute(0) and not score.player.stream_paused,"unmute")
	check(await peak(.33)>.001,"music resumed")

func transitions() -> void:
	var stream = score.player.get_stream_playback()
	for scene in ["lobby","tailor","sneak","till","jury","escape","depot","orbit","loss","win","lobby"]:
		var prior: String = score.SCENES[score.scene_name()]
		score.enter(scene)
		var part: String = score.SCENES[scene]
		if prior != part:
			score.tick(score._fade_seconds*.5,0.,false)
			check(score.weight(prior)>0. and score.weight(part)>0.,"transition "+scene)
		score.tick(1.5,0.,false)
		capture.clear_buffer()
		var high := await peak(.31)
		var db: float = score._music.get_sync_stream_volume(score.PARTS.find(part))
		print("BGM ",scene," part=",part," stem_db=",db," output=",high," playback_s=",score.player.get_playback_position())
		check(db > -11. and high>.001 and high<1.,"no scene audio "+scene)
		check(score.player.get_stream_playback()==stream and score.scene_name()==scene,"uninterrupted "+scene)
		if scene=="sneak":
			fx.play_wobble()
			await wait(.20)
			var bump: float = score.weight("pulse")
			await wait(1.45)
			check(bump>.05 and score.weight("pulse")<.01,"encounter transient")
			for danger in [0,55,100,0]:
				fx.set_suspicion_tension(danger)
				score.tick(1.5,0.,false)
				var pulse: float = score.weight("pulse")
				var chase: float = score.weight("chase")
				print("BGM suspicion=",danger," pulse=",pulse," chase=",chase," transient_peak=",bump)
				check((pulse>.7)==(danger>=55) and (chase>.7)==(danger==100),"danger layers")
		if scene=="jury":
			score.judge(1.)
			score.encounter(1.)
			score.tick(.5,0.,false)
			check(score.weight("chase")==0. and score.weight("pulse")==0. and absf(score.weight("jury")-.27)<.01,"neutral verdict")
			print("JURY held=",score.weight("jury"))
	fx.set_dialogue(true,true)
	await wait(.24)
	var speaking: float = score.player.volume_db
	fx.set_dialogue(true,false)
	await wait(.35)
	var reading: float = score.player.volume_db
	fx.set_dialogue(false)
	await wait(.53)
	var clear: float = score.player.volume_db
	var listener := preload("res://scripts/ParcelFoley.gd").new()
	add_child(listener)
	var seat := NetworkManager.local_role
	NetworkManager.local_role = NetworkManager.Role.LEGS
	listener.play_reference(2)
	await wait(.21)
	print("DUCK typing=",speaking," reading=",reading," clear=",clear," clue=",score.player.volume_db)
	check(score.player.volume_db<speaking and speaking<reading and reading<clear,"dialogue and clues")
	await wait(1.45)
	NetworkManager.local_role = seat
	listener.queue_free()


func voice_route() -> void:
	NetworkManager.set_process(false)
	NetworkManager.peer_names = {1:"QA",2:"Remote"}
	NetworkManager.is_solo = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	VoiceChat.set_mode(VoiceChat.Mode.LISTEN)
	VoiceChat.set_voice_volume(.5)
	var samples := PackedVector2Array()
	for i in VoiceChat.BLOCK:
		samples.append(Vector2.ONE*.44*sin(TAU*i/32.))
	var packet := VoiceChat._encode(samples,1.)
	fx.set_gain("effects",0.)
	for i in 4:
		VoiceChat._play(2,packet)
	await wait(.12)
	check(VoiceChat.is_speaking(2) and score.player.volume_db<score.LEVEL_DB-4.,"receive ducking")
	print("VOICE duck=",score.player.volume_db)
	fx.bgm_enabled = false
	VoiceChat.set_voice_volume(0.)
	await isolate()
	VoiceChat._play(2,packet)
	check(VoiceChat._players.is_empty(),"voice slider silence")
	VoiceChat.set_voice_volume(.5)
	for i in 4:
		VoiceChat._play(2,packet)
	var high := await peak(.21)
	print("VOICE loopback_peak=",high," volume=",VoiceChat.voice_volume," music=off effects=0")
	check(high>.05 and high<.3,"decoded remote voice")
	fx.toggle_mute()
	VoiceChat._play(2,packet)
	check(VoiceChat._players.is_empty(),"global mute overrides listeners")
	fx.toggle_mute()
	VoiceChat.set_mode(VoiceChat.Mode.OFF)
	VoiceChat._play(2,packet)
	check(VoiceChat._players.is_empty(),"voice disabled")
	NetworkManager.peer_names.clear()
	NetworkManager.is_solo = true


func mishap_pcm() -> void:
	# Render with the game's oscillators directly. No hardware or profile writes.
	fx._silent = false
	fx.muted = false
	fx.master_gain = 1.
	fx.fx_gain = 1.
	fx._mix()
	fx._fx_rng.seed = 19
	fx.reset_effects()
	var frames := int(fx.MIX_RATE * .5)
	fx._mono.resize(frames)
	var signatures := {}
	for args in CALLS.mishap:
		var card: int = args[0]
		fx.play_mishap(card)
		fx._mono.fill(0.)
		for voice in fx._voices:
			check(fx._render_voice(voice,frames),"long tail %s" % card)
		var high := 0.
		var energy := 0.
		var end := 0
		for frame in frames:
			var sample: float = fx._mono[frame]
			high = maxf(high,absf(sample))
			energy += sample*sample
			if absf(sample) > .0001:
				end = frame
		var rms := sqrt(energy/frames)
		print("MISHAP ",card," layers=",fx._voices.size()," ms=",roundi(end*1000./fx.MIX_RATE),
			" peak=",high," rms=",rms)
		check(high>.06 and high<.36 and rms>.017 and rms<.12,"levels %s" % card)
		signatures[hash(fx._mono)] = true
		fx.reset_effects()
	check(signatures.size()==9,"duplicate cues")
	fx.play_mishap(-1)
	fx.play_mishap(9)
	check(fx._voices.is_empty(),"invalid card")
	for option in ["muted","master_gain","fx_gain"]:
		fx.set(option,true if option=="muted" else 0.)
		for args in CALLS.mishap:
			fx.play_mishap(args[0])
		check(fx._voices.is_empty(),"queued despite "+option)
		fx.set(option,false if option=="muted" else 1.)
	check(fx.event_stats().mishap.muted==27,"muted count")
	if not failed:
		print("PASS 9 mishap cues and 27 mute checks")
	get_tree().quit(1 if failed else 0)


func _ready() -> void:
	if fx._silent and OS.get_cmdline_user_args().has("--mishap-pcm"):
		mishap_pcm()
		return
	if not GameProfile.save_path.ends_with("-qa.cfg") or fx._silent or not score._music:
		push_error("Use tools/goal.ps1 audio in graphical mode with the QA profile and score")
		get_tree().quit(1)
		return
	GameProfile.temporary = true
	if fx.muted:
		fx.toggle_mute()
	fx.set_master_gain(1.)
	fx.set_gain("effects",1.)
	fx.bgm_enabled = false
	capture.buffer_length = 1.
	AudioServer.add_bus_effect(0,capture)
	await wait(.65)
	await interactions()
	await blips()
	await gains()
	await transitions()
	await voice_route()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	fx._stop_audio()
	await wait(.25)
	if not failed:
		print("PASS AudioMatrix calls, mixed samples, timing, state transitions, ducking, mute and routing")
	get_tree().quit(1 if failed else 0)
