extends RefCounted

## The shelf clones share a resting material. Only the parcel in the gloves
## has a writable material, driven by motion rather than any package data.
const RESPONSE := &"touch_material"


static func make_held(shelf := false) -> Node3D:
	var cloud := VisualAssets.instantiate_glb("res://assets/models/mystery_cloud.glb")
	if cloud == null:
		cloud = Node3D.new()
		var ball := MeshInstance3D.new()
		ball.mesh = VisualAssets.MeshKitScript.sphere(.19, 24)
		cloud.add_child(ball)
	cloud.name = "MysteryCloud"
	var mist := ShaderMaterial.new()
	mist.shader = VisualAssets.get_shader("res://shaders/mystery.gdshader")
	if shelf:
		# Draw these after the closed-coat lens, behind the inner pocket.
		mist.render_priority = -90
	else:
		cloud.set_meta(RESPONSE,mist)
	for part in cloud.find_children("*","MeshInstance3D",true,false):
		part.layers = 4
		part.material_override = mist
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not shelf:
			part.extra_cull_margin = .11
	return cloud


static func respond(cloud: Node3D, touch) -> void:
	if not is_instance_valid(cloud) or not cloud.has_meta(RESPONSE):
		return
	var mist: ShaderMaterial = cloud.get_meta(RESPONSE)
	mist.set_shader_parameter(&"pressure", Vector4(touch.squash,touch.sway.x,touch.sway.y,touch.flutter))
	mist.set_shader_parameter(&"contact", Vector4(touch.sweep,touch.slide,touch.friction,touch.trail))
