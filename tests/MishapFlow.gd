extends Node

## Godot --headless --fixed-fps 60 tests/MishapFlow.tscn
## The AI and campaign clock are suspended between fixtures. Incidents,
## input dispatch, the host motor and the physics server advance normally.
const Stock = preload("res://scripts/StockPlan.gd")
const LANES := [Vector3(0,.08,8.8),Vector3(-8,.08,10),Vector3(0,.08,10)]
@onready var game = $Main
@onready var rig = game.rig
@onready var incidents = game.mishaps
var checks := 0
var failed := false
var accepted := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error("FAIL %s stage=%d card=%d marks=%d pos=%s" % [label,game.run_stage,incidents.card,incidents.mask,rig.position])
		get_tree().quit(1)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code,true)
	_key(code,false)


func _clean(label: String) -> void:
	_check(incidents.card < 0 and not incidents.props.visible and not incidents.cue.visible,label+" hidden")
	_check(rig.comic_push == Vector3.ZERO and rig.comic_lean == Vector2.ZERO,label+" cleared")


func _round(stage: int) -> void:
	game._rpc_begin_match(732+stage,1,stage,0.,45+stage)
	await _ticks(4)
	_clean("reset")
	_check(incidents.mask==0 and incidents.serial==0 and incidents.earned==0,"no round history")
	_check(not game.departed and game.run_stage==maxi(0,stage),"briefing")
	incidents.begin_incident(maxi(0,stage-1)*3)
	_clean("intro")
	game._depart(game.match_seed)
	if stage in [-1,4]:
		incidents.begin_incident(0)
		incidents._next = 0.
		_key(KEY_W,true)
		await _ticks(15)
		_key(KEY_W,false)
		_clean("training/bonus")
		_check(incidents.serial==0 and incidents._next==0.,"no exclusion draws")
		return
	rig.position = LANES[stage-1]
	await _ticks(5)
	_check(not incidents._protected(),"unprotected lane")


func _decks(base: int) -> void:
	# Exercise the boundary rule repeatedly with independent permutations.
	var previous := -1
	for deck in 48:
		var set_bits := 0
		for slot in 3:
			var index: int = incidents._draw_card()
			_check(index != previous and index >= base and index < base+3,"deck range or repeat")
			previous = index
			set_bits |= 1 << (index-base)
		_check(set_bits==7,"all three incident types before next deck")


func _save(index: int) -> void:
	incidents.begin_incident(index)
	await _ticks(4)
	_check(incidents.card==index and incidents.cue.visible,"started")
	var serial: int = incidents.serial
	var marks := 0
	var order: Array = incidents.seat_order.duplicate()
	if index%3 == incidents.RELAY:
		_tap(KEY_1+order[1])
		_tap(KEY_B)
		_check(incidents.mask==0,"wrong relay seat")
	else:
		order.reverse()
	if index%3 == incidents.CROSSING:
		var mesh: MeshInstance3D = incidents.props._shape
		_check(mesh.name == ["Melon","Cooler","Duck"][index/3] and mesh.is_visible_in_tree(),"stage prop")
		_check(mesh.layers==16 and rig.cam_head.cull_mask & 16 and not ((rig.cam_arms.cull_mask|rig.cam_legs.cull_mask)&16),"head only")
	for role in order:
		_tap(KEY_1+role)
		_check(NetworkManager.local_role == role,"role input")
		_key(KEY_B,true,true)
		_key(KEY_B,false)
		incidents._accept(role,serial-1,marks)
		_check(incidents.mask==marks,"ignore echo, release and stale serial")
		_tap(KEY_B)
		marks |= 1<<role
		_check(incidents.mask==marks,"seat accepted")
		accepted += 1
		_tap(KEY_B)
		await _ticks(2)
		_check(incidents.serial==serial and incidents.mask==marks,"duplicate ignored")
	_check(incidents.card==-1 and incidents.banner=="save" and incidents.last_result==index,"three-seat rescue")
	_check(incidents._next>6. and incidents._next<=12.5,"cooldown reset")
	_check((GameProfile.mishap_stickers() & (1<<index)) != 0,"sticker")
	var before: float = incidents._next
	await _ticks(6)
	_check(is_equal_approx(before,incidents._next),"cooldown pauses at rest")


func _cross(index: int, dodge: bool) -> void:
	_tap(KEY_3)
	var start: Vector3 = rig.position
	incidents.begin_incident(index)
	if dodge:
		_key(KEY_W,true)
		await _ticks(27)
		_key(KEY_W,false)
		_check(start.distance_to(rig.position) > 1.,"actual walk out of path")
	for tick in 350:
		if incidents.card < 0:
			break
		await get_tree().physics_frame
	await _ticks(14)
	var travel := start.distance_to(rig.position)
	_check(incidents.card==-1 and not incidents.props.visible,"prop removed")
	if dodge:
		_check(incidents.banner=="dodge" and incidents.dodges==1,"dodge by walking")
	else:
		_check(incidents.banner=="miss" and incidents.tumbles==1,"stationary collision")
		_check(travel>.23,"swept impact displaces body")
		_check(rig._comic.kind.is_empty() and rig._shake_amount==0.,"reduced motion keeps physics")
	print("CROSS card=",index," outcome=",incidents.banner," distance=",travel)


func _safety(base: int) -> void:
	incidents.begin_incident(base+2)
	await _ticks(23)
	_check(rig.comic_push.length()>.05 and rig.comic_lean.length()>.03,"active tug")
	rig.position = game.mission.target() if game.mission.active else Stock.plate_center(0)
	rig.velocity = Vector3.ZERO
	await _ticks(2)
	_clean("plate")
	_check(incidents.tumbles==1 and incidents.saves==3,"no penalty or reward on cancellation")
	rig.position = LANES[game.run_stage-1]
	await _ticks(6)
	if base == 0:
		incidents.begin_incident(1)
		await _ticks(4)
		_check(incidents.props.visible,"verdict fixture ready")
		game.reviewing = true
		await _ticks(3)
		_tap(KEY_B)
		incidents.begin_incident(2)
		_clean("verdict")
		_check(incidents.mask==0 and game.wrong_count==0 and not game.paid,"no verdict leak")
		game.reviewing = false
		game.item_on_belt = true
		incidents.begin_incident(1)
		_clean("belt")
		game.item_on_belt = false
		game.paid = true
		incidents.begin_incident(1)
		_clean("paid")
		game.paid = false
	var before: int = incidents.serial
	incidents._next = .36
	await _ticks(30)
	_check(incidents.serial==before,"idle deck")
	_key(KEY_W,true)
	await _ticks(8)
	_check(incidents.serial==before and incidents._next<.36,"travel cooldown")
	# Allow the orbital motor to reach walking speed before the next draw.
	for i in 24:
		if incidents.card >= 0:
			break
		await get_tree().physics_frame
	_key(KEY_W,false)
	_check(incidents.card>=base and incidents.card<base+3 and incidents.serial==before+1,"automatic draw")
	_check(game.elapsed_sec==0. and not game.match_ended,"incidents do not debit the clock")


func _depot_trial() -> void:
	# Identical patch of dry floor, heading and incident seed for each pair.
	_tap(KEY_3)
	game.mission.reset(2,47)
	rig.reset_rig(LANES[1])
	incidents.reset()
	await _ticks(10)
	_check(game.mission.hazard(rig.position)=="" and not incidents._protected(),"clear depot lane")


func _prediction() -> void:
	for stop in [false,true]:
		await _depot_trial()
		# Walk sideways so the path is perpendicular to the coat's facing.
		rig.position.x = 8.
		rig.rotation.y = PI*.5
		_key(KEY_D,true)
		await _ticks(36)
		var start: Vector3 = rig.position
		incidents.begin_incident(4)
		var lead: Vector3 = incidents.origin-start
		lead.y = 0.
		_check(-lead.z>4. and absf(lead.x)<.01 and absf(incidents.axis.x)>.99,"lead follows lateral motion")
		if stop:
			_key(KEY_D,false)
		for tick in 310:
			if incidents.card < 0:
				break
			await get_tree().physics_frame
		_key(KEY_D,false)
		var travel: float = start.z-rig.position.z
		_check(incidents.banner==("dodge" if stop else "miss") and incidents.card<0,"predicted interception")
		_check(travel<.3 if stop else absf(travel+lead.z)<.95,"actual approach to intercept")
		print("PREDICT stop=",stop," lead=",-lead.z," travel=",travel," outcome=",incidents.banner)
	await _depot_trial()
	_key(KEY_S,true)
	await _ticks(8)
	var start: Vector3 = rig.position
	incidents.begin_incident(4)
	var projected: float = incidents.origin.z-start.z
	var free: float = rig.velocity.z*incidents.duration*.62
	await _ticks(48)
	_key(KEY_S,false)
	_check(projected>0. and projected<free and rig.is_on_wall(),"shorten prediction at wall")
	_check(absf(rig.position.z-incidents.origin.z)<.04,"predicted stop matches physical wall")
	print("PREDICT free=",free," capped=",projected," actual=",rig.position.z-start.z)


func _resistance(index: int, defense: String) -> float:
	await _depot_trial()
	incidents.begin_incident(index)
	var start: Vector3 = rig.position
	var held := KEY_NONE
	match defense:
		"against","with":
			_tap(KEY_1)
			held = KEY_J if (incidents.side>0.)==(defense=="against") else KEY_L
		"tuck":
			_tap(KEY_2)
			held = KEY_SHIFT
		"shield":
			_tap(KEY_2)
			_tap(KEY_G)
		"low":
			held = KEY_C
	if held!=KEY_NONE:
		_key(held,true)
	if index==5:
		# Sample only the first outward swing, before the hose reverses.
		await _ticks(60)
		_check(incidents.card==5 and incidents.mask==0,"active hose without B")
	else:
		await _ticks(185)
		_check(incidents.card<0 and incidents.tumbles==1,"unblocked collision")
	if held!=KEY_NONE:
		_key(held,false)
	_check((rig.height_stance=="low")== (defense=="low"),"legs stance")
	_check(rig.arms_tucked==(defense=="tuck"),"arms grip")
	_check((game.mission.shield>0.)==(defense=="shield"),"field shield")
	if defense in ["against","with"]:
		_check(absf(rig.head_yaw_offset)>1.,"head turned")
	return absf(rig.position.x-start.x)


func _braking() -> void:
	var distances := {}
	var previous := -1
	for action in ["straight","left","right","catch","low"]:
		await _depot_trial()
		var first: int = incidents._draw_card()
		_check(first!=previous,"new opener on retry")
		previous = first
		if action!="straight":
			_tap(KEY_1)
			var turn := KEY_L if action=="right" else KEY_J
			_key(turn,true)
			await _ticks(35)
			_key(turn,false)
			_tap(KEY_3)
		_key(KEY_W,true)
		_key(KEY_SHIFT,true)
		await _ticks(23)
		_check(rig.velocity.length()>5.5,"real sprint")
		var x: float = rig.position.x
		if action=="catch":
			_tap(KEY_2)
		if action=="low":
			_key(KEY_C,true)
		_key(KEY_W,false)
		await _ticks(24)
		_key(KEY_SHIFT,false)
		_key(KEY_C,false)
		distances[action] = rig.position.x-x
		_check(incidents.skids==int(action in ["left","right"]),"only unbraced sideways braking skids")
	_check(distances.left<-.15 and distances.right>.15,"inertia follows passenger gaze")
	for action in ["straight","catch","low"]:
		_check(absf(distances[action])<.02,"protected brake")
	print("BRAKE horizontal meters=",distances)


func _role_controls() -> void:
	await _round(2)
	await _prediction()
	await _braking()
	for index in [5,4]:
		var distances := {}
		var cases := ["neutral","tuck","low","shield"]
		if index==5:
			cases.append_array(["against","with"])
		for defense in cases:
			distances[defense] = await _resistance(index,defense)
		print("TRAVEL card=",index," meters=",distances)
		_check(distances.neutral>.3,"neutral displacement")
		_check(distances.tuck<distances.neutral and distances.low<distances.tuck,"tuck and crouch reduce travel")
		_check(distances.shield<distances.low and distances.shield>0.,"shield softens impact")
		if index==5:
			_check(distances.against<distances.neutral and distances.with>distances.neutral,"look against vs into pull")


func _ready() -> void:
	if not GameProfile.temporary or DisplayServer.get_name()!="headless":
		get_tree().quit(1)
		return
	var root := ProjectSettings.globalize_path("res://.tmp/mishaps-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(root)!=OK:
		get_tree().quit(1)
		return
	GameProfile.save_path = root.path_join("stamps.cfg")
	GameProfile.temporary = false
	GameProfile._load_profile()
	NetworkManager.start_solo(2)
	game.set_process(false)
	await _ticks(4)
	await _round(-1)
	for stage in [1,2,3]:
		await _round(stage)
		var base: int = (stage-1)*3
		_decks(base)
		incidents.begin_incident((base+3)%9)
		_check(incidents.card==-1,"reject wrong stage")
		for index in range(base,base+3):
			await _save(index)
		_check(incidents.saves==3 and incidents.earned==(7<<base),"all incident types rescued")
		await _cross(base+1,true)
		rig.position = LANES[stage-1]
		rig.velocity = Vector3.ZERO
		await _ticks(30)
		rig.set_reduce_motion(true)
		await _cross(base+1,false)
		rig.set_reduce_motion(false)
		await _ticks(36)
		await _safety(base)
		print("STAGE ",stage," decks=48 boundary=47 saves=",incidents.saves," dodges=",incidents.dodges," tumbles=",incidents.tumbles)
	game.elapsed_sec = 240.
	_check(game._update_deadline() and game.match_ended,"deadline")
	incidents.begin_incident(7)
	_clean("timeout")
	await _role_controls()
	await _round(4)
	game._return_to_lobby()
	_clean("lobby")
	GameProfile.file = ConfigFile.new()
	GameProfile._load_profile()
	_check(GameProfile.mishap_stickers()==511 and not GameProfile.save_error,"reopen all nine")
	GameProfile.temporary = true
	if not failed:
		print("PASS MishapFlow checks=",checks," B_edges=",accepted," reopened=",GameProfile.mishap_stickers()," isolated=",root)
		get_tree().quit()
