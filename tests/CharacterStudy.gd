extends Node

## Offline cast comparison. No changes to saves or to the live GLBs.
const UI = preload("res://scripts/Sticker.gd")
const VARIANTS = ["peach","midnight","forest","stakeout","superette","patchwork","haunted","mochi"]
const TITLES = ["피치 소다","미드나잇","숲속 마트","잠복근무","골목 슈퍼","인형 극장","심야 괴담"]
const SHADOWS = [Color("1d2639"),Color("46222d"),Color("17323c"),Color("292046")]
const INKS = [Color("ff7649"),Color("ffb443"),Color("b9ed58"),Color("67ecd3")]
const TONES = [Color("ff8e8d"),Color("939dff"),Color("54cca5")]
const LIGHT = [Color("ffe9cd"),Color("d9eeff"),Color("e2fbbf")]
const FILES = {"clerk":"crew_clerk.glb","trio":"trench_trio.glb"}
const JOINTS = {
	"clerk":["clerk_Body","clerk_Head","clerk_Eyes","clerk_Brows","clerk_Gasp","clerk_Smile","clerk_ArmLeft","clerk_ArmRight","clerk_LegLeft","clerk_LegRight"],
	"trio":["Coat","Captain","Picker","Scout","CaptainEyes","PickerEyes","ScoutEyes","Fedora","Wave","Carry"]
}
const OUT = "res://builds/characters/"
var base := false
var second := false
var market := false
var tower := false
var side := false


func _ready() -> void:
	GameProfile.temporary = true
	GameProfile.file.clear()
	# This renderer runs faster than the audio mixer at fixed frame rates.
	# Discard the autoload's startup audio before capturing any poses.
	SoundFX._silent = true
	SoundFX._stop_audio()
	if not OS.has_feature("editor"):
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_tree().create_timer(90).timeout.connect(func(): get_tree().quit(1))
	run.call_deferred()


func cast(i: int, role: String) -> Node3D:
	var path := "res://art_source/cast_variants/%s/%s.glb" % [VARIANTS[i],role]
	if base:
		path = "res://assets/models/" + FILES[role]
	var model := VisualAssets.instantiate_glb(path)
	assert(model != null, path)
	for key in JOINTS[role]:
		assert(model.find_child(key,true,false) != null,path + " missing " + key)
	return model


func run() -> void:
	var args := OS.get_cmdline_user_args()
	base = args.has("--base")
	second = args.has("--new")
	tower = args.has("--tower")
	side = args.has("--side")
	market = args.has("--market") or tower
	if args.has("--store"):
		var index := int(args[args.find("--store")+1])
		await in_game(index)
	elif market:
		await sheet("cast")
	else:
		for role in ["clerk","trio"]:
			await sheet(role)
	print("PASS cast")
	SoundFX.quit_game()


func in_game(i: int) -> void:
	# Install preview copies into this process only, before loading the game scene.
	for role in FILES:
		var preview := cast(i,role)
		var path: String = "res://assets/models/" + FILES[role]
		if VisualAssets._glb_cache.has(path):
			VisualAssets._glb_cache[path].free()
		VisualAssets._glb_cache[path] = preview
	var main = load("res://scenes/Main.tscn").instantiate()
	add_child(main)
	var tag: String = VARIANTS[i] + "_"
	await get_tree().create_timer(.92).timeout
	await save_view(get_viewport(),tag+"lobby")
	var trio = main.lobby._trio
	trio.set_style(1)
	await get_tree().create_timer(.24).timeout
	assert(trio._jump > 0.)
	trio.set_style(0)
	NetworkManager.start_solo(0)
	main.dev_freeze_suspicion = true
	main.rig.global_position = Vector3(5.9,.1,4.6)
	main.rig.rotation.y = -PI*.5
	await get_tree().create_timer(.32).timeout
	main.rig.active = false
	main.hud.visible = false
	var clerk = main.mart.clerk_npc
	assert(clerk._parts.size() == 9)
	var cam: Camera3D = main.rig.cam_head
	cam.look_at_from_position(Vector3(6.21,1.76,4.84),Vector3(8.42,1.58,5.62),Vector3.UP)
	cam.fov = 41.
	await get_tree().create_timer(.94).timeout
	await save_view(get_viewport(),tag+"store")
	for item in main.mart.shop_items:
		if item.trap_kind == "trap_sound":
			main.relay.mark(item.item_id,0)
			main.relay.mark(item.item_id,2)
			main._move_item(item,main.ItemAction.TAKE)
			main._on_place_requested(Vector3.ZERO,"mid")
			break
	await get_tree().create_timer(2.3).timeout
	assert(main.belt_scanned)
	main.relay.tuned = true
	main.relay.solved = true
	main.rig.mustache_glitch = 0.
	main.rig.eye_glitch = 0.
	main.rig.mouth_glitch = 0.
	main.rig.arm_reach = 0.
	await get_tree().create_timer(1.12).timeout
	main.hud.visible = true
	main._on_grab_or_pay_requested(Vector3.ZERO,"mid")
	await get_tree().create_timer(1.45).timeout
	assert(main.reviewing,"submission did not start")
	assert(not clerk._parts.Gasp.visible,"unexpected alert during scan")
	await save_view(get_viewport(),tag+"scan")
	await get_tree().create_timer(1.65).timeout
	assert(not main.reviewing and main.wrong_count == 1 and clerk._parts.Gasp.visible)
	await save_view(get_viewport(),tag+"gasp")
	main._return_to_lobby()
	await get_tree().create_timer(1.15).timeout
	main.queue_free()
	await get_tree().process_frame


func save_view(view: Viewport, file: String) -> void:
	await RenderingServer.frame_post_draw
	var capture := view.get_texture().get_image()
	var prefix := "reference_" if base and not (file == "market" or file.begins_with("mochi_")) else ""
	if view == get_viewport() and capture.get_width() != 1600:
		prefix += str(capture.get_width()) + "_"
	var err := capture.save_png(OUT + prefix + file + ".png")
	assert(err == OK,file)
	print("Captured ",file)


func sheet(role: String) -> void:
	var subjects: Array[Node3D] = []
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1440 if market else (2880 if second else 2160),982)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	add_child(viewport)
	for column in (2 if market else (4 if second else 3)):
		var i := 7 if market else column + (3 if second else 0)
		if market:
			role = "trio" if column == 0 or tower else "clerk"
		var stage := Control.new()
		stage.position = Vector2(720*column,0)
		stage.size = Vector2(720,982)
		stage.clip_contents = true
		stage.theme = GameProfile.ui_theme
		viewport.add_child(stage)
		if market:
			stage.draw.connect(market_card.bind(stage,column))
		else:
			stage.draw.connect(paint.bind(stage,i,role))
			var text := UI.label(stage,TITLES[i],54,UI.PAPER if second else UI.INK,true)
			text.position = Vector2(162,38)
			text.size = Vector2(496,86)
			var letter := UI.label(stage,"ABCDEFG"[i],64,UI.INK if second else UI.PAPER,true)
			letter.position = Vector2(201,32)
			letter.size = Vector2(90,96)
			letter.position.x += 12. if i == 1 else 0.
		var portrait := SubViewport.new()
		portrait.size = Vector2i(1296,1512)
		portrait.transparent_bg = true
		portrait.own_world_3d = true
		portrait.msaa_3d = Viewport.MSAA_4X
		portrait.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		stage.add_child(portrait)
		var model := cast(i,role)
		portrait.add_child(model)
		VisualAssets.cartoon_cast(model)
		var clerk := role == "clerk"
		model.rotation.y = PI+.15 if clerk else -.13
		if tower:
			subjects.append(model)
			if column == 1 or side:
				for key in ["Overcoat","Wave","Carry","Fedora"]:
					model.find_child(key,true,false).hide()
			if side:
				model.rotation.y = -1.57 if column == 0 else 2.76
			else:
				model.rotation.y = -.04 if column == 0 else -.29
		if second:
			model.rotation.y = PI+.095 if clerk else -.08
		if clerk and i == 2:
			model.position.x = -.16
		if clerk:
			model.find_child("clerk_Gasp",true,false).hide()
			model.find_child("clerk_Head",true,false).rotation.z = -.045
			model.find_child("clerk_ArmLeft",true,false).rotation.z = -.12
			model.find_child("clerk_ArmRight",true,false).rotation.z = .12
		else:
			model.find_child("Wave",true,false).rotation.z = .11
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 2.65 if clerk else 3.76
		camera.far = 15.
		camera.environment = Environment.new()
		camera.environment.background_mode = Environment.BG_COLOR
		portrait.add_child(camera)
		var y := 1.18 if clerk else 1.66
		camera.position = Vector3(0,y+.58,8)
		camera.look_at(Vector3(0,y,0))
		VisualAssets.attach_outline_postprocess(camera,1,true)
		var image := TextureRect.new()
		image.texture = portrait.get_texture()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.size = Vector2(720,840)
		image.position = Vector2(0,121)
		if market:
			image.position.y = 62
		stage.add_child(image)
	await get_tree().process_frame
	await get_tree().process_frame
	var file := "market" if market else ("new_" if second else "") + role
	if tower:
		file = "tower_side" if side else "tower"
	await save_view(viewport,file)
	if tower and OS.get_cmdline_user_args().has("--spin"):
		await turntable(viewport,subjects)
	viewport.queue_free()
	await get_tree().process_frame


func turntable(viewport: SubViewport, models: Array[Node3D]) -> void:
	var folder := "res://.shots/tower/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for frame in 150:
		var phase := TAU*frame/150.
		var turn := phase - sin(phase)*.82
		for i in 2:
			var model := models[i]
			model.rotation.y = -.17 - turn
			model.find_child("Wave",true,false).rotation.z = .15+.135*sin(4.*phase)
			for j in 3:
				var gaze: String = ["CaptainEyes","PickerEyes","ScoutEyes"][j]
				var blink := absf(frame - 12 - j*5)
				model.find_child(gaze,true,false).scale.y = clampf(blink*.48,.07,1.)
		await RenderingServer.frame_post_draw
		var path := folder + "%03d.png" % frame
		var err := viewport.get_texture().get_image().save_png(path)
		assert(err == OK,path)


func market_card(stage: Control,column: int) -> void:
	var cream := Color("fff2d8")
	var accent := Color("96e2cc") if column == 0 else Color("ffb8a7")
	stage.draw_rect(Rect2(0,0,720,982),cream)
	stage.draw_circle(Vector2(360,494),318,accent,true,-1,true)
	stage.draw_circle(Vector2(360,494),328,accent,false,3,true)
	for p in [Vector3(91,318,24),Vector3(133,279,11),Vector3(583,687,26),Vector3(621,647,10)]:
		sparkle(stage,int(p.x),int(p.y),p.z)
	stage.draw_set_transform(Vector2(360,853),0.,Vector2(1,.14))
	stage.draw_circle(Vector2.ZERO,202,Color("51344642"),true,-1,true)
	stage.draw_set_transform(Vector2.ZERO)
	for j in 18:
		for k in 2:
			stage.draw_rect(Rect2(40*j,902+40*k,40,40),accent if (j+k)%2 == 0 else accent.lerp(cream,.66))


func sparkle(stage: Control,x: int,y: int,r: float) -> void:
	var shape := PackedVector2Array()
	for j in 8:
		var point := Vector2.RIGHT.rotated(PI*j*.25) * r
		point.y *= 1.33
		shape.append(Vector2(x,y) + (point if j%2 == 0 else point*.28))
	stage.draw_colored_polygon(shape,UI.PAPER)


func paint(stage: Control,i:int,role: String) -> void:
	if i >= 3:
		night(stage,i-3,role)
		return
	var tone: Color = TONES[i]
	var cream: Color = LIGHT[i]
	stage.draw_rect(Rect2(0,0,720,982),cream)
	stage.draw_circle(Vector2(360,524),323,tone.lerp(cream,.42),true,-1,true)
	for j in 12:
		for k in 6:
			var pt := Vector2(28+j*20,240+k*20)
			if Vector2(115,290).distance_to(pt) < 90.:
				stage.draw_circle(pt,3.6,Color(UI.INK,.14),true,-1,true)
				stage.draw_circle(Vector2(720,1020)-pt,3.6,Color(UI.INK,.14),true,-1,true)
	sparkle(stage,593,251,31)
	sparkle(stage,640,296,11)
	sparkle(stage,108,700,26)
	sparkle(stage,77,737,10)
	stage.draw_circle(Vector2(360,2040),1255,tone,true,-1,true)
	stage.draw_set_transform(Vector2(360,910),0.,Vector2(1,.16))
	stage.draw_circle(Vector2.ZERO,185 if role == "clerk" else 162,Color(UI.INK,.21),true,-1,true)
	stage.draw_set_transform(Vector2.ZERO)
	var p := Vector2(258 if i == 1 else 246,81)
	stage.draw_circle(p,43,UI.INK,true,-1,true)
	if i:
		stage.draw_line(Vector2(1,0),Vector2(1,982),UI.INK,4.)


func night(stage: Control, j: int, role: String) -> void:
	var accent: Color = INKS[j]
	var dark: Color = SHADOWS[j]
	stage.draw_rect(Rect2(0,0,720,982),dark)
	var center := Vector2(360,523)
	stage.draw_circle(center,315,dark.lerp(accent,.22),true,-1,true)
	stage.draw_arc(center,326,-.88,3.95,120,Color(accent,.4),2.,true)
	for r in 9:
		for c in 9:
			if c+r < 9:
				var p := Vector2(24+c*18,189+r*18)
				var color := Color(accent,.40)
				stage.draw_circle(p,4.-.32*(r+c),color)
				stage.draw_circle(Vector2(720,1007)-p,4.-.32*(r+c),color)
	stage.draw_colored_polygon(PackedVector2Array([Vector2(0,842),Vector2(720,774),Vector2(720,982),Vector2(0,982)]),dark.lerp(accent,.37))
	stage.draw_set_transform(Vector2(360,911),-.01,Vector2(1,.15))
	stage.draw_circle(Vector2.ZERO,191 if role == "clerk" else 216,Color("1512229c"),true,-1,true)
	stage.draw_set_transform(Vector2.ZERO)
	stage.draw_line(Vector2(0,3),Vector2(720,3),accent,8)
	stage.draw_circle(Vector2(246,81),43,accent,true,-1,true)
	if j:
		stage.draw_line(Vector2(2,0),Vector2(2,982),Color("141324"),6)
