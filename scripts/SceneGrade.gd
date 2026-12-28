extends RefCounted

## The HUD and printed packaging never pass through a level tint. Each
## viewport owns its own environment. Boots keep their black, isolated world.
const STUDIO := -1
const DEPOT := 2
const PORT := 3
const ENCORE := 4
const KEY := {
	STUDIO: [Color("ffe4c8"),1.58,Color("f3ddff"),.47,Color("ffe4d5")],
	1: [Color("fff2d6"),1.7,Color("dbd6fa"),.44,Color("dbedff")],
	DEPOT: [Color("c4eaff"),1.62,Color("c2d1ff"),.50,Color("adddff")],
	PORT: [Color("ffdfcf"),1.32,Color("c7baff"),.41,Color("8176d1")],
	ENCORE: [Color("ffe4f1"),1.48,Color("cab6f7"),.48,Color("6c5aa6")]
}
const TINT := {
	STUDIO: [Color("efdfed"),Color(1.05,1.,.95),Color("32162b")],
	1: [Color(.93,.95,1.06),Color(1.04,1.01,.95),Color(.16,.09,.21)],
	DEPOT: [Color(.84,.94,1.08),Color(.99,1.03,1.06),Color("152049")],
	PORT: [Color(.94,.85,1.13),Color(1.05,.99,1.04),Color("180e36")],
	ENCORE: [Color(.91,.87,1.08),Color(1.06,.99,1.03),Color("26133a")]
}

var environment: Environment
var sun: DirectionalLight3D
var stage := 1
var _accents: Array[OmniLight3D] = []


static func portrait(camera: Camera3D, kind: String) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("211941") if kind == "walk" else Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	# Preserve the front, side and LOT ink exactly under the inspection camera.
	env.adjustment_saturation = 1. if kind=="inspect" else 1.035
	env.adjustment_contrast = 1. if kind=="inspect" else 1.025
	if kind == "walk":
		env.glow_enabled = true
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.glow_intensity = .33
		env.glow_hdr_threshold = 1.15
	camera.environment = env
	camera.set_meta("presentation",kind)


func setup(owner: Node, env: Environment, key_light: DirectionalLight3D) -> void:
	environment = env
	sun = key_light
	# Reposition a fixed pair of unshadowed practical lights on scene changes.
	for i in 2:
		var lamp := OmniLight3D.new()
		lamp.name = "SetAccent%d" % i
		lamp.shadow_enabled = false
		lamp.light_specular = .2
		lamp.light_cull_mask = 1
		lamp.visible = false
		owner.add_child(lamp)
		_accents.append(lamp)


func _light(index: int, at: Vector3, color: Color, energy: float, radius: float) -> void:
	var lamp := _accents[index]
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = radius
	lamp.visible = true


func apply(place: int, rig) -> void:
	stage = place if KEY.has(place) else 1
	var lighting: Array = KEY[stage]
	sun.light_color = lighting[0]
	sun.light_energy = lighting[1]
	environment.ambient_light_color = lighting[2]
	environment.ambient_light_energy = lighting[3]
	environment.fog_light_color = lighting[4]
	environment.fog_density = .0033 if stage == DEPOT else (.0004 if stage == PORT else (.0012 if stage == ENCORE else .0016))
	environment.glow_intensity = .64 if stage == ENCORE else (.62 if stage == PORT else .55)
	environment.glow_hdr_threshold = 1.15 if stage == DEPOT else 1.05
	environment.adjustment_saturation = 1.03 if stage == DEPOT else (1.07 if stage == ENCORE else 1.06)
	environment.adjustment_contrast = 1.025 if stage == PORT else 1.
	for camera: Camera3D in [rig.cam_head,rig.cam_arms]:
		var lens := camera.get_meta("lens") as ShaderMaterial
		lens.set_shader_parameter("tactile_view",camera == rig.cam_arms)
		var tint: Array = TINT[stage]
		lens.set_shader_parameter("shadow_grade",tint[0])
		lens.set_shader_parameter("light_grade",tint[1])
		lens.set_shader_parameter("outline_color",tint[2])
		lens.set_shader_parameter("outline_opacity",0.98 if GameProfile.outline_enabled else 0.0)
		lens.set_shader_parameter("vignette_strength",.26 if stage == PORT else (.22 if stage == ENCORE else .20))
		lens.set_shader_parameter("haze_color",lighting[4])
		lens.set_shader_parameter("haze_amount",.105 if stage == DEPOT else (.052 if stage == PORT else (.036 if stage == ENCORE else .0)))
	for lamp in _accents:
		lamp.hide()
	match stage:
		STUDIO:
			_light(0,Vector3(-4.8,3.55,-2.),Color("ffd18c"),.56,5.5)
			_light(1,Vector3(6.,3.6,4.2),Color("ffe2b0"),.55,4.6)
		DEPOT:
			_light(0,Vector3(-8.,2.8,-8.6),Color("ffbd74"),1.7,5.2)
			_light(1,Vector3(7.,3.,8.7),Color("80deff"),2.,5.4)
		PORT:
			_light(0,Vector3(-1.,3.2,-11.7),Color("73eaff"),2.4,7.)
			_light(1,Vector3(1.,2.5,8.2),Color("fd78df"),1.8,6.)
		ENCORE:
			_light(0,Vector3(0.,3.6,-6.2),Color("7affec"),1.85,6.8)
			_light(1,Vector3(0.,2.9,1.8),Color("ffd67a"),1.5,6.2)
		_:
			_light(0,Vector3(7.35,3.7,5.35),Color("ffdda0"),.8,5.)
			_light(1,Vector3(-4.5,3.8,8.),Color("bcfaff"),.4,4.2)
