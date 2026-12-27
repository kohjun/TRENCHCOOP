extends Node

## Verifies all 4 rehearsal beats: warmup sync, 3-face inspection + 4-pill glove
## feedback + shake confirmation, cardboard guard + zero-penalty B drill, and
## checkout handoff without polluting career stats or stickers.
const Grip = preload("res://tests/MouseGrip.gd")
const Coach = preload("res://scripts/RehearsalCoach.gd")
@onready var game = $Main
@onready var rig = game.rig
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error("FAIL " + message)
		failures += 1


func dt(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func _ready() -> void:
	run.call_deferred()


func _rotate_pack(steps: int) -> void:
	var p := Vector2(600., 380.)
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	game.hud.inspection._gui_input(ev)
	for i in steps:
		var mv := InputEventMouseMotion.new()
		mv.position = p + Vector2(18. * (i + 1), 0.)
		mv.relative = Vector2(18., 0.)
		mv.button_mask = MOUSE_BUTTON_MASK_LEFT
		game.hud.inspection._gui_input(mv)
		await get_tree().process_frame
	ev.pressed = false
	game.hud.inspection._gui_input(ev)


func run() -> void:
	NetworkManager.solo_strict_controls = false
	NetworkManager.start_solo(0, true)
	await dt(8)
	var coach = game.journey.coach
	check(game.training and game.playing, "training room active")
	check(game.mart.find_child("CardboardGuard", true, false) != null, "cardboard guard prop exists")
	check(game.mart.staff_npcs == [game.mart.clerk_npc], "cardboard guard does not pollute staff_npcs")
	check(game.hud._rehearsal.visible, "4-beat rehearsal bar visible at spawn")
	check(not coach.beat_done(0) and coach.active_beat() == 0, "starts on Beat 1 warmup")

	# Beat 1: Head Q fix, Arms Shift tuck, Legs F stomp + Space stance.
	tap(KEY_Q)
	await dt(2)
	check(coach.has(Coach.HEAD_READY), "Beat 1 Head ready")
	tap(KEY_2)
	key(KEY_SHIFT, true)
	await dt(6)
	check(coach.has(Coach.ARMS_TUCK), "Beat 1 Arms tuck")
	key(KEY_SHIFT, false)
	tap(KEY_3)
	tap(KEY_F)
	key(KEY_SPACE, true)
	await dt(8)
	key(KEY_SPACE, false)
	await dt(4)
	check(coach.has(Coach.LEGS_STOMP) and coach.has(Coach.LEGS_STANCE), "Beat 1 Legs stomp and stance")
	check(coach.beat_done(0), "Beat 1 complete")

	# Beat 2: Head 3-face inspect (side + back LOT), Arms 4 tactile pills + shake ping, Legs X listen.
	var target: Node3D
	for item in game.mart.shop_items:
		if item.trap_kind == "target":
			target = item
			break
	check(target != null, "training target exists")
	var pos: Vector3 = game.mart.stand_for(target)
	pos.y = .1
	rig.position = pos
	rig.rotation.y = 0.
	var stance := KEY_SPACE if target.height_tier == "high" else (KEY_C if target.height_tier == "low" else KEY_NONE)
	if stance != KEY_NONE:
		key(stance, true)
	await dt(12)
	tap(KEY_1)
	await dt(4)
	key(KEY_X, true)
	await dt(3)
	check(game.hud.inspection.visible and not game.hud._rehearsal.visible, "rehearsal strip hides during inspection")
	check(not game.hud.inspection.seen_side and not game.hud.inspection.seen_back, "inspection starts on front")
	await _rotate_pack(14)
	check(game.hud.inspection.seen_side and game.hud.inspection.seen_back, "rotation discovers side and back LOT")
	check(coach.has(Coach.HEAD_BACK), "Beat 2 Head back LOT milestone")
	key(KEY_X, false)
	await dt(3)

	tap(KEY_3)
	tap(KEY_X)
	await dt(2)
	check(coach.has(Coach.LEGS_LISTEN), "Beat 2 Legs order listen milestone")

	tap(KEY_2)
	await dt(2)
	await Grip.hold(get_tree(), .75)
	await dt(4)
	check(game.held_item_node == target, "Arms picks up target")
	if stance != KEY_NONE:
		key(stance, false)
	var glove = game.hud._coach
	check(glove._pills_row.visible, "4 tactile pills visible in training")
	for action in ["press", "lift", "rub", "shake"]:
		rig._touch.gesture.emit(action, .85, 1.1)
	await dt(3)
	check(coach.has(Coach.ARMS_FEEL) and coach.has(Coach.ARMS_SHAKE), "Beat 2 Arms tactile and shake milestones")
	check(coach.shake_ping_left > 0., "Arms receives shake-heard confirmation")
	check(coach.beat_done(1), "Beat 2 complete")

	# Beat 3: Carry past cardboard guard with Shift tucked + clear safe B drill.
	var before_stickers := GameProfile.mishap_stickers()
	game.departed = true
	rig.position = Vector3(-.5, .1, -1.8)
	key(KEY_SHIFT, true)
	await dt(8)
	check(coach.has(Coach.CARRY_TUCK), "Beat 3 Arms carry tuck milestone")
	check(game.mishaps.practice_drill and game.mishaps.card == 0, "safe practice B drill triggers mid-studio")
	check(game.mishaps.cue.visible, "practice drill cue visible")
	for role_key in [KEY_1, KEY_2, KEY_3]:
		tap(role_key)
		await dt(2)
		tap(KEY_B)
		await dt(2)
	check(coach.has(Coach.DRILL_SAVED) and coach.beat_done(2), "Beat 3 safe B drill cleared")
	check(game.suspicion == 0. and game.mishaps.earned == 0 and GameProfile.mishap_stickers() == before_stickers,
		"practice drill leaves suspicion and career stickers untouched")
	key(KEY_SHIFT, false)

	# Verify a drill auto-clears cleanly with zero penalty upon reaching checkout.
	game.mishaps.begin_practice_drill()
	await dt(2)
	check(game.mishaps.practice_drill and game.mishaps.card == 0, "second drill started for auto-clear test")
	rig.position = Vector3(5.9, .1, 4.6)
	rig.rotation.y = -PI * .5
	await dt(6)
	check(not game.mishaps.practice_drill and game.mishaps.card < 0 and game.suspicion == 0.,
		"practice drill auto-clears at checkout with zero penalty")

	# Beat 4: Checkout handoff & approval.
	tap(KEY_2)
	await dt(2)
	tap(KEY_G)
	await dt(150)
	check(game.belt_scanned and not game.paid, "item scanned on belt")
	tap(KEY_3)
	tap(KEY_F)
	await dt(4)
	check(coach.has(Coach.BELT_LOCK), "Beat 4 belt locked")
	tap(KEY_1)
	for k in [KEY_Q, KEY_E, KEY_F]:
		tap(k)
	await dt(4)
	check(coach.has(Coach.FACE_CLEAR), "Beat 4 disguise cleared")
	tap(KEY_2)
	tap(KEY_F)
	await dt(10)
	check(game.reviewing and not game.hud._rehearsal.visible, "rehearsal strip hides during robot review")
	await dt(185)
	check(game.paid and coach.beat_done(3) and game.suspicion == 0., "Beat 4 checkout approved safely")

	print("REHEARSAL flags=%d checks=%d failures=%d" % [coach.flags, checks, failures])
	if failures == 0:
		print("PASS RehearsalFlow")
	get_tree().quit(1 if failures > 0 else 0)
