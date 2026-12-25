extends Node

## Run with -- --locale-test, then -- --locale-test --restore to verify persistence.
## In non-headless runs, save the same screens for visual review.
@onready var main = $Main
@onready var lobby = main.lobby
var rendered := DisplayServer.get_name() != "headless"
var folder: String
var failed := false
var hangul := RegEx.create_from_string("[가-힣]")
const GAINS := {"music":35,"effects":60,"master":75,"voice_volume":55,"mic_volume":95}


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	if GameProfile.save_path != "user://locale-qa.cfg" or not NetworkManager._loopback:
		check(false,"Run only in the editor build with -- --locale-test.")
		return
	if rendered:
		var size := DisplayServer.window_get_size()
		folder = "res://.shots/locale_%dx%d" % [size.x,size.y]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	get_tree().create_timer(100).timeout.connect(func(): check(false,"test deadline"))
	run.call_deferred()


func check(ok: bool, context: String) -> void:
	if not ok and not failed:
		failed = true
		push_error("Locale test failed: " + context)
		get_tree().quit(1)


func settle() -> void:
	if rendered:
		await get_tree().create_timer(.32).timeout
	for i in 4:
		await get_tree().process_frame


func screen(key: String) -> void:
	await settle()
	if lobby._sheet.visible:
		var card: Control = lobby._sheet.get_child(0)
		var area := Rect2(Vector2.ZERO,lobby._sheet.size)
		check(area.encloses(card.get_global_rect()),key + " outside viewport " + str(card.get_global_rect()))
		print(key," ",card.size)
	if GameProfile.language == "en":
		for node in main.find_children("*","Control",true,false):
			if not node.is_visible_in_tree() or node.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED:
				continue
			if node is Label or node is Button or node is LineEdit:
				var s: String = node.placeholder_text if node is LineEdit else node.text
				check(hangul.search(node.tr(s)) == null,key + " missing " + s)
	if rendered:
		await RenderingServer.frame_post_draw
		check(get_viewport().get_texture().get_image().save_png(folder.path_join(key+".png")) == OK,key+" capture")


func click(caption: String) -> void:
	for b in main.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and (b.name == caption or b.tr(b.tooltip_text if b.text.is_empty() else b.text).begins_with(caption)):
			var p: Vector2 = b.get_global_transform_with_canvas() * (b.size*.5)
			var move := InputEventMouseMotion.new()
			move.position = p
			get_viewport().push_input(move,true)
			for down in [true,false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.position = p
				event.global_position = p
				event.pressed = down
				get_viewport().push_input(event,true)
			await settle()
			return
	check(false,"missing button "+caption)


func check_title_language(code: String) -> void:
	check(GameProfile.language == code,"active language " + code)
	for id in GameProfile.LANGUAGES:
		var button: Button = lobby._title.find_child("TitleLanguage" + id.capitalize(),true,false)
		check(button != null and button.button_pressed == (id == code),"title selects " + code)
		check(button.text == ("English" if id == "en" else "한국어"),"native language name")
		check(button.is_visible_in_tree() == lobby._title.is_visible_in_tree(),"language choices stay with title")


func run() -> void:
	await settle()
	if OS.get_cmdline_user_args().has("--restore"):
		check(GameProfile.language == "ko" and tr("설정") == "설정","Korean after restart")
		check_title_language("ko")
		check(VoiceChat.mode == 1,"listen mode after restart")
		await click("설정")
		await screen("restored")
		for id in GAINS:
			var slider: HSlider = lobby._sheet.find_child(id,true,false)
			check(slider.value == GAINS[id],id+" after restart")
		await click("LanguageEn")
		await click("VoiceMode0")
		check(tr("설정") == "Settings" and VoiceChat.mode == 0,"restore English")
		print("PASS LocaleFlow restore")
		get_tree().quit()
		return

	if GameProfile.file.has_section_key("options","language"):
		GameProfile.set_language("en")
	check(GameProfile.language == "en" and tr("설정") == "Settings","English default")
	for key in GameProfile.English.MESSAGES:
		check(tr(key) == GameProfile.English.MESSAGES[key],"catalog lookup for "+key)
	await screen("title")
	check_title_language("en")
	await click("TitleLanguageKo")
	await screen("title_ko")
	check_title_language("ko")
	check(lobby._page.is_empty() and lobby._title.visible and not lobby._sheet.visible,"language stays on title")
	check(lobby._title.find_child("menu_settings",true,false).tooltip_text=="설정","title shortcuts translated")
	check(GameProfile.setting("language","")=="ko" and not GameProfile.save_error,"title selection saved")
	await click("TitleLanguageEn")
	check_title_language("en")
	await click("Settings")
	await screen("settings")
	for id in GAINS:
		var slider: HSlider = lobby._sheet.find_child(id,true,false)
		for value in [0,100,GAINS[id]]:
			slider.value = value
			check(is_equal_approx(GameProfile.setting(id,-1.),value/100.),id+" gain")
	await click("VoiceMode1")
	check(VoiceChat.mode == 1,"listen mode")
	await click("Mute all")
	check(SoundFX.muted,"mute on")
	await click("Unmute")
	check(not SoundFX.muted,"mute off")
	var input: OptionButton = lobby._sheet.find_child("InputDevice",true,false)
	check(input.item_count > 0 and input.selected >= 0,"input devices")
	await click("LanguageKo")
	await screen("korean")
	check_title_language("ko")
	check(tr("설정") == "설정","switch to Korean")
	await click("LanguageEn")
	await click("Back")
	await click("Field guide")
	await screen("guide")
	for i in [2,3,4]:
		await click(str(i)+"   ")
		await screen("guide%d"%i)
	await click("Done")
	await click("Collection")
	await screen("collection")
	await click("Back")
	await click("Play together")
	await screen("join")
	await click("Join")
	await screen("bad_code")
	check(NetworkManager.host_game(17931,"Captain",3) == OK,"isolated room")
	lobby._room()
	await screen("room")
	await click("VoiceMode0")
	check(VoiceChat.mode == 0 and lobby._page == "room","voice controls stay in room")
	await click("VoiceMode1")
	await click("Ready")
	check(lobby._start_btn.disabled,"room still waiting for two players")
	await click("Leave room")
	await click("Solo practice")
	await screen("solo")
	await click("1    Head")
	await screen("head")
	lobby._pause()
	await settle()
	await click("Settings")
	await click("LanguageKo")
	await screen("pause_ko")
	check_title_language("ko")
	check(tr("주문") == "주문" and not GameProfile.save_error,"Korean saved")
	# A pinned clue must switch in place without re-sending a team signal.
	lobby._close()
	main._rpc_begin_match(3721,0,2,0.,3721)
	main.rig.position = main.mission.target() + Vector3.UP*.1
	await settle()
	main._receive_ping(main.match_seed,2,"pressure/1")
	check(main.hud._message.text == "압력  2" and is_inf(main.hud._ping_left),"pinned Korean clue")
	lobby._pause()
	await settle()
	await click("설정")
	await click("LanguageEn")
	check(main.hud._message.text == "Pressure  2" and is_inf(main.hud._ping_left),"live English clue")
	await click("LanguageKo")
	check(main.hud._message.text == "압력  2" and is_inf(main.hud._ping_left),"live Korean clue")
	print("PASS LocaleFlow")
	get_tree().quit()
