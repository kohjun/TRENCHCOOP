extends Node

## Godot --headless --fixed-fps 60 --path . tests/FootworkFlow.tscn
## Real rig, input events and 3D collision. Pause unrelated guard suspicion and
## the session clock so each approach to a hazard can be repeated exactly.
const STEP := 1./60.
const Stock = preload("res://scripts/StockPlan.gd")
const Ground = preload("res://scripts/Footwork.gd")
@onready var main = $Main
@onready var rig = main.rig
@onready var ground: Ground = main.ground
var failed := false


func _ready() -> void:
	if not GameProfile.temporary or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	NetworkManager.start_solo(NetworkManager.Role.LEGS)
	main.hud.story.clear()
	main.set_process(false)
	main.set_physics_process(false)
	await get_tree().process_frame
	await _ticks(3)
	_check(main.playing and rig.active and ground.visible and rig.ground == ground, "active crossing")
	await _shelves()
	await _wet_crossings()
	_difficulty()
	_cart()
	_snapshot()
	main._return_to_lobby()
	await get_tree().process_frame
	await _ticks(3)
	_check(not ground.visible, "cart hidden in lobby")
	if not failed:
		print("PASS 72 selectable and braceable, plate edges, wet warnings, Q/E, stop, W stumble, cart, 3 difficulties, RPC recovery")
		get_tree().quit()


func _check(ok: bool, label: String) -> void:
	if not ok and not failed:
		failed = true
		push_error("FAIL %s at %s, foot %s, suspicion %s" % [label,rig.global_position,ground.snapshot(),main.suspicion])
		get_tree().quit(1)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _shelves() -> void:
	var checked := {}
	for row in 3:
		_key(KEY_C, row==0)
		_key(KEY_SPACE, row==2)
		await _ticks(15)
		_check(rig.height_stance==Stock.TIERS[row],"legs height keys")
		for item in main.mart.shop_items:
			if item.row_idx != row:
				continue
			var bay: int = item.bay_id
			rig.global_position = main.mart.stand_for(item)
			rig.rotation.y = 0. if bay<2 else -PI/2
			rig.velocity = Vector3.ZERO
			var current = main._select_item(rig.get_grab_world_position())
			_check(current == item,"select %s" % item.item_id)
			_check(ground.on_plate(rig.global_position),"fine control on plate")
			main.team.tick(.13,current)
			if not main.team.sampled_bay(bay):
				_check(not main.team.can_brace(item),"plant feet before bracing")
				main.team.sample(bay)
				_check(not main.team.can_brace(item),"wait for boots to settle")
				main.team.tick(1.1,current)
			_check(main.team.sampled_bay(bay),"current plate marked")
			var code: String = main.team.RACKS[bay]
			_check(main.mart.has_node("Bay_"+code),"matching bay sign")
			for seat in 3:
				var state: Dictionary = main.team.state(item,seat)
				_check(state.sampled and state.bay == bay and not state.has("pattern") and not state.has("listening"),"footing without order cues")
				_check(state.tag.begins_with("Shelf "+code if GameProfile.language=="en" else code),"feedback address")
			_check(main.team.can_brace(item),"stable brace %s" % item.item_id)
			rig.velocity = Vector3.RIGHT
			main.team.tick(.16,current)
			_check(not main.team.can_brace(item),"no moving brace")
			rig.rotation.y += PI
			_check(main._select_item(Vector3.ZERO)==null,"back turned")
			checked[item.item_id] = true
	_key(KEY_SPACE,false)
	_check(checked.size()==72,"all shelves")
	rig.velocity = Vector3.ZERO
	rig.rotation.y = 0.
	rig.global_position = Vector3(-4.5,0,-7.9)
	_check(main._select_item(Vector3.ZERO)==null and not ground.on_plate(rig.global_position),"between plates")
	rig.global_position = main.mart.plate_center(0)
	main.held_item_node = main.mart.shop_items[0]
	_check(main._select_item(Vector3.ZERO)==null and not ground.on_plate(rig.global_position),"carrying disables plate")
	main.held_item_node = null
	await _ticks(12)


func _reset(level: int, x: float = -2.93) -> void:
	rig.global_position = Vector3(x,.03,1.24)
	rig.rotation.y = 0.
	rig.velocity = Vector3.ZERO
	main.suspicion = 0.
	main.balance = 0.
	main.elapsed_sec = 0.
	ground.reset(0,level)


func _wet_crossings() -> void:
	for index in 2:
		_reset(2,Ground.TILES[index].get_center().x)
		_key(KEY_W,true)
		await _ticks(3)
		var direction := -1 if index==0 else 1
		_check(ground.state().warning==Ground.WET and ground._lean*direction>.5,"wet warning and direction")
		var counter := KEY_E if index==0 else KEY_Q
		_key(counter,true)
		await _ticks(18)
		_check(ground._countered and is_zero_approx(ground._lean),"correct opposite step")
		_key(counter,false)
		await _ticks(37)
		_key(KEY_W,false)
		_check(rig.global_position.z < Ground.TILES[index].position.y and main.suspicion==0.,"cross without slipping")
	_reset(1)
	_key(KEY_W,true)
	await _ticks(4)
	_key(KEY_W,false)
	await _ticks(66)
	_check(ground._countered and main.suspicion==0. and ground._lean==0.,"stop recovers")
	_key(KEY_W,true)
	await _ticks(40)
	_key(KEY_W,false)
	_check(main.suspicion==0.,"safe restart")
	_reset(1)
	_key(KEY_W,true)
	await _ticks(43)
	_key(KEY_W,false)
	_check(ground.state().warning==Ground.STUMBLE and main.suspicion==5.,"pushing ahead slips once")
	await _ticks(40)
	_check(ground.state().recover==0. and main.suspicion==5.,"regain footing")


func _difficulty() -> void:
	var previous := 1000
	var forward: Vector3 = Vector3.FORWARD*rig.MOVE_SPEED
	for level in 3:
		_reset(level)
		var ticks := 0
		while ground._recover<=0. and ticks<120:
			ground.steer(rig.global_position,forward,Vector3.RIGHT,-1,STEP)
			ticks += 1
		_check(ticks<previous and ticks<120,"higher difficulty shortens response")
		_check(main.suspicion==[2.,5.,8.][level],"difficulty penalty")
		previous = ticks
		ground.reset(0,level)
		_check(ground.snapshot()==Vector3.ZERO,"reset after slip")
		main.reviewing = true
		_check(ground.steer(rig.global_position,forward,Vector3.RIGHT,0,STEP)==forward,"review ignores hazards")
		_check(ground.snapshot()==Vector3.ZERO,"review does not collect warnings")
		main.reviewing = false


func _cart() -> void:
	var speed: Vector3 = Vector3.FORWARD*rig.MOVE_SPEED
	var previous := 0.
	for level in 3:
		_reset(level)
		main.elapsed_sec = .5
		var x := ground._cart_position().x
		_check(x>previous and x>0.,"cart moves faster")
		previous = x
		ground.reset(0,level)
		_check(is_equal_approx(ground.cart.position.x,x),"same seed and clock")
	_reset(1)
	var hit := ground._cart_position()+Vector3.BACK*.57
	var near := hit+Vector3.BACK*.55
	ground.steer(near,Vector3.ZERO,Vector3.RIGHT,0,STEP)
	_check(ground.state().warning==Ground.CART and main.suspicion==0.,"cart warning before collision")
	_check(ground.steer(hit,-speed,Vector3.RIGHT,0,STEP)==-speed,"can reverse")
	_check(ground.steer(hit,Vector3.FORWARD,Vector3.RIGHT,0,STEP)==Vector3.ZERO,"blocked at walking pace")
	_check(main.suspicion==0.,"no penalty if slow")
	_check(ground.steer(hit,speed,Vector3.RIGHT,0,STEP)==Vector3.ZERO,"collision")
	_check(main.suspicion==5. and ground._recover>0.,"cart suspicion")
	for i in 52:
		ground.steer(hit,speed,Vector3.RIGHT,0,STEP)
	_check(main.suspicion==5.,"cooldown protects against repeat collision")
	main.held_item_node = main.mart.shop_items[0]
	var exposed := 0.
	for tucked in [false,true]:
		_reset(2)
		main.suspicion = 99.
		rig.arms_tucked = tucked
		ground.steer(hit,speed,Vector3.RIGHT,0,STEP)
		_check(main.suspicion==100.,"suspicion capped")
		if tucked:
			_check(main.balance>0. and main.balance<exposed,"tucking protects load")
		else:
			exposed = main.balance
	main.held_item_node = null
	rig.arms_tucked = false


func _snapshot() -> void:
	var expected := ground.snapshot()
	var patrols := []
	for npc in main.mart.staff_npcs:
		patrols.append(npc.patrol_snapshot())
	ground.reset(0,1)
	for stale in [Vector2i(1,0),Vector2i(0,1),Vector2i(0,0)]:
		main._rpc_snapshot(main.match_seed+stale.x,24.,5.,patrols,0.,0.,false,main.relay.revision+stale.y,expected)
		if stale != Vector2i.ZERO:
			_check(ground.snapshot()==Vector3.ZERO,"old snapshot ignored")
	_check(ground.snapshot()==expected and main.suspicion==24.,"current snapshot restores warning")
	ground.restore(Vector3.ZERO)
	_check(ground.snapshot()==Vector3.ZERO,"no stale feedback")
