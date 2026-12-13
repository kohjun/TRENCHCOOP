extends Node

## Stylised comic VFX toolkit (GPUParticles3D billboards + tweened meshes, zero external sprites).
## Sprites are generated procedurally by MeshKit.sprite_tex(): star, spark, flake, puff, ring, drop...
##
## Layers: 1 = world (HEAD + TORSO), 2 = LEGS sonar void, 4 = TORSO-only tactile sense.

const MeshKit = preload("res://scripts/MeshKit.gd")

var _fade_ramp: GradientTexture1D
var _pop_ramp: GradientTexture1D
var _confetti_ramp: GradientTexture1D
var _shrink_curve: CurveTexture
var _grow_curve: CurveTexture
var _mat_cache: Dictionary = {}


func _ready() -> void:
	_fade_ramp = _ramp([0.0, 0.18, 0.75, 1.0], [Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	_pop_ramp = _ramp([0.0, 0.7, 1.0], [Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	_confetti_ramp = _ramp(
		[0.0, 0.2, 0.4, 0.6, 0.8, 1.0],
		[Color(1.0, 0.82, 0.24), Color(0.26, 0.86, 0.62), Color(0.36, 0.72, 1.0), Color(0.98, 0.44, 0.40), Color(0.74, 0.56, 0.98), Color(1.0, 0.96, 0.86)]
	)
	_shrink_curve = _curve([Vector2(0.0, 0.2), Vector2(0.15, 1.0), Vector2(0.6, 0.9), Vector2(1.0, 0.0)])
	_grow_curve = _curve([Vector2(0.0, 0.3), Vector2(1.0, 1.0)])


func _ramp(offsets: Array, colors: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


func _sprite_quad(sprite: String, size: float, additive: bool = false) -> QuadMesh:
	var key: String = "%s|%s" % [sprite, additive]
	var m: StandardMaterial3D
	if _mat_cache.has(key):
		m = _mat_cache[key]
	else:
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = MeshKit.sprite_tex(sprite)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		# Keep sweat drops and bursts from covering the view at point-blank range.
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = .38
		m.distance_fade_max_distance = .75
		m.disable_receive_shadows = true
		if additive:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat_cache[key] = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	return q


func _emitter(parent: Node, world_pos: Vector3, layer: int, local: bool = false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.layers = layer
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	if local:
		p.position = world_pos
	else:
		p.global_position = world_pos
	return p


func _autofree(node: Node, after: float) -> void:
	# A round restart can remove the whole mart before an effect expires.
	# A bound method disconnects automatically when its receiver is freed.
	get_tree().create_timer(after, false).timeout.connect(node.queue_free)


func _process_mat(spread: float, v_min: float, v_max: float, grav: Vector3, scale_min: float, scale_max: float, col: Color) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = spread
	pm.initial_velocity_min = v_min
	pm.initial_velocity_max = v_max
	pm.gravity = grav
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.color = col
	pm.color_ramp = _fade_ramp
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	return pm


# ---------------------------------------------------------------- ambient

func spawn_ambient_sun_dust(parent: Node3D) -> void:
	var p: GPUParticles3D = _emitter(parent, Vector3(0.0, 2.3, 1.0), 1, true)
	p.amount = 260
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.visibility_aabb = AABB(Vector3(-12, -3, -14), Vector3(24, 6, 28))
	var pm: ParticleProcessMaterial = _process_mat(180.0, 0.03, 0.14, Vector3(0.0, -0.01, 0.0), 0.4, 1.3, Color(1.0, 0.95, 0.74, 0.55))
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10.0, 2.2, 11.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.turbulence_noise_scale = 2.6
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.08
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("soft", 0.045, true)


func spawn_cooler_mist(parent: Node3D, pos: Vector3, width: float) -> void:
	var p: GPUParticles3D = _emitter(parent, pos, 1, true)
	p.amount = 46
	p.lifetime = 3.4
	p.preprocess = 3.4
	p.visibility_aabb = AABB(Vector3(-width, -1.5, -1.5), Vector3(width * 2.0, 3.5, 4.0))
	var pm: ParticleProcessMaterial = _process_mat(25.0, 0.10, 0.26, Vector3(0.0, -0.10, 0.0), 0.7, 1.6, Color(0.86, 0.96, 1.0, 0.20))
	pm.direction = Vector3(0.0, -0.3, 1.0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.5, 0.35, 0.05)
	pm.scale_curve = _grow_curve
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("puff", 0.75)


# ---------------------------------------------------------------- TORSO tactile sense (layer 4)

func attach_item_tactile_vfx(parent: Node3D, temp_key: String) -> Array:
	var out: Array = []
	if temp_key == "cold":
		var flakes: GPUParticles3D = _emitter(parent, Vector3(0.0, 0.34, 0.0), 4, true)
		flakes.amount = 14
		flakes.lifetime = 1.9
		var pm: ParticleProcessMaterial = _process_mat(70.0, 0.05, 0.22, Vector3(0.0, -0.32, 0.0), 0.5, 1.2, Color(0.62, 0.92, 1.0, 1.0))
		pm.direction = Vector3(0.0, -1.0, 0.0)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.26
		pm.angular_velocity_min = -90.0
		pm.angular_velocity_max = 90.0
		flakes.process_material = pm
		flakes.draw_pass_1 = _sprite_quad("flake", 0.11, true)
		out.append(flakes)

		var mist: GPUParticles3D = _emitter(parent, Vector3(0.0, 0.06, 0.0), 4, true)
		mist.amount = 9
		mist.lifetime = 2.2
		var mm: ParticleProcessMaterial = _process_mat(80.0, 0.04, 0.14, Vector3(0.0, -0.12, 0.0), 0.8, 1.5, Color(0.70, 0.92, 1.0, 0.34))
		mm.direction = Vector3(0.0, -0.2, 1.0)
		mm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		mm.emission_sphere_radius = 0.2
		mm.scale_curve = _grow_curve
		mist.process_material = mm
		mist.draw_pass_1 = _sprite_quad("puff", 0.42)
		out.append(mist)
	else:
		var steam: GPUParticles3D = _emitter(parent, Vector3(0.0, 0.30, 0.0), 4, true)
		steam.amount = 10
		steam.lifetime = 1.7
		var sm: ParticleProcessMaterial = _process_mat(16.0, 0.22, 0.46, Vector3(0.0, 0.18, 0.0), 0.6, 1.3, Color(1.0, 0.66, 0.34, 0.50))
		sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		sm.emission_sphere_radius = 0.16
		sm.scale_curve = _grow_curve
		sm.turbulence_enabled = true
		sm.turbulence_noise_strength = 0.6
		sm.turbulence_noise_scale = 1.6
		sm.turbulence_influence_min = 0.05
		sm.turbulence_influence_max = 0.18
		steam.process_material = sm
		steam.draw_pass_1 = _sprite_quad("puff", 0.30)
		out.append(steam)

		var embers: GPUParticles3D = _emitter(parent, Vector3(0.0, 0.2, 0.0), 4, true)
		embers.amount = 8
		embers.lifetime = 1.3
		var em: ParticleProcessMaterial = _process_mat(30.0, 0.3, 0.7, Vector3(0.0, 0.3, 0.0), 0.4, 1.0, Color(1.0, 0.78, 0.30, 1.0))
		em.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		em.emission_sphere_radius = 0.2
		embers.process_material = em
		embers.draw_pass_1 = _sprite_quad("spark", 0.07, true)
		out.append(embers)
	return out


## Rotating dashed scan ring that hugs whatever TORSO's hands are sensing (layer 4).
func make_scan_ring(parent: Node3D) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.31
	tm.outer_radius = 0.322
	tm.rings = 48
	tm.ring_segments = 6
	ring.mesh = tm
	ring.layers = 4
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec3 col : source_color = vec3(0.5, 0.95, 1.0);
uniform float power = 1.0;
void fragment() {
	float dash = step(0.45, fract(UV.x * 14.0 - TIME * 0.9));
	ALBEDO = col * (0.25 + 0.55 * dash) * power;
	ALPHA = (0.15 + 0.6 * dash) * power;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	ring.material_override = sm
	parent.add_child(ring)
	return ring


# ---------------------------------------------------------------- bursts

func burst(parent: Node, world_pos: Vector3, col: Color, count: int, sprite: String = "star", size: float = 0.16, speed: float = 3.0, layer: int = 1, life: float = 0.7, gravity: float = -5.5, additive: bool = false) -> GPUParticles3D:
	var p: GPUParticles3D = _emitter(parent, world_pos, layer)
	p.amount = count
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	var pm: ParticleProcessMaterial = _process_mat(180.0, speed * 0.45, speed, Vector3(0.0, gravity, 0.0), 0.55, 1.35, col)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.08
	pm.damping_min = 1.6
	pm.damping_max = 3.0
	pm.angular_velocity_min = -320.0
	pm.angular_velocity_max = 320.0
	pm.scale_curve = _shrink_curve
	pm.color_ramp = _pop_ramp
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad(sprite, size, additive)
	p.emitting = true
	_autofree(p, life + 0.5)
	return p


## Flat comic shock ring that expands and fades. `up` = ring normal.
func ring_pop(parent: Node, world_pos: Vector3, col: Color, radius: float = 0.9, dur: float = 0.38, layer: int = 1, facing_camera: bool = true) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	mi.mesh = q
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = MeshKit.sprite_tex("ring", 128)
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if facing_camera:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	mi.material_override = m
	parent.add_child(mi)
	mi.global_position = world_pos
	if not facing_camera:
		mi.rotation_degrees.x = -90.0
	mi.scale = Vector3.ONE * 0.15
	var tw: Tween = mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius * 2.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


func spawn_comic_burst(parent: Node3D, world_pos: Vector3, col: Color, count: int = 22) -> void:
	burst(parent, world_pos, col, count, "star", 0.17, 3.4)
	burst(parent, world_pos, Color(1.0, 1.0, 0.92), maxi(4, count / 3), "spark", 0.22, 1.6, 1, 0.45, 0.0, true)
	ring_pop(parent, world_pos, col.lightened(0.3), 0.7)


func spawn_alert_sparks(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(1.0, 0.34, 0.28), 14, "spark", 0.24, 2.6, 1, 0.5, -2.0, true)
	burst(parent, world_pos + Vector3(0.0, 0.1, 0.0), Color(0.72, 0.90, 1.0), 6, "drop", 0.14, 2.2, 1, 0.7, -7.0)
	ring_pop(parent, world_pos, Color(1.0, 0.4, 0.3), 0.6, 0.3)


func spawn_face_fix(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(0.50, 1.0, 0.74), 16, "star", 0.10, 1.6, 1, 0.6, -1.5)
	burst(parent, world_pos, Color(1.0, 0.96, 0.7), 8, "spark", 0.14, 1.0, 1, 0.45, 0.0, true)
	ring_pop(parent, world_pos, Color(0.6, 1.0, 0.8), 0.36, 0.3)


func spawn_temp_puff(parent: Node3D, world_pos: Vector3, temp_key: String) -> void:
	if temp_key == "cold":
		burst(parent, world_pos, Color(0.70, 0.94, 1.0), 18, "flake", 0.15, 2.0, 4, 0.9, -1.2, true)
		ring_pop(parent, world_pos, Color(0.6, 0.9, 1.0), 0.6, 0.4, 4)
	else:
		burst(parent, world_pos, Color(1.0, 0.70, 0.36, 0.7), 14, "puff", 0.30, 1.4, 4, 0.9, 1.6)
		ring_pop(parent, world_pos, Color(1.0, 0.7, 0.3), 0.6, 0.4, 4)


func spawn_dust_puff(parent: Node3D, world_pos: Vector3, amount: int = 6) -> void:
	var p: GPUParticles3D = burst(parent, world_pos, Color(0.98, 0.94, 0.84, 0.5), amount, "puff", 0.30, 0.9, 1, 0.6, 0.3)
	(p.process_material as ParticleProcessMaterial).spread = 80.0


func spawn_scan_flash(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(1.0, 0.36, 0.30), 10, "spark", 0.16, 1.6, 1, 0.35, 0.0, true)
	ring_pop(parent, world_pos, Color(1.0, 0.4, 0.35), 0.5, 0.25, 1, false)


func spawn_checkout_celebration(parent: Node3D, world_pos: Vector3) -> void:
	# confetti fountain
	var p: GPUParticles3D = _emitter(parent, world_pos + Vector3(0.0, 0.2, 0.0), 1)
	p.amount = 140
	p.lifetime = 2.4
	p.one_shot = true
	p.explosiveness = 0.86
	var pm: ParticleProcessMaterial = _process_mat(42.0, 3.4, 7.4, Vector3(0.0, -6.4, 0.0), 0.7, 1.5, Color.WHITE)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.damping_min = 1.0
	pm.damping_max = 2.2
	pm.angular_velocity_min = -540.0
	pm.angular_velocity_max = 540.0
	pm.color_initial_ramp = _confetti_ramp
	pm.color_ramp = _pop_ramp
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.20
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("rect", 0.12)
	p.emitting = true
	_autofree(p, 3.2)

	var stars: GPUParticles3D = burst(parent, world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.88, 0.30), 26, "star", 0.24, 5.2, 1, 1.3, -4.0)
	(stars.process_material as ParticleProcessMaterial).spread = 70.0
	burst(parent, world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.98, 0.84), 18, "spark", 0.30, 2.6, 1, 0.6, 0.0, true)
	ring_pop(parent, world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.9, 0.5), 1.6, 0.5)
	ring_pop(parent, world_pos + Vector3(0.0, 0.05, 0.0), Color(1.0, 0.85, 0.4), 1.8, 0.6, 1, false)


# ---------------------------------------------------------------- LEGS sonar void (layer 2)

func spawn_sonar_sparks(parent: Node3D, world_pos: Vector3, col: Color, count: int = 10, upward: float = 1.6) -> void:
	var p: GPUParticles3D = burst(parent, world_pos, col, count, "spark", 0.07, upward, 2, 0.7, 0.6, true)
	var pm := p.process_material as ParticleProcessMaterial
	pm.spread = 55.0
	pm.damping_min = 0.5
	pm.damping_max = 1.2


func make_stance_streaks(parent: Node3D) -> GPUParticles3D:
	# vertical light streaks around LEGS: rise when tip-toeing, sink when crouching
	var p: GPUParticles3D = _emitter(parent, Vector3(0.0, 0.2, -0.5), 2, true)
	p.amount = 22
	p.lifetime = 0.8
	p.emitting = false
	var pm: ParticleProcessMaterial = _process_mat(4.0, 1.6, 2.8, Vector3.ZERO, 0.6, 1.4, Color(0.5, 1.0, 0.9, 0.9))
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0.0, 1.0, 0.0)
	pm.emission_ring_radius = 0.9
	pm.emission_ring_inner_radius = 0.6
	pm.emission_ring_height = 0.05
	pm.angle_min = 0.0
	pm.angle_max = 0.0
	p.process_material = pm
	var q: QuadMesh = _sprite_quad("streak", 0.5, true)
	q.size = Vector2(0.05, 0.5)
	p.draw_pass_1 = q
	return p
