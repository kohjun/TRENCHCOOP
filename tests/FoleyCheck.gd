extends Node

# Inspect the generated PCM without an audio driver. -- --listen exports a reel.
func _ready() -> void:
	var sounds := preload("res://scripts/InteractionSounds.gd").new()
	add_child(sounds)
	var reel := PackedByteArray()
	var variants := 0
	for event in sounds.VARIANTS:
		for v in sounds.VARIANTS[event]:
			var sound := sounds._clip(event,v)
			var pcm := sound.data
			var peak := 0
			for i in pcm.size()/2:
				peak = maxi(peak,absi(pcm.decode_s16(i*2)))
			if (peak<800 or peak>=20643 or sound.get_length()>.65 or
					pcm.decode_s16(0)!=0 or pcm.decode_s16(pcm.size()-2)!=0 or
					sound!=sounds._clip(event,v)):
				push_error("Invalid one-shot %s/%s peak=%s"%[event,v,peak])
				get_tree().quit(1)
				return
			variants += 1
			reel.append_array(pcm)
			reel.resize(reel.size()+sounds.RATE/4)
	if OS.get_cmdline_user_args().has("--listen"):
		var output := AudioStreamWAV.new()
		output.mix_rate = sounds.RATE
		output.format = AudioStreamWAV.FORMAT_16_BITS
		output.data = reel
		output.save_to_wav("res://.shots/foley-reel.wav")
	sounds.set_mix(.5)
	for player in sounds._players:
		if not is_equal_approx(player.volume_linear,.5):
			push_error("pool mix")
			get_tree().quit(1)
			return
	sounds.set_mix(0.)
	sounds._enabled = true # Exercise the real pool through Godot's dummy driver.
	sounds.play("step")
	if not sounds._due.is_empty():
		push_error("Muted events must not queue")
		get_tree().quit(1)
		return
	sounds.set_mix(.9)
	await get_tree().create_timer(.06).timeout
	sounds.play("rustle")
	sounds.play("rustle")
	if not sounds._players[0].playing or sounds._players[1].playing:
		push_error("Rustle cooldown")
		get_tree().quit(1)
		return
	for event in sounds.VARIANTS:
		sounds.play(event,99)
	await get_tree().create_timer(.06).timeout
	sounds.clear()
	for player in sounds._players:
		if player.playing:
			push_error("Transition must stop tails")
			get_tree().quit(1)
			return
	await get_tree().create_timer(.15).timeout
	print("PASS ",sounds.VARIANTS.size()," interaction sounds, ",variants," distinct cached variants")
	get_tree().quit()
