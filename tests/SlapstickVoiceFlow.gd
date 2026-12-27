extends Node

## Quantitative verification for the per-role Coat Voice Filter DSP and
## suspicion-driven disguise breakdown / slapstick comedy poses.
const Voice = preload("res://scripts/VoiceChat.gd")
const Pose = preload("res://scripts/ComicPose.gd")
@onready var game = $Main
@onready var rig = game.rig
var failures := 0
var checks := 0
var _tiers: Array[int] = []


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error("FAIL " + message)
		failures += 1


func _rms(frames: PackedVector2Array) -> float:
	if frames.is_empty():
		return 0.
	var total := 0.
	for f in frames:
		total += f.x * f.x
	return sqrt(total / float(frames.size()))


func _tone(hz: float, role: int) -> float:
	var state := [0., 0., 0.]
	var phase := 0.
	var step := TAU * hz / float(Voice.RATE)
	var out := PackedVector2Array()
	for _block in 5:
		var src := PackedVector2Array()
		src.resize(Voice.BLOCK)
		for i in Voice.BLOCK:
			var s := .65 * sin(phase)
			phase += step
			src[i] = Vector2(s, s)
		out = Voice.filter_frames(src, role, state)
	var ref_rms := .65 / sqrt(2.)
	return _rms(out) / ref_rms


func _dt(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _ready() -> void:
	run.call_deferred()


func run() -> void:
	# 1. Coat Voice Filter DSP spectral attenuation & speech-band intelligibility.
	var hi_head := _tone(3200., 0)
	var hi_arms := _tone(3200., 1)
	var hi_legs := _tone(3200., 2)
	var lo_arms := _tone(300., 1)
	var lo_legs := _tone(300., 2)
	check(absf(hi_head - 1.) < .02, "Head voice passes unfiltered")
	check(hi_arms < .55 and hi_legs < .35 and hi_legs < hi_arms, "Arms/Legs high frequencies muffled in order")
	check(lo_arms > .75 and lo_legs > .70, "Arms/Legs speech fundamental stays intelligible")

	# Setting toggle persistence in isolated profile.
	var old_path := GameProfile.save_path
	GameProfile.save_path = "res://.tmp/slapstick-voice-qa.cfg"
	GameProfile.temporary = false
	VoiceChat.set_coat_filter(false)
	check(not VoiceChat.coat_filter and VoiceChat._dsp.is_empty(), "coat_filter disables cleanly")
	var cfg := ConfigFile.new()
	check(cfg.load(GameProfile.save_path) == OK and not bool(cfg.get_value("options", "coat_filter", true)), "coat_filter=false persisted")
	VoiceChat.set_coat_filter(true)
	check(VoiceChat.coat_filter, "coat_filter re-enables cleanly")
	GameProfile.save_path = old_path
	GameProfile.temporary = true

	# 2. Disguise breakdown tiers, exterior buttons, antennae, and sweat VFX.
	NetworkManager.start_solo(0, false)
	await _dt(6)
	game.dev_freeze_suspicion = true
	game.departed = true
	rig.disguise_breakdown.connect(func(tier: int, _pos: Vector3): _tiers.append(tier))
	check(rig.breakdown_tier == 0, "starts calm at tier 0")
	check(rig._coat_buttons.size() == 2 and rig._coat_buttons[0].visible and rig._coat_buttons[1].visible, "both exterior buttons intact")
	check(rig._antennae.size() == 2 and not rig._antennae[0].visible, "antennae retracted when calm")

	game.suspicion = 55.
	await _dt(6)
	check(rig.breakdown_tier == 1 and _tiers == [1], "50%+ triggers breakdown tier 1")
	check(not rig._coat_buttons[0].visible and rig._coat_buttons[1].visible, "first coat button popped")
	check(rig._antennae[0].visible, "antennae peek out under brim at 55%")

	# Hysteresis check: dipping to 44% must not re-pop on rising to 52%.
	game.suspicion = 44.
	await _dt(3)
	check(rig.breakdown_tier == 1 and _tiers == [1], "hysteresis holds tier 1 above 40%")

	game.suspicion = 88.
	await _dt(12)
	check(rig.breakdown_tier == 2 and _tiers == [1, 2], "80%+ triggers breakdown tier 2")
	check(not rig._coat_buttons[0].visible and not rig._coat_buttons[1].visible, "both coat buttons popped at panic")
	check(rig._antennae[0].visible and rig._antennae[0].scale.y > .75, "antennae fully popped at 88%")
	check(VfxManager.pool_stats().dropped == 0, "slapstick VFX pools stay bounded without drops")

	game.suspicion = 20.
	await _dt(6)
	check(rig.breakdown_tier == 0 and rig._coat_buttons[0].visible and rig._coat_buttons[1].visible, "calm recovery restores buttons")
	check(not rig._antennae[0].visible, "calm recovery retracts antennae")

	# 3. Slapstick ComicPose tumble & reject animations + reduce_motion compliance.
	for ev in ["tumble", "reject"]:
		var pose := Pose.new()
		pose.start(ev)
		var peak_hop := 0.
		var peak_squash := 0.
		for _f in 30:
			pose.advance(1. / 60., Vector2.ZERO, Vector2.ZERO, 0.)
			peak_hop = maxf(peak_hop, pose.hop)
			peak_squash = maxf(peak_squash, absf(pose.squash))
		check(peak_hop > .25 and peak_squash > .45, "ComicPose %s produces lively secondary motion" % ev)

	rig.set_reduce_motion(true)
	game.suspicion = 90.
	await _dt(8)
	check(rig._sweat_cd == 0. and rig._shake_amount == 0., "reduce_motion suppresses panic sweat and camera shake")
	VfxManager.clear_transients()
	check(VfxManager.pool_stats().active == 0, "pooled VFX retired cleanly")

	print("SLAPSTICK_VOICE hi=%.3f/%.3f/%.3f lo=%.3f/%.3f checks=%d failures=%d" % [
		hi_head, hi_arms, hi_legs, lo_arms, lo_legs, checks, failures])
	if failures == 0:
		print("PASS SlapstickVoiceFlow")
	get_tree().quit(1 if failures > 0 else 0)
