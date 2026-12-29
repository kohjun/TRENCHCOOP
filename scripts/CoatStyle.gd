extends RefCounted

## The lobby and solo use personal preferences. Co-op shares the host's dyes.
## 0..3: Always unlocked defaults | 4..7: Golden S-Stamp unlocks | 8..9: Achievement exclusives
const NAMES := [
	"햇살 오렌지", "심야 민트", "체리 소다", "포도 크림",
	"프로스트 아틱", "갤럭시 성운", "사쿠라 파스텔", "블랙 느와르",
	"황금 마왕 코트", "달빛 세탁왕",
]
const CLOTH := [
	Color("cc763e"), Color("263c6b"), Color("d34877"), Color("754ec3"),
	Color("5fb6e5"), Color("2e2568"), Color("f29bc0"), Color("2e2a38"),
	Color("e5aa2b"), Color("d8e6fc"),
]
const ACCENT := [
	Color("ffbb60"), Color("4dd8bc"), Color("ffb3ba"), Color("ffd054"),
	Color("eef8ff"), Color("56f0ea"), Color("7becc9"), Color("fff1cf"),
	Color("873596"), Color("4be0d8"),
]
const HEM := [
	Color("91422c"), Color("336394"), Color("a63260"), Color("563a97"),
	Color("3779a8"), Color("c94596"), Color("c45b88"), Color("a82e4a"),
	Color("9e294a"), Color("725fd1"),
]
const BELT := [
	Color("662d36"), Color("192240"), Color("692647"), Color("3d255d"),
	Color("ff8a47"), Color("1a143c"), Color("823859"), Color("171320"),
	Color("4a1834"), Color("2f2b66"),
]
const COST := [0, 0, 0, 0, 1, 2, 2, 3, -1, -1]
const UNLOCK_HINTS := [
	"", "", "", "",
	"황금 도장 1개로 해금",
	"황금 도장 2개로 해금",
	"황금 도장 2개로 해금",
	"황금 도장 3개로 해금",
	"연속 작전 S랭크 달성",
	"달빛 세탁소 S랭크 달성",
]


static func cost(index: int) -> int:
	return COST[index] if index >= 0 and index < COST.size() else 0


static func is_achievement(index: int) -> bool:
	return cost(index) < 0


static func unlock_hint(index: int) -> String:
	return UNLOCK_HINTS[index] if index >= 0 and index < UNLOCK_HINTS.size() else ""


static func is_unlocked(index: int) -> bool:
	if index < 0 or index >= NAMES.size():
		return false
	return index < 4 or GameProfile.skin_unlocked(index)


static func selected() -> int:
	var value: int = GameProfile.setting("style",0)
	return value if value >= 0 and value < NAMES.size() and is_unlocked(value) else 0


static func dress_trio(model: Node3D, index: int) -> void:
	# Only the wearable parts. The carton and the captain's nose also use honey.
	var dyes := {
		"cloth": CLOTH[index], "lapel": ACCENT[index], "hem": HEM[index],
		"belt": BELT[index], "honey": ACCENT[index].darkened(.15)
	}
	var shoes := {"cherry": ACCENT[index], "melon": ACCENT[index].lightened(.15)}
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var part := mesh as MeshInstance3D
		if part.get_parent().name not in ["Coat","Overcoat","Fedora","Wave","Carry","BootL","BootR"]:
			continue
		var colors := shoes if part.get_parent().name in ["BootL","BootR"] else dyes
		for n in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(n) as BaseMaterial3D
			if source == null or not colors.has(source.resource_name):
				continue
			var paint := part.get_surface_override_material(n) as ShaderMaterial
			# New material per surface so changing the boots won't repaint the nose.
			if not paint.has_meta("outfit"):
				paint = paint.duplicate()
				paint.set_meta("outfit",true)
				part.set_surface_override_material(n,paint)
			paint.set_shader_parameter("pigment",source.albedo_color if index == 0 else colors[source.resource_name])
