extends Node

## Verify guest snapshot jitter smoothing, teleport snapping, and 120Hz sub-tick
## visual interpolation without compromising 60Hz physical capsule positions.
const RigScript = preload("res://scripts/TrenchcoatRig.gd")
const DT := 1.0 / 60.0
var checks := 0
var failed := false


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error("FAIL NetInterpFlow " + reason)


func _std(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var mean := 0.0
	for v in values:
		mean += v
	mean /= values.size()
	var variance := 0.0
	for v in values:
		var d := v - mean
		variance += d * d
	return sqrt(variance / values.size())


func _ready() -> void:
	if not GameProfile.temporary or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	var rig := RigScript.new()
	add_child(rig)
	rig.reset_rig(Vector3(0.0, 0.1, 8.0))
	rig.round_id = 77
	rig.active = true
	NetworkManager.is_solo = false
	NetworkManager.local_role = NetworkManager.Role.ARMS
	NetworkManager.peer_roles = {1: NetworkManager.Role.LEGS, 2: NetworkManager.Role.ARMS}

	# 1. First packet & large teleport (>1.2m) snap both logical and visual positions on the exact tick.
	rig._apply_sync_state(77, Vector3(0.0, 0.1, 8.0), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, 0.0, 100000)
	_check(rig.visual_position().distance_to(Vector3(0.0, 0.1, 8.0)) < 0.0001, "initial snap")
	rig._apply_sync_state(77, Vector3(4.5, 0.1, 2.0), 1.1, 0.0, 0.0, 0.0, 0.52, 0.52, 0.0, false, 0.4, 200000)
	_check(rig.global_position.distance_to(Vector3(4.5, 0.1, 2.0)) < 0.0001, "logical teleport snap")
	_check(rig.visual_position().distance_to(Vector3(4.5, 0.1, 2.0)) < 0.0001, "visual teleport snap")
	_check(is_equal_approx(rig.rotation.y, 1.1) and rig.height_stance == "high", "immediate authoritative stance")

	# 2. Simulate 180 ticks (3.0s) of 4.2 m/s host travel under realistic WAN packet
	# jitter (1..3 tick stalls followed by burst delivery and 10% packet drop).
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var host_pos := Vector3(4.5, 0.1, 2.0)
	var host_yaw := 1.1
	var raw_steps := PackedFloat64Array()
	var smooth_steps := PackedFloat64Array()
	var queue: Array[Dictionary] = []
	var max_raw_jump := 0.0
	var max_smooth_jump := 0.0

	for tick in 180:
		var now_usec := 300000 + tick * 16667
		host_yaw += 0.35 * DT
		var fwd := Vector3(-sin(host_yaw), 0.0, -cos(host_yaw))
		host_pos += fwd * (4.2 * DT)
		if rng.randf() >= 0.10:
			var delay_ticks := 0
			var roll := rng.randf()
			if roll > 0.72:
				delay_ticks = 2
			elif roll > 0.45:
				delay_ticks = 1
			queue.append({"due": tick + delay_ticks, "pos": host_pos, "yaw": host_yaw, "usec": now_usec})
		var delivered := 0
		var remain: Array[Dictionary] = []
		for pkt in queue:
			if int(pkt.due) <= tick:
				rig._apply_sync_state(77, pkt.pos, pkt.yaw, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, 0.25, int(pkt.usec) + delivered * 1000)
				delivered += 1
			else:
				remain.append(pkt)
		queue = remain
		var prev_smooth := rig.visual_position()
		rig._prev_phys_pos = prev_smooth
		rig._prev_phys_yaw = rig._smooth_yaw
		rig._step_guest_snapshot(DT)
		if tick >= 10:
			var raw_step := 0.0 if delivered == 0 else (4.2 * DT * delivered)
			var smooth_step := rig.visual_position().distance_to(prev_smooth)
			raw_steps.append(raw_step)
			smooth_steps.append(smooth_step)
			max_raw_jump = maxf(max_raw_jump, raw_step)
			max_smooth_jump = maxf(max_smooth_jump, smooth_step)

	var raw_jitter := _std(raw_steps)
	var smooth_jitter := _std(smooth_steps)
	print("NET_INTERP raw_std=", snappedf(raw_jitter, 0.0001), " smooth_std=", snappedf(smooth_jitter, 0.0001),
		" max_raw=", snappedf(max_raw_jump, 0.0001), " max_smooth=", snappedf(max_smooth_jump, 0.0001))
	_check(smooth_jitter < raw_jitter * 0.45, "jitter standard deviation reduced by >55%")
	_check(max_smooth_jump < max_raw_jump * 0.70, "burst frame jump suppressed")

	# 3. Convergence when the host stops: settle within 3mm in 0.35s without overshoot.
	var stop_pos := host_pos
	for tick in 22:
		var now_usec := 3400000 + tick * 16667
		rig._apply_sync_state(77, stop_pos, host_yaw, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, 0.25, now_usec)
		rig._step_guest_snapshot(DT)
	var settle_err := rig.visual_position().distance_to(stop_pos)
	print("NET_INTERP settle_err_m=", snappedf(settle_err, 0.0001))
	_check(settle_err < 0.003, "clean stop convergence")

	# 4. 120Hz sub-tick visual interpolation moves _body_pivot halfway on intermediate render frames
	# and immediately resets cleanly on an external scripted move.
	NetworkManager.is_solo = true
	var p0 := Vector3(1.0, 0.1, 4.0)
	var p1 := Vector3(1.0, 0.1, 3.9)
	rig.global_position = p1
	rig.rotation.y = 0.4
	rig._smooth_pos = p1
	rig._smooth_yaw = 0.4
	rig._prev_phys_pos = p0
	rig._prev_phys_yaw = 0.2
	rig._last_sim_pos = p1
	rig._last_sim_yaw = 0.4
	rig._apply_render_interpolation(0.5)
	_check(rig.visual_position().distance_to(p0.lerp(p1, 0.5)) < 0.0001, "120Hz midpoint position")
	_check(absf(wrapf(rig._body_pivot.global_rotation.y - 0.3, -PI, PI)) < 0.0001, "120Hz midpoint yaw")
	# External scripted move cancels sub-tick lag immediately.
	rig.global_position = Vector3(2.0, 0.1, 1.0)
	rig._apply_render_interpolation(0.5)
	_check(rig._body_pivot.position.is_zero_approx(), "external move snaps visual pivot")

	NetworkManager.peer_roles.clear()
	NetworkManager.is_solo = true
	rig.free()
	if not failed:
		print("PASS NetInterpFlow checks=", checks)
	get_tree().quit(1 if failed else 0)
