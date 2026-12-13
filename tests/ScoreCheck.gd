extends Node

## Real-time output mixed by the dummy driver, with no input device or saves.
var capture := AudioEffectCapture.new()
var failed := false


func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failed = true


func measure() -> float:
	await get_tree().create_timer(.18).timeout
	capture.clear_buffer()
	await get_tree().create_timer(.34).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	check(frames.size()>2000,"no mixer frames")
	var peak := 0.
	for s in frames:
		peak = maxf(peak,maxf(absf(s.x),absf(s.y)))
	return peak


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	var score = SoundFX.score
	AudioServer.set_bus_mute(0,false)
	AudioServer.set_bus_volume_db(0,0.)
	capture.buffer_length = 1.
	AudioServer.add_bus_effect(0,capture)
	score.load_parts(SoundFX._backup_loop)
	score.mix_gain(1.,true)
	var bank := score.player.stream as AudioStreamSynchronized
	if not bank:
		push_error("missing arrangements")
		get_tree().quit(1)
		return
	check(await measure() > .002,"lobby audible")
	bank.set_sync_stream_volume(0,-80.)
	check(await measure() < .0001,"live stem faders silence the lobby")
	bank.set_sync_stream_volume(0,0.)
	for scene in ["tailor","sneak","till","jury","escape","depot","orbit","win","loss","lobby"]:
		score.enter(scene)
		score.tick(1.,0.,false)
		var peak := await measure()
		print(scene," peak ",peak)
		check(peak>.002 and peak<.95,"bad mix "+scene)
		if scene in ["depot","orbit"]:
			check(score.weight(scene)>.98 and score.weight("sneak")<.01,"dedicated level score")
			score.suspicion(55.)
			score.tick(.5,0.,false)
			check(score.weight("pulse")>.7 and score.weight(scene)>.8,"hazards build over stage music")
		if scene=="sneak":
			score.suspicion(99.)
			score.tick(1.,0.,false)
			check(score.weight("chase")>.8 and score.weight("pulse")>.8,"both layers")
			score.listen_for_clue(1.)
			score.tick(.2,0.,true)
			check(score.player.volume_db < -17.,"clue over chat and music")
		if scene=="jury":
			score.judge(1.)
			score.tick(.25,0.,false)
			check(absf(score.weight("jury")-.27)<.01,"hold for late announcement")
			score.enter("escape")
			score.tick(.01,0.,false)
			check(score.weight("jury")<=.271,"no jump before cadence")
	score.mix_gain(0.,true)
	check(await measure()<.0001,"zero music gain")
	score.mix_gain(.85,true)
	check(await measure()>.002,"music restored")
	score.mix_gain(1.,false)
	check(await measure()<.0001,"disabled")
	score.mix_gain(1.,true)
	check(await measure()>.002,"re-enabled")
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	score.shutdown()
	bank = null
	# Give the audio thread time to retire the nine PCM playbacks.
	await get_tree().create_timer(.3).timeout
	if not failed:
		print("PASS live synchronized mix, crossfades, layers, cue space and recovery")
	get_tree().quit(1 if failed else 0)
