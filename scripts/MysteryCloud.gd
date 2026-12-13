extends RefCounted

## Tactile-only proxy. Its construction deliberately takes no item or appearance data.
static func make_held(shelf: bool = false) -> Node3D:
	var cloud := VisualAssets.instantiate_glb("res://assets/models/mystery_cloud.glb")
	if cloud == null:
		cloud = Node3D.new()
		var ball := MeshInstance3D.new()
		ball.mesh = VisualAssets.MeshKitScript.sphere(.19, 24)
		cloud.add_child(ball)
	cloud.name = "MysteryCloud"
	var mist := ShaderMaterial.new()
	mist.shader = VisualAssets.get_shader("res://shaders/mystery.gdshader")
	if not shelf:
		for pos in [Vector3(-.19,.115,-.036),Vector3(.15,.156,.01),Vector3(.212,-.044,.028)]:
			var mote := MeshInstance3D.new()
			mote.mesh = VisualAssets.MeshKitScript.sphere(.018, 12)
			mote.position = pos
			cloud.add_child(mote)
	for part in cloud.find_children("*","MeshInstance3D",true,false):
		part.layers = 4
		part.material_override = mist
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return cloud
