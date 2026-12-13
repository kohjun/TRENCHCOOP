extends "res://tests/UIFlow.gd"

# Isolated QA profile. Use the real booth collision, physics ticks and views.
func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"), "QA only")
	await wait(.4)
	NetworkManager.start_solo(2)
	await wait(.42)
	rig.set_reduce_motion(false)
	rig.position = Vector3(0.,.05,9.65)
	rig.rotation.y = PI
	await wait(.15)
	edge(KEY_W,true)
	for tick in 100:
		await get_tree().physics_frame
		if rig._hit_hold > 0.:
			break
	edge(KEY_W,false)
	check(rig._bump_cd > 0. and rig.is_on_wall() and rig._shake_amount > .03, "real impact")
	var pose: float = rig._time
	var clock: float = main.elapsed_sec
	var z: float = rig.position.z
	var pitch: float = rig.cam_legs.rotation.x
	var frozen := 0
	var rebound := 0.
	var tilt := 0.
	edge(KEY_S,true)
	for i in 25:
		if rig._time == pose:
			frozen += 1
		rebound = maxf(rebound,rig._recoil.x)
		tilt = maxf(tilt,absf(rig.cam_legs.rotation.x-pitch))
		await get_tree().physics_frame
	edge(KEY_S,false)
	print("IMPACT ticks=",frozen," hz=",Engine.physics_ticks_per_second,
		" recoil=",rebound," tilt_rad=",tilt," travel=",z-rig.position.z," elapsed=",main.elapsed_sec-clock)
	check(frozen == 3 and rebound > .015 and tilt > .01,"contact, recoil and camera response")
	check(z-rig.position.z > .2 and main.elapsed_sec-clock > .33 and Engine.time_scale == 1.,"live input and timer")
	check(rig._shake_amount == 0. and rig._recoil.is_zero_approx() and rig._hit_hold == 0.,"settled")
	main._on_npc_became_alert(main.mart.staff_npcs[1])
	check(rig._hit_hold > 0. and rig._hit_hold < .02,"shorter patrol cue")
	rig.set_reduce_motion(true)
	rig.impact(1.)
	check(rig._shake_amount == 0. and rig._fov_kick == 0. and rig._hit_hold == 0. and rig._rebound_time == 0.,"reduce motion")
	rig.set_reduce_motion(false)
	for stage in [2,3]:
		main._rpc_begin_match(330+stage,stage-1,stage,0.,58)
		await wait(.24)
		var start: float = main.elapsed_sec
		main.mission._hit("QA")
		main.mission._hit("QA")
		var penalty := 4. if stage == 2 else 2.
		check(main.mission.impacts == 1 and rig._hit_hold > 0.,"cooldown")
		check(is_equal_approx(main.elapsed_sec-start,penalty),"stage penalty")
		print("FIELD stage=",stage," impacts=",main.mission.impacts," penalty=",penalty," hold=",rig._hit_hold)
		await wait(.4)
		check(rig._recoil.is_zero_approx() and rig._shake_amount == 0., "recover")
	await _reuse()
	main._return_to_lobby()
	check(VfxManager.pool_stats().active == 0,"no round effects behind lobby")
	print("PASS ImpactCheck")
	finish()


func _reuse() -> void:
	VfxManager.clear_transients()
	var anchor := Node3D.new()
	main.add_child(anchor)
	var particles := {}
	for wave in 3:
		for j in 12:
			var p: Vector3 = rig.position + Vector3((j-5)*.24,1.,-2.)
			var layer := 4 if wave == 0 else 1
			var emitter := VfxManager.burst(anchor,p,Color.AQUA,7,"star",.1,2.,layer,.19)
			if wave == 0:
				particles[emitter.get_instance_id()] = true
			check(emitter.layers == layer and emitter.is_visible_in_tree(),"new layer")
			VfxManager.ring_pop(anchor,p,Color.WHITE,.46,.16,layer)
		var stats: Dictionary = VfxManager.pool_stats()
		print("POOL wave=",wave," ",stats)
		check(stats.active >= 24 and stats.dropped == 0,"active pool")
		if wave == 1:
			check(stats.bursts.reused >= 12 and stats.rings.reused >= 12, "both pools reused")
			var matches := 0
			for id in particles:
				var instance := instance_from_id(id) as GPUParticles3D
				if instance and instance.is_visible_in_tree() and instance.layers == 1:
					matches += 1
			print("REUSE shared emitter IDs=",matches)
			check(matches > 0,"same particles, new layer")
		if wave == 2:
			anchor.queue_free()
			await wait(.1)
		else:
			await wait(.47)
		check(VfxManager.pool_stats().active == 0,"released on expiry or owner exit")
	VfxManager.ring_pop(main,rig.position,Color.WHITE,1.,1.)
