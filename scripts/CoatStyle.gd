extends RefCounted

## The lobby and solo use personal preferences. Co-op shares the host's dyes.
const NAMES := ["햇살 오렌지", "심야 민트", "체리 소다", "포도 크림"]
const CLOTH := [Color("cc763e"),Color("263c6b"),Color("d34877"),Color("754ec3")]
const ACCENT := [Color("ffbb60"),Color("4dd8bc"),Color("ffb3ba"),Color("ffd054")]
const HEM := [Color("91422c"),Color("336394"),Color("a63260"),Color("563a97")]
const BELT := [Color("662d36"),Color("192240"),Color("692647"),Color("3d255d")]


static func selected() -> int:
	var value: int = GameProfile.setting("style",0)
	return value if value >= 0 and value < NAMES.size() else 0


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
