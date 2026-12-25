extends Node
const Grip = preload("res://tests/MouseGrip.gd")
const Sense = preload("res://scripts/GloveSense.gd")
@onready var game = $Main
@onready var rig = game.rig
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error("FAIL "+message)
		failures += 1


func dt(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func key(code: Key, pressed: bool) -> void:
	var e = InputEventKey.new()
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func click(code: MouseButton, pressed: bool) -> void:
	Grip.edge(get_viewport(),pressed,code)


func drag(x: float,y: float) -> void:
	var e = InputEventMouseMotion.new()
	e.position = Vector2(606,386)
	e.relative = Vector2(x,y)
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func check_focus(selected: Node3D = null) -> void:
	for pack in game.mart.shop_items:
		check((pack._clarity > 0.) == (pack == selected),"clarity confined to active palm target")
		check((pack._beacon.layers & rig.cam_arms.cull_mask) == 0,"no coloured label ring through lining")
		for mist in pack._mist_parts:
			check(mist.get_instance_shader_parameter(&"reach") == pack._clarity,"per-item mist, not shared material")


func unit() -> void:
	var a := Sense.new()
	var b := Sense.new()
	a.equip({"texture_key":"smooth","temp_key":"cold","weight_key":"light"})
	b.equip({"texture_key":"stiff","temp_key":"warm","weight_key":"heavy"})
	for sense in [a,b]:
		sense.button(MOUSE_BUTTON_LEFT,true)
		sense.move(Vector2(1,-1))
		sense.button(MOUSE_BUTTON_LEFT,false)
		check(sense.turn==0. and sense.lift==0. and sense.pulse==0.,"no click clue")
		sense.button(MOUSE_BUTTON_RIGHT,true)
		for i in 12: sense.update(1./60.,false)
		check(sense.pulse==0.,"short squeeze")
		sense.button(MOUSE_BUTTON_RIGHT,false)
		sense.button(MOUSE_BUTTON_LEFT,true)
		sense.move(Vector2(130,0))
		for i in 25: sense.update(1./60.,false)
		sense.move(Vector2(0,-90))
		for i in 24: sense.update(1./60.,false)
		sense.button(MOUSE_BUTTON_LEFT,false)
	print("surfaces ",a.turn," / ",b.turn," lifts ",a.lift," / ",b.lift)
	check(a.turn>b.turn*1.5 and b.turn>.4,"smooth and stiff")
	check(a.lift>b.lift*1.9 and b.lift>.03,"weight")
	var peaks := []
	for sense in [a,b]:
		sense.button(MOUSE_BUTTON_RIGHT,true)
		var rising := false
		var count := 0
		for i in 120:
			sense.update(1./60.,false)
			if sense.squeeze>.7 and not rising:
				count += 1
			rising = sense.squeeze>.7
		peaks.push_back(count)
		check(sense.lift<.00001,"settled")
		sense.button(MOUSE_BUTTON_RIGHT,false)
		check(sense.pulse==0.,"release")
	print("pressure peaks ",peaks)
	check(peaks[0]>=7 and peaks[1]==2,"fast vs slow pulses")


func _ready() -> void:
	GameProfile.temporary=true
	unit()
	await dt(3)
	NetworkManager.start_solo(1)
	await dt(4)
	game._rpc_begin_match(84736,0,1,0.,84736)
	game._depart(game.match_seed)
	game.dev_freeze_suspicion = true
	rig._glitch_trigger_cd = 90.
	var item = game.mart.shop_items[50]
	rig.position = game.mart.stand_for(item)
	rig.rotation.y = -PI*.5
	rig.dev_force_stance = -1
	await dt(26)
	check(game.hud._task.visible and not game.hud._right.visible,"no readout")
	check(not game.hud._peep.visible and rig.cam_arms.get_meta("lens").get_shader_parameter("tactile_view"),"closed placket")
	check(not rig.cam_head.get_meta("lens").get_shader_parameter("tactile_view"),"unfiltered head")
	check_focus()
	check(game.team.address(game.mart.shop_items[3]) == ("Shelf A  ·  Bottom row  ·  Slot 4" if GameProfile.language == "en" else "A 진열대  ·  아랫줄  ·  왼쪽 4번째"),"slot address")
	key(KEY_F,true)
	await dt(50)
	key(KEY_F,false)
	check(game.held_item_node == null and game.probe.progress(item)==0.,"F cannot pick up")
	click(MOUSE_BUTTON_LEFT,true)
	await dt(13)
	check(game.probe.progress(item)>0. and game._build_hud_state(item).tactile_scan == {"mode":"grip"},"no traits on contact")
	var partial: float = item._clarity
	check(partial>0. and partial<1. and rig._extension>0.,"partial reach")
	check_focus(item)
	click(MOUSE_BUTTON_LEFT,false)
	await dt(40)
	check_focus()
	check(rig._extension == 0.,"retract after release")
	check(game.held_item_node == null and game.probe.progress(item)==0.,"short click cancels")
	click(MOUSE_BUTTON_LEFT,true)
	await dt(19)
	game.input_blocked = true
	await dt(30)
	game.input_blocked = false
	click(MOUSE_BUTTON_LEFT,false)
	check(game.held_item_node == null,"menu interrupts grip")
	check_focus()
	click(MOUSE_BUTTON_LEFT,true)
	await dt(20)
	rig.dev_force_stance = 1
	await dt(50)
	click(MOUSE_BUTTON_LEFT,false)
	check(game.held_item_node == null,"changing shelves cancels grip")
	check_focus()
	rig.dev_force_stance = -1
	await dt(35)
	click(MOUSE_BUTTON_LEFT,true)
	await dt(33)
	check(item._clarity>partial and rig._extension>.95 and game.held_item_node == null,"gloves meet before pickup")
	check_focus(item)
	await dt(68)
	check_focus()
	check(game.held_item_node == item and game.relay.stamps == 0,"hold alone picks up")
	check(rig.held_item_spec == {"held":true} and rig._held_item_holder.has_node("MysteryCloud"),"anonymous cloud")
	check(game.hud._handling.is_visible_in_tree() and not game.hud._task.visible,"handling guide replaces pickup")
	var coach = game.hud._coach
	check(not game.hud._guide.visible and coach._row.is_visible_in_tree(),"one action prompt")
	check(coach._mouse.motion == "press" and coach._tried.is_empty(),"grabbing teaches no trait")
	for element in game.hud._bottom.find_children("*","Control",true,false):
		check(element.mouse_filter == Control.MOUSE_FILTER_IGNORE,"mouse goes through bottom prompts")
	check(game._build_hud_state(null).tactile_scan == {"mode":"empty"},"held item has no readout")
	check(rig.cam_arms.cull_mask == 5,"cloud only")
	check(rig._touch.turn==0. and rig._touch.lift==0. and rig._touch.pulse==0.,"neutral")
	for i in 12:
		drag(12,1)
		await dt(1)
	check(rig._touch.turn>.4,"turn without releasing the original grip")
	check(coach._tried.has("rub") and not coach._tried.has("press"),"can try gestures out of order")
	for i in 12:
		drag(1,-10)
		await dt(1)
	await dt(17)
	check(rig._touch.lift>.04,"lift")
	click(MOUSE_BUTTON_LEFT,false)
	await dt(8)
	check(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"pointer restored")
	check(coach._tried.has("lift"),"lifting acknowledged")
	click(MOUSE_BUTTON_RIGHT,true)
	await dt(3)
	click(MOUSE_BUTTON_RIGHT,false)
	await dt(3)
	check(not coach._tried.has("press"),"a tap is not a temperature check")
	key(KEY_F1,true)
	key(KEY_F1,false)
	check(game.lobby._page=="guide" and game.lobby._book_page==2,"F1 opens touch while holding")
	key(KEY_RIGHT,true)
	key(KEY_RIGHT,false)
	check(game.lobby._book_page==3,"next notebook page")
	key(KEY_1,true)
	key(KEY_1,false)
	check(game.lobby._book_page==0 and NetworkManager.local_role==1,"page shortcuts preserve seat")
	key(KEY_F1,true)
	key(KEY_F1,false)
	await dt(4)
	check(not get_tree().paused and game.held_item_node==item,"close guide with same grip")
	click(MOUSE_BUTTON_RIGHT,true)
	await dt(33)
	check(game.held_item_node==item and rig._touch.squeeze>=.45,"compress")
	check(coach._tried.has("press") and coach._mouse.motion=="press","real squeeze triggers explanation")
	key(KEY_1,true)
	key(KEY_1,false)
	await dt(5)
	check(not rig._touch.pressing and rig._touch.pulse==0.,"switch")
	check_focus()
	click(MOUSE_BUTTON_RIGHT,false)
	key(KEY_2,true)
	key(KEY_2,false)
	await dt(24)
	click(MOUSE_BUTTON_LEFT,true)
	await dt(2)
	drag(103,0)
	await dt(5)
	drag(-96,0)
	await dt(4)
	check(coach._tried.has("shake") and not coach.heard,"shaking queues the solo handoff")
	click(MOUSE_BUTTON_LEFT,false)
	var sample: Dictionary = game._build_hud_state(null)
	sample.training = true
	sample.role = 2
	var before: String = game.journey.guide(sample,false)
	key(KEY_3,true)
	key(KEY_3,false)
	await dt(4)
	check(coach.heard and game.journey.guide(sample,coach.heard) != before,"Legs compares only after the shake")
	key(KEY_2,true)
	key(KEY_2,false)
	await dt(4)
	click(MOUSE_BUTTON_LEFT,true)
	drag(103,0)
	await dt(5)
	key(KEY_G,true)
	key(KEY_G,false)
	await dt(6)
	check(game.held_item_node==null and not rig._touch.dragging and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"return G")
	check(not coach.is_visible_in_tree() and coach._recent.is_empty() and not coach.heard,"return clears gesture feedback")
	click(MOUSE_BUTTON_LEFT,false)
	check_focus()
	if failures == 0:
		print("PASS GloveFlow checks=",checks," pads=",Input.get_connected_joypads().size())
	get_tree().quit(1 if failures else 0)
