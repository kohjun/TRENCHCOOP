extends RefCounted

## Per-alien skin & eye color customization for Nuri (Head), Moa (Arms), and Duri (Legs).
## Syncs across Lobby 3D Trio, Multiplayer Waiting Room, 3D Dressing Room, 1st-person views, and Result Polaroid.

const SKIN_NAMES := [
	"민트 모찌", "딸기 모찌", "소다 블루", "레몬 스타",
	"라벤더 성운", "피치 코랄", "라임 젤리", "스노우 크림",
]
const SKIN_COLORS := [
	Color("73edb5"), Color("ff99bd"), Color("82adff"), Color("ffe066"),
	Color("c59bff"), Color("ffa07a"), Color("9ef05a"), Color("eef6ff"),
]

const EYE_NAMES := [
	"에메랄드", "베리 로즈", "코발트 별", "앰버 골드",
	"네온 바이올렛", "루비 코랄", "아이스 시안", "라임 글로우",
]
const EYE_COLORS := [
	Color("2fb8bc"), Color("ec639c"), Color("597efe"), Color("ffb830"),
	Color("b56bff"), Color("ff5c6c"), Color("63f5ff"), Color("7cf26d"),
]

const ROLE_BODIES := ["CaptainBody", "PickerBody", "ScoutBody"]
const FACE_SKIN_MATS := ["skin_nuri", "skin_moa", "skin_duri"]
const FACE_SKIN_FROM := [Color("68e7ac"), Color("ff99be"), Color("74acff")]
const IRIS_MATS := ["iris_nuri", "iris_moa", "iris_duri"]
const IRIS_FROM := [Color("2fb8bc"), Color("ec639c"), Color("597efe")]
const LIMB_SKIN_FROM := [Color("73edb5"), Color("ff99bd"), Color("82adff")]


static func clamp_skin(idx: int) -> int:
	return clampi(idx, 0, SKIN_COLORS.size() - 1)


static func clamp_eye(idx: int) -> int:
	return clampi(idx, 0, EYE_COLORS.size() - 1)


static func solo_skins() -> Array[int]:
	var out: Array[int] = [0, 1, 2]
	var saved: Variant = GameProfile.setting("alien_skins", [0, 1, 2])
	if saved is Array and saved.size() >= 3:
		for i in 3:
			out[i] = clamp_skin(int(saved[i]))
	return out


static func solo_eyes() -> Array[int]:
	var out: Array[int] = [0, 1, 2]
	var saved: Variant = GameProfile.setting("alien_eyes", [0, 1, 2])
	if saved is Array and saved.size() >= 3:
		for i in 3:
			out[i] = clamp_eye(int(saved[i]))
	return out


static func set_solo_alien(role_idx: int, skin_idx: int, eye_idx: int) -> void:
	var r := clampi(role_idx, 0, 2)
	var skins := solo_skins()
	var eyes := solo_eyes()
	skins[r] = clamp_skin(skin_idx)
	eyes[r] = clamp_eye(eye_idx)
	GameProfile.set_option("alien_skins", [skins[0], skins[1], skins[2]])
	GameProfile.set_option("alien_eyes", [eyes[0], eyes[1], eyes[2]])
	# Keep multiplayer personal default synced with the most recently edited alien!
	GameProfile.set_option("my_skin", skins[r])
	GameProfile.set_option("my_eye", eyes[r])


static func my_skin() -> int:
	return clamp_skin(int(GameProfile.setting("my_skin", solo_skins()[0])))


static func my_eye() -> int:
	return clamp_eye(int(GameProfile.setting("my_eye", solo_eyes()[0])))


static func set_my_alien(skin_idx: int, eye_idx: int) -> void:
	GameProfile.set_option("my_skin", clamp_skin(skin_idx))
	GameProfile.set_option("my_eye", clamp_eye(eye_idx))


## Resolves the active [HEAD(0), ARMS(1), LEGS(2)] skin and eye arrays across Solo, 2P Duo, and 3P Trio.
static func active_crew() -> Dictionary:
	var skins := solo_skins()
	var eyes := solo_eyes()
	if NetworkManager.is_solo:
		return {"skins": skins, "eyes": eyes}

	# Start from canonical defaults in multiplayer so unassigned slots look clean
	skins = [0, 1, 2]
	eyes = [0, 1, 2]
	var assigned := [false, false, false]

	if NetworkManager.preparing:
		# STACK_ORDER is [LEGS(2), ARMS(1), HEAD(0)]
		for slot in min(3, NetworkManager.role_plan.size()):
			var pid := int(NetworkManager.role_plan[slot])
			if pid > 0:
				var role_idx: int = NetworkManager.STACK_ORDER[slot]
				var look: Vector2i = NetworkManager.peer_alien(pid, role_idx)
				skins[role_idx] = clamp_skin(look.x)
				eyes[role_idx] = clamp_eye(look.y)
				assigned[role_idx] = true
	else:
		for pid in NetworkManager.peer_roles:
			var r := int(NetworkManager.peer_roles[pid])
			if r in [0, 1, 2]:
				var look2: Vector2i = NetworkManager.peer_alien(int(pid), r)
				skins[r] = clamp_skin(look2.x)
				eyes[r] = clamp_eye(look2.y)
				assigned[r] = true

	# In 2P Duo mode, Upper owns Head+Arms (slot 0 -> mirror glove accent to slot 1 if unassigned)
	if NetworkManager.is_duo() and assigned[0] and not assigned[1]:
		skins[1] = skins[0]
		eyes[1] = eyes[0]

	return {"skins": skins, "eyes": eyes}


static func dress_trio(model: Node3D, skins: Array = [], eyes: Array = []) -> void:
	if model == null:
		return
	var crew := active_crew()
	var s_arr: Array = crew.skins if skins.size() < 3 else skins
	var e_arr: Array = crew.eyes if eyes.size() < 3 else eyes
	for role_idx in 3:
		var body := model.find_child(ROLE_BODIES[role_idx], true, false) as Node3D
		if body != null:
			dress_role_subtree(body, role_idx, clamp_skin(int(s_arr[role_idx])), clamp_eye(int(e_arr[role_idx])))


static func dress_role_subtree(body_root: Node3D, role_idx: int, skin_idx: int, eye_idx: int) -> void:
	if body_root == null:
		return
	var r := clampi(role_idx, 0, 2)
	var s_idx := clamp_skin(skin_idx)
	var e_idx := clamp_eye(eye_idx)
	var face_mat_name: String = FACE_SKIN_MATS[r]
	var iris_mat_name: String = IRIS_MATS[r]
	var custom_skin := (s_idx != r)
	var custom_eye := (e_idx != r)

	for node in body_root.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		for surf_i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(surf_i) as BaseMaterial3D
			if source == null:
				continue
			var mname := source.resource_name
			var mode := 0
			var col_from := Color.WHITE
			var col_to := Color.WHITE
			if mname == face_mat_name:
				mode = 1 if custom_skin else 0
				col_from = FACE_SKIN_FROM[r]
				col_to = SKIN_COLORS[s_idx]
			elif mname == iris_mat_name:
				mode = 2 if custom_eye else 0
				col_from = IRIS_FROM[r]
				col_to = EYE_COLORS[e_idx]
			elif mname == "batch_skin":
				mode = 3 if custom_skin else 0
				col_from = LIMB_SKIN_FROM[r]
				col_to = SKIN_COLORS[s_idx]
			else:
				continue

			var paint := part.get_surface_override_material(surf_i) as ShaderMaterial
			if paint == null:
				continue
			if int(paint.get_meta("alien_dye", -1)) != r:
				paint = paint.duplicate() as ShaderMaterial
				paint.set_meta("alien_dye", r)
				part.set_surface_override_material(surf_i, paint)
			paint.set_shader_parameter("custom_mode", mode)
			if mode != 0:
				paint.set_shader_parameter("custom_from", col_from)
				paint.set_shader_parameter("custom_to", col_to)


static func dress_disguise(disguise_root: Node3D, skins: Array = []) -> void:
	if disguise_root == null:
		return
	var crew := active_crew()
	var s_arr: Array = crew.skins if skins.size() < 3 else skins
	var legs_skin := clamp_skin(int(s_arr[2]))
	for boot_name in ["BootL", "BootR"]:
		var boot := disguise_root.find_child(boot_name, true, false) as Node3D
		if boot == null:
			continue
		for node in boot.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			if part.mesh == null:
				continue
			for surf_i in part.mesh.get_surface_count():
				var source := part.mesh.surface_get_material(surf_i) as BaseMaterial3D
				if source == null or source.resource_name != "batch_skin":
					continue
				var paint := part.get_surface_override_material(surf_i) as ShaderMaterial
				if paint == null:
					continue
				if int(paint.get_meta("alien_dye", -1)) != 2:
					paint = paint.duplicate() as ShaderMaterial
					paint.set_meta("alien_dye", 2)
					part.set_surface_override_material(surf_i, paint)
				paint.set_shader_parameter("custom_mode", 3 if legs_skin != 2 else 0)
				if legs_skin != 2:
					paint.set_shader_parameter("custom_from", LIMB_SKIN_FROM[2])
					paint.set_shader_parameter("custom_to", SKIN_COLORS[legs_skin])
