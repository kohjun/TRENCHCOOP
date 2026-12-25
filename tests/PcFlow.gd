extends "res://tests/UIFlow.gd"


func select_option(id: String) -> void:
	await wait(.32)
	var button: Button = lobby._sheet.find_child(id,true,false)
	check(button != null and button.is_visible_in_tree(),"option " + id)
	if button:
		await tap_button(button)


func check_limit(expected: int) -> void:
	check(Engine.max_fps == expected,"active FPS limit")
	check(GameProfile.setting("fps_limit",0) == expected,"saved FPS limit")
	for rate in [60,120]:
		var button: Button = lobby._sheet.find_child("Fps%d" % rate,true,false)
		check(button != null and button.button_pressed == (rate == expected),"selected FPS button")


func layout(key: String) -> void:
	await shot("pc_" + key)
	var card: Control = lobby._sheet.get_child(0)
	var bounds := card.get_global_rect()
	check(lobby._sheet.get_global_rect().encloses(bounds),"settings inside screen")
	var controls := 0
	for child: Control in card.find_children("*","Control",true,false):
		if child.is_visible_in_tree() and (child is Button or child is Slider):
			check(bounds.encloses(child.get_global_rect()),"unclipped " + child.name)
			controls += 1
	print("PANEL locale=",GameProfile.language," controls=",controls," bounds=",bounds)
	check(controls >= 18,"settings control count")


func drag_view() -> Vector2:
	var before := Vector2(rig.head_yaw_offset,rig.head_pitch)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = get_viewport().get_visible_rect().get_center()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if down:
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
			motion.position = event.position
			motion.relative = Vector2(20,20)
			get_viewport().push_input(motion,true)
	return Vector2(rig.head_yaw_offset,rig.head_pitch)-before


func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg") and GameProfile.language == "en","QA only")
	# Never alter the shared smoke-test profile or its backup.
	GameProfile.save_path = "user://pc-qa.cfg"
	GameProfile.file = ConfigFile.new()
	rig.load_look_options()
	var sync := DisplayServer.window_get_vsync_mode()
	await wait(.5)
	await click("Settings")
	await layout("english")
	var physics := Engine.physics_ticks_per_second
	await select_option("Fps120")
	check_limit(120)
	check(DisplayServer.window_get_vsync_mode() == sync,"frame limit preserves VSync")
	var slider: HSlider = lobby._sheet.find_child("look_speed",true,false)
	check(slider.value == 100. and not rig.invert_y,"default camera")
	slider.value = 25.
	check(is_equal_approx(rig.look_speed,.25),"minimum")
	slider.value = 200.
	check(is_equal_approx(rig.look_speed,2.),"maximum")
	slider.value = 150.
	await select_option("InvertY")
	await select_option("VSync")
	await wait(.35)
	var changed := DisplayServer.window_get_vsync_mode()
	check(changed != sync,"display sync changed")
	await select_option("LanguageKo")
	await layout("korean")
	check(tr("상하 반전") == "상하 반전" and GameProfile.language == "ko","translated menu")
	GameProfile.file = ConfigFile.new()
	GameProfile._load_profile()
	rig.load_look_options()
	check_limit(120)
	check(GameProfile.setting("vsync",sync != DisplayServer.VSYNC_DISABLED) == (changed != DisplayServer.VSYNC_DISABLED),"display saved")
	check(rig.invert_y and is_equal_approx(rig.look_speed,1.5),"camera persisted")
	await select_option("VSync")
	await select_option("LanguageEn")
	await click("돌아가기")
	check(DisplayServer.window_get_vsync_mode() == sync,"display restored")
	NetworkManager.start_solo(0)
	await wait(.45)
	var custom := drag_view()
	check(custom.is_equal_approx(Vector2(-.114,.096)),"custom camera")
	press(KEY_ESCAPE)
	await click("설정")
	check(main.input_blocked and drag_view().is_zero_approx(),"pause blocks look")
	await select_option("Fps60")
	check_limit(60)
	check(Engine.physics_ticks_per_second == physics,"unchanged physics ticks")
	await select_option("InvertY")
	await wait(.35)
	slider = lobby._sheet.find_child("look_speed",true,false)
	slider.value = 100.
	press(KEY_ESCAPE)
	press(KEY_ESCAPE)
	await wait(.25)
	var standard := drag_view()
	check(standard.is_equal_approx(Vector2(-.076,-.064)),"restored default camera")
	press(KEY_3)
	await wait(.2)
	check(drag_view().is_zero_approx(),"legs do not steer head")
	print("INPUT original=",standard," custom=",custom," sync=",sync," -> ",changed," -> ",DisplayServer.window_get_vsync_mode())
	main._return_to_lobby()
	print("PASS PcFlow 120/60 FPS, saved options, mouse input, pause and role isolation")
	finish()
