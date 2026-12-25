extends "res://tests/UIFlow.gd"

## GPU smoke test. Isolated save, actual keyboard and menu button events.
const LANES := [Vector3(0,.08,8.8),Vector3(-8,.08,10),Vector3(0,.08,10)]
const SHOTS := ["pepper","melon","tape","freeze","cooler","hose","hiccups","duck","beam"]


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	folder = ProjectSettings.globalize_path("res://.tmp/funshots")
	DirAccess.make_dir_recursive_absolute(folder)
	get_tree().create_timer(140).timeout.connect(func(): check(false,"deadline"))
	run.call_deferred()


func snap(key: String) -> void:
	await wait(.12)
	await RenderingServer.frame_post_draw
	if done:
		return
	var viewport := get_viewport()
	var image := viewport.get_texture().get_image()
	check(image.save_png(folder.path_join(key+".png"))==OK,"save "+key)
	print("Shot ",key)


func run() -> void:
	GameProfile.temporary = true
	GameProfile.file.clear()
	GameProfile.set_language("en",false)
	await wait(.4)
	lobby._records()
	await wait(.35)
	await tap_button(lobby.find_child("MishapBook",true,false))
	await wait(.3)
	check(lobby._page=="stickers","open album")
	await snap("locked")
	press(KEY_ESCAPE)
	check(lobby._page=="records","back to album")
	lobby._back()
	NetworkManager.start_solo(0)
	await wait(.45)
	var d = main.mishaps
	for stage in [1,2,3]:
		main._rpc_begin_match(330+stage,stage-1,stage,0.,45+stage)
		await wait(.48)
		main._depart(main.match_seed)
		rig.position = LANES[stage-1]
		await wait(.22)
		for slot in 3:
			var index: int = (stage-1)*3+slot
			d.begin_incident(index)
			check(d.card==index,"card "+str(index))
			if slot==1:
				d.origin = rig.position-rig.global_basis.z*2.85
				d.origin.y = 0.
				d.age = d.duration*.59
				d._previous_point = d.crossing_point()
			await snap(SHOTS[index])
			check(main.hud._mirror.visible and d.cue.visible,"head sees mirror "+str(index))
			if index==1:
				for r in [1,2]:
					press(KEY_1+r)
					await snap("privacy"+str(r))
					check(not main.hud._mirror.visible and d.cue.visible,"separate view")
			for r in d.seat_order:
				press(KEY_1+r)
				press(KEY_B)
			press(KEY_1)
			check(d.saves==slot+1,"saved "+str(index))
			if index==7:
				await snap("caught")
			await wait(.17)
		main.elapsed_sec = 22.
		if main.mission.active:
			main.mission.step = 3
		else:
			main.paid = true
			main.relay.solved = true
			main.relay.stamps = main.relay.PAIR
		main._finish_match(true)
		check(main.match_ended and main.hud._result.visible,"receipt "+str(stage))
		await wait(.75)
		await snap("result"+str(stage))
	check(GameProfile.mishap_stickers()==511 and GameProfile.encore_unlocked(),"progression")
	main._start_encore()
	await wait(.5)
	check(main.run_stage==4,"encore start")
	main._depart(main.match_seed)
	await snap("laundry")
	main.elapsed_sec = 30.
	main.mission.step = 3
	main._finish_match(true)
	await wait(.65)
	await snap("bonuswin")
	main._return_to_lobby()
	await wait(.35)
	for lang in ["en","ko"]:
		GameProfile.set_language(lang,false)
		lobby._records()
		await wait(.35)
		await snap("album_"+lang)
		await tap_button(lobby.find_child("MishapBook",true,false))
		await wait(.35)
		await snap("stickers_"+lang)
		check(lobby._page=="stickers" and lobby.find_child("Sticker8",true,false)!=null,"sticker page")
		check(Rect2(Vector2.ZERO,lobby._sheet.size).encloses(lobby._sheet.get_child(0).get_rect()),"stickers inside screen")
		lobby._solo()
		await wait(.35)
		await snap("solo_"+lang)
	await tap_button(lobby.find_child("EncoreButton",true,false))
	await wait(.5)
	check(main.run_stage==4 and main.playing and not main.match_ended,"solo replay")
	if not done:
		done = true
		print("PASS MishapShots")
		get_tree().quit()
