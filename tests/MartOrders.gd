extends Node

## Run Godot --headless --path . res://tests/MartOrders.tscn.
## Seeded logic is tested without creating 172,800 scenes. One live mart also
## checks asset loading, appearance occlusion, visibility and interactions.

const Mart = preload("res://scripts/MartBuilder.gd")
const Relay = preload("res://scripts/CrewRelay.gd")
const SEEDS := 1200
const LOOK := ["recipe"]
const FEEL := ["temp_key", "texture_key", "weight_key"]
const SOUND := ["echo_id"]
const Stock = preload("res://scripts/StockPlan.gd")

class Sample:
	extends "res://scripts/MartBuilder.gd"

	var positions: Array[Vector3] = []

	func _spawn_one_item(spec: Dictionary, pos: Vector3) -> void:
		shop_items.append(spec)
		positions.append(pos)

	func roll(seed_code: int) -> Dictionary:
		shop_items.clear()
		positions.clear()
		return _spawn_mystery_items(seed_code)


var failed := false

func _check(ok: bool, what: String) -> void:
	if not ok and not failed:
		failed = true
		push_error("FAIL " + what)
		get_tree().quit(1)


func _ready() -> void:
	var orders := Sample.new()
	_test_orders(orders)
	_test_practice(orders)
	orders.free()
	if failed:
		return
	var mart := Mart.new()
	add_child(mart)
	mart.build_mart(12345)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_test_scene(mart)
	if GameProfile.temporary:
		_test_dialogue()
	mart.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	if not failed:
		print("PASS %d seeds x 2, 72 packs, front + side + back UVs, 18 brands, one-detail twins, 18/9/12 > 3 > 1, six plates and masks" % SEEDS)
		get_tree().quit()


func _test_practice(orders: Sample) -> void:
	orders.location = -1
	var slots := {}
	for n in 240:
		var id := n*7919
		var target := orders.roll(id)
		var items := orders.shop_items.duplicate()
		_check(orders.roll(id)==target and orders.shop_items==items,"practice replication")
		_check(items.size()==24 and orders.recipe_lists.size()==2,"practice inventory")
		var outcomes := [0,0,0,0]
		for item in items:
			outcomes[Relay.discrepancy(target,item)+1] += 1
		_check(outcomes[0]==1 and not outcomes.has(0),"one answer, three roles needed")
		slots[target.id] = true
	_check(slots.size()==24,"all rehearsal slots available")
	if not failed:
		print("PASS 240 rehearsal orders x 2, 24 slots, 3 required clues")


func _test_orders(orders: Sample) -> void:
	var signatures := {}
	var sound_codes := {}
	var target_slots := {}
	var target_recipes := {}
	var runs_by_sku := {}
	var near_misses := {}
	var listed_indices := {}
	var rng := RandomNumberGenerator.new()
	for n in range(SEEDS):
		var target := orders.roll(n)
		var sample := orders.shop_items.duplicate()
		var lists := orders.recipe_lists.duplicate(true)
		var positions := orders.positions.duplicate()
		_check(orders.roll(n) == target, "seed %d target" % n)
		_check(sample == orders.shop_items and positions == orders.positions, "seed %d replication" % n)
		_check(sample.size() == 72 and positions.size() == 72, "seed %d stock count" % n)
		if failed:
			return
		rng.seed = n
		_check(target.name == Mart.CATALOG[Stock.draw_sku(rng)].name, "route order")
		_check(target.zone_key == Stock.ZONES[floori(target.sku/24.)], "route aisle")
		var inventory := {}
		var runs := {}
		var twin := false
		target_recipes[target.recipe] = true
		_check(lists.size()==6 and orders.recipe_lists==lists and target.recipes.size()==18,"shared shopping list")
		var listed := {}
		for bay in 6:
			var local: Array = lists[bay]
			_check(local.size()==3,"three clues per rack")
			var brands := {}
			for run in local:
				var brand: String = Stock.CATALOG[run & ~3].brand
				_check(not brands.has(brand),"one recipe per brand per list")
				brands[brand] = true
				listed[Stock.recipe(run)] = bay
			if bay == target.bay_id:
				listed_indices[local.find(target.print_run)] = true
		_check(listed.size() == 18 and target.recipe in listed,"all brands, including goal")
		_check(not listed_indices.has(-1),"order contains goal on its own rack")
		var singles := [0,0,0]
		var rack_candidates := {}
		var visible_touches := {}
		var by_type := {}
		var occupied := {}
		var per_row := {}
		var pair_hits := [0,0,0]
		var shelf_sounds := {}
		for i in sample.size():
			var entry: Dictionary = sample[i]
			var spot: Vector3 = positions[i]
			var bay: int = entry.bay_id
			var sku: int = entry.sku
			_check(sku in range(72) and not inventory.has(sku),"SKU appears exactly once")
			inventory[sku] = true
			_check(entry.name == Mart.CATALOG[sku].name and entry.shape_key == Mart.CATALOG[sku].shape,"SKU identity")
			_check(entry.zone_key == Stock.ZONES[floori(sku/24.)],"merchandising by department")
			_check(sample[i-i%4].shape_key == entry.shape_key, "sibling brands stay together")
			_check(sample[i^1].sku == Stock.partner(sku),"twin pair adjacent")
			_check(entry.id == "slot_%02d" % i and i == bay*12+entry.row_idx*4+entry.column_idx, "unique address")
			_check(entry.zone_key == Stock.ZONES[floori(bay/2.)], "zone for %s" % entry.id)
			_check(entry.height_tier == Stock.TIERS[entry.row_idx], "tier for %s" % entry.id)
			_check(not entry.has("pattern_id") and not target.has("pattern_id"), "order has no plate clue")
			var signature := Vector2i(bay,entry.echo_id)
			shelf_sounds[signature] = shelf_sounds.get(signature,0)+1
			_check(spot == Stock.slot(bay,entry.row_idx,entry.column_idx) and not occupied.has(spot), "unique shelf slot")
			occupied[spot] = true
			var kind: String = entry.trap_kind
			by_type[kind] = by_type.get(kind,0)+1
			var mismatch := []
			var included := listed.has(entry.recipe)
			var run: int = entry.print_run
			_check((sku>>2)==(run>>2) and not runs.has(run),"each brand has all four ingredient / lot combinations")
			runs[run] = true
			if not runs_by_sku.has(sku):
				runs_by_sku[sku] = {}
			runs_by_sku[sku][run] = true
			var addition: String = Stock.Wrap.EXTRAS[sku>>2][(run>>1)&1]
			var lot: int = Stock.Wrap.LOTS[sku>>2][run&1]
			_check(entry.recipe=="%s/%s/%02d"%[Stock.CATALOG[sku].brand,addition,lot], "logo + side ingredient + rear lot")
			_check(included==(entry.recipe in target.recipes),"order agrees with cards")
			if not included:
				mismatch.append("recipe")
			else:
				_check(listed[entry.recipe] == bay,"card belongs to this rack")
				var row := floori(i/4.)
				_check(not per_row.has(row),"one visual candidate per row")
				per_row[row] = true
			for key in FEEL+SOUND:
				if entry[key] != target[key]:
					mismatch.append(key)
			var feel: String = entry.temp_key+entry.texture_key+entry.weight_key
			visible_touches[feel] = visible_touches.get(feel,0)+1
			var matches := [included, entry.temp_key==target.temp_key and entry.texture_key==target.texture_key and entry.weight_key==target.weight_key, entry.echo_id==target.echo_id]
			_check(entry.echo_id in range(6) and sample[i^1].echo_id==entry.echo_id,"audible twins")
			for role in 3:
				if matches[role]:
					singles[role] += 1
				if matches[(role+1)%3] and matches[(role+2)%3]:
					pair_hits[role] += 1
			if included and matches[1]:
				_check(not rack_candidates.has(bay),"Head + Arms leave a choice of products")
				rack_candidates[bay] = true
			if included:
				var neighbor: Dictionary = sample[i^1]
				var difference: int = run ^ neighbor.print_run
				_check(difference in [1,2],"the twin differs only on the side or on the back")
				if entry.is_target:
					near_misses[difference] = true
				for key in FEEL:
					_check(neighbor[key]==entry[key],"no sensory shortcut across recipe pair")
				_check(neighbor.recipe not in listed, "at most one flavor of a twin pair on list")
			_check(entry.is_target == (kind == "target"), "seed %d target flag" % n)
			# Test the till with just the three private observations.
			var anonymous := {}
			for k in LOOK+FEEL+SOUND:
				anonymous[k] = entry[k]
			var result := Relay.discrepancy(target,anonymous)
			_check((result == -1) == entry.is_target, "seed %d robot decision" % n)
			if kind in ["trap_tactile","trap_appearance","trap_sound"]:
				_check(result == ["trap_appearance","trap_tactile","trap_sound"].find(kind), "role-specific retry")
			if kind == "trap_tactile":
				_check(mismatch.size()==1 and mismatch[0] in FEEL,"one tactile difference")
			if kind == "trap_appearance":
				_check(mismatch.size()==1 and mismatch[0] in LOOK,"one visual difference")
				if entry.shape_key == target.shape_key:
					_check(Stock.partner(entry.sku) == target.sku and (entry.column_idx^1)==target.column_idx,"closest recipe differs only on one detail")
					twin = true
			if kind == "trap_sound":
				_check(mismatch.size()==1 and mismatch.front() in SOUND,"one leg clue differs")
			if failed:
				return
		_check(twin and inventory.size()==72,"same-brand visual near miss and full stock")
		_check(per_row.size()==18 and singles==[18,9,12],"solo clues narrow down to 18 / 9 / 12")
		_check(visible_touches.size()==8,"eight feels")
		for count in visible_touches.values():
			_check(count==9,"exact tactile frequency")
		_check(rack_candidates.size()==3,"three plausible racks")
		for entry in sample:
			if not rack_candidates.has(entry.bay_id) or entry.recipe not in listed:
				continue
			var changes := 0
			for key in FEEL:
				if entry[key] != target[key]:
					changes += 1
			_check(changes<=1,"each plausible rack also has two single-touch decoys")
		_check(shelf_sounds.size()==36,"all six sounds present on every shelf")
		for amount in shelf_sounds.values():
			_check(amount==2,"each sound twice per shelf")
		_check(pair_hits == [3,3,3],"any two clues leave three candidates")
		var counts := {"target":1,"trap_tactile":2,"trap_appearance":2,"trap_sound":2,"extra":65}
		_check(by_type==counts,"seed %d trap counts" % n)
		if not signatures.has(target.name):
			signatures[target.name] = {}
		signatures[target.name][target.zone_key+target.temp_key+target.weight_key+target.texture_key] = true
		sound_codes[Vector2i(target.bay_id,target.echo_id)] = true
		target_slots[target.id] = true
	_check(signatures.size()==72 and target_recipes.size()==72 and listed_indices.size()==3 and near_misses.size()==2,"both types of twins, all orders and shuffled clue positions")
	for options in runs_by_sku.values():
		_check(options.size()==4,"front flavor cannot predict a fixed side or lot")
	for key in signatures:
		_check(signatures[key].size()>=2, "recipes cannot predict feel for %s" % key)
	_check(sound_codes.size()==36 and target_slots.size()==72,"all sounds can be ordered on any shelf")


func _check_stance(mart: Mart, query: PhysicsShapeQueryParameters3D, pos: Vector3, bay: int) -> void:
	_check(mart.plate_at(pos)==bay, "stand on intended plate")
	query.transform = Transform3D(Basis.IDENTITY,pos + Vector3.UP*1.06)
	var hits := mart.get_world_3d().direct_space_state.intersect_shape(query)
	_check(hits.is_empty(),"rig blocked at %s on plate %d" % [pos,bay])


func _test_dialogue() -> void:
	var dialogue := preload("res://scripts/StoryDialogue.gd").new()
	add_child(dialogue)
	var lines := {}
	for stage in 4:
		dialogue.begin(stage,32)
		_check(dialogue._active and dialogue._box.visible and SoundFX._dialogue, "intro and music")
		dialogue.obstructed(true)
		dialogue._process(8.)
		_check(not dialogue._active and dialogue._index == 0 and not SoundFX._dialogue, "suspend during chat")
		dialogue.obstructed(false)
		for i in 3:
			var line: String = dialogue._line.text
			_check(dialogue._index == i and not lines.has(line), "distinct story chapters")
			_check(dialogue._icon.texture != null and not line.is_empty(), "portrait and text")
			lines[line] = true
			dialogue._process(6.)
		_check(not dialogue._active and not SoundFX._dialogue, "auto advance and release music")
		for key in dialogue.BANTER:
			dialogue.cue(key)
			_check(dialogue._subtitle.visible and not dialogue._box.visible, "in-play subtitle")
			dialogue.advance()
			dialogue.cue(key)
			_check(not dialogue._active, "once per event")
		for result in [[true,false],[false,true],[false,false]]:
			dialogue.finish(stage,result[0],result[1])
			_check(dialogue._active and dialogue._ending, "result lines")
			for i in 3:
				dialogue.advance()
			_check(not dialogue._active, "skippable result")
	for mode in [1,2,0]:
		GameProfile.set_option("dialogue", mode)
		dialogue.begin(0,17)
		_check(dialogue._subtitle.visible == (mode == 1) and dialogue._box.visible == (mode == 0), "dialogue option")
	dialogue.clear()
	dialogue.queue_free()
	if not failed:
		print("PASS dialogue chapters, timing, priority, outcomes and options")


func _test_scene(mart: Mart) -> void:
	var recipes := {}
	for i in 36:
		var path := Stock.print_path(i*2,"clue")
		var texture := VisualAssets.get_texture(path)
		var digest := FileAccess.get_sha256(path)
		_check(texture != null and texture.get_size()==Vector2(424,160),"recipe card "+path)
		_check(not digest.is_empty() and not recipes.has(digest),"distinct recipes")
		recipes[digest] = true
	for npc in mart.staff_npcs:
		_check(npc._parts.size() == 9, "Blender joints for %s" % npc.npc_name)
		var state: PackedFloat32Array = npc.patrol_snapshot()
		npc.position.x += 2.0
		npc.apply_patrol_snapshot(state)
		_check(npc.position.x == state[0], "restore patrol")
	_check(mart.shop_items.size()==72,"live stock count")
	_check(mart.plate_at(Vector3.ZERO)==-1,"outside plates")
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 2.12
	capsule.radius = .45
	query.shape = capsule
	query.collision_mask = 1
	for bay in Stock.NUM_BAYS:
		_check(mart.has_node("Plate_%02d" % bay),"physical plate")
		var size := Stock.plate_size(bay)
		for u in [-.499,.499]:
			for v in [-.499,.499]:
				var corner := Vector3(size.x*u,0,size.y*v)
				if bay>=2:
					corner = Vector3(corner.z,0,corner.x)
				_check_stance(mart,query,mart.plate_center(bay)+corner,bay)
	var forms := {}
	var designs := {}
	for item in mart.shop_items:
		var label_file := "res://assets/labels/sku_%02d.png"%item.sku
		var digest := FileAccess.get_sha256(label_file)
		_check(not digest.is_empty() and not designs.has(digest), "missing or duplicate art "+label_file)
		designs[digest] = true
		var found := {}
		for part: MeshInstance3D in item._mesh_root.find_children("*","MeshInstance3D",true,false):
			forms[part.mesh.get_instance_id()] = true
			for idx in part.mesh.get_surface_count():
				var key := part.mesh.surface_get_material(idx).resource_name
				var mat: ShaderMaterial = part.get_surface_override_material(idx)
				found[key] = mat != null
				if key in ["SIDE_PRINT","BACK_PRINT"]:
					var face := "side" if key=="SIDE_PRINT" else "back"
					var texture := VisualAssets.get_texture(Stock.print_path(item.print_run,face))
					_check(texture!=null and mat.get_shader_parameter("artwork")==texture,"real surface "+face)
				if key == "PRINT":
					_check(mat.get_shader_parameter("artwork") == VisualAssets.get_texture(label_file),"correct UV label")
					_check(not mat.shader.code.contains("uniform sampler2D seal") and not mat.shader.code.contains("uniform sampler2D band"),"unobstructed artwork")
		_check(found.get("PRINT",false) and found.get("BODY",false) and found.get("TRIM",false),"authored packaging surfaces")
		_check(found.get("SIDE_PRINT",false) and found.get("BACK_PRINT",false),"both new print faces")
		var front := Vector3.BACK if item.zone_key == "fridge" else Vector3.LEFT
		var stand := mart.stand_for(item)
		_check_stance(mart,query,stand,item.bay_id)
		_check(item.is_accessible_from(stand),"front reach")
		var spec: Dictionary = item.get_spec_dict()
		_check(spec.echo_id == item.echo_id and spec.echo_id in range(6),"item-only sound")
		_check(spec.is_target == (Relay.discrepancy(mart.target_spec,spec)==-1),"live till result")
		for bay in Stock.NUM_BAYS:
			_check(item.is_accessible_from(mart.plate_center(bay)) == (bay == item.bay_id),"no cross-plate reach")
		_check(not item.is_accessible_from(item.global_position - front), "through shelf")
		_check(item.get_child_count()==3 and item._beacon.get_parent()==item,"only package, anonymous cloud and focus ring")
		_check(not spec.has("seal_key") and not spec.has("band_key") and not spec.has("size_key"), "no secondary visual code")
		_check(item._mesh_root.scale==item.PACK_SCALE and spec.recipe==Stock.recipe(item.print_run),"normal scale and correct print run")
		for root in [item._mesh_root, item._cloud]:
			var layers := 4 if root == item._cloud else 16
			var parts: Array = root.find_children("*", "GeometryInstance3D", true, false)
			_check(not parts.is_empty(), "appearance geometry")
			for part in parts:
				_check(part.layers == layers, "exclusive product layer %s" % part.name)
				_check(part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no silhouette")
		item.set_highlighted(true)
		item._process(.1)
		_check(item.get_child_count() == 3 and item._beacon.visible,"focus adds no temperature effects")
		item.pick_up()
		_check(not item.is_accessible_from(stand) and not item.visible,"no duplicate after pickup")
		item.place_at(mart.belt_drop_pos,"mid",true)
		_check(not item.is_accessible_from(stand) and item.on_belt and not item._beacon.visible,"belt state")
		item.place_at(item.home_pos,item.home_tier)
		_check(item.is_accessible_from(stand) and item.get_spec_dict()==spec,"return to shelf")
	_check(forms.size() == 18 and designs.size() == 72, "18 shared meshes and 72 independent prints")
	var staff = mart.staff_npcs[1]
	staff.global_position = Vector3(-1.75, 0.0, -4.1)
	staff.rotation_degrees.y = -90
	var hidden: Dictionary = staff.evaluate_player(Vector3(1.75, 0.0, -4.1), 1.0, true, 0.01)
	var seen: Dictionary = staff.evaluate_player(Vector3(-1.11, 0.0, -4.1), 1.0, true, 0.01)
	_check(not hidden.looking_at_player and hidden.suspicion_rate == 0.0, "shelf hides player")
	_check(seen.looking_at_player and seen.suspicion_rate > 0.0, "nearby player visible")
	_check(mart.exit_barrier.collision_layer == 1, "door blocks unpaid escape")
	mart.set_exit_doors_open(true)
	_check(mart.exit_barrier.collision_layer == 0, "paid escape")
	mart.set_exit_doors_open(false)
	_check(mart.exit_barrier.collision_layer == 1, "door relocks")
