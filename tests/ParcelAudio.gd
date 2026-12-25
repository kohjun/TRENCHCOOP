extends Node

## Run headless. Check generated PCM directly and use the dummy output driver
## to exercise the real mixer path, including the local listening gate.
var foley := preload("res://scripts/ParcelFoley.gd").new()
var failed := false
var starts := 0
var clips := 0


func check(ok: bool, why: String) -> void:
	if not ok:
		push_error("FAIL ParcelAudio " + why)
		failed = true


func inspect_clip(id: int, action: String, echo_id := 0) -> PackedFloat32Array:
	var clip := foley._clip(id,action,echo_id)
	check(foley._clip(id,action,echo_id) == clip,"uncached "+action)
	var pcm := clip.data
	var frames := pcm.size() >> 1
	var high := 0
	var energy := 0.
	for i in frames:
		var sample := pcm.decode_s16(2*i)
		high = maxi(high,absi(sample))
		energy += sample*sample
	var rms := sqrt(energy/frames)/32767.
	check(high <= 9831 and rms > .012 and rms < .063,"level %s/%d peak=%d rms=%.5f" % [action,id,high,rms])
	check(pcm.decode_s16(0)==0 and pcm.decode_s16(pcm.size()-2)==0,"nonzero endpoints "+action)
	clips += 1
	var unit := PackedFloat32Array()
	if action in ["shake","reference"]:
		check(clip.get_length()<.42,"cue overlaps next gesture")
		unit.resize(frames)
		var norm := sqrt(energy)
		for i in frames:
			unit[i] = pcm.decode_s16(2*i)/norm
	return unit


func compare_shakes() -> void:
	var refs: Array[PackedFloat32Array] = []
	var closest := 0.
	var weakest := 1.
	var shakes := {}
	for id in 6:
		refs.append(inspect_clip(id,"reference"))
	for sku in 72:
		for echo_id in 6:
			var shake := inspect_clip(sku,"shake",echo_id)
			shakes[hash(shake)] = true
			# Normalized cross-correlation on the final PCM at the same onset.
			# Compare each shake against every isolated sound, zero-padding tails.
			for ref_id in 6:
				var reference := refs[ref_id]
				var score := 0.
				for i in mini(shake.size(),reference.size()):
					score += shake[i]*reference[i]
				if ref_id == echo_id:
					weakest = minf(score,weakest)
					check(score<.99,"contents lost")
				else:
					closest = maxf(absf(score),closest)
	check(weakest>.85 and closest<.36,"ambiguous reference")
	check(shakes.size()==432,"repeated shake")
	print("PARCEL PCM ",clips," cached clips, ",shakes.size()," shakes, lowest match=",weakest," highest other=",closest)


func wait_for_mixer(milliseconds: int) -> void:
	# The dummy audio thread keeps wall time even under --fixed-fps.
	var end := Time.get_ticks_msec()+milliseconds
	while Time.get_ticks_msec()<end:
		await get_tree().process_frame
		OS.delay_msec(4)


func overlapping_shakes() -> void:
	var before := starts
	foley.play_reference(1)
	foley.play(17,"shake",.25,1.,3)
	foley.play(18,"shake",1.,1.,5)
	check(starts==before+1,"shake interrupted reference")
	await wait_for_mixer(610)
	var voice := foley._players[0]
	check(starts==before+2 and voice.stream==foley._clip(17,"shake",3),"first shake lost or duplicated")
	check(is_equal_approx(voice.get_meta("gain"),.5),"queued gain")
	foley.stop_all()
	for change_role in [false,true]:
		foley.play_reference(1)
		foley.play(17,"shake",.7,1.,2)
		check(foley._after_reference.is_valid(),"missing pending shake")
		if change_role:
			NetworkManager.local_role = NetworkManager.Role.HEAD
		else:
			foley.stop_all() # Drop or change item.
		await get_tree().process_frame
		await get_tree().process_frame
		check(not foley._after_reference.is_valid() and not voice.playing,"stale shake")
		NetworkManager.local_role = NetworkManager.Role.LEGS
	check(starts==before+4,"canceled shake played")


func mixed_output() -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.
	AudioServer.add_bus_effect(0,capture)
	for role in 3:
		NetworkManager.local_role = role
		capture.clear_buffer()
		foley.play(23,"shake",1.,1.,5)
		await wait_for_mixer(570)
		var frames := capture.get_buffer(capture.get_frames_available())
		check(frames.size()>1000,"missing mixer frames")
		var peak := 0.
		for frame in frames:
			peak = maxf(peak,absf(frame.x))
		print("PARCEL MIX role=",role," frames=",frames.size()," peak=",peak)
		check(peak>.01 and peak<1. if role==2 else peak==0.,"mixed role %d" % role)
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)


func _ready() -> void:
	add_child(foley)
	foley.triggered.connect(func(_action,started):
		if started:
			starts += 1)
	for id in 72:
		for action in ["tap","rub","turn","lift","press","release"]:
			inspect_clip(id,action)
	compare_shakes()
	for role in [NetworkManager.Role.HEAD,NetworkManager.Role.ARMS]:
		NetworkManager.local_role = role
		foley.play(0,"rub",1.)
		foley.play_reference(1)
	NetworkManager.local_role = NetworkManager.Role.LEGS
	for key in ["muted","master_gain","fx_gain"]:
		SoundFX.set(key,true if key=="muted" else 0.)
		foley.play(0,"shake",1.)
		SoundFX.set(key,false if key=="muted" else 1.)
	foley.play(-1,"shake",1.)
	foley.play(72,"shake",1.)
	foley.play(17,"shake",1.,1.,6)
	foley.play_reference(-1)
	foley.play_reference(6)
	foley.play(0,"bad",1.)
	foley.play(0,"lift",NAN)
	check(starts==0,"wrong role, silenced or invalid sound started")
	foley.play(1,"shake",.6,1.,4)
	foley.play(1,"rub",1.)
	foley.play(1,"shake",.6)
	check(starts==1,"interference during a shake")
	NetworkManager.local_role = NetworkManager.Role.HEAD
	await get_tree().process_frame
	await get_tree().process_frame
	check(not foley._players[0].playing,"role change left a tail")
	NetworkManager.local_role = NetworkManager.Role.LEGS
	foley.play_reference(1)
	check(starts==2 and foley._players[0].playing,"inaudible reference")
	foley.stop_all()
	foley.play(17,"lift",.7)
	foley.play(17,"shake",1.)
	check(starts==4,"active gesture blocked the shake")
	foley.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	for player in foley._players:
		check(not player.playing,"lost focus")
	await overlapping_shakes()
	await wait_for_mixer(190)
	if "--parcel-mix" in OS.get_cmdline_user_args():
		await mixed_output()
	if not failed:
		print("PASS ParcelAudio roles, six resonances, mix and focus")
	get_tree().quit(1 if failed else 0)
