extends "res://tests/UIFlow.gd"

## Rendered evidence, kept separate from the input and gameplay regressions.
## Asset counts include hidden alternatives. "copies" expands MultiMeshes by
## their visible_instance_count, while "parts" counts the source nodes.
const MODEL_DIR := "res://assets/models"
const OUTLINE := "res://shaders/stylized_outline.gdshader"
const PORTRAIT := "res://shaders/portrait_ink.gdshader"

var _files := 0
var _shots := 0
var _cameras := 0
var _trim := {}


func _measure(key: String, root: Node, expected_layer := 0) -> void:
	check(is_instance_valid(root), "missing mesh root " + key)
	if not is_instance_valid(root):
		return
	var nodes := root.find_children("*","GeometryInstance3D",true,false)
	if root is GeometryInstance3D:
		nodes.push_front(root)
	var parts := 0
	var surfaces := 0
	var copies := 0
	var vertices := 0
	var batches := 0
	var names := PackedStringArray()
	var paints := {}
	var shaders := {}
	var textures := {}
	var counts := {}
	for node in nodes:
		var mesh: Mesh
		var instances := 1
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh:
			var multi: MultiMesh = node.multimesh
			mesh = multi.mesh
			instances = multi.instance_count if multi.visible_instance_count < 0 else multi.visible_instance_count
			batches += 1
		else:
			continue
		if mesh == null:
			continue
		if expected_layer:
			check(node.layers == expected_layer,"private mesh layer " + key + "/" + node.name)
		parts += 1
		copies += instances
		if node.name.begins_with("Trim") and not key.begins_with("glb/"):
			_trim[node.name] = true
		if names.size() < 16:
			names.append(node.name)
		if not counts.has(mesh):
			var n := 0
			for i in mesh.get_surface_count():
				var data := mesh.surface_get_arrays(i)
				if not data.is_empty() and data[Mesh.ARRAY_VERTEX] != null:
					n += data[Mesh.ARRAY_VERTEX].size()
			counts[mesh] = n
		vertices += counts[mesh] * instances
		surfaces += mesh.get_surface_count()
		for i in mesh.get_surface_count():
			var paint: Material = node.material_override
			if node is MeshInstance3D:
				paint = node.get_active_material(i)
			elif not paint:
				paint = mesh.surface_get_material(i)
			if not paint or paints.has(paint):
				continue
			paints[paint] = true
			if paint is BaseMaterial3D:
				for texture in [paint.albedo_texture,paint.normal_texture,paint.roughness_texture]:
					if texture:
						textures[texture] = true
			elif paint is ShaderMaterial:
				check(paint.shader != null and not paint.shader.code.is_empty(), "shader " + key)
				shaders[paint.shader] = true
				if paint.shader == VisualAssets.get_shader("res://shaders/alien_finish.gdshader"):
					for slot in ["color_map","material_map","bump"]:
						var map = paint.get_shader_parameter(slot)
						if map:
							textures[map] = true
	print("MESH ",key," parts=",parts," copies=",copies," multimesh=",batches,
		" surfaces=",surfaces," vertices=",vertices," materials=",paints.size(),
		" shaders=",shaders.size()," maps=",textures.size()," sample=",",".join(names))
	check(parts > 0 and surfaces > 0 and vertices > 0 and not paints.is_empty(),"geometry and material " + key)


func _library() -> void:
	for file in DirAccess.get_files_at(MODEL_DIR):
		if file.get_extension().to_lower() != "glb":
			continue
		# The cloud intentionally has no baked paint. Its live shader is assigned by this factory.
		var model := preload("res://scripts/MysteryCloud.gd").make_held(true) if file == "mystery_cloud.glb" else VisualAssets.instantiate_glb(MODEL_DIR.path_join(file))
		_measure("glb/" + file,model)
		if not model:
			return
		model.free()
		_files += 1
	check(_files >= 45,"complete model library")


func _camera(key: String, viewport: Viewport, kind: String) -> void:
	var camera := viewport.get_camera_3d()
	check(camera != null and camera.is_current(),"current camera " + key)
	if not camera:
		return
	var env := camera.environment if camera.environment else camera.get_world_3d().environment
	check(env != null,"environment " + key)
	if not env:
		return
	var lens: ShaderMaterial = camera.get_meta("lens") if camera.has_meta("lens") else null
	var lens_layer := 0
	if lens:
		for child in camera.get_children():
			if child is MeshInstance3D and child.mesh is QuadMesh and child.material_override == lens and child.is_visible_in_tree():
				lens_layer = child.layers & camera.cull_mask
		var expected := PORTRAIT if kind == "lobby" else OUTLINE
		check(lens_layer > 0 and lens.shader == VisualAssets.get_shader(expected),"active ink " + key)
	print("CAMERA ",key," mask=",camera.cull_mask," lens_layer=",lens_layer,
		" filmic=",env.tonemap_mode == Environment.TONE_MAPPER_FILMIC," ssao=",env.ssao_enabled,
		" glow=",env.glow_enabled," adjustment=",env.adjustment_enabled,
		" saturation=",env.adjustment_saturation," contrast=",env.adjustment_contrast)
	if kind == "legs":
		check(camera == rig.cam_legs and camera.cull_mask == rig.BOOT_LAYER,"boots only")
		check(camera.environment != null and not lens and not env.glow_enabled and env.background_color.get_luminance() < .1,"closed hem")
	elif kind in ["head","arms"]:
		var head := kind == "head"
		check(camera == (rig.cam_head if head else rig.cam_arms),"seat " + key)
		check(camera.cull_mask == (25 if head else 5) and lens_layer == (8 if head else 4),"private lens " + key)
		# The head retains the shader default, so its material has no override.
		var tactile = lens.get_shader_parameter("tactile_view")
		if tactile == null:
			check(lens.shader.code.contains("uniform bool tactile_view = false;"),"default view")
			tactile = false
		check(tactile != head, "tactile shader " + key)
		if not head:
			check(not main.hud._peep.visible and lens.get_shader_parameter("coat_lining") is Texture2D, "closed lining " + key)
		check(env == main.grade.environment and env.tonemap_mode == Environment.TONE_MAPPER_FILMIC and env.adjustment_enabled and env.ssao_enabled and env.glow_enabled,"world stack " + key)
		print("LIGHT ",key," sun=",main.grade.sun.light_color," key=",main.grade.sun.light_energy,
			" ambient=",env.ambient_light_color," glow=",env.glow_intensity," accent_count=",main.grade._accents.size(),
			" tint=",lens.get_shader_parameter("shadow_grade")," haze=",lens.get_shader_parameter("haze_amount"))
		check(main.grade.sun.is_visible_in_tree() and main.grade.sun.light_energy > 0 and main.grade._accents.size() == 2,"lighting " + key)
		for lamp in main.grade._accents:
			check(lamp.is_visible_in_tree() and lamp.light_energy > 0,"accent " + key)
	else:
		check(camera.environment != null and camera.get_meta("presentation","") == kind and env.adjustment_enabled,"viewport grade " + key)
		if kind in ["lobby","walk"]:
			check(lens_layer == 1 and (kind != "walk" or env.glow_enabled),"viewport ink " + key)
		if kind == "inspect":
			check(camera.cull_mask == 16 and env.adjustment_saturation == 1. and env.adjustment_contrast == 1. and env.adjustment_brightness == 1. and not lens,"neutral packaging")
	_cameras += 1


func _capture(key: String) -> void:
	await wait()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	check(not image.is_empty() and image.save_png(folder.path_join(key + ".png")) == OK,"capture " + key)
	_shots += 1
	print("SHOT ",folder.path_join(key + ".png")," ",image.get_size())


func _venue(key: String, root: Node) -> void:
	_measure("scene/" + key,root)
	var detail: String = preload("res://scripts/LocationDetails.gd").NAMES[key]
	_measure("set/" + detail,root.find_child(detail,true,false),1 if root is SubViewport else 16)


func _staging() -> void:
	var actor = lobby._trio
	_camera("title",actor._viewport,"lobby")
	_venue("lobby",actor._viewport)
	await _capture("01_title")
	actor.set_uncovered(true)
	await wait(.6)
	check(not actor._parts.Overcoat.visible,"open coat")
	await _capture("02_tower")
	actor.set_uncovered(false)
	for i in main.CoatStyle.NAMES.size():
		actor.set_style(i)
		_measure("style/" + str(i),actor._parts.Overcoat)
	actor.set_style(main.CoatStyle.selected())
	# Stage the replicated roster without opening sockets. The live preparation
	# scene is still responsible for reparenting, climbing and buckling.
	NetworkManager.peer_names = {1:"Comet",2:"Luna",3:"Nova"}
	NetworkManager.preparing = true
	lobby.show_preparation()
	await wait(.35)
	var prep = lobby._prep
	_camera("fitting",prep._room,"prep")
	_venue("prep",prep._room)
	for i in 3:
		_measure("alien/" + prep.FACES[i],prep._people[i])
		check(prep._eyes[i].is_visible_in_tree() and prep._faces[i].is_visible_in_tree(),"exposed face")
	await _capture("03_fitting")
	NetworkManager.role_plan = [2,3,1]
	for id in NetworkManager.role_plan:
		NetworkManager.role_votes.append(id)
		if NetworkManager.role_votes.size() == 3:
			NetworkManager.stack_ids = NetworkManager.role_plan.duplicate()
		prep._refresh()
		await wait(.24 if NetworkManager.stack_ids.is_empty() else 1.5)
	await _capture("04_stack")
	NetworkManager.buckled = true
	prep._refresh()
	await wait(.5)
	check(prep._disguise.is_visible_in_tree(),"human disguise")
	for body in prep._people:
		check(not body.is_visible_in_tree(),"hidden aliens")
	_measure("cast/sealed",prep._disguise)
	await _capture("05_buckled")
	lobby.show_lobby()
	NetworkManager.start_solo(0,true)
	await wait(.7)
	_world("practice",-1)
	_stock(24)
	await _capture("06_rehearsal")
	main.journey.start_walk()
	await wait(1.8)
	var walk = main.journey.walk
	_camera("passage",walk._world,"walk")
	_venue("walk",walk._world)
	_measure("cast/walk",walk._trio)
	await _capture("07_departure")
	walk.finish()
	await wait(.6)


func _world(key: String, stage: int) -> void:
	check(main.playing and main.mart.location == stage and main.grade.stage == stage,"live scene " + key)
	_venue(key,main.mart)
	_camera(key,get_viewport(),"head")
	for node in main.mart.find_children("*","GeometryInstance3D",true,false):
		check(not (node.layers & rig.BOOT_LAYER),"blocked hem " + key + "/" + node.name)


func _stock(expected: int) -> void:
	var items: Array = main.mart.shop_items
	check(items.size() == expected,"stock " + str(expected))
	var packs := 0
	var clouds := 0
	for item in items:
		for part in item._mesh_root.find_children("*","GeometryInstance3D",true,false):
			check(part.layers == 16,"head-only package")
			packs += 1
		for part in item._cloud.find_children("*","GeometryInstance3D",true,false):
			check(part.layers == 4 and part.material_override.shader == VisualAssets.get_shader("res://shaders/mystery.gdshader"),"anonymous cloud")
			clouds += 1
	check(packs >= expected and clouds >= expected,"shelf proxies")
	print("VISIBILITY stock=",items.size()," package_nodes=",packs," cloud_nodes=",clouds," hem_world_nodes=0")
	_measure("stock/cloud",items[0]._cloud,4)


func _mart() -> void:
	main._begin_match_with_seed(84735)
	main.dev_freeze_suspicion = true
	main.hud.story.clear()
	await wait(.7)
	_world("mart",1)
	_stock(72)
	await _capture("08_mart")
	_measure("cast/exterior",rig._disguise,rig.EXTERIOR_LAYER)
	check(not (rig.EXTERIOR_LAYER & (rig.cam_legs.cull_mask | rig.cam_head.cull_mask | rig.cam_arms.cull_mask)),"exterior clipping")
	_measure("cast/left_glove",rig._left_arm_pivot,4)
	_measure("cast/right_glove",rig._right_arm_pivot,4)
	_measure("cast/left_shoe",rig._left_foot,rig.BOOT_LAYER)
	_measure("cast/right_shoe",rig._right_foot,rig.BOOT_LAYER)
	check(main.mart.staff_npcs.size() == 3,"crew")
	for staff in main.mart.staff_npcs:
		_measure("staff/" + staff._variant,staff._visual)
	_measure("cast/robot",main.mart.scan_robot)
	for mascot in ["Penguin","Toast","Soda"]:
		var part = main.mart.find_child(mascot + "*",true,false)
		check(part != null,"missing " + mascot)
		if part:
			_measure("promo/" + mascot,part.get_parent(),16)
	var item = main.mart.shop_items[11]
	rig.global_position = main.mart.stand_for(item)
	rig.rotation.y = 0. if item.bay_id < 2 else -PI*.5
	rig.dev_force_stance = item.row_idx - 1
	rig.head_pitch = -.05
	await wait(.65)
	await _capture("09_head")
	edge(KEY_X,true)
	await _capture("10_inspect")
	var viewer = main.hud.inspection
	check(viewer.visible and viewer.subject == item,"physical pickup")
	_camera("inspect",viewer._view,"inspect")
	_measure("scene/inspect",viewer._view)
	_measure("stock/held",viewer._pack,16)
	edge(KEY_X,false)
	press(KEY_2)
	await _capture("11_arms")
	_camera("mart/arms",get_viewport(),"arms")
	press(KEY_3)
	await _capture("12_legs")
	_camera("mart/legs",get_viewport(),"legs")
	rig.dev_force_stance = 0
	press(KEY_1)
	rig.global_position = Vector3(5.9,.1,4.6)
	rig.rotation.y = -PI*.5
	await wait(.55)
	await _capture("13_counter")
	rig.frame_counter(Vector3(main.mart.belt_drop_pos.x,main.mart.belt_drop_pos.y,main.mart.BELT_SCAN_Z))
	main.mart.begin_review()
	await _capture("14_scanner")
	rig.end_counter_shot()


func _halls() -> void:
	for stage in [2,3]:
		var hall := "depot" if stage == 2 else "orbit"
		main._rpc_begin_match(987 + stage,stage - 1,stage,0.,41 + 2 * stage)
		await wait(.85)
		_world(hall,stage)
		check(main.mart.shop_items.is_empty(),"no supermarket in " + hall)
		_measure("hall/" + hall,main.mart.hall)
		await _capture("15_" + hall)
		rig.position = main.mission.target() + .1 * Vector3.UP
		rig.rotation.y = -main.mission.side * PI * .5 if stage == 3 else 0.
		await wait(.4)
		await _capture("16_" + hall + "_station")
		press(KEY_2)
		await _capture("17_" + hall + "_arms")
		_camera(hall + "/arms",get_viewport(),"arms")
		press(KEY_3)
		await _capture("18_" + hall + "_legs")
		_camera(hall + "/legs",get_viewport(),"legs")
		press(KEY_1)
		await wait(.3)


func run() -> void:
	check(GameProfile.save_path.ends_with("-qa.cfg"),"use --profile-test")
	GameProfile.temporary = true
	folder = "res://.tmp/screenshots"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) == OK,"screenshots directory")
	await wait(.6)
	print("DEVICE ",RenderingServer.get_video_adapter_name()," driver=",RenderingServer.get_current_rendering_driver_name())
	_library()
	await _staging()
	await _mart()
	await _halls()
	print("ATTACHED ",_trim.keys())
	check(_trim.size() == 13,"all cast attachments in live scenes")
	check(_cameras == 14 and _shots == 22,"all camera checks and captures completed")
	if not done:
		print("PASS VisualAudit GLBs=",_files," cameras=",_cameras," captures=",_shots)
		finish()
