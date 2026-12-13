extends Node

## Local records are kept separate from scene state and from QA sessions.
const FONT_PATH := "res://assets/fonts/Jua-Regular.ttf"
const English = preload("res://scripts/English.gd")
const LANGUAGES := ["en","ko"]
var language := "en"
var file := ConfigFile.new()
var save_path := "user://trio.cfg"
var font: Font
var ui_theme := Theme.new()
var save_error := false
var temporary := false


func _ready() -> void:
	temporary = DisplayServer.get_name() == "headless"
	if OS.has_feature("editor"):
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--shots") or arg == "--field-tour":
				temporary = true
			if arg == "--profile-test":
				save_path = "user://trio-qa.cfg"
			if arg == "--locale-test":
				save_path = "user://locale-qa.cfg"
	if not temporary or save_path.ends_with("-qa.cfg"):
		temporary = false
		if file.load(save_path) != OK:
			file.clear()
		if OS.get_cmdline_args().has("--resolution") == false and setting("fullscreen", false):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

	English.install()
	var preferred: String = setting("language","en")
	if OS.has_feature("editor"):
		var args := OS.get_cmdline_user_args()
		if args.has("--profile-test"):
			preferred = "ko"
		if args.has("--english"):
			preferred = "en"
	set_language(preferred, false)

	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH)
	elif FileAccess.file_exists(FONT_PATH):
		var raw := FontFile.new()
		raw.data = FileAccess.get_file_as_bytes(FONT_PATH)
		font = raw
	ui_theme.default_font = font
	ui_theme.default_font_size = 20


func set_language(code: String, persist := true) -> void:
	language = code if code in LANGUAGES else "en"
	TranslationServer.set_locale(language)
	# Keep the original project name so existing save folders remain valid.
	get_window().title = "Totally Earthling!" if language == "en" else "Totally Earthling! (트렌치코트 3인조)"
	if persist:
		set_option("language",language)


func setting(key: String, fallback: Variant) -> Variant:
	var value: Variant = file.get_value("options", key, fallback)
	return value if typeof(value) == typeof(fallback) else fallback


func set_option(key: String, value: Variant) -> void:
	file.set_value("options", key, value)
	save()


func save() -> void:
	if temporary:
		return
	save_error = file.save(save_path) != OK
	if save_error:
		push_warning(tr("기록을 저장할 수 없습니다. ") + save_path)


func best(target: String, solo: bool) -> float:
	var value: Variant = file.get_value("solo" if solo else "team", target, 0.0)
	return value if value is float and is_finite(value) and value > 0 else 0.0


func wins() -> int:
	var n: Variant = file.get_value("career", "wins", 0)
	return maxi(0, n) if n is int else 0


func record(target: String, elapsed: float, solo: bool, wrong: int) -> bool:
	var prev := best(target, solo)
	var pb := prev == 0 or elapsed < prev
	if pb:
		file.set_value("solo" if solo else "team", target, elapsed)
	if wrong == 0:
		file.set_value("perfect", target, true)
	file.set_value("career", "wins", wins() + 1)
	file.set_value("career", "last_gift", target)
	save()
	return pb


func record_field(stage: int, elapsed: float, solo: bool) -> bool:
	# Station records do not unlock a grocery card or replace the last gift.
	var key := ("solo" if solo else "team") + str(stage)
	var prior: Variant = file.get_value("dispatch",key,0.)
	var best_time: bool = not prior is float or prior <= 0. or elapsed < prior
	if best_time:
		file.set_value("dispatch",key,elapsed)
	file.set_value("career","wins",wins()+1)
	save()
	return best_time


func run_best(solo: bool) -> float:
	var value: Variant = file.get_value("run", "solo" if solo else "team", 0.0)
	return value if value is float and is_finite(value) and value > 0. else 0.


func record_run(total: float, solo: bool) -> bool:
	var prev := run_best(solo)
	if total <= 0. or (prev > 0. and prev <= total):
		return false
	file.set_value("run","solo" if solo else "team",total)
	save()
	return true


static func clock(seconds: float) -> String:
	var n := floori(seconds)
	return "%02d:%02d" % [floori(n / 60.0), n % 60]
