extends SceneTree

## Run from an empty project so no source files can hide omissions from the PCK.
var checked := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var stage := args[0]
	var release := args[1]
	var pack := ""
	for candidate in ["TRENCHCOOP.exe", "Trenchcoop.exe", "Trenchcoop.pck"]:
		var full := release.path_join(candidate)
		if FileAccess.file_exists(full):
			pack = full
			break
	if pack.is_empty() or not ProjectSettings.load_resource_pack(pack):
		push_error("Could not load exported resource pack from " + release)
		quit(1)
		return
	if not ResourceLoader.exists("res://scenes/Main.tscn") or ResourceLoader.exists("res://scripts/DevCapture.gd"):
		push_error("Unexpected scene or development scripts in the release pack.")
		quit(1)
		return
	if not _verify_files(stage, "assets") or not _verify_files(stage, "shaders") or checked == 0:
		quit(1)
		return
	var notices := FileAccess.open(release.path_join("Godot-LICENSES.txt"), FileAccess.WRITE)
	if notices == null:
		quit(1)
		return
	notices.store_line("Godot Engine " + Engine.get_version_info().string + "\nhttps://godotengine.org\n")
	notices.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		notices.store_line("\n" + component.name)
		for part in component.parts:
			notices.store_line("Files: " + ", ".join(part.files))
			for owner in part.copyright:
				notices.store_line("Copyright (c) " + owner)
			notices.store_line("License: " + part.license)
	var licenses := Engine.get_license_info()
	for id in licenses:
		notices.store_line("\n" + id + "\n\n" + licenses[id])
	notices.close()
	print("Verified %d assets and shaders from %s." % [checked, pack.get_file()])
	quit()


func _verify_files(stage: String, folder: String) -> bool:
	var source := stage.path_join(folder)
	for dir in DirAccess.get_directories_at(source):
		if folder == "assets" and dir == "store":
			continue
		if not _verify_files(stage, folder.path_join(dir)):
			return false
	for file in DirAccess.get_files_at(source):
		var path := "res://" + folder.path_join(file)
		match file.get_extension().to_lower():
			"ttf":
				if not ResourceLoader.load(path) is FontFile:
					push_error("Missing font in release pack: " + path)
					return false
			"png", "svg", "glb", "mp3", "wav", "gdshader", "txt":
				var digest := FileAccess.get_sha256(path)
				if digest.is_empty() or digest != FileAccess.get_sha256(source.path_join(file)):
					push_error("Missing or changed runtime asset in release pack: " + path)
					return false
			_:
				continue
		checked += 1
	return true
