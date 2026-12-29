extends Node

## Local records are kept separate from scene state and from QA sessions.
const FONT_PATH := "res://assets/fonts/Jua-Regular.ttf"
const English = preload("res://scripts/English.gd")
const Controls = preload("res://scripts/Controls.gd")
const LANGUAGES := ["en","ko"]
const FPS_LIMITS := [60,120]
const DEFAULT_FPS := 60
const GRAPHICS_PRESETS := ["high","medium","low"]
# A comment keeps old ConfigFile readers working. It also distinguishes a
# valid empty profile from a torn write that happens to parse as an empty CFG.
const STAMP := "; trio-v1 sha256 "
signal graphics_changed
var language := "en"
var graphics_preset := "high"
var outline_enabled := true
var mirror_enabled := true
var rumble_enabled := true
var file := ConfigFile.new()
var save_path := "user://trio.cfg"
var font: Font
var ui_theme := Theme.new()
var save_error := false
var temporary := false


func _ready() -> void:
	Controls.install()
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
		_load_profile()
		Controls.load_saved()
		if OS.get_cmdline_args().has("--resolution") == false and setting("fullscreen", false):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		if file.has_section_key("options","vsync"):
			apply_vsync(setting("vsync",true))
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--max-fps"):
		apply_fps_limit(setting("fps_limit",DEFAULT_FPS),false)
	var saved_preset := str(setting("graphics_preset","high"))
	apply_graphics(saved_preset, false)
	if file.has_section_key("options","outline_enabled"):
		set_outline_enabled(bool(setting("outline_enabled",outline_enabled)), false)
	if file.has_section_key("options","mirror_enabled"):
		set_mirror_enabled(bool(setting("mirror_enabled",mirror_enabled)), false)
	rumble_enabled = bool(setting("rumble_enabled",true))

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


func apply_fps_limit(limit: int, persist := true) -> void:
	# Limit rendering only. Physics and network ticks keep their existing rates.
	Engine.max_fps = limit if limit in FPS_LIMITS else DEFAULT_FPS
	if persist:
		set_option("fps_limit",Engine.max_fps)


func apply_vsync(enabled: bool) -> void:
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--disable-vsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED)


func apply_graphics(preset: String, persist := true) -> void:
	graphics_preset = preset if preset in GRAPHICS_PRESETS else "high"
	outline_enabled = graphics_preset != "low"
	mirror_enabled = graphics_preset != "low"
	if DisplayServer.get_name() != "headless":
		var vp := get_viewport()
		if vp != null:
			match graphics_preset:
				"low":
					vp.msaa_3d = Viewport.MSAA_DISABLED
					vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
					RenderingServer.directional_shadow_atlas_set_size(1024, true)
				"medium":
					vp.msaa_3d = Viewport.MSAA_2X
					vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
					RenderingServer.directional_shadow_atlas_set_size(2048, true)
				_:
					vp.msaa_3d = Viewport.MSAA_4X
					vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
					RenderingServer.directional_shadow_atlas_set_size(4096, true)
	if persist:
		file.set_value("options","graphics_preset",graphics_preset)
		file.set_value("options","outline_enabled",outline_enabled)
		file.set_value("options","mirror_enabled",mirror_enabled)
		save()
	graphics_changed.emit()


func set_outline_enabled(on: bool, persist := true) -> void:
	outline_enabled = on
	if persist:
		set_option("outline_enabled", on)
	graphics_changed.emit()


func set_mirror_enabled(on: bool, persist := true) -> void:
	mirror_enabled = on
	if persist:
		set_option("mirror_enabled", on)
	graphics_changed.emit()


func set_rumble_enabled(on: bool, persist := true) -> void:
	rumble_enabled = on
	if not on and DisplayServer.get_name() != "headless":
		for pad in Input.get_connected_joypads():
			Input.stop_joy_vibration(pad)
	if persist:
		set_option("rumble_enabled", on)


func vfx_scale() -> float:
	match graphics_preset:
		"low": return 0.25
		"medium": return 0.55
		_: return 1.0


func rumble(weak: float, strong: float, duration := 0.08) -> void:
	if DisplayServer.get_name() == "headless" or not rumble_enabled:
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var scale := 0.5 if bool(setting("reduce_motion",false)) else 1.0
	Input.start_joy_vibration(pads[0], clampf(weak * scale, 0.0, 1.0), clampf(strong * scale, 0.0, 1.0), clampf(duration, 0.02, 0.6))


func set_language(code: String, persist := true) -> void:
	language = code if code in LANGUAGES else "en"
	TranslationServer.set_locale(language)
	# Keep the original project name so existing save folders remain valid.
	get_window().title = "Totally Earthling!" if language == "en" else "Totally Earthling! (트렌치코트 3인조)"
	if persist:
		set_option("language",language)


func setting(key: String, fallback: Variant) -> Variant:
	var value: Variant = file.get_value("options", key, fallback)
	if typeof(value) != typeof(fallback) or (value is float and not is_finite(value)):
		return fallback
	return value


func set_option(key: String, value: Variant) -> void:
	if value is float and not is_finite(value):
		return
	file.set_value("options", key, value)
	save()


func _read_profile(path: String, source_hash := "") -> ConfigFile:
	if not FileAccess.file_exists(path):
		return null
	var reader := FileAccess.open(path,FileAccess.READ)
	if reader == null:
		return null
	var body := reader.get_as_text()
	reader.close()
	if body.begins_with(STAMP):
		var split := body.find("\n")
		if split < 0:
			return null
		var expected := body.substr(STAMP.length(),split-STAMP.length())
		body = body.substr(split+1)
		if body.sha256_text() != expected or (source_hash != "" and source_hash != expected):
			return null
	elif source_hash != "" or not body.strip_edges().begins_with("["):
		return null
	var candidate := ConfigFile.new()
	return candidate if candidate.parse(body) == OK else null


func _load_profile() -> void:
	save_error = false
	var path := ProjectSettings.globalize_path(save_path)
	var current := _read_profile(path)
	if current != null:
		file = current
		return
	# Only a previously committed generation can replace a damaged save.
	var previous := _read_profile(path+".bak")
	if previous != null:
		file = previous
		save_error = not _replace(path,file)
	else:
		file = ConfigFile.new()
		save_error = FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak")


func _replace(path: String, source: ConfigFile) -> bool:
	var pending := path+".tmp"
	if DirAccess.dir_exists_absolute(path) or DirAccess.dir_exists_absolute(pending):
		return false
	var body := source.encode_to_text()
	var digest := body.sha256_text()
	var writer := FileAccess.open(pending,FileAccess.WRITE)
	if writer == null:
		return false
	writer.store_string(STAMP+digest+"\n"+body)
	writer.close()
	# Compare the actual serialized bytes before parsing. Re-encoding a
	# parsed float may round the last decimal differently.
	if _read_profile(pending,digest) == null:
		return false
	return DirAccess.rename_absolute(pending,path) == OK


func save() -> void:
	if temporary:
		return
	var path := ProjectSettings.globalize_path(save_path)
	var current := _read_profile(path)
	# Never rotate a corrupt primary over a valid backup. Both generations
	# stay beside this profile, even when QA switches save paths mid-session.
	if current != null and not _replace(path+".bak",current):
		save_error = true
		return
	save_error = not _replace(path,file)
	if save_error and current != null and not FileAccess.file_exists(path):
		DirAccess.copy_absolute(path+".bak",path)


func _time(section: String, key: String) -> float:
	var value: Variant = file.get_value(section,key,0.)
	return value if value is float and is_finite(value) and value > 0. else 0.


func best(target: String, solo: bool) -> float:
	return _time("solo" if solo else "team",target)


func wins() -> int:
	var n: Variant = file.get_value("career", "wins", 0)
	return maxi(0, n) if n is int else 0


func record(target: String, elapsed: float, solo: bool, wrong: int) -> bool:
	if elapsed <= 0. or not is_finite(elapsed) or target.is_empty() or wrong < 0:
		return false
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


func field_best(stage: int, solo: bool) -> float:
	return _time("dispatch",("solo" if solo else "team")+str(stage))


func record_field(stage: int, elapsed: float, solo: bool, total := 0.) -> bool:
	if stage not in [2,3] or elapsed <= 0. or not is_finite(elapsed):
		return false
	if not is_finite(total) or (total != 0. and total < elapsed):
		return false
	# Station records do not unlock a grocery card or replace the last gift.
	var key := ("solo" if solo else "team") + str(stage)
	var prior := field_best(stage,solo)
	var best_time := prior == 0. or elapsed < prior
	if best_time:
		file.set_value("dispatch",key,elapsed)
	if stage == 3:
		_update_run(total,solo)
	file.set_value("career","wins",wins()+1)
	save()
	return best_time


func mishap_stickers() -> int:
	var bits: Variant = file.get_value("career","mishaps",0)
	return bits if bits is int and bits >= 0 and bits < 512 else 0


func collect_mishap(card: int) -> void:
	if card < 0 or card >= 9 or mishap_stickers() & (1<<card):
		return
	file.set_value("career","mishaps",mishap_stickers() | (1<<card))
	save()


func encore_unlocked() -> bool:
	return run_best(true) > 0. or run_best(false) > 0. or _time("laundry","solo") > 0. or _time("laundry","team") > 0.


func encore_best(solo: bool) -> float:
	return _time("laundry","solo" if solo else "team")


func record_encore(elapsed: float, solo: bool) -> bool:
	if elapsed <= 0. or not is_finite(elapsed):
		return false
	var key := "solo" if solo else "team"
	var prior := _time("laundry",key)
	var pb := prior <= 0. or elapsed < prior
	if pb:
		file.set_value("laundry",key,elapsed)
	file.set_value("career","wins",wins()+1)
	save()
	return pb


func run_best(solo: bool) -> float:
	return _time("run","solo" if solo else "team")


func _update_run(total: float, solo: bool) -> bool:
	var prev := run_best(solo)
	if not is_finite(total) or total <= 0. or (prev > 0. and prev <= total):
		return false
	file.set_value("run","solo" if solo else "team",total)
	return true


func record_run(total: float, solo: bool) -> bool:
	if not _update_run(total,solo):
		return false
	save()
	return true


func s_stamps() -> int:
	var n: Variant = file.get_value("rewards", "s_stamps", 0)
	return maxi(0, n) if n is int else 0


func best_rank(key: String) -> String:
	var g: Variant = file.get_value("ranks", key, "")
	return str(g) if g is String and g in ["F", "D", "C", "B", "A", "S"] else ""


func best_score(key: String) -> int:
	var s: Variant = file.get_value("scores", key, 0)
	return maxi(0, s) if s is int else 0


func skin_unlocked(index: int) -> bool:
	if index < 0:
		return false
	if index < 4:
		return true
	var bits: Variant = file.get_value("rewards", "unlocked_skins", 15)
	var mask: int = bits if bits is int and bits >= 0 else 15
	return (mask & (1 << index)) != 0


func buy_skin(index: int, price: int) -> bool:
	if index < 4 or price <= 0 or skin_unlocked(index):
		return false
	var current := s_stamps()
	if current < price:
		return false
	var bits: Variant = file.get_value("rewards", "unlocked_skins", 15)
	var mask: int = (bits if bits is int and bits >= 0 else 15) | 15 | (1 << index)
	file.set_value("rewards", "s_stamps", current - price)
	file.set_value("rewards", "unlocked_skins", mask)
	save()
	return true


func unlock_achievement_skin(index: int) -> bool:
	if index < 4 or skin_unlocked(index):
		return false
	var bits: Variant = file.get_value("rewards", "unlocked_skins", 15)
	var mask: int = (bits if bits is int and bits >= 0 else 15) | 15 | (1 << index)
	file.set_value("rewards", "unlocked_skins", mask)
	return true


func record_rank(key: String, grade: String, score: int, run_s_complete := false) -> Dictionary:
	var Rank = preload("res://scripts/RankScore.gd")
	var prev_grade := best_rank(key)
	var had_s := prev_grade == "S"
	var new_best_rank := Rank.grade_index(grade) > Rank.grade_index(prev_grade)
	if new_best_rank:
		file.set_value("ranks", key, grade)
	if score > best_score(key):
		file.set_value("scores", key, score)
	var stamps_earned := 0
	var first_s := false
	if grade == "S":
		first_s = not had_s
		stamps_earned = 2 if first_s else 1
		file.set_value("rewards", "s_stamps", s_stamps() + stamps_earned)
	var unlocked_skins: Array[int] = []
	if run_s_complete:
		if Rank.grade_index("S") > Rank.grade_index(best_rank("run")):
			file.set_value("ranks", "run", "S")
		if unlock_achievement_skin(8):
			unlocked_skins.append(8)
	if key == "stage_4" and grade == "S":
		if unlock_achievement_skin(9):
			unlocked_skins.append(9)
	save()
	return {
		"stamps_earned": stamps_earned,
		"first_s": first_s,
		"total_stamps": s_stamps(),
		"unlocked_skins": unlocked_skins,
		"new_best_rank": new_best_rank,
	}


static func clock(seconds: float) -> String:
	var n := floori(seconds)
	return "%02d:%02d" % [floori(n / 60.0), n % 60]
