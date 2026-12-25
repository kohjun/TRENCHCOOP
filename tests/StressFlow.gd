extends "res://tests/UIFlow.gd"

# The shipped camera, active shelf labels, patrol AI, shadows, HUD, sound and
# postprocessing all run. Only the number of patrols and bursts is synthetic.
const Guard = preload("res://scripts/GuardNPC.gd")
const COUNT := 720
const BUDGET := 16.6
var waves := 0
var next_wave := 0
var samples := PackedFloat64Array()
var gpu := PackedFloat64Array()
var cpu := PackedFloat64Array()
var calls := PackedFloat64Array()
var triangles := PackedFloat64Array()
var moving := {}


func _crowd() -> void:
	for i in 6:
		var actor := Guard.new()
		main.mart.add_child(actor)
		var start := Vector3(-6.5+i*2.35,0.,2.4 if i%2==0 else 4.)
		var step := 2.3 if i%2==0 else -2.3
		actor.setup("QA %d" % i,false,[start,start+Vector3(step,0.,0.)],"berry" if i%2 else "citrus")
		actor.sight_blockers = main.mart.staff_npcs[1].sight_blockers
		actor.footstep_vibration.connect(main.mart._on_npc_footstep)
		main.mart.staff_npcs.append(actor)
	main._connect_npcs()


func _wave(now: int) -> void:
	if now < next_wave:
		return
	waves += 1
	next_wave = now + 145000
	for i in 6:
		var point := Vector3(-3.25+i*1.3,1.38+.31*sin(waves+i),3.9+i%3)
		var tint := Color("ffe460") if i%2 else Color("7efdee")
		VfxManager.burst(main,point,tint,22,"star",.10,1.9,1,.55)
		VfxManager.ring_pop(main,point,tint,.7,.36)
	for npc in main.mart.staff_npcs:
		if not npc.is_clerk and npc._is_walking:
			moving[npc.get_instance_id()] = true


func _summary(label: String, values: PackedFloat64Array) -> Vector2:
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.
	var late := 0
	for v in sorted:
		sum += v
		if label.ends_with("_MS") and v > BUDGET:
			late += 1
	var avg := sum/COUNT
	var p95 := sorted[ceili(COUNT*.95)-1]
	print("%s n=%d mean=%.3f p50=%.3f p95=%.3f p99=%.3f max=%.3f over_ms_budget=%d" % [
		label,COUNT,avg,sorted[COUNT/2-1],p95,sorted[ceili(COUNT*.99)-1],sorted[-1],late])
	return Vector2(avg,p95)


func run() -> void:
	await wait(.32)
	check(GameProfile.save_path.ends_with("-qa.cfg") and DisplayServer.get_name() != "headless","rendered QA")
	# Measure the renderer's headroom without including the frame limiter's sleep.
	Engine.max_fps = 0
	NetworkManager.start_solo(0)
	await wait(.5)
	rig.position = Vector3(-.35,.05,8.65)
	_crowd()
	check(main.mart.shop_items.size()==72 and main.mart.staff_npcs.size()==9,"population")
	var view := get_viewport()
	var rid := view.get_viewport_rid()
	print("BENCH ",DisplayServer.window_get_size()," view=",view.get_visible_rect()," scale=",view.scaling_3d_scale,
		" msaa=",view.msaa_3d," vsync=",DisplayServer.window_get_vsync_mode()," fps_limit=",Engine.max_fps,
		" GPU=",RenderingServer.get_video_adapter_name()," CPU=",OS.get_processor_name())
	check(view.get_visible_rect().size == Vector2(1366,768) and Engine.max_fps == 0, "resolution and limiter")
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var warmup := Time.get_ticks_usec()
	while Time.get_ticks_usec()-warmup < 3200000:
		_wave(Time.get_ticks_usec())
		await RenderingServer.frame_post_draw
	var stats: Dictionary = VfxManager.pool_stats()
	var initial: float = main.elapsed_sec
	var before := waves
	print("WARMUP us=",Time.get_ticks_usec()-warmup," waves=",before," pool=",stats)
	var previous := Time.get_ticks_usec()
	for i in COUNT:
		_wave(previous)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now-previous)*.001)
		previous = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		calls.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		triangles.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	var last: Dictionary = VfxManager.pool_stats()
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var path := ProjectSettings.globalize_path("res://.tmp/").path_join("frame-times.csv")
	var raw := FileAccess.open(path, FileAccess.WRITE)
	raw.store_line("frame,wall_ms,viewport_gpu_ms,viewport_cpu_ms,visible_draws,primitives")
	for i in COUNT:
		raw.store_line("%d,%.3f,%.4f,%.4f,%d,%d" % [i,samples[i],gpu[i],cpu[i],calls[i],triangles[i]])
	raw.close()
	var timing := _summary("WALL_MS",samples)
	_summary("VIEW_GPU_MS",gpu)
	_summary("VIEW_CPU_MS",cpu)
	_summary("DRAWS",calls)
	_summary("PRIMITIVES",triangles)
	print("LOAD patrols=",moving.size()," products=",main.mart.shop_items.size()," waves=",waves-before,
		" elapsed=",main.elapsed_sec-initial," reused=",last.reused-stats.reused," pool=",last)
	check(main.playing and not main.match_ended and main.departed and moving.size()==8,"active game and patrols")
	check(last.peak>=30 and last.reused-stats.reused>=120 and last.dropped==0,"pool capacity and reuse")
	check(calls[0]>0 and triangles[0]>0 and get_viewport().get_camera_3d()==rig.cam_head,"live renderer")
	main._return_to_lobby()
	check(VfxManager.pool_stats().active==0,"release")
	check(timing.x <= BUDGET and timing.y <= BUDGET,"16.6ms mean and p95")
	if not done:
		print("PASS StressFlow")
		finish()
