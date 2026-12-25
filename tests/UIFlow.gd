extends Node

## In-engine desktop UI regression. Pass --profile-test to isolate saves.
const Grip = preload("res://tests/MouseGrip.gd")
@onready var main = $Main
@onready var lobby = main.lobby
@onready var rig = main.rig
var folder: String
var done := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var window := DisplayServer.window_get_size()
	folder = "res://.shots/ui_" + str(window.x) + ("_4x3" if window.x * 3 == window.y * 4 else "")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	get_tree().create_timer(195).timeout.connect(func(): check(false,"deadline"))
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok and not done:
		push_error("FAIL " + what)
		done = true
		get_tree().quit(1)


func wait(seconds := .35) -> void:
	await get_tree().create_timer(seconds).timeout


func shot(key: String) -> void:
	await wait()
	await RenderingServer.frame_post_draw
	if main.playing and main.hud._right.is_visible_in_tree():
		var margin: float = main.hud._layer.size.x - main.hud._right.get_rect().end.x
		check(absf(margin - 19.) < 2., "tools pinned right at " + key)
	if main.playing and main.hud.story._active:
		var dialogue = main.hud.story
		var panel: PanelContainer = dialogue._box if dialogue._box.visible else dialogue._subtitle
		check(Rect2(Vector2.ZERO,dialogue.size).encloses(panel.get_rect()),"caption inside viewport " + key)
		if main.hud._guide.is_visible_in_tree():
			check(not panel.get_global_rect().intersects(main.hud._guide.get_global_rect()),"separate actions and dialogue " + key)
		if main.match_ended:
			var receipt = main.hud._result.get_child(1).get_child(0)
			check(receipt.get_global_rect().end.y < panel.get_global_rect().position.y, "receipt unobstructed")
	if key in ["head","cloud"]:
		var y: float = main.hud._feedback.state.focus_uv.y * main.hud._layer.size.y
		check(main.hud._task.visible and not main.hud._guide.visible, "single shelf prompt")
		check(absf(main.hud._task.get_rect().get_center().y - y) > 114., "product clear of prompt")
	if key in ["review","review_late","decoy_review","robot_head","robot_legs"]:
		for widget in [main.hud._progress,main.hud._right,main.hud._headset,main.hud._dial,main.hud._task,main.hud._feedback,main.hud._guide]:
			check(not widget.is_visible_in_tree(),"only the neutral robot during review " + key)

	var image := get_viewport().get_texture().get_image()
	check(image.save_png(folder.path_join(key + ".png")) == OK,"save " + key)
	print("Shot ",key)


func edge(code: Key,down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func press(code: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func click(title: String) -> void:
	await wait(.3)
	for button in main.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and (button.text.begins_with(title) or (button.text.is_empty() and button.tooltip_text.begins_with(button.tr(title)))):
			await tap_button(button)
			return
	check(false, "button " + title)


func tap_button(button: Button) -> void:
	var pos: Vector2 = button.get_global_transform_with_canvas() * (button.size*.5)
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	get_viewport().push_input(motion,true)
	print("Click ",button.text," ",pos," on ",get_viewport().gui_get_hovered_control())
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = pos
		event.global_position = pos
		event.pressed = down
		get_viewport().push_input(event,true)
	await wait(.1)


func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"), "use --profile-test")
	await wait(.6)
	await shot("lobby")
	check(SoundFX.score.scene_name() == "lobby","fresh process starts in the lobby")
	if OS.get_cmdline_user_args().has("--reopen"):
		check(GameProfile.wins() >= 1 and SoundFX.muted and GameProfile.setting("dialogue",-1) == 0, "record + sound and dialogue persistence")
		await click("수집 기록")
		await shot("records")
		check(lobby._page == "records", "records reopened")
		press(KEY_ESCAPE)
		SoundFX.toggle_mute()
		finish()
		return
	var actor = lobby._stage.find_child("TrioDisplay",true,false)
	check(actor != null, "3D title cast")
	if actor == null:
		return
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = actor.get_global_transform_with_canvas() * (actor.size*.5)
	get_viewport().push_input(tap,true)
	tap.pressed = false
	get_viewport().push_input(tap,true)
	check(actor._jump > .9, "title jump")
	await shot("jump")
	await tap_button(lobby._coat_view)
	check(actor.uncovered and not actor._parts.Overcoat.visible, "show the stack")
	await wait(.53)
	await shot("stack")
	var center: Vector2 = actor.get_global_transform_with_canvas() * (actor.size*.5)
	var motion := InputEventMouseMotion.new()
	motion.position = center
	get_viewport().push_input(motion,true)
	tap.pressed = true
	tap.position = center
	get_viewport().push_input(tap,true)
	motion.relative = Vector2(-actor.size.x*.35,0)
	motion.position += motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(motion,true)
	tap.pressed = false
	tap.position = motion.position
	get_viewport().push_input(tap,true)
	await shot("turn")
	check(absf(actor._model.rotation.y) > 2. and not actor._dragging, "inspect tower from behind")
	await tap_button(lobby._coat_view)
	check(not actor.uncovered and actor._parts.Overcoat.visible, "put coat back on")
	await tap_button(lobby._coat_view)
	if SoundFX.muted:
		SoundFX.toggle_mute()
	await tap_button(lobby._swatches[1])
	check(not actor.uncovered and not lobby._coat_view.button_pressed, "style restores coat")
	check(GameProfile.setting("style",0) == 1, "style via button")
	await shot("mint")
	await click("작전 수첩")
	await shot("book")
	check(lobby._page == "guide", "guide")
	await click("2   계산과 탈출")
	await shot("guide_checkout")
	await click("3   기호")
	await shot("legend")
	await click("확인")
	await click("설정")
	await shot("settings")
	var score = SoundFX.score
	var transport: AudioStreamPlayer = score.player
	var mix := transport.stream as AudioStreamSynchronized
	check(transport.playing and score.weight("lounge") > .95 and score.weight("sneak") < .01, "lobby music")
	check(mix != null and mix.stream_count == 9, "all nine score layers share one transport")
	if mix == null:
		return
	for i in mix.stream_count:
		var track := mix.get_sync_stream(i) as AudioStreamWAV
		check(track != null and track.loop_mode == AudioStreamWAV.LOOP_FORWARD and is_equal_approx(track.get_length(),38.4), "loop available on layer %d" % i)
		if track:
			check(track.loop_begin == 0 and track.loop_end == roundi(track.mix_rate*38.4),"loop sample boundaries on layer %d" % i)
	for mode in [1,2,0]:
		await click("대사 표시")
		check(GameProfile.setting("dialogue",0) == mode,"dialogue preference")
	if OS.get_cmdline_user_args().has("--options"):
		var sliders: Array = lobby._sheet.find_children("*","HSlider",true,false)
		sliders[0].value = 35
		sliders[1].value = 60
		check(is_equal_approx(SoundFX.music_gain,.35) and is_equal_approx(SoundFX.fx_gain,.60),"gain controls")
		await click("전체 화면")
		await wait(.7)
		check(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, "fullscreen")
		await shot("full")
		await click("창 모드")
		await wait(.7)
		check(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED, "windowed")
	await click("모두 음소거")
	check(SoundFX.muted and AudioServer.is_bus_mute(0), "mute")
	press(KEY_ESCAPE)
	await click("친구와 잠입")
	await shot("room")
	lobby._address.text = "not-an-ip"
	await click("참가")
	check(NetworkManager.is_solo and not lobby._status.text.is_empty(),"invalid ip")
	if OS.get_cmdline_user_args().has("--options"):
		lobby._address.text = "TC1|127.0.0.1|7777|ABC234"
		await click("참가")
		await wait(8.5)
		check(NetworkManager.is_solo and lobby._status.text.contains("연결"),"join timeout")
	lobby._name_field.text = "우주인"
	await click("방 만들기")
	await shot("host")
	check(NetworkManager.peer_names.get(1) == "우주인","host name")
	check(NetworkManager.local_role == NetworkManager.UNASSIGNED, "no roles before assembly")
	await click("준비 완료")
	check(NetworkManager.peer_ready.get(1,false) and lobby._start_btn.disabled, "wait for two guests")
	await click("준비 취소")
	await click("방 나가기")
	await click("혼자 잠입")
	await shot("solo")
	await click("1    머리")
	check(main.playing,"start")
	check(score.scene_name()=="sneak","scene changes while muted")
	await shot("start")
	check(not main.hud._progress.visible and main.hud._guide.visible,"untimed entrance skips the clock")
	check(not main.hud._right.visible,"no healthy disguise buttons or empty meter")
	var story = main.hud.story
	check(story._box.visible and SoundFX._dialogue,"intro dialogue")
	press(KEY_SPACE)
	await shot("talk")
	check(story._index == 1 and story._icon.texture != null, "next by key")
	await tap_button(story._next)
	await shot("talk_legs")
	check(story._index == 2, "next by mouse")
	press(KEY_SPACE)
	check(not story._box.visible and not SoundFX._dialogue,"dismiss local dialogue")
	press(KEY_M)
	check(not SoundFX.muted and SoundFX._playback != null,"game audio enabled")
	await wait(.55)
	check(transport.playing and not transport.stream_paused and transport.stream==mix and not AudioServer.is_bus_mute(0),"resume synchronized music")
	check(score.weight("sneak") > .95 and score.weight("lounge") < .01 and is_zero_approx(SoundFX._duck_db),"scene crossfade")
	if OS.get_cmdline_user_args().has("--options"):
		transport.seek(38.4 - .35)
		await wait(.95)
		check(transport.playing and fposmod(transport.get_playback_position(),38.4) < 2.,"real music loop")
	press(KEY_3)
	press(KEY_F)
	await wait(.68)
	var cooldown: float = main.stomp_cooldown
	press(KEY_F)
	check(cooldown > 0 and cooldown == main.stomp_cooldown, "stomp cooldown")
	await shot("pulse")
	check(rig.cam_legs.cull_mask == rig.BOOT_LAYER, "no mart, shelf, item or staff geometry seen through coat hem")
	check(rig._disguise.visible and rig._disguise.find_child("Captain",true,false) != null, "human exterior")
	for part in rig._disguise.find_children("*","MeshInstance3D",true,false):
		check((part.layers & (rig.cam_legs.cull_mask | rig.cam_arms.cull_mask | rig.cam_head.cull_mask)) == 0, "no exterior clipping")
	press(KEY_2)
	await shot("buttonhole")
	check(main.hud._peep_mat.get_shader_parameter("custom_dye"),"lining dye")
	press(KEY_1)
	press(KEY_ESCAPE)
	await shot("pause")
	check(get_tree().paused,"pause")
	await click("계속하기")
	check(not get_tree().paused,"unpause")
	press(KEY_F1)
	check(get_tree().paused and lobby._page == "guide","in-game help")
	press(KEY_F1)
	check(not get_tree().paused,"resume from help")
	main.dev_freeze_suspicion = true
	# The host meter naturally decays at 5.5 points/s while staff are frozen.
	# Exercise both the rising and falling transitions on this same order.
	check(score.weight("pulse") < .01 and score.weight("chase") < .01, "calm at the entrance")
	main.suspicion = 98.
	await wait(2.)
	check(main.hud._danger.is_visible_in_tree(),"suspicion reveals the eye meter")
	check(score.weight("pulse") > .5 and score.weight("chase") > .5, "high suspicion layers")
	check(transport.playing and transport.stream == mix and is_equal_approx(transport.pitch_scale,1.), "tension keeps the musical clock")
	main.suspicion = 0.
	for label in main.mart.find_children("*","Label3D",true,false):
		if label.text in ["01","02","03","냉장고","중앙","음료"]:
			check(not (label.layers & rig.cam_arms.cull_mask),"no sharp text over fog")
	var item
	for candidate in main.mart.shop_items:
		if candidate.is_overlord_target:
			item = candidate
		for mesh in candidate.find_children("*","GeometryInstance3D",true,false):
			if candidate._mesh_root.is_ancestor_of(mesh):
				check(mesh.layers == 16 and not (mesh.layers & rig.cam_arms.cull_mask), "no appearance leaks")
			elif candidate._cloud.is_ancestor_of(mesh):
				check(mesh.layers == 4 and not (mesh.layers & rig.cam_head.cull_mask),"exclusive mist")
	var fridge: bool = item.zone_key == "fridge"
	rig.global_position = main.mart.stand_for(item)
	rig.global_position.y = .1
	rig.rotation.y = 0 if fridge else -PI*.5
	rig.dev_force_stance = 1 if item.height_tier == "high" else (-1 if item.height_tier == "low" else 0)
	rig.head_pitch = -.05
	await wait(3.8)
	check(score.weight("pulse") < .01 and score.weight("chase") < .01, "calm after suspicion recedes")
	await shot("head")
	check(not main.hud._danger.is_visible_in_tree(),"eye meter clears at zero")
	var slips: Array = main.hud._clues.find_children("*","Label",true,false)
	check(slips.size()==3,"three reference lots")
	for slip in slips:
		check(slip.text.begins_with("LOT ") and slip.text.length()==6,"no product name readout")
	press(KEY_Z)
	await wait(.4)
	check(main.team.notes.size() == 1 and main.team.notes[0].votes == [0,-1,-1],"head pin")
	check(not main.hud._callout.visible,"the sender sees a pin without a duplicate message")
	press(KEY_R)
	check(main.relay.stamps == 1, "head stamp")
	press(KEY_3)
	await shot("height")
	check(not main.hud._dial._button.visible, "only one F action for planting feet")
	var readout: Dictionary = main._build_hud_state(item)
	check(readout.shelf_slot == item.row_idx*4+item.column_idx and not readout.target_spec.has("shape_key") and readout.tactile_scan.mode == "empty" and readout.bearing == Vector2.ZERO,"anonymous shelf alignment")
	press(KEY_R)
	check(main.relay.stamps == 1, "legs cannot brace before planting feet")
	press(KEY_F)
	press(KEY_R)
	check(main.relay.stamps == 1, "wait for the boots to settle")
	await wait(1.17)
	await shot("footing")
	readout = main._build_hud_state(item)
	check(readout.shelf.sampled and readout.shelf.braced,"boots planted")
	check(not readout.shelf.has("pattern") and not readout.target_spec.has("pattern_id"),"no rhythm on the plate or order")
	press(KEY_R)
	check(main.relay.stamps == 5, "leg stamp")
	press(KEY_2)
	await wait(1.4)
	await shot("cloud")
	readout = main._build_hud_state(item)
	check(not readout.shelf.has("pattern"),"no floor code on touch view")
	check(readout.tactile_scan == {"mode":"ready"} and readout.touch == 0.,"no passive scan")
	check(not main.hud._right.is_visible_in_tree(),"no product readout before contact")
	edge(KEY_Z,true)
	await wait(.42)
	press(KEY_D)
	await shot("vote")
	check(not main.hud._task.visible,"reply selector replaces shelf actions")
	edge(KEY_Z,false)
	await wait(.15)
	check(main.team.notes[0].votes == [0,2,-1] and not rig.choosing,"torso reply")
	edge(KEY_F,true)
	await wait(.85)
	edge(KEY_F,false)
	check(main.held_item_node == null,"keyboard cannot pick up a product")
	Grip.edge(get_viewport(),true)
	await wait(.28)
	readout = main._build_hud_state(item)
	check(readout.touch > 0. and readout.touch < 1. and readout.tactile_scan == {"mode":"grip"},"hold progress without properties")
	await wait(.62)
	Grip.edge(get_viewport(),false)
	await wait(.08)
	check(main.held_item_node == item,"release keeps the cloud in hand")
	await shot("gloves")
	check(main.hud._handling.is_visible_in_tree(),"handling controls appear on pickup")
	check(main.hud._tool.get_children() == [main.hud._hide_hands],"only the safety hint may appear in the right corner")
	Grip.edge(get_viewport(),true,MOUSE_BUTTON_RIGHT)
	await wait(.35)
	Grip.edge(get_viewport(),false,MOUSE_BUTTON_RIGHT)
	check(main.held_item_node == item,"right mouse never drops the item")
	await shot("grip")
	check(story._subtitle.visible and not story._box.visible and SoundFX._duck_db < -3.0,"subtitles and duck")
	press(KEY_Z)
	await shot("ping")
	check(main.hud._callout.visible,"ping")
	main._on_rig_bump_vibration(rig.position)
	await shot("wobble")
	check(main.hud._hide_hands.is_visible_in_tree() and not main.hud._task.visible,"grip warning clear of balance bar")
	check(main.balance > .28,"carry meter")
	press(KEY_3)
	await shot("sonar")
	rig.dev_force_stance = 0
	press(KEY_2)
	rig.global_position = Vector3(5.9,.1,4.6)
	rig.rotation.y = -PI*.5
	await wait()
	check(main.hud._task.visible and not main.hud._hide_hands.is_visible_in_tree() and not main.hud._handling.is_visible_in_tree(),"place prompt replaces the handling guide")
	press(KEY_G)
	await shot("belt")
	check(score.scene_name()=="till", "belt starts checkout music")
	await wait(1.9)
	check(score.weight("till") > .5 and score.weight("jury") < .01, "checkout music before review")
	check(main.belt_scanned, "barcode")
	press(KEY_F)
	check(not main.relay.tuned and not main.reviewing,"lock before stomp")
	press(KEY_3)
	await shot("listen")
	await click("F    벨트 고정")
	check(main.relay.tuned, "belt held steady")
	await wait(.4)
	await shot("belt_steady")
	press(KEY_1)
	await shot("repair")
	for key in [KEY_Q,KEY_E,KEY_F]:
		press(key)
	press(KEY_2)
	await wait(.2)
	for key in [KEY_J,KEY_K,KEY_L]:
		press(key)
	check(not main.relay.solved and not main.reviewing, "typing cannot submit")
	await shot("submit")
	await click("F   직원에게 맡기기")
	await shot("review")
	check(main.relay.solved and main.reviewing and main.hud.review.waiting and not main.paid and main.mart.review_ring.visible,"robot still checking")
	check(score.scene_name()=="jury", "confirmation starts review music")
	press(KEY_F)
	await wait(1.1)
	await shot("review_late")
	check(main.reviewing and not main.paid and not main.mart._belt_paid,"no early approval")
	check(score.scene_name()=="jury" and score.weight("jury") > .5,"neutral review until approval")
	await wait(1.1)
	await shot("approved")
	check(main.hud._headset.visible and main.hud._step.is_visible_in_tree(),"exit cue after announcement")
	check(main.paid and not main.reviewing and main.hud.review.title.text == "주문 일치", "approve and pay")
	check(score.scene_name()=="escape", "approved escape cue")
	press(KEY_M)
	check(SoundFX.muted, "mute before reopen")
	press(KEY_1)
	rig.global_position = main.mart.exit_pos
	await shot("win")
	check(story._box.visible and story._ending, "epilogue")
	press(KEY_SPACE)
	check(story._index == 1, "advance epilogue by Space")
	await shot("epilogue")
	check(main.match_ended and GameProfile.wins() >= 1,"victory")
	check(score.scene_name()=="win", "victory cue")
	await click("새 지령")
	check(main.playing and not main.match_ended,"retry")
	if OS.get_cmdline_user_args().has("--verdict") or OS.get_cmdline_user_args().has("--options"):
		await wrong_checkout()
	main._finish_match(false)
	await shot("lost")
	check(score.scene_name()=="loss", "loss cue")
	await click("연속 작전")
	await shot("run")
	check(main.run_stage == 1 and not main.match_ended,"start 3-stage run")
	main._finish_match(false)
	await shot("checkpoint")
	var target: String = main.target_spec.name
	await click("이 단계 다시")
	check(main.target_spec.name == target and not main.match_ended,"retry checkpoint")
	main._finish_match(false)
	await click("로비로")
	check(not main.playing and lobby._scene.visible,"back")
	check(score.scene_name()=="lobby" and not SoundFX._dialogue and not story._active,"clear narrative and restore lobby music")
	await tap_button(lobby._swatches[0])
	check(GameProfile.setting("style",0) == 0,"reset style")
	await click("혼자 잠입")
	await click("3    다리")
	press(KEY_ESCAPE)
	await click("설정")
	await click("대사 표시")
	await click("돌아가기")
	await click("계속하기")
	await shot("subtitles")
	check(story._subtitle.visible and not story._box.visible,"subtitle-only setting")
	press(KEY_ESCAPE)
	await click("설정")
	await click("대사 표시")
	await click("돌아가기")
	await click("계속하기")
	await wait(.3)
	check(not story._active and not SoundFX._dialogue,"dialogue disabled")
	press(KEY_ESCAPE)
	await click("설정")
	await click("대사 표시")
	await click("돌아가기")
	await click("로비로 나가기")
	await click("나가기")
	check(not get_tree().paused and not main.playing and not GameProfile.save_error,"leave")
	check(score.scene_name()=="lobby", "return from pause to lobby music")
	finish()


func wrong_checkout() -> void:
	main.dev_freeze_suspicion = true
	var item
	for candidate in main.mart.shop_items:
		if candidate.trap_kind == "trap_tactile":
			item = candidate
	var fridge: bool = item.zone_key == "fridge"
	rig.global_position = main.mart.stand_for(item)
	rig.global_position.y = .1
	rig.rotation.y = 0 if fridge else -PI*.5
	rig.dev_force_stance = 1 if item.height_tier == "high" else (-1 if item.height_tier == "low" else 0)
	await wait(.65)
	press(KEY_2)
	await wait(.2)
	check(main.relay.stamps == 0,"no confirmations required")
	await Grip.hold(get_tree())
	check(main.held_item_node == item,"take decoy directly with the mouse")
	await shot("decoy")
	rig.dev_force_stance = 0
	rig.global_position = Vector3(5.9,.1,4.6)
	rig.rotation.y = -PI*.5
	await wait()
	press(KEY_G)
	press(KEY_1)
	await shot("decoy_belt")
	await wait(1.95)
	check(main.wrong_count == 0 and main.belt_scanned and not main.paid,"decoy also reaches handoff")
	check(SoundFX.score.scene_name()=="till" and SoundFX.score.weight("jury") < .01,"normal checkout cue on decoy")
	press(KEY_3)
	press(KEY_F)
	press(KEY_1)
	await shot("decoy_repair")
	for key in [KEY_Q,KEY_E,KEY_F]:
		press(key)
	press(KEY_2)
	press(KEY_F)
	await wait(1.)
	await shot("decoy_review")
	check(main.reviewing and main.wrong_count == 0 and main.hud.review.waiting,"same presentation")
	check(SoundFX.score.scene_name()=="jury" and SoundFX.score.weight("jury") > .5,"neutral review until rejection")
	await wait(1.65)
	await shot("rejected")
	check(not main.reviewing and main.wrong_count == 1 and not main.item_on_belt and main.hud.review.title.text == "주문 불일치","robot rejects late")
	check(SoundFX.score.scene_name()=="sneak","resume shopping music after rejection")
	press(KEY_1)
	await shot("robot_error")


func finish() -> void:
	if not done:
		done = true
		print("PASS UI")
		SoundFX.quit_game()
