extends Node

## Stylised comic VFX toolkit (GPUParticles3D billboards + pooled meshes, zero external sprites).
## Sprites are generated procedurally by MeshKit.sprite_tex(): star, spark, flake, puff, ring, drop...
##
## Layers: 1 = world, 2 = masked world sonar.

const MeshKit = preload("res://scripts/MeshKit.gd")

var _fade_ramp: GradientTexture1D
var _pop_ramp: GradientTexture1D
var _confetti_ramp: GradientTexture1D
var _shrink_curve: CurveTexture
var _grow_curve: CurveTexture
var _mat_cache: Dictionary = {}
var _ring_mesh := QuadMesh.new()


func _ready() -> void:
	_ring_mesh.size = Vector2.ONE
	_word_mesh.size = Vector2(0.88, 0.55)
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


func _sprite_quad(sprite: String, size: float, additive: bool = false, quad: QuadMesh = null) -> QuadMesh:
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
	var q := quad if quad else QuadMesh.new()
	if q.size != Vector2(size, size):
		q.size = Vector2(size, size)
	if q.material != m:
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


# A slot keeps its node and private, mutable material across rounds. The
# autoload owns all the nodes. A short-lived source can disappear first.
class Effect:
	var node: GeometryInstance3D
	var source: Node
	var elapsed: float
	var duration: float
	var diameter: float
	var color: Color


class EffectPool:
	var active: Array[Effect] = []
	var idle: Array[Effect] = []
	var capacity: int
	var requested := 0
	var reused := 0
	var dropped := 0
	var peak := 0

	func _init(limit: int) -> void:
		capacity = limit

	func take(parent: Node, duration: float) -> Effect:
		requested += 1
		var slot: Effect
		if not idle.is_empty():
			slot = idle.pop_back()
			reused += 1
		elif active.size() >= capacity:
			# Retire the oldest tail for the latest gameplay cue.
			slot = active.pop_front()
			reused += 1
			dropped += 1
		else:
			slot = Effect.new()
		slot.source = parent
		slot.elapsed = 0.
		slot.duration = duration
		active.append(slot)
		peak = maxi(peak,active.size())
		return slot

	func retire(index: int) -> void:
		var slot := active[index]
		active.remove_at(index)
		slot.source = null
		slot.node.hide()
		if slot.node is GPUParticles3D:
			(slot.node as GPUParticles3D).emitting = false
		idle.append(slot)

	func tick(delta: float) -> void:
		for i in range(active.size()-1, -1, -1):
			var slot := active[i]
			slot.elapsed += delta
			if slot.elapsed >= slot.duration or not is_instance_valid(slot.source) or not slot.source.is_inside_tree():
				retire(i)
			elif slot.node is MeshInstance3D:
				# Cubic ease-out expansion and quadratic ease-in fade.
				var t := slot.elapsed / slot.duration
				var remaining := 1. - t
				slot.node.scale = Vector3.ONE * lerpf(slot.diameter, .15, remaining * remaining * remaining)
				var tint := slot.color
				tint.a *= 1. - t * t
				(slot.node.material_override as StandardMaterial3D).albedo_color = tint

	func stats() -> Dictionary:
		return {"requested":requested, "created":active.size()+idle.size(), "reused":reused,
				"dropped":dropped, "active":active.size(), "peak":peak, "capacity":capacity}


var _bursts := EffectPool.new(64)
var _rings := EffectPool.new(32)
var _words := EffectPool.new(16)
var _word_mesh := QuadMesh.new()
var _peak := 0


func _process(delta: float) -> void:
	_bursts.tick(delta)
	_rings.tick(delta)
	_tick_words(delta)
	if _bursts.active.is_empty() and _rings.active.is_empty() and _words.active.is_empty():
		set_process(false)


func _tick_words(delta: float) -> void:
	var quiet := bool(GameProfile.setting("reduce_motion", false))
	for i in range(_words.active.size() - 1, -1, -1):
		var slot := _words.active[i]
		slot.elapsed += delta
		if slot.elapsed >= slot.duration or not is_instance_valid(slot.source) or not slot.source.is_inside_tree():
			_words.retire(i)
			continue
		var t := clampf(slot.elapsed / slot.duration, 0.0, 1.0)
		var pop := 1.0 if quiet else (lerpf(0.28, 1.18, minf(1.0, t / 0.16)) if t < 0.16 else lerpf(1.18, 1.0, minf(1.0, (t - 0.16) / 0.18)))
		slot.node.scale = Vector3.ONE * slot.diameter * pop
		if not quiet:
			slot.node.global_position.y += delta * (0.48 * (1.0 - t))
		var fade := 1.0 - smoothstep(0.62, 1.0, t)
		var mat := slot.node.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(1.0, 1.0, 1.0, fade)


func clear_transients() -> void:
	for pool in [_bursts, _rings, _words]:
		while not pool.active.is_empty():
			pool.retire(pool.active.size()-1)
	set_process(false)


func pool_stats() -> Dictionary:
	var stats := {"bursts":_bursts.stats(), "rings":_rings.stats(), "words":_words.stats(), "peak":_peak}
	for key in ["requested", "created", "reused", "dropped", "active", "capacity"]:
		stats[key] = stats.bursts[key] + stats.rings[key] + stats.words[key]
	return stats


func _activate(slot: Effect, pos: Vector3, layer: int) -> void:
	slot.node.layers = layer
	slot.node.global_position = pos
	slot.node.show()
	_peak = maxi(_peak, _bursts.active.size() + _rings.active.size() + _words.active.size())
	set_process(true)


func _burst_slot(parent: Node, pos: Vector3, layer: int, duration: float) -> GPUParticles3D:
	var slot := _bursts.take(parent, duration)
	if not slot.node:
		var emitter := _emitter(self, pos, layer)
		emitter.one_shot = true
		emitter.process_material = ParticleProcessMaterial.new()
		emitter.draw_pass_1 = QuadMesh.new()
		slot.node = emitter
	_activate(slot, pos, layer)
	return slot.node as GPUParticles3D


func _process_mat(spread: float, v_min: float, v_max: float, grav: Vector3, scale_min: float, scale_max: float, col: Color, reuse: ParticleProcessMaterial = null) -> ParticleProcessMaterial:
	var pm := reuse if reuse else ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = spread
	pm.initial_velocity_min = v_min
	pm.initial_velocity_max = v_max
	pm.gravity = grav
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.color = col
	pm.color_ramp = _pop_ramp if reuse else _fade_ramp
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	return pm


# ---------------------------------------------------------------- ambient

func _ambient_amount(base: int) -> int:
	return maxi(12, roundi(float(base) * GameProfile.vfx_scale()))


func spawn_ambient_sun_dust(parent: Node3D) -> void:
	var p: GPUParticles3D = _emitter(parent, Vector3(0.0, 2.3, 1.0), 16, true)
	p.amount = _ambient_amount(260)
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
	var p: GPUParticles3D = _emitter(parent, pos, 16, true)
	p.amount = _ambient_amount(46)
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


func spawn_frost_flakes(parent: Node3D) -> void:
	var quiet := bool(GameProfile.setting("reduce_motion", false))
	var p: GPUParticles3D = _emitter(parent, Vector3(0.0, 4.2, 0.0), 16, true)
	p.amount = _ambient_amount(200)
	p.lifetime = 7.5
	p.preprocess = 7.5
	p.visibility_aabb = AABB(Vector3(-14, -5, -14), Vector3(28, 10, 28))
	var speed := 0.12 if quiet else 0.42
	var pm: ParticleProcessMaterial = _process_mat(45.0, speed * 0.4, speed, Vector3(0.08, -0.22 if not quiet else -0.06, 0.04), 0.55, 1.35, Color(0.84, 0.96, 1.0, 0.72))
	pm.direction = Vector3(0.25, -1.0, 0.15)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.2, 3.1, 12.2)
	pm.angular_velocity_min = -45.0 if not quiet else 0.0
	pm.angular_velocity_max = 45.0 if not quiet else 0.0
	pm.turbulence_enabled = not quiet
	pm.turbulence_noise_strength = 0.55
	pm.turbulence_noise_scale = 2.4
	pm.turbulence_influence_min = 0.04
	pm.turbulence_influence_max = 0.12
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("flake", 0.085, true)


func spawn_orbit_stardust(parent: Node3D) -> void:
	var quiet := bool(GameProfile.setting("reduce_motion", false))
	var p: GPUParticles3D = _emitter(parent, Vector3(0.0, 2.8, 0.0), 16, true)
	p.amount = _ambient_amount(190)
	p.lifetime = 8.5
	p.preprocess = 8.5
	p.visibility_aabb = AABB(Vector3(-16, -4, -16), Vector3(32, 10, 32))
	var pm: ParticleProcessMaterial = _process_mat(180.0, 0.02, 0.08 if quiet else 0.22, Vector3(0.0, 0.015, 0.0), 0.45, 1.35, Color.WHITE)
	pm.color_initial_ramp = _ramp([0.0, 0.45, 0.8, 1.0], [Color(0.50, 0.96, 1.0, 0.72), Color(1.0, 0.85, 0.45, 0.70), Color(1.0, 0.52, 0.82, 0.65), Color(0.86, 0.92, 1.0, 0.72)])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(13.5, 3.0, 13.5)
	pm.turbulence_enabled = not quiet
	pm.turbulence_noise_strength = 0.40
	pm.turbulence_noise_scale = 2.8
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.08
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("spark", 0.075, true)


func spawn_thruster_plume(parent: Node3D, local_pos: Vector3, local_dir := Vector3.RIGHT) -> GPUParticles3D:
	var p: GPUParticles3D = _emitter(parent, local_pos, 16, true)
	p.amount = _ambient_amount(28)
	p.lifetime = 0.48
	p.preprocess = 0.35
	p.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(8, 4, 4))
	var pm: ParticleProcessMaterial = _process_mat(14.0, 6.2, 8.8, Vector3(0.0, 0.2, 0.0), 0.55, 1.45, Color(1.0, 0.74, 0.32, 0.92))
	pm.direction = local_dir.normalized()
	pm.color_ramp = _ramp([0.0, 0.25, 0.72, 1.0], [Color(1.0, 0.98, 0.78, 0.95), Color(1.0, 0.70, 0.28, 0.85), Color(1.0, 0.36, 0.30, 0.45), Color(1.0, 0.32, 0.30, 0.0)])
	pm.scale_curve = _grow_curve
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.14
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("spark", 0.36, true)
	return p


func spawn_laundry_bubbles(parent: Node3D) -> void:
	var quiet := bool(GameProfile.setting("reduce_motion", false))
	var p: GPUParticles3D = _emitter(parent, Vector3(0.0, 1.1, 0.0), 16, true)
	p.amount = _ambient_amount(115)
	p.lifetime = 7.2
	p.preprocess = 7.2
	p.visibility_aabb = AABB(Vector3(-11, -1, -11), Vector3(22, 8, 22))
	var lift := 0.12 if quiet else 0.42
	var pm: ParticleProcessMaterial = _process_mat(38.0, lift * 0.45, lift, Vector3(0.0, 0.09 if not quiet else 0.03, 0.0), 0.55, 1.65, Color.WHITE)
	pm.color_initial_ramp = _ramp([0.0, 0.4, 0.75, 1.0], [Color(0.54, 0.96, 0.98, 0.62), Color(1.0, 0.76, 0.90, 0.58), Color(1.0, 0.96, 0.80, 0.58), Color(0.68, 0.92, 1.0, 0.62)])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8.8, 0.9, 8.8)
	pm.turbulence_enabled = not quiet
	pm.turbulence_noise_strength = 0.65
	pm.turbulence_noise_scale = 2.1
	pm.turbulence_influence_min = 0.04
	pm.turbulence_influence_max = 0.14
	p.process_material = pm
	p.draw_pass_1 = _sprite_quad("ring", 0.19, true)


# ---------------------------------------------------------------- bursts

func burst(parent: Node, world_pos: Vector3, col: Color, count: int, sprite: String = "star", size: float = 0.16, speed: float = 3.0, layer: int = 1, life: float = 0.7, gravity: float = -5.5, additive: bool = false) -> GPUParticles3D:
	# 95% explosiveness delays the last particle by up to 5% of its
	# lifetime, plus one particle simulation tick at 30 Hz.
	var p := _burst_slot(parent, world_pos, layer, life * 1.05 + 1./30.)
	if p.amount != count:
		p.amount = count
	p.lifetime = life
	p.explosiveness = 0.95
	var pm: ParticleProcessMaterial = _process_mat(180.0, speed * 0.45, speed, Vector3(0.0, gravity, 0.0), 0.55, 1.35, col, p.process_material)
	pm.color_initial_ramp = null
	pm.turbulence_enabled = false
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.08
	pm.damping_min = 1.6
	pm.damping_max = 3.0
	pm.angular_velocity_min = -320.0
	pm.angular_velocity_max = 320.0
	pm.scale_curve = _shrink_curve
	_sprite_quad(sprite, size, additive, p.draw_pass_1)
	p.restart()
	return p


## Flat comic shock ring that expands and fades.
func ring_pop(parent: Node, world_pos: Vector3, col: Color, radius: float = 0.9, dur: float = 0.38, layer: int = 1, facing_camera: bool = true) -> void:
	var slot := _rings.take(parent, dur)
	if not slot.node:
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.albedo_texture = MeshKit.sprite_tex("ring", 128)
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.billboard_keep_scale = true
		ring.material_override = paint
		add_child(ring)
		slot.node = ring
	_activate(slot, world_pos, layer)
	slot.diameter = radius * 2.
	slot.color = col
	var m := slot.node.material_override as StandardMaterial3D
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if facing_camera else BaseMaterial3D.BILLBOARD_DISABLED
	slot.node.rotation.x = 0. if facing_camera else -PI/2.
	slot.node.scale = Vector3.ONE * .15


func spawn_comic_word(parent: Node3D, world_pos: Vector3, kind: String, size_scale: float = 1.0, layer: int = 16) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var tex_path: String
	match kind:
		"bonk": tex_path = "res://assets/ui/pop_bonk.png"
		"whoa": tex_path = "res://assets/ui/pop_whoa.png"
		"splat": tex_path = "res://assets/ui/pop_splat.png"
		"pop": tex_path = "res://assets/ui/pop_pop.png"
		"nice": tex_path = "res://assets/ui/pop_nice.png"
		_: return
	var tex := VisualAssets.get_texture(tex_path)
	if tex == null:
		return
	var slot := _words.take(parent, 0.78)
	if not slot.node:
		var card := MeshInstance3D.new()
		card.mesh = _word_mesh
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		paint.billboard_keep_scale = true
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.no_depth_test = false
		paint.render_priority = 8
		paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		paint.distance_fade_min_distance = 0.45
		paint.distance_fade_max_distance = 0.85
		paint.disable_receive_shadows = true
		card.material_override = paint
		add_child(card)
		slot.node = card
	_activate(slot, world_pos, layer)
	slot.diameter = size_scale
	slot.color = Color.WHITE
	var mat := slot.node.material_override as StandardMaterial3D
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	slot.node.scale = Vector3.ONE * size_scale * 0.28


func spawn_comic_burst(parent: Node3D, world_pos: Vector3, col: Color, count: int = 22) -> void:
	burst(parent, world_pos, col, count, "star", 0.17, 3.4)
	burst(parent, world_pos, Color(1.0, 1.0, 0.92), maxi(4, count / 3), "spark", 0.22, 1.6, 1, 0.45, 0.0, true)
	ring_pop(parent, world_pos, col.lightened(0.3), 0.7)


func spawn_alert_sparks(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(1.0, 0.34, 0.28), 14, "spark", 0.24, 2.6, 1, 0.5, -2.0, true)
	burst(parent, world_pos + Vector3(0.0, 0.1, 0.0), Color(0.72, 0.90, 1.0), 6, "drop", 0.14, 2.2, 1, 0.7, -7.0)
	ring_pop(parent, world_pos, Color(1.0, 0.4, 0.3), 0.6, 0.3)
	spawn_comic_word(parent, world_pos + Vector3(0.0, 0.42, 0.0), "whoa", 0.85)


func spawn_sweat_drops(parent: Node3D, world_pos: Vector3, count: int = 8) -> void:
	var p: GPUParticles3D = burst(parent, world_pos, Color(0.68, 0.92, 1.0, 0.95), count, "drop", 0.15, 2.5, 1, 0.65, -8.5)
	(p.process_material as ParticleProcessMaterial).spread = 95.0


func spawn_button_pop(parent: Node3D, world_pos: Vector3, tier: int = 1) -> void:
	var col := Color(1.0, 0.82, 0.24) if tier == 1 else Color(1.0, 0.46, 0.34)
	burst(parent, world_pos, col, 10 + tier * 4, "star", 0.15, 3.6, 1, 0.65, -7.5)
	spawn_sweat_drops(parent, world_pos + Vector3(0.0, 0.35, 0.0), 6 + tier * 2)
	ring_pop(parent, world_pos, col.lightened(0.2), 0.55 + tier * 0.15, 0.32)
	spawn_comic_word(parent, world_pos + Vector3(0.0, 0.35, 0.0), "pop", 0.90)


func spawn_slapstick_spill(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(1.0, 0.86, 0.30), 18, "star", 0.19, 3.8, 1, 0.75, -6.5)
	spawn_sweat_drops(parent, world_pos + Vector3(0.0, 0.45, 0.0), 10)
	spawn_dust_puff(parent, world_pos - Vector3(0.0, 0.5, 0.0), 8)
	ring_pop(parent, world_pos, Color(1.0, 0.52, 0.34), 0.95, 0.38)
	spawn_comic_word(parent, world_pos + Vector3(0.0, 0.58, 0.0), "splat", 1.05)


func spawn_face_fix(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(0.50, 1.0, 0.74), 16, "star", 0.10, 1.6, 1, 0.6, -1.5)
	burst(parent, world_pos, Color(1.0, 0.96, 0.7), 8, "spark", 0.14, 1.0, 1, 0.45, 0.0, true)
	ring_pop(parent, world_pos, Color(0.6, 1.0, 0.8), 0.36, 0.3)


func spawn_dust_puff(parent: Node3D, world_pos: Vector3, amount: int = 6) -> void:
	var p: GPUParticles3D = burst(parent, world_pos, Color(0.98, 0.94, 0.84, 0.5), amount, "puff", 0.30, 0.9, 1, 0.6, 0.3)
	(p.process_material as ParticleProcessMaterial).spread = 80.0


func spawn_scan_flash(parent: Node3D, world_pos: Vector3) -> void:
	burst(parent, world_pos, Color(1.0, 0.36, 0.30), 10, "spark", 0.16, 1.6, 1, 0.35, 0.0, true)
	ring_pop(parent, world_pos, Color(1.0, 0.4, 0.35), 0.5, 0.25, 1, false)


func spawn_checkout_celebration(parent: Node3D, world_pos: Vector3) -> void:
	# confetti fountain
	var p: GPUParticles3D = _burst_slot(parent, world_pos + Vector3(0.0, 0.2, 0.0), 1, 3.2)
	p.amount = 140
	p.lifetime = 2.4
	p.explosiveness = 0.86
	var pm: ParticleProcessMaterial = _process_mat(42.0, 3.4, 7.4, Vector3(0.0, -6.4, 0.0), 0.7, 1.5, Color.WHITE, p.process_material)
	pm.scale_curve = null
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.damping_min = 1.0
	pm.damping_max = 2.2
	pm.angular_velocity_min = -540.0
	pm.angular_velocity_max = 540.0
	pm.color_initial_ramp = _confetti_ramp
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.20
	_sprite_quad("rect", 0.12, false, p.draw_pass_1)
	p.restart()

	var stars: GPUParticles3D = burst(parent, world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.88, 0.30), 26, "star", 0.24, 5.2, 1, 1.3, -4.0)
	(stars.process_material as ParticleProcessMaterial).spread = 70.0
	burst(parent, world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.98, 0.84), 18, "spark", 0.30, 2.6, 1, 0.6, 0.0, true)
	ring_pop(parent, world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.9, 0.5), 1.6, 0.5)
	ring_pop(parent, world_pos + Vector3(0.0, 0.05, 0.0), Color(1.0, 0.85, 0.4), 1.8, 0.6, 1, false)
	spawn_comic_word(parent, world_pos + Vector3(0.0, 1.05, 0.0), "nice", 1.15)


# -------------------------------------------------------- masked world sonar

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
