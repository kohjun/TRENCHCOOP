extends "res://tests/UIFlow.gd"

## Three real peers on loopback. The final seat uses the desktop interface.
var seat: String
var port: int
var heard_assignment := false


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	GameProfile.temporary = true
	GameProfile.file.clear()
	if SoundFX.muted:
		SoundFX.toggle_mute()
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or args[0] != "--profile-test" or not NetworkManager._loopback:
		check(false, "run tests/guest.ps1")
		return
	seat = args[1]
	port = args[2].to_int()
	folder = "res://.shots/" + args[3]
	get_tree().create_timer(60).timeout.connect(func(): check(false,"deadline"))
	run.call_deferred()


func run() -> void:
	lobby._chat.room_message.connect(func(_sender: String, message: String):
		if NetworkManager.preparing and message == "마지막에 올라갈게!":
			heard_assignment = true
	)
	var invitation := folder.path_join("invite.txt")
	if seat == "host":
		GameProfile.set_option("training_done",true)
		check(NetworkManager.host_game(port, "초대대장", 2) == OK, "open")
		lobby._room()
		check(lobby._start_btn.disabled, "no early start")
		var f := FileAccess.open(invitation, FileAccess.WRITE)
		f.store_string(NetworkManager.invite_string())
		f.close()
	else:
		while not FileAccess.file_exists(invitation):
			await wait(.1)
		var invite := FileAccess.get_file_as_string(invitation)
		if seat == "peer":
			check(NetworkManager.join_game(invite, port, "우주고등어") == OK, "peer")
			lobby._room()
		else:
			await _join_by_lan(invite)
	while NetworkManager.peer_roles.size() != 3:
		await wait(.1)
	if seat == "guest":
		await _prepare_guest()
	else:
		if seat == "host":
			VoiceChat.set_mode(VoiceChat.Mode.PTT)
			await wait(.5)
			lobby._chat.send_room_message("반가워요")
			# Exercise the actual in-room voice relay, without opening a device.
			var samples := PackedVector2Array()
			for i in 320:
				samples.append(Vector2.ONE*.013*sin(TAU*6*i/320.))
			var frame := VoiceChat._encode(samples,1.)
			while not lobby._log.get_parsed_text().contains("다들 준비"):
				VoiceChat._submit_frame(frame)
				await wait(.02)
		while not lobby._log.get_parsed_text().contains("다들 준비"):
			await wait(.1)
		NetworkManager.set_ready(true)
		while not NetworkManager.can_start_match():
			await wait(.1)
		if seat == "host":
			await wait(2.)
			check(not lobby._start_btn.disabled, "enabled")
			lobby._start_btn.pressed.emit()
	await _assemble_team()
	while not main.playing:
		await wait(.2)
	check(main.difficulty == 2 and main.run_stage == 1 and not main.training and main.mart.shop_items.size() == 72, "direct entry with the selected level")
	check(not NetworkManager.preparing and NetworkManager.match_active, "enter mart after buckle")
	check(NetworkManager.local_role == {"host": NetworkManager.Role.LEGS, "peer": NetworkManager.Role.ARMS, "guest": NetworkManager.Role.HEAD}[seat], "confirmed role")
	check(main.hud.story._box.visible, "each seat sees the opening")
	if seat == "guest":
		press(KEY_SPACE)
		await shot("story")
		check(main.hud.story._index == 1, "guest advances own dialogue")
		press(KEY_ENTER)
		await wait(.16)
		check(lobby._chat.editing and not main.hud.story._active, "input has priority")
		lobby._chat._entry.text = "외계인 셋 준비!"
		press(KEY_ENTER)
	while lobby._chat.history.is_empty():
		await wait(.1)
	await wait(.2)
	check(not main.hud.story._active and not SoundFX._dialogue, "chat has priority over character lines")
	if seat != "guest":
		check(main.hud.story._index == 0, "guest can't skip peers' lines")
	if seat == "guest":
		await shot("chat")
	await wait(1.)
	finish()


func _join_by_lan(invite: String) -> void:
	await click("친구와 잠입")
	lobby._name_field.text = "화성멸치"
	# Use the test-specific discovery port to allow a normal game on 7777.
	check(NetworkManager.search_rooms(port) == OK, "search")
	while NetworkManager.rooms.is_empty() and NetworkManager.searching:
		await wait(.1)
	await shot("lan")
	await click("초대대장의 방")
	check(lobby._address.text == "127.0.0.1:%d" % port, "LAN selection")
	var code := invite.get_slice("|",3)
	lobby._code.text = "BAD234" if code != "BAD234" else "BAD235"
	await click("참가")
	while not NetworkManager.is_solo or lobby._page == "connecting":
		await wait(.1)
	check(lobby._status.text.contains("코드"), "wrong code")
	check(lobby._name_field.text == "화성멸치", "name kept after failed connection")
	lobby._code.text = code
	await click("참가")


func _prepare_guest() -> void:
	await shot("guest")
	check(NetworkManager.local_role == -1, "claim roles in preparation only")
	while not lobby._log.get_parsed_text().contains("반가워요"):
		await wait(.1)
	check(NetworkManager.difficulty == 2, "guest level")
	GameProfile.set_language("en",false)
	lobby._room()
	await wait(.25)
	await tap_button(lobby._sheet.find_child("VoiceMode1",true,false))
	while not VoiceChat.is_speaking(1):
		await wait(.04)
	await shot("voice_lobby")
	check(VoiceChat._panel.visible and VoiceChat._speakers.text.contains("초대대장"),"host speaking before start")
	await tap_button(lobby._sheet.find_child("VoiceMode0",true,false))
	await wait(.3)
	check(not VoiceChat.is_speaking(1) and not VoiceChat._panel.visible,"silence while still connected")
	await tap_button(lobby._sheet.find_child("VoiceMode2",true,false))
	GameProfile.set_language("ko",false)
	lobby._room()
	await wait(.25)
	press(KEY_ENTER)
	lobby._entry.text = "다들 준비"
	press(KEY_ENTER)
	await click("준비 완료")
	while not NetworkManager.can_start_match():
		await wait(.1)
	await shot("go")


func _assemble_team() -> void:
	while not NetworkManager.preparing:
		await wait(.05)
	check(not main.playing and not rig.active and lobby._page == "prep", "preparation before play")
	if seat == "guest":
		await shot("prep")
		await tap_button(lobby._prep.find_child("Role2",true,false))
		while NetworkManager.role_plan[0] == 0:
			await wait(.05)
		check(NetworkManager.role_plan == [multiplayer.get_unique_id(),0,0], "claim legs")
		await wait(.7)
		check(NetworkManager.local_role == -1 and NetworkManager.stack_ids.is_empty(), "first seat is provisional")
		await shot("legs")
		press(KEY_ENTER)
		check(lobby._entry.has_focus(), "chat focus during preparation")
		lobby._entry.text = "마지막에 올라갈게!"
		press(KEY_ENTER)
		check(not lobby._entry.has_focus(),"chat releases focus")
		await tap_button(lobby._prep.find_child("Role2",true,false))
		while NetworkManager.role_plan[1] == 0:
			await wait(.05)
		check(not NetworkManager.role_plan.has(multiplayer.get_unique_id()), "leaving frees the seat")
		check(NetworkManager.coat_style == 2, "shared coat")
		await shot("climb")
		await tap_button(lobby._prep.find_child("Role0",true,false))
		while NetworkManager.role_votes.size() != 2:
			await wait(.05)
		check(NetworkManager.stack_ids.is_empty() and not NetworkManager.buckled, "guest must agree too")
		await tap_button(lobby._prep.find_child("RoleConfirm",true,false))
		while NetworkManager.stack_ids.size() != 3:
			await wait(.05)
		check(not main.playing and not NetworkManager.buckled, "no auto-entry")
		await wait(1.35)
		check(NetworkManager.stack_ids.back() == multiplayer.get_unique_id(), "reselected Head")
		await shot("head_seat")
		await click("코트 조이기")
		while not NetworkManager.buckled:
			await wait(.05)
		await shot("buckled")
	elif seat == "host":
		while NetworkManager.role_plan[0] == 0:
			await wait(.05)
		while NetworkManager.role_plan[0] != 0:
			await wait(.05)
		NetworkManager.choose_coat(2)
		NetworkManager.choose_role(NetworkManager.Role.LEGS)
		while NetworkManager.role_plan.has(0):
			await wait(.05)
		NetworkManager.confirm_roles()
		while not NetworkManager.buckled:
			await wait(.05)
		while not FileAccess.file_exists(folder.path_join("buckled.png")):
			await wait(.05)
		await click("바로 출발")
		await wait(.65)
		check(main.walking and not main.playing,"host takes direct route")
		press(KEY_SPACE)
	else:
		while NetworkManager.role_plan[0] != 1:
			await wait(.05)
		NetworkManager.choose_role(NetworkManager.Role.ARMS)
		while NetworkManager.role_plan.has(0):
			await wait(.05)
		NetworkManager.confirm_roles()
	while not heard_assignment:
		await wait(.05)
