extends "res://tests/UIFlow.gd"

## English HUD, real input and a fixed route for repeatable visual inspections.
func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"),"use --profile-test")
	GameProfile.temporary = true
	await wait(.3)
	NetworkManager.start_solo(0)
	if OS.get_cmdline_user_args().has("--hands"):
		main._begin_match_with_seed(84736)
		await _tour()
		finish()
		return
	main._begin_match_with_seed(84735)
	main.dev_freeze_suspicion = true
	main.hud.story.clear()
	await wait(.7)
	await shot("en_entrance")
	var cart: Vector3 = main.ground.cart.position
	rig.global_position = Vector3(cart.x,.1,cart.z+1.)
	press(KEY_3)
	await shot("en_cart")
	rig.global_position = Vector3(-2.6,.1,1.05)
	edge(KEY_W,true)
	await shot("en_slip")
	edge(KEY_W,false)
	edge(KEY_E,true)
	await wait(.35)
	edge(KEY_E,false)
	await wait(.65)
	check(absf(main.ground.snapshot().y)<.01,"counterstep")
	rig.velocity = Vector3.ZERO
	press(KEY_1)
	rig.global_position = Vector3(-4.5,.1,-6.48)
	rig.rotation.y = 0.
	rig.head_pitch = -.30
	await shot("en_rows")
	rig.head_pitch = -.05
	press(KEY_3)
	edge(KEY_SPACE,true)
	var objects: Array = main.mart.shop_items
	for col in 4:
		rig.global_position = main.mart.stand_for(objects[8+col])
		await wait(.49)
		press(KEY_Z)
		check(main.team.notes.front().id == objects[8+col].item_id,"pin slot")
	check(main.team.notes.size() == 3 and main.team.notes.back().id == objects[9].item_id,"evict oldest")
	await wait(.4)
	press(KEY_F)
	await wait(1.25)
	edge(KEY_Z,true)
	await wait(.41)
	press(KEY_A)
	await wait(.19)
	check(rig.height_stance == "high" and rig.choosing,"hold high row during vote")
	edge(KEY_Z,false)
	press(KEY_R)
	edge(KEY_SPACE,false)
	await shot("en_plate")
	check(main.relay.stamps == 4 and main.team.notes[0].votes[2] == 3,"high row locked with independent opinion")
	press(KEY_1)
	await wait(.38)
	check_list(objects[11])
	press(KEY_Z)
	press(KEY_R)
	await shot("en_package")
	edge(KEY_X,true)
	await shot("en_compare")
	check_lift(objects[11])
	press(KEY_2)
	await wait(.17)
	check(not main.hud.inspection.visible and objects[11]._mesh_root.get_child_count()==1,"pack returned on switching role")
	check(main.hud._listed.is_empty() and not main._build_hud_state(objects[11]).target_spec.has("listed"),"no recipes through buttonhole")
	edge(KEY_X,false)
	edge(KEY_Z,true)
	await wait(.4)
	press(KEY_D)
	await shot("en_opinions")
	edge(KEY_Z,false)
	await wait(.35)
	check(main.team.notes[0].votes == [0,2,3],"three opinions")
	await Grip.hold(get_tree())
	await wait(.45)
	check(main.held_item_node == objects[11],"opinions do not auto-veto")
	press(KEY_G)
	await wait(.55)
	check(main.held_item_node == null and main.relay.stamps == 0,"return")
	main._begin_match_with_seed(84736)
	await wait(.4)
	check(not rig.choosing and main.team.notes.is_empty() and main.team.sampled == 0,"new match clears hints")
	if OS.get_cmdline_user_args().has("--tour"):
		await _tour()
	finish()


func check_list(item) -> void:
	var state: Dictionary = main._build_hud_state(item)
	var list: Array = main.mart.recipe_lists[item.bay_id]
	check(state.target_spec.size()==2 and state.target_spec.listed==list,"Head sees only the round key and three reference drawings")
	check(main.hud._listed==list and main.hud._clues.get_child_count()==3,"three clues on approach")
	check(main.hud._clues.find_children("*","Label",true,false).size()==3,"lot numbers only")
	for i in 3:
		var card = main.hud._clues.get_child(i).get_child(0)
		check(card.get_child(0).texture==VisualAssets.get_texture(main.mart.Stock.print_path(list[i],"clue")),"correct rack and ingredient")
		check(card.get_child(1).text=="LOT %02d"%main.mart.Stock.lot(list[i]),"batch printed on order")
	check(main.hud._headset.get_global_rect().end.x < main.hud._layer.size.x*.5 - 65.,"Head clues clear of objective")


func mouse(button: MouseButton,down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = main.hud._layer.size*.5
	event.button_index = button
	event.pressed = down
	get_viewport().push_input(event,true)


func drag(dx: float,dy := 0.) -> void:
	mouse(MOUSE_BUTTON_LEFT,true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(dx,dy)
	motion.position = main.hud._layer.size*.5 + motion.relative
	get_viewport().push_input(motion,true)
	mouse(MOUSE_BUTTON_LEFT,false)


func check_lift(item) -> void:
	var viewer = main.hud.inspection
	check(viewer.visible and viewer.subject == item and viewer._pack.get_parent()==viewer._origin,"one physical product")
	check(item._mesh_root.get_child_count()==0 and item.in_world and main.held_item_node==null,"no duplicate on shelf, purchase untouched")
	check(viewer.find_children("*","TextureRect",true,false).size()==2,"3D view and inspect icon only")
	check(viewer._hands.size()==2 and viewer._address.text==main.team.address(item),"gloved hands and neutral address")
	check(not main.hud._task.visible and main.hud._headset.visible,"list visible without shelf prompt")


func _tour() -> void:
	press(KEY_1)
	main.hud.story.clear()
	main.dev_freeze_suspicion = true
	var types := {}
	var quick := OS.get_cmdline_user_args().has("--quick")
	var viewer = main.hud.inspection
	await wait(.6)
	for i in [2,4]:
		var stand: Vector3 = main.mart.plate_center(i)
		rig.global_position = Vector3(stand.x-1.77,.1,-4.1)
		rig.rotation.y = -PI*.5
		rig.head_pitch = -.32
		await wait(.35)
		await shot("en_bay%d"%i)
	rig.head_pitch = -.05
	for item in main.mart.shop_items:
		if types.has(item.shape_key) or (quick and item.shape_key not in ["jar","bar","carton","butter","glass"]):
			continue
		if item.shape_key=="jar" and not item.is_overlord_target:
			continue
		var key: String = item.shape_key
		types[key]=true
		rig.global_position = main.mart.stand_for(item)
		rig.rotation.y = 0 if item.bay_id < 2 else -PI*.5
		rig.dev_force_stance = item.row_idx-1
		await wait(.49)
		check_list(item)
		var original: Node3D = item._mesh_root.get_child(0)
		var home: Transform3D = original.transform
		var yaw: float = rig.head_yaw_offset
		if key=="jar":
			await shot("at_jar")
		edge(KEY_X,true)
		await shot("front_"+key)
		if done:
			return
		check_lift(item)
		check(viewer._pack==original,"moved original shelf node")
		if key=="jar":
			rig.eye_glitch = 1.
			await wait(.12)
			check(main.hud._face[1].is_visible_in_tree(),"damaged feature opens on demand")
			await tap_button(main.hud._face[1])
			check(not viewer._dragging and rig.eye_glitch==0. and viewer.visible,"click disguise fix while holding pack")
		drag(PI*.5/viewer.TURN)
		await shot("side_"+key)
		check(is_equal_approx(viewer._yaw,PI*.5),"drag to side")
		drag(PI*.5/viewer.TURN)
		await shot("back_"+key)
		check(is_equal_approx(absf(viewer._yaw),PI),"drag to rear")
		if key in ["jar","carton","jug"]:
			for j in 9:
				mouse(MOUSE_BUTTON_WHEEL_UP,true)
				mouse(MOUSE_BUTTON_WHEEL_UP,false)
			check(is_equal_approx(viewer._zoom,viewer.ZOOM_MAX),"maximum zoom")
			check(not viewer._tab.visible,"slot tag out of way at maximum zoom")
			if key=="jar":
				await shot("zoom_jar")
			drag(PI*.5/viewer.TURN,350.)
			check(is_equal_approx(viewer._yaw,-PI*.5) and is_equal_approx(viewer._pitch,viewer.TILT),"wrap yaw and tilt limit")
			for j in 10:
				mouse(MOUSE_BUTTON_WHEEL_DOWN,true)
				mouse(MOUSE_BUTTON_WHEEL_DOWN,false)
			check(is_equal_approx(viewer._zoom,viewer.ZOOM_MIN),"minimum zoom")
			drag(0.,-350.)
			check(is_equal_approx(viewer._pitch,-viewer.TILT),"underside")
			drag(0.,viewer.TILT/viewer.TURN)
			await shot("other_"+key)
			mouse(MOUSE_BUTTON_RIGHT,true)
			mouse(MOUSE_BUTTON_RIGHT,false)
			check(is_zero_approx(viewer._yaw) and viewer._zoom==1.,"reset pose")
		check(is_equal_approx(yaw,rig.head_yaw_offset) and main.relay.stamps==0 and main.team.notes.is_empty(),"no view turn, confirmation or ping")
		edge(KEY_X,false)
		await wait(.08)
		check(not viewer.visible and original.get_parent()==item._mesh_root and original.transform==home,"exact mesh restored")
		if key=="jar":
			var other = main.mart.shop_items[item.bay_id*12+item.row_idx*4+(item.column_idx^1)]
			edge(KEY_X,true)
			await wait(.26)
			rig.global_position = main.mart.stand_for(other)
			await wait(.35)
			check(not viewer.visible and original.get_parent()==item._mesh_root,"movement cancels without switching")
			edge(KEY_X,false)
			edge(KEY_X,true)
			await wait(.27)
			check_lift(other)
			drag(PI*.5/viewer.TURN)
			await shot("twin_side")
			drag(PI*.5/viewer.TURN)
			await shot("twin_back")
			press(KEY_3)
			await wait(.18)
			check(not viewer.visible and main.hud._listed.is_empty() and not main._build_hud_state(other).target_spec.has("listed"),"no hint in sonar")
			edge(KEY_X,false)
			press(KEY_1)
			await wait(.15)
			edge(KEY_X,true)
			await wait(.28)
			press(KEY_ESCAPE)
			await wait(.17)
			check(not viewer.visible and other._mesh_root.get_child_count()==1,"pause cancels inspection")
			edge(KEY_X,false)
			press(KEY_ESCAPE)
			await wait(.2)
	check(types.size()==(5 if quick else 18),"all package types")
	edge(KEY_X,true)
	await wait(.3)
	check(viewer.visible,"inspection before new match")
	main._begin_match_with_seed(84737)
	await wait(.25)
	check(not viewer.visible and viewer.subject==null and main.mart.shop_items.size()==72,"new order clears shelf references")
	edge(KEY_X,false)
