extends SceneTree

## Run outside the staged game with --main-pack. Only the package supplies
## Main, its autoloads and the menu. The build's scratch folder owns the save.
func _initialize() -> void:
	_check_menu.call_deferred()


func _check_menu() -> void:
	var args := OS.get_cmdline_user_args()
	var profile = root.get_node_or_null("GameProfile")
	if DisplayServer.get_name() != "headless" or not profile or not profile.temporary or args.size() != 1:
		push_error("FPS verification needs a headless game and an isolated scratch folder.")
		quit(1)
		return
	profile.save_path = args[0].path_join("fps-%d.cfg" % OS.get_process_id())
	profile.temporary = false
	var game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var lobby = game.lobby
	lobby._settings()
	for rate in [120,60]:
		var button := lobby._sheet.find_child("Fps%d" % rate,true,false) as Button
		if not button or not button.is_visible_in_tree() or button.disabled:
			push_error("Missing or disabled %d FPS option in the game menu." % rate)
			quit(1)
			return
		button.pressed.emit()
		profile.file = ConfigFile.new()
		profile._load_profile()
		if profile.save_error or profile.setting("fps_limit",0) != rate or Engine.max_fps != rate:
			push_error("Could not apply and save %d FPS." % rate)
			quit(1)
			return
		lobby._settings()
		var selected := lobby._sheet.find_child("Fps%d" % rate,true,false) as Button
		if not selected or not selected.button_pressed:
			push_error("Menu lost the %d FPS selection." % rate)
			quit(1)
			return
	print("Verified 60 and 120 FPS menu options and saved limits.")
	quit()
