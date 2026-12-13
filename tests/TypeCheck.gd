extends Node

# Compile the entire script tree in the project context, including autoload
# types and test-only branches. Godot also prints dependency errors, which
# the caller scans because they do not all propagate to the process exit code.
var checked := 0
var failed := 0


func _ready() -> void:
	for folder in ["scripts", "tests", "tools"]:
		_check_folder("res://" + folder)
	print("TYPECHECK compiled=%d invalid=%d" % [checked,failed])
	if failed == 0 and checked > 0:
		print("PASS TypeCheck")
		get_tree().quit()
	else:
		get_tree().quit(1)


func _check_folder(path: String) -> void:
	for child in DirAccess.get_directories_at(path):
		if not child.begins_with("."):
			_check_folder(path.path_join(child))
	for file in DirAccess.get_files_at(path):
		if file.get_extension() != "gd":
			continue
		var full := path.path_join(file)
		var code := ResourceLoader.load(full,"GDScript") as GDScript
		if not code or not code.can_instantiate():
			push_error("Cannot compile " + full)
			failed += 1
		else:
			print("COMPILED ",full)
			checked += 1
