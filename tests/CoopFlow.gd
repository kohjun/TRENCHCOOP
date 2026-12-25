extends Node

## Launch with tests/coop.ps1. The solo tour uses keyboard and mouse events for every
## movement and interaction, including the high and low shelf posture changes.
## The multi-process tests stage positions on the host to isolate ENet actions.

const Grip = preload("res://tests/MouseGrip.gd")
@onready var main = $Main
@onready var rig = main.rig
var players: int
var finished := false
var acknowledgements := {}
var auto_fix := false
var _fix_cd := 0.0
var _wrong_before_scan := 0
var _rejected_round := -1
var _rejected_version := -1
var _staged_tier := ""
var _staged_id := ""
var _parcel_cues := []


func _ready() -> void:
	if not OS.has_feature("editor") or not is_instance_valid(rig):
		get_tree().quit(1)
		return
	get_tree().create_timer(135).timeout.connect(func(): _check(false, "deadline"))
	main.parcel.foley.triggered.connect(func(action,started):
		_parcel_cues.append([action,started]))
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not finished:
		finished = true
		push_error("FAIL %s at %s, role %d, suspicion %.1f, elapsed %.1f" % [message, rig.global_position, NetworkManager.local_role, main.suspicion, main.elapsed_sec])
		get_tree().quit(1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or args[3].length() != 32 or not args[3].is_valid_hex_number():
		_check(false, "launch with tests/coop.ps1")
		return
	var path := "res://.shots/tour-invite-%s.txt" % args[3]
	players = int(args[0])
	_check(NetworkManager.join_game("") == ERR_INVALID_PARAMETER, "invalid address")
	if players == 1:
		await _solo_tour()
	elif args[1] == "host":
		_check(NetworkManager.host_game(int(args[2]), "host", 0) == OK, "server start")
		NetworkManager.set_ready(true)
		NetworkManager.start_multiplayer_match()
		_check(not main.playing and not NetworkManager.can_start_match(), "single host cannot start")
		var file := FileAccess.open(path, FileAccess.WRITE)
		if not file:
			_check(false, "create local invitation")
			return
		file.store_string(NetworkManager.invite_string("127.0.0.1"))
		file.close()
		await _until(func(): return NetworkManager.peer_roles.size() == players, "room filled")
		await _host()
	else:
		_check(NetworkManager.join_game("127.0.0.1", int(args[2]), args[1]) == ERR_INVALID_PARAMETER, "missing room code")
		await _until(func(): return FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) != "", "invitation")
		var invite := FileAccess.get_file_as_string(path)
		_check(NetworkManager.join_game(invite, int(args[2]), args[1]) == OK, "join by invitation")
		await _until(func(): return NetworkManager.peer_roles.size() == players, "guest registered")
		if players == 3:
			await _until(func(): return NetworkManager.match_active, "start received", 20)
		await _until(func(): return NetworkManager.is_solo, "disconnect", 110)
	await _wait(0.4)
	_check(not main.playing and not rig.active and main.lobby._scene.visible and NetworkManager.is_solo, "disconnect cleanup")
	_check(not NetworkManager.preparing and not NetworkManager.buckled and NetworkManager.stack_ids.is_empty(), "stack cleared on leave")
	if not finished:
		print("PASS ", players, " ", args[1])
		get_tree().quit()


func _until(condition: Callable, label: String, timeout: int = 12) -> void:
	var deadline := Time.get_ticks_msec() + timeout * 1000
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			_check(false, "timeout: " + label)
			return
		await get_tree().process_frame


func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _press(key: Key) -> void:
	_key(key, true)
	_key(key, false)


func _repair() -> void:
	for key in [KEY_Q, KEY_E, KEY_F]:
		_press(key)


func _pick_item(id: String) -> void:
	_check(NetworkManager.local_role == NetworkManager.Role.ARMS, "only Arms grab a product")
	_check(main.team._focus_id == id and main.held_item_node == null, "reachable cloud")
	var item: Node3D = main.team._cache[id]
	var scan: Dictionary = main._build_hud_state(item).tactile_scan
	_check(scan == {"mode":"ready"}, "looking does not reveal properties")
	Grip.edge(get_viewport(),true)
	await _wait(.28)
	scan = main._build_hud_state(item).tactile_scan
	_check(scan == {"mode":"grip"} and main.held_item_node == null, "partial hold gives no property or pickup")
	await _until(func(): return main.held_item_node == item, "mouse hold picks up the item", 3)
	Grip.edge(get_viewport(),false)
	await _wait(.1)
	scan = main._build_hud_state(null).tactile_scan
	_check(scan.size() == 1 and scan.has("mode"), "no property readout while carrying")
	_check(main.held_item_node == item, "release keeps the cloud in hand")


func _ignore_old_keys() -> void:
	var version: int = main.relay.revision
	for key in [KEY_J, KEY_K, KEY_L]:
		_press(key)
	_check(main.relay.revision == version and not main.relay.solved and not main.reviewing, "legacy keys have no effect")


func _solo_read_pulses() -> void:
	_check(main.belt_scanned and not main.reviewing and not main.relay.tuned and main.stomp_cooldown <= 0.0, "fresh pulse reading required")
	_press(KEY_2)
	_ignore_old_keys()
	_press(KEY_F)
	_check(not main.paid and not main.reviewing and not main.relay.tuned and not main.relay.solved, "body cannot tune")
	_press(KEY_3)
	_press(KEY_F)
	_check(main.relay.tuned, "legs read pulses")
	_check(not main.relay.solved and not main.reviewing, "legs cannot submit payment")
	_press(KEY_2)
	_ignore_old_keys()


func _submit_for_review(expect_payment: bool) -> void:
	# Identical inputs and checks for a genuine offering and a decoy. The
	# cashier must not disclose the verdict before the review has elapsed.
	var item: Node3D = main.belt_item_node
	var wrong: int = main.wrong_count
	var version: int = main.relay.revision
	_check(item != null and main.item_on_belt and main.belt_scanned and main.relay.tuned, "ready for submission")
	_check(not main.paid, "submission required")
	if NetworkManager.local_role == NetworkManager.Role.ARMS:
		# The other seats may already have received this peer's submission.
		_check(not main.reviewing and not main.relay.solved, "no automatic submission")
		_check(SoundFX.score.scene_name() == "till", "waiting for the handoff without disclosing the result")
		_press(KEY_F)
	await _until(func(): return main.reviewing, "cashier starts review", 2)
	if finished:
		return
	var start_frame := Engine.get_physics_frames()
	var position := _position()
	var elapsed: float = main.elapsed_sec
	var meter: float = main.suspicion
	_check(SoundFX.score.scene_name() == "jury", "same suspense cue for both submissions")
	_check(not rig.active and not main.paid and main.wrong_count == wrong, "submission freezes movement before verdict")
	if NetworkManager.can_control_role(NetworkManager.Role.LEGS):
		_key(KEY_W, true)
	await _wait(.42)
	_key(KEY_W, false)
	_check(_position().distance_to(position) < .02, "review ignores movement")
	if _rejected_round == main.match_seed:
		# Simulate an old verdict arriving during the replacement's review.
		main._announce_review(_rejected_round, _rejected_version, 1, 100.)
		_check(main.reviewing and main.wrong_count == wrong, "stale verdict ignored")
	if NetworkManager.local_role == NetworkManager.Role.ARMS:
		# A second payment request must neither finish nor restart the review.
		_press(KEY_F)
		_press(KEY_F)
		_press(KEY_G)
	await _wait(2.05)
	_check(main.reviewing and not main.match_ended and not main.paid and main.wrong_count == wrong, "no early verdict")
	_check(SoundFX.score.scene_name() == "jury", "stale verdict and repeated inputs cannot change the cue")
	_check(main.belt_item_node == item and main.item_on_belt and main.belt_scanned, "same product pending")
	_check(main.relay.solved and main.relay.revision == version, "review ignores duplicate inputs")
	_check(absf(main.elapsed_sec - elapsed) < .01 and absf(main.suspicion - meter) < .01, "timer and suspicion frozen")
	await _until(func(): return not main.reviewing, "cashier verdict", 2)
	var seconds := float(Engine.get_physics_frames() - start_frame) / Engine.physics_ticks_per_second
	_check(absf(seconds - 2.8) < .17, "review lasts 2.8 seconds (got %.2f)" % seconds)
	_check(rig.active and not main.match_ended and main.paid == expect_payment, "review restores controls")
	_check(SoundFX.score.scene_name() == ("escape" if expect_payment else "sneak"), "music resolves with the robot announcement")
	_check(main.wrong_count == wrong + int(not expect_payment), "one verdict per submission")
	if expect_payment:
		_check(main.belt_scanned and main.relay.solved, "correct offering paid automatically")
		return
	_rejected_round = main.match_seed
	_rejected_version = version
	_check(not main.item_on_belt and not main.belt_scanned and main.belt_item_node == null, "rejected belt cleared")
	_check(item.in_world and not item.on_belt and item.global_position == item.home_pos, "rejected product back on shelf")
	_check(main.relay.stamps == 0 and main.relay.candidate.is_empty(), "rejection clears both confirmations")
	_check(not main.relay.solved and not main.relay.tuned and main.relay.revision > version, "rejected challenge invalidated")
	_check(main.relay.felt_id.is_empty(), "rejection clears tactile confirmation")
	if NetworkManager.is_host_or_solo():
		_check(absf(main.suspicion - meter - 18.) < .75, "rejection adds 18 suspicion once")


func _process(delta: float) -> void:
	if not auto_fix or NetworkManager.local_role != NetworkManager.Role.HEAD:
		return
	_fix_cd -= delta
	if _fix_cd <= 0.0:
		_fix_cd = 0.4
		if rig.mustache_glitch > 0.3:
			_press(KEY_Q)
		if rig.eye_glitch > 0.3:
			_press(KEY_E)
		if rig.mouth_glitch > 0.3:
			_press(KEY_F)


func _item(kind: String) -> Node3D:
	for item in main.mart.shop_items:
		if item.trap_kind == kind:
			return item
	_check(false, "item not found")
	return null


func _position() -> Vector2:
	return Vector2(rig.global_position.x, rig.global_position.z)


func _steady_coat() -> void:
	# The longer tactile check changes when a moving hazard crosses the route.
	# Use the ordinary reaction controls rather than moving the player back.
	if not NetworkManager.is_solo or NetworkManager.bot_test or main.mishaps.card < 0:
		return
	var previous := NetworkManager.local_role
	var keys := [KEY_1,KEY_2,KEY_3]
	for role in main.mishaps.seat_order:
		if main.mishaps.can_press(role):
			_press(keys[role])
			_press(KEY_B)
	_press(keys[previous])


func _turn(yaw: float) -> void:
	var diff := wrapf(yaw - rig.rotation.y, -PI, PI)
	var key := KEY_A if diff > 0 else KEY_D
	_key(key, true)
	while absf(wrapf(yaw - rig.rotation.y, -PI, PI)) > 0.021 and not main.match_ended:
		_steady_coat()
		await get_tree().physics_frame
	_key(key, false)


func _walk(destination: Vector2) -> void:
	var diff := destination - _position()
	if diff.length() < 0.25:
		return
	await _turn(atan2(-diff.x, -diff.y))
	var start := Time.get_ticks_msec()
	_key(KEY_W, true)
	while (destination - _position()).dot(diff.normalized()) > 0.36 and not main.match_ended:
		_check(Time.get_ticks_msec() - start < 7000, "walk to %s" % destination)
		_steady_coat()
		await get_tree().physics_frame
	_key(KEY_W, false)
	await _wait(0.42)
	_check(_position().distance_to(destination) < 0.48 or (main.match_ended and main.paid), "reach %s" % destination)


func _cross_tiles(x: float) -> void:
	# Take one step onto the warning strip and pause until the planted
	# foot catches. A passing restock cart can temporarily block the lane.
	await _walk(Vector2(x,.22))
	await _wait(.52)
	_check(main.ground._entered and main.ground._countered and main.ground._recover <= 0., "regain footing on wet tiles")


func _sidestep() -> void:
	# Every peer observes the same movement, but only the legs player sends it.
	var legs := NetworkManager.is_viewing_role(NetworkManager.Role.LEGS)
	var start := _position()
	var yaw: float = rig.rotation.y
	var right := Vector2(cos(yaw), -sin(yaw))
	if legs:
		_key(KEY_Q, true)
	await _wait(.60)
	var left := _position() - start
	_check(left.dot(right) < -.48 and absf(left.cross(right)) < .04, "Q steps left without advancing")
	if legs and NetworkManager.is_host_or_solo():
		_check(absf(rig.velocity.dot(rig.global_basis.x) + 1.6) < .04, "left speed")
	if legs:
		_key(KEY_E, true)
	await _wait(.45)
	var stopped := _position()
	_check(absf((stopped - start).dot(right) + .96) < .25, "opposing keys cancel")
	await _wait(.16)
	_check(_position().distance_to(stopped) < .05, "no drift while Q and E held")
	if legs:
		_key(KEY_Q, false)
		_key(KEY_SHIFT, true)
	await _wait(.60)
	_check((_position() - stopped).dot(right) > .48, "E steps right")
	if legs and NetworkManager.is_host_or_solo():
		_check(absf(rig.velocity.dot(rig.global_basis.x) - 1.6) < .04, "sprint does not accelerate sidesteps")
	if legs:
		_key(KEY_E, false)
		_key(KEY_SHIFT, false)
	await _wait(.48)
	_check(_position().distance_to(start) < .24 and absf(rig.rotation.y - yaw) < .01, "sidestep recovery")


func _solo_sidestep() -> void:
	var start := _position()
	# Solo shared movement must still leave Q and E free for face repair.
	for view in [KEY_1, KEY_2]:
		_press(view)
		for key in [KEY_Q, KEY_E]:
			_key(key, true)
			await _wait(.2)
			_key(key, false)
			_check(_position().distance_to(start) < .01, "no sidestep outside legs view")
	_press(KEY_3)
	await _turn(PI * .5)
	await _sidestep()
	_key(KEY_C, true)
	_key(KEY_E, true)
	await _wait(.5)
	_check(absf(rig.velocity.dot(rig.global_basis.x) - .928) < .04, "crouching slows sidesteps")
	_key(KEY_C, false)
	_press(KEY_2)
	await _wait(.5)
	_check(rig.velocity.length() < .04, "leaving legs view stops held E")
	_key(KEY_E, false)
	_press(KEY_3)
	_key(KEY_W, true)
	_key(KEY_Q, true)
	await _wait(.5)
	_check(absf(rig.velocity.length() - rig.MOVE_SPEED) < .06 and rig.velocity.dot(rig.global_basis.x) < -1., "diagonal speed capped")
	_key(KEY_W, false)
	_key(KEY_Q, false)
	await _wait(.5)
	print("SIDESTEP PASS")


func _solo_tour() -> void:
	NetworkManager.start_solo()
	_check(main.difficulty == 0, "default difficulty")
	await _wait(8.0)
	_check(not main.departed and main.elapsed_sec == 0.0 and main.suspicion == 0.0 and main.relay.face_clear(rig), "safe briefing")
	_press(KEY_R)
	_check(main.relay.stamps == 0, "out of reach")
	_press(KEY_ESCAPE)
	var start := _position()
	_key(KEY_W, true)
	await _wait(0.25)
	_key(KEY_W, false)
	_check(get_tree().paused and _position() == start, "paused input")
	_press(KEY_ESCAPE)
	_check(not get_tree().paused and not main.input_blocked, "resume")
	await _solo_sidestep()
	_press(KEY_3)
	_press(KEY_F)
	_check(is_equal_approx(main.stomp_cooldown, 3.0) and not main.relay.tuned, "exploration stomp")
	await _wait(1.0)
	var remaining: float = main.stomp_cooldown
	_press(KEY_F)
	_check(remaining > 1.8 and remaining < 2.1 and main.stomp_cooldown == remaining, "stomp cooldown blocks repeats")
	await _wait(2.1)
	_check(main.stomp_cooldown <= 0.0, "stomp cooldown expires")
	_press(KEY_F)
	_check(is_equal_approx(main.stomp_cooldown, 3.0), "stomp available again")
	print("STOMP PASS")
	# Choose one reproducible order in each aisle. Never adjust the player
	# transform, suspicion, stance or item flags in these playthroughs.
	var zones := {}
	var rng := RandomNumberGenerator.new()
	for n in range(300):
		rng.seed = n
		var plan: Dictionary = main.mart.Stock.roll(rng)
		for index in plan.items.size():
			if plan.items[index].kind == main.mart.Stock.Kind.TARGET:
				var zone_id := floori(index/24.)
				var row := floori(index/4.) % 3
				if row == 2 - zone_id:
					zones[main.mart.Stock.ZONES[zone_id]] = n
				break
		if zones.size() == 3:
			break
	_check(zones.size() == 3, "all zones")
	for zone in zones:
		main._begin_match_with_seed(zones[zone])
		auto_fix = true
		await _wait(0.4)
		_check(SoundFX.score.scene_name() == "sneak", "new order resets music")
		_check(not main.relay.solved and main.relay.stamps == 0 and not main.reviewing and not main.paid, "new order clears relay")
		_check(not main.relay.tuned and main.stomp_cooldown <= 0.0, "new order resets stomp")
		_press(KEY_1)
		_press(KEY_3)
		_check(rig.cam_legs.current, "sonar camera")
		_press(KEY_1)
		var item := _item("target")
		_check(item.zone_key == zone, "seed selection")
		_check(main.mart.shop_items.size() == 72, "six stocked racks")
		var stand: Vector3 = main.mart.stand_for(item)
		var aisle_x := -2.95 if zone == "fridge" else stand.x
		var shelf_z := stand.z
		await _walk(Vector2(aisle_x, 3.75))
		await _cross_tiles(aisle_x)
		await _walk(Vector2(aisle_x, shelf_z))
		if zone == "fridge":
			await _walk(Vector2(stand.x, shelf_z))
		await _turn(0.0 if zone == "fridge" else -PI * 0.5)
		_press(KEY_TAB)
		_check(NetworkManager.solo_strict_controls, "strict mode")
		_press(KEY_3)
		var posture := KEY_SPACE if zone == "fridge" else KEY_C
		if zone != "center":
			_key(posture, true)
		await _wait(.35)
		_check(main.team._focus_id == item.item_id and rig.height_stance == item.height_tier, "centered on target row")
		_press(KEY_R)
		_check(main.relay.stamps == 0, "legs must plant feet before bracing")
		_press(KEY_F)
		await _wait(.25)
		_press(KEY_R)
		_check(main.relay.stamps == 0 and main.team._sample_lock > 0., "cannot stamp while feet settle")
		await _wait(.85)
		_check(main.team.can_brace(item) and main.team.sampled_bay(item.bay_id), "stable footing")
		_check(not main.team.state(item,2).has("pattern"), "no floor rhythm")
		_press(KEY_1)
		_key(KEY_J, true)
		await _wait(.57)
		_key(KEY_J, false)
		_press(KEY_R)
		_check(main.relay.stamps == 0, "head looking away")
		_press(KEY_K)
		await _wait(.25)
		_press(KEY_R)
		_check(main.relay.stamps == 1, "head confirms product")
		if zone == "fridge":
			_press(KEY_2)
			await Grip.hold(get_tree(),.2)
			_check(main.held_item_node == null, "short press cancels without pickup")
		_press(KEY_3)
		_key(posture, zone == "center")
		await _wait(.35)
		_check(main.team._focus_id != item.item_id and main.relay.stamps == 0, "changing rows clears approval")
		_check(main.probe.progress(item) == 0., "no lingering input after a row change")
		_key(posture, zone != "center")
		await _wait(.35)
		_press(KEY_1)
		_press(KEY_R)
		_check(main.relay.stamps == 1, "head confirms the restored row")
		_press(KEY_2)
		await _wait(0.3)
		_check(rig.cam_arms.current and rig.height_stance == item.height_tier, "stance carried over")
		_check(item._highlighted, "selected item")
		var count := 0
		for candidate in main.mart.shop_items:
			count += int(candidate._highlighted)
		_check(count == 1, "only one highlight")
		_press(KEY_R)
		_press(KEY_F)
		_check(main.held_item_node == null and main.relay.stamps == 1, "Arms cannot select with keyboard shortcuts")
		_press(KEY_3)
		_press(KEY_R)
		_check(main.relay.stamps == 5, "both confirm same item")
		_key(posture, false)
		await _wait(0.4)
		_check(rig.height_stance == item.height_tier, "height held after release")
		_press(KEY_2)
		_key(KEY_SHIFT, true)
		await _wait(.35)
		await Grip.hold(get_tree())
		_check(rig.arms_tucked and main.held_item_node == null, "tucked hands cannot grab")
		_key(KEY_SHIFT, false)
		await _wait(.1)
		_check(main.relay.stamps == 5 and rig.height_stance == item.height_tier, "tucking preserves stationary confirmations")
		_key(KEY_F,true)
		await _wait(.85)
		_key(KEY_F,false)
		await _wait(.1)
		_check(main.held_item_node == null, "F cannot grab even after both teammates mark the item")
		await _pick_item(item.item_id)
		_press(KEY_1)
		_press(KEY_2)
		_check(main.held_item_node == item, "pickup persists across role changes")
		_key(KEY_SHIFT, true)
		await _wait(0.1)
		_press(KEY_G)
		_check(rig.arms_tucked and main.held_item_node == item, "tucked hands cannot return")
		_key(KEY_SHIFT, false)
		await _wait(0.1)
		_press(KEY_G)
		_check(item.in_world and item.global_position == item.home_pos and main.relay.stamps == 0, "return clears stamps")
		_check(main.relay.felt_id.is_empty(), "return clears previous grip")
		_press(KEY_F)
		_check(main.held_item_node == null, "return invalidates pickup")
		await _wait(0.4)
		_check(rig.height_stance == "mid" and rig.brace == 0, "return clears height")
		_press(KEY_3)
		if zone != "center":
			_key(posture, true)
			await _wait(0.35)
		_check(main.relay.stamps == 0,"no teammate marks on the returned item")
		_press(KEY_2)
		await _wait(.1)
		await _pick_item(item.item_id)
		_check(main.held_item_node == item, "regrab without any teammate marks")
		_key(posture, false)
		_press(KEY_TAB)
		_press(KEY_1)
		if zone == "fridge":
			await _walk(Vector2(aisle_x, shelf_z))
		await _cross_tiles(aisle_x)
		await _walk(Vector2(aisle_x, 3.75))
		await _walk(Vector2(5.65, 5.1))
		auto_fix = zone != "drinks"
		if not auto_fix:
			await _until(func(): return not main.relay.face_clear(rig), "facial slip")
		_press(KEY_3)
		_press(KEY_F)
		_check(main.stomp_cooldown > 2.9 and not main.relay.tuned, "ordinary stomp before belt")
		_press(KEY_2)
		_press(KEY_G)
		_press(KEY_F)
		_check(main.item_on_belt and not main.belt_scanned and not main.relay.solved and not main.reviewing and not main.paid, "scan lock")
		_check(SoundFX.score.scene_name() == "till", "counter starts on placement")
		_press(KEY_1)
		await _wait(2.1)
		if auto_fix:
			_repair()
		_solo_read_pulses()
		if not auto_fix:
			_press(KEY_F)
			_check(not main.paid and not main.reviewing and not main.relay.face_clear(rig), "a broken disguise blocks handoff")
			_press(KEY_1)
			_repair()
			_press(KEY_2)
			auto_fix = true
		await _submit_for_review(true)
		_press(KEY_1)
		await _walk(Vector2(0.0, 10.5))
		_check(main.match_ended and main.suspicion < 100, "escape")
		_check(SoundFX.score.scene_name() == "win", "exit resolves escape music")
		print("WALK PASS ", zone, " ", main.elapsed_sec, "s")
	# Exercise both timed levels at the boundary without waiting several minutes.
	for level in [1, 2]:
		main.difficulty = level
		main._restart_match()
		await _wait(.35)
		_check(not main.departed and main.elapsed_sec == 0.0 and main.finish_reason.is_empty(), "restart safe")
		_key(KEY_W, true)
		await _wait(.55)
		_key(KEY_W, false)
		_check(main.departed and main.elapsed_sec > 0.0, "walking starts timer")
		main.elapsed_sec = (240.0 if level == 1 else 150.0) - .4
		await _wait(.20)
		_check(not main.match_ended, "before deadline")
		await _wait(.25)
		_check(main.match_ended and main.finish_reason == "마감 시간 초과", "deadline")
		_check(SoundFX.score.scene_name() == "loss", "deadline changes music")
		print("TIMER PASS ", level)
	main._return_to_lobby()
	_check(SoundFX.score.scene_name() == "lobby", "solo returns to lobby music")


func _host() -> void:
	NetworkManager.start_multiplayer_match()
	_check(not main.playing and not NetworkManager.can_start_match(), "unready room blocked")
	await _step("ready")
	if players == 2:
		NetworkManager.start_multiplayer_match()
		await _step("two_blocked")
		main._return_to_lobby()
		return

	_check(NetworkManager.can_start_match(), "three ready")
	NetworkManager.start_multiplayer_match()
	await _assemble(["host", "guest2", "guest3"], 2)
	await _step("start")
	await _step("chat")
	await _step("sidestep")
	await _step("walk")
	await _step("stop")
	_check(rig.global_position.z < 8.2, "legs movement")
	rig.mustache_glitch = 0.9
	await _step("fix")
	_check(main.fixes_count > 0, "remote head fix")
	# Change slots on the same rack. A stamp or a vote for one product must
	# never count towards a different slot.
	_stage(_item("target"))
	await _step("stance")
	await _step("note")
	await _step("reply")
	await _step("head")
	_stage(_item("trap_tactile"))
	await _step("stance")
	await _step("read_plate")
	await _step("legs_only")
	await _step("locked")
	await _step("head_second")
	await _step("short_click")
	await _step("grab")
	_check(main.held_item_node == _item("trap_tactile"), "wrong item available")
	await _team_checkout(false)
	_check(main.wrong_count == 1 and not main.paid, "wrong item rejected after submission")

	await _checkout()
	rig.global_position = main.mart.exit_pos
	await _step("won")
	main._restart_match()
	await _step("reset")
	# A win keeps roles. A defeat requires a new tower even on direct retry.
	main._finish_match(false)
	await _step("lost")
	main._restart_match()
	await _assemble(["guest3", "host", "guest2"], 1)
	await _step("reset")
	main._finish_match(false)
	await _step("lost")
	main._regroup()
	await _step("prep")
	NetworkManager.regroup()
	await _step("room")
	await _step("ready")
	NetworkManager.start_multiplayer_match()
	await _assemble(["guest2", "guest3", "host"], 3)
	await _step("rejoined")
	await _step("sidestep")
	# Verify the same checkout with a remote legs player reading the counter.
	await _checkout()
	await _step("leave")
	await _until(func(): return not main.playing, "team member quit")
	_check(SoundFX.score.scene_name() == "lobby", "disconnect resets music")


func _assemble(names: Array, style: int) -> void:
	var order := await _plan_and_buckle(names, style)
	NetworkManager.enter_mart()
	await _step("entry", order)


func _plan_and_buckle(names: Array, style: int) -> Array:
	# Each peer proposes their own role and accepts the complete plan.
	# The same steps are shared by the encore and campaign tours.
	await _step("prep")
	NetworkManager.choose_coat(style)
	var order := []
	for nickname in names:
		var id: int = NetworkManager.peer_names.find_key(nickname)
		order.append(id)
	await _step("roles", [order, style])
	await _step("confirm_roles", order)
	await _step("buckle", order)
	return order


func _checkout() -> void:
	_stage(_item("target"))
	await _step("stance")
	await _step("inspect", [_item("target").print_run])
	await _step("head")
	await _step("locked")
	await _step("read_plate")
	await _step("legs_second")
	await _step("short_click")
	await _step("grab")
	_check(main.held_item_node == _item("target"), "remote pickup")
	await _team_checkout(true)


func _team_checkout(expect_payment: bool) -> void:
	await _step("shake")
	rig.global_position = main.mart.checkout_pos + Vector3.UP * 0.1
	await _step("place")
	await _step("pay_early")
	await _until(func(): return main.belt_scanned, "barcode")
	await _step("scan")
	await _step("tune")
	await _step("submit", [expect_payment])


func _stage(item: Node3D) -> void:
	_staged_tier = item.height_tier
	_staged_id = item.item_id
	rig.global_position = main.mart.stand_for(item)
	rig.rotation.y = 0.0 if item.zone_key == "fridge" else -PI / 2.0


func _step(action: String, code: Array = []) -> void:
	acknowledgements.clear()
	if action in ["stance", "note", "reply", "read_plate", "grab"]:
		code = [_staged_tier, _staged_id]
		if action == "read_plate":
			code.append(not main.team.sampled_bay(main.mart.plate_at(rig.global_position)))
	_execute.rpc(action, code)
	await _until(func(): return acknowledgements.size() == players, action, 6)
	if not finished:
		print("NET PASS ", action)


@rpc("authority", "call_local", "reliable")
func _execute(action: String, code: Array) -> void:
	await _wait(0.15)
	var legs := NetworkManager.can_control_role(NetworkManager.Role.LEGS)
	var arms := NetworkManager.can_control_role(NetworkManager.Role.ARMS)
	var head := NetworkManager.can_control_role(NetworkManager.Role.HEAD)
	match action:
		"ready":
			NetworkManager.set_ready(true)
		"prep":
			auto_fix = false
			_check(SoundFX.score.scene_name() == "tailor", "dressing room music on every client")
			_check(NetworkManager.preparing and not NetworkManager.match_active and not main.playing, "no play before entry")
			_check(not rig.active and main.lobby._page == "prep" and main.lobby._prep.is_visible_in_tree(), "preparation visible")
			_check(NetworkManager.stack_ids.is_empty() and not NetworkManager.buckled, "fresh tower")
			_check(NetworkManager.role_plan == [0,0,0] and NetworkManager.role_votes.is_empty(), "fresh role plan")
			_check(NetworkManager.peer_roles.values().count(-1) == 3 and NetworkManager.local_role == -1, "roles unassigned")
		"roles":
			var slot: int = code[0].find(multiplayer.get_unique_id())
			_check(slot >= 0, "player in proposed lineup")
			NetworkManager.choose_role(NetworkManager.STACK_ORDER[slot])
			await _until(func(): return NetworkManager.role_plan == code[0], "synchronized proposal", 2)
		"confirm_roles":
			NetworkManager.confirm_roles()
			await _until(func(): return NetworkManager.stack_ids == code, "unanimous team", 2)
		"buckle":
			if multiplayer.get_unique_id() == code[2]:
				NetworkManager.buckle()
		"entry":
			_check(SoundFX.score.scene_name() == ["sneak","sneak","depot","orbit"][main.run_stage], "stage music on every client")
			_check(not NetworkManager.preparing and NetworkManager.match_active and main.playing and rig.active, "joined mart")
			for index in range(3):
				_check(NetworkManager.peer_roles[code[index]] == [NetworkManager.Role.LEGS, NetworkManager.Role.ARMS, NetworkManager.Role.HEAD][index], "role follows stack order")
			_check(NetworkManager.local_role == NetworkManager.peer_roles[multiplayer.get_unique_id()], "my role matches host roster")
		"start", "rejoined":
			_check(main.playing and NetworkManager.peer_roles.size() == 3 and main.difficulty == 0, "roster")
			_check(int(legs) + int(arms) + int(head) == 1, "exclusive roles")
			if action == "rejoined":
				_check(NetworkManager.peer_roles[1] == NetworkManager.Role.HEAD, "new roles synced")
				auto_fix = head
			var original := NetworkManager.local_role
			_press(KEY_1)
			_press(KEY_2)
			_press(KEY_3)
			_check(NetworkManager.local_role == original, "no role switch during match")
		"chat":
			if arms or multiplayer.is_server():
				_press(KEY_ENTER)
				_check(main.lobby._chat.editing and main.input_blocked, "chat input focus")
				main.lobby._chat._entry.text = "테스트 공물" if arms else "준비 완료"
				_press(KEY_ENTER)
				_check(not main.lobby._chat.editing and not main.input_blocked, "chat releases input")
		"sidestep":
			await _sidestep()
		"walk":
			if legs:
				_key(KEY_W, true)
		"stop":
			_key(KEY_W, false)
		"fix":
			if head:
				_press(KEY_Q)
				auto_fix = true
		"stance":
			if legs:
				var tier: String = code[0]
				_key(KEY_SPACE, tier == "high")
				_key(KEY_C, tier == "low")
			await _wait(.16)
		"inspect":
			# Keep X held through both confirmations and a remote pickup.
			_check(_item("target").print_run == code[0], "same physical print on all peers")
			_key(KEY_X, true)
		"note":
			if head:
				_press(KEY_Z)
		"reply":
			if arms or legs:
				_key(KEY_Z,true)
			await _wait(.4)
			if arms or legs:
				_check(rig.choosing, "opinion wheel held")
				_press(KEY_RIGHT if arms else KEY_LEFT)
				_key(KEY_Z,false)
				_check(not rig.choosing, "release wheel")
			if arms:
				# Invalid attempts to replace the head's vote and to comment on
				# another slot must not displace this shelf pin.
				main.team._request.rpc_id(1, main.match_seed, 0, code[1], 3)
				main.team._request.rpc_id(1, main.match_seed, 1, _item("trap_tactile").item_id, 1)
		"read_plate":
			var bay: int = main.mart.plate_at(rig.global_position)
			if code[2]:
				if legs:
					_press(KEY_R)
					_press(KEY_F)
					_press(KEY_R)
				await _wait(.3)
				_check((main.relay.stamps & 4) == 0 and main.team._sample_lock > 0., "cannot brace before boots settle")
				await _until(func(): return main.team._sample_lock <= 0., "brace delay", 2)
			_check(main.team.sampled_bay(bay) and main.team._sample_lock <= 0., "footing synced")
			var footing: Dictionary = main.team.state(null,NetworkManager.local_role)
			_check(footing.sampled and not footing.has("pattern") and not footing.has("listening"), "no rhythm sent to any seat")
		"head", "head_second":
			if head:
				_press(KEY_R)
		"legs_only", "legs_second":
			if legs:
				_press(KEY_R)
		"locked":
			if arms:
				_press(KEY_R)
				# Even an input sent as the missing teammate must be rejected.
				var missing := NetworkManager.Role.HEAD if main.relay.stamps == 4 else NetworkManager.Role.LEGS
				main._request_input.rpc_id(1, main.match_seed, missing, main.relay.candidate, -1, main.relay.revision)
				_press(KEY_F)
		"short_click":
			if arms:
				_press(KEY_F)
				# A remote pickup request cannot replace the host's hold timer.
				rig.trigger_arms_grab_or_pay()
				await Grip.hold(get_tree(),.18)
		"grab":
			if arms:
				await _pick_item(code[1])
			else:
				await _until(func(): return main.held_item_node == main.team._cache[code[1]], "remote mouse pickup", 4)
				var state: Dictionary = main._build_hud_state(null)
				_check(state.tactile_scan == {"mode":"empty"}, "no property readout on other seats")
		"shake":
			_parcel_cues.clear()
			await _wait(.12)
			if arms:
				Grip.edge(get_viewport(),true)
				for x in [75.,-80.]:
					var motion := InputEventMouseMotion.new()
					motion.button_mask = MOUSE_BUTTON_MASK_LEFT
					motion.relative = Vector2(x,0.)
					Input.parse_input_event(motion)
					Input.flush_buffered_events()
					await _wait(.04)
				Grip.edge(get_viewport(),false)
				_check(rig._touch.flutter>0.,"physical stroke reversal")
			await _wait(.4)
		"pay_early":
			if arms:
				_press(KEY_F)
		"place":
			_wrong_before_scan = main.wrong_count
			if legs:
				_key(KEY_SPACE, false)
				_key(KEY_C, false)
			if arms:
				_press(KEY_G)
		"scan":
			if head:
				_repair()
			elif arms:
				_ignore_old_keys()
				_press(KEY_F)
		"tune":
			if legs:
				_press(KEY_F)
			elif arms:
				await _until(func(): return main.relay.tuned, "remote counter ready", 2)
				_ignore_old_keys()
		"submit":
			await _submit_for_review(code[0])
	await _wait(0.25)
	if action in ["place", "pay_early", "scan", "tune"]:
		_check(main.wrong_count == _wrong_before_scan and not main.paid and not main.reviewing, "no verdict before F")
		_check(SoundFX.score.scene_name() == "till", "counter music until the handoff")
	match action:
		"ready":
			for id in NetworkManager.peer_roles:
				_check(NetworkManager.peer_ready.get(id, false), "ready synced")
		"two_blocked":
			_check(not main.playing and not NetworkManager.match_active and not NetworkManager.preparing and not NetworkManager.can_start_match(), "two ready still blocked")
		"roles":
			_check(NetworkManager.role_plan == code[0] and NetworkManager.coat_style == code[1], "proposal and coat synchronized")
			_check(NetworkManager.stack_ids.is_empty() and NetworkManager.role_votes.is_empty(), "proposal alone cannot stack")
		"confirm_roles":
			_check(NetworkManager.stack_ids == code, "stack after unanimous consent")
			_check(not NetworkManager.buckled and not main.playing and not rig.active, "agreement does not start play")
		"buckle":
			_check(NetworkManager.stack_ids == code and NetworkManager.buckled and not main.playing, "head seals coat, waits for host")
			_check(SoundFX.score.scene_name() == "tailor", "no premature mart music")
		"chat":
			var messages := str(main.lobby._chat.history)
			_check(messages.contains("테스트 공물") and messages.contains("준비 완료"), "guest and host chat relay")
		"stance":
			_check(rig.height_stance == code[0] and main.team._focus_id == code[1], "slot and height on every client")
		"inspect":
			_check(main.hud.inspection.visible == head and main.hud._listed.is_empty() == (not head), "inspection restricted to Head")
			_check(_item("target")._mesh_root.get_child_count() == (0 if head else 1), "only Head borrows the shelf mesh")
			_check(main.relay.stamps == 0 and main.held_item_node == null, "inspection grants no stamps")
		"note", "reply":
			var notes: Array = main.team.notes
			_check(notes.size() == 1 and notes[0].id == code[1], "all roles see the same product pin")
			var votes := [0,-1,-1] if action == "note" else [0,2,3]
			_check(notes[0].votes == votes, "role opinions survive replies")
			_check(main.relay.stamps == 0 and main.held_item_node == null, "votes never grant stamps")
		"head":
			_check(main.relay.stamps == 1, "head stamp synced")
		"legs_only":
			_check(main.relay.stamps == 4, "different product invalidates head stamp")
		"head_second", "legs_second":
			_check(main.relay.stamps == 5, "both stamps synced")
		"locked":
			_check(main.held_item_node == null and main.relay.stamps != 5, "no forged teammate input or keyboard pickup")
		"short_click":
			_check(main.held_item_node == null and main.relay.felt_id.is_empty(), "short click and keyboard do not grab")
		"grab":
			_check(main.held_item_node != null, "held item synced")
			_check(not main.hud.inspection.visible and main.held_item_node._mesh_root.get_child_count()==1,"remote grab ends inspection and restores mesh")
			_key(KEY_X, false)
		"shake":
			if legs:
				_check(["shake",true] in _parcel_cues,"hear actual remote shake")
			else:
				_check(_parcel_cues.is_empty(),"no product audio sent to Head or Arms")
			print("PARCEL role=",NetworkManager.local_role," received=",_parcel_cues)
		"place":
			_check(main.held_item_node == null and main.item_on_belt and not main.belt_scanned, "place synced")
		"pay_early":
			_check(main.item_on_belt and not main.belt_scanned and not main.paid and main.belt_item_node.position.z > 4.35, "belt moving")
		"scan", "tune":
			_check(main.relay.tuned == (action == "tune"), "counter pulse synced")
			_check(main.belt_scanned and not main.relay.solved and not main.paid, "wait for handoff")
		"submit":
			_check(not main.reviewing and main.paid == code[0] and main.wrong_count == _wrong_before_scan + int(not code[0]), "verdict stable")
		"won":
			_check(main.match_ended and main.paid and main.fixes_count > 0 and main.wrong_count == 1, "result synced")
			_check(SoundFX.score.scene_name() == "win", "win cue synchronized")
		"lost":
			_check(main.playing and main.match_ended and not main.paid, "defeat synced")
			_check(SoundFX.score.scene_name() == "loss", "loss cue synchronized")
		"room":
			_check(SoundFX.score.scene_name() == "lobby", "regroup restores lobby music")
			_check(not main.playing and not NetworkManager.match_active and not NetworkManager.is_solo, "regroup")
			_check(main.lobby._page == "room" and main.lobby._scene.visible and not rig.active, "room visible")
			_check(NetworkManager.peer_roles.size() == 3 and not NetworkManager.can_start_match(), "same members remain")
			for id in NetworkManager.peer_roles:
				_check(NetworkManager.peer_ready.get(id) == false, "room clears readiness")
		"reset", "rejoined":
			_check(not main.match_ended and rig.active and not main.paid and not main.reviewing and main.wrong_count == 0, "reset")
			_check(SoundFX.score.scene_name() == ["sneak","sneak","depot","orbit"][main.run_stage], "retry resets the score")
			_check(not main.relay.tuned and not main.relay.solved and main.relay.stamps == 0 and not main.belt_scanned, "checkout reset")
			_check(main.lobby._chat.history.is_empty(), "chat reset")
			_check(main.team.sampled == 0 and main.team.notes.is_empty(), "footing and pins reset")
	_ack.rpc_id(1, [])
	if action == "leave" and arms:
		await _wait(0.6)
		main._return_to_lobby()


@rpc("any_peer", "call_local", "reliable")
func _ack(_payload: Array) -> void:
	acknowledgements[multiplayer.get_remote_sender_id()] = true
