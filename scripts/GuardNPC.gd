extends Node3D

## Friendly mart staff & checkout clerk.
## - Sculpted GLB bodies with a hop-waddle walk, curious lean and a startled hop when they notice something off
## - Soft gradient sight fan on the floor (warms from honey to coral as they get suspicious)
## - Comic eye badge + '?' / '!' pop above the head — no floating walls of text
## - Emits footstep vibrations (position, facing, left/right) for LEGS' sonar footprints

signal footstep_vibration(world_pos: Vector3, is_clerk: bool, yaw: float, side: float)
signal became_alert(npc: Node3D)

@export var npc_name: String = "마트 직원"
@export var is_clerk: bool = false
@export var move_speed: float = 2.35
@export var view_distance: float = 8.4
@export var view_half_angle_deg: float = 44.0

var waypoints: Array[Vector3] = []
var sight_blockers: Array[AABB] = []
var is_looking: bool = false
var alert_level: float = 0.0

var _wp_idx: int = 0
var _greet_left := 0.
var _yield_left := 0.
var _duck_side := 0.
var _wait_timer: float = 0.0
var _time: float = 0.0
var _step_pulse_timer: float = 0.0
var _step_side: float = 1.0
var _spark_cd: float = 0.0
var _was_alert: bool = false
var _hop: float = 0.0
var _badge_pop: float = 0.0

var _visual: Node3D
var _fan_mat: ShaderMaterial
var _fan_alert := -1.
var _badge: MeshInstance3D
var _status_label: Label3D
var _is_walking: bool = false
var _stride: float = 0.0
var _parts: Dictionary = {}
var _variant: String
var _review_reach := 0.0
var _review_reject := 0.0
var _serving := false
var _glance_left := 0.
var _glance_side := 1.


func setup(p_name: String, p_is_clerk: bool, p_waypoints: Array, variant: String) -> void:
	npc_name = p_name
	is_clerk = p_is_clerk
	set_process(is_clerk)
	_variant = variant
	waypoints.clear()
	for wp in p_waypoints:
		waypoints.append(wp as Vector3)
	if waypoints.size() > 0:
		global_position = waypoints[0]
	_build_visual()


func patrol_snapshot() -> PackedFloat32Array:
	return PackedFloat32Array([position.x, position.z, rotation.y, alert_level, float(_wp_idx), _wait_timer])


func apply_patrol_snapshot(values: PackedFloat32Array) -> void:
	if values.size() != 6:
		return
	var pos := Vector3(values[0], position.y, values[1])
	# Preserve local interpolation between snapshots, snap outright after a large drift.
	var blend: float = 1.0 if position.distance_squared_to(pos) > 0.36 else 0.45
	position = position.lerp(pos, blend)
	rotation.y = lerp_angle(rotation.y, values[2], blend)
	alert_level = values[3]
	_wp_idx = int(values[4])
	_wait_timer = values[5]


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)

	var glb_path: String = "res://assets/models/crew_%s.glb" % _variant
	var model: Node3D = VisualAssets.instantiate_glb(glb_path)
	if model != null:
		_visual.add_child(model)
		VisualAssets.cartoon_cast(model)
		_bind_crew(model)
	else:
		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.34
		cap.height = 1.4
		body.mesh = cap
		body.position.y = 0.85
		body.layers = 1
		body.material_override = VisualAssets.make_toon_mat(Color(0.24, 0.78, 0.62), 0.45)
		_visual.add_child(body)

	if not is_clerk:
		_build_sight_fan()
	var pad := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.51, 1.1)
	pad.mesh = plane
	pad.layers = 16
	pad.position.y = 0.036
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow := StandardMaterial3D.new()
	shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.albedo_texture = VisualAssets.MeshKitScript.sprite_tex("soft")
	shadow.albedo_color = Color(0.18, 0.09, 0.31, 0.56)
	pad.material_override = shadow
	add_child(pad)

	# eye badge that pops when they are looking straight at the coat
	_badge = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.52, 0.52)
	_badge.mesh = qm
	_badge.layers = 16
	var bm: StandardMaterial3D = VisualAssets.icon_mat("res://assets/icons/alert_eye.svg")
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bm.billboard_keep_scale = true
	bm.render_priority = 5
	_badge.material_override = bm
	_badge.position = Vector3(0.0, 2.42, 0.0)
	_badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_badge.visible = false
	add_child(_badge)

	_status_label = Label3D.new()
	_status_label.text = ""
	_status_label.font_size = 84
	_status_label.pixel_size = 0.0042 if is_clerk else 0.008
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.outline_size = 20
	_status_label.outline_modulate = Color(0.16, 0.13, 0.11)
	_status_label.position = Vector3(0.42, 2.52, 0.0)
	_status_label.layers = 16
	add_child(_status_label)


func _bind_crew(model: Node3D) -> void:
	# Each part's origin in mart_crew.blend is the joint used here.
	for key in ["Head", "Eyes", "Brows", "Smile", "Gasp", "LegLeft", "LegRight", "ArmLeft", "ArmRight"]:
		var joint := model.find_child("*_" + key, true, false) as Node3D
		if joint == null:
			push_warning("Missing crew mesh %s" % key)
			_parts.clear()
			return
		_parts[key] = joint
	_parts.Gasp.visible = false


# Keep a patroller from walking between the coat and an incoming melon.
# The actual sight cone, alert accumulation and route stay intact.
func notice_crossing(player: Vector3, crossing: Vector3) -> void:
	if is_clerk or alert_level > .25:
		return
	var gap := global_position.distance_to(player)
	if gap > 3.72 or global_position.distance_to(crossing) > 4.7:
		return
	var eye := global_position+Vector3.UP*1.55
	for obstacle in sight_blockers:
		if obstacle.intersects_segment(eye,player+Vector3.UP*1.55) != null \
				or obstacle.intersects_segment(eye,crossing+Vector3.UP*.5) != null:
			return
	_yield_left = .75
	_duck_side = clampf(to_local(crossing).x*.46,-1.,1.)


func greet() -> void:
	if not is_clerk:
		_greet_left = 1.16


func _animate_crew(delta: float) -> void:
	if _parts.is_empty():
		return
	_stride = lerpf(_stride, sin(_time * 7.4) * 0.52 if _is_walking else 0.0, minf(1.0, delta * 19.0))
	var phase: float = 1.4 if _variant == "citrus" else (0.25 if is_clerk else 2.7)
	var blink: float = smoothstep(0.0, 0.09, absf(fmod(_time + phase, 3.65) - 1.0))
	var surprise: float = maxf(alert_level, _hop)
	_parts.Gasp.visible = surprise > 0.24
	_parts.Smile.visible = not _parts.Gasp.visible
	_parts.Eyes.scale.y = maxf(0.07, blink) * (1.0 + surprise * 0.22)
	_parts.Brows.position.y = (1.794 - 1.325) + surprise * 0.043
	_parts.Brows.rotation.z = sin(_time * 3.8) * alert_level * 0.16
	_parts.Head.rotation.z = -0.12 * alert_level + sin(_time * 2.0) * 0.035
	_parts.Head.rotation.y = (0.12 if is_clerk else 0.22) * sin(_time * 1.7) * (1.0 - alert_level)
	_parts.LegLeft.rotation.x = _stride
	_parts.LegRight.rotation.x = -_stride
	_parts.ArmLeft.rotation.x = -_stride * 0.72 + _hop * 1.9
	_parts.ArmRight.rotation.x = _stride * 0.72 + _hop * 1.9
	_parts.ArmLeft.rotation.z = -surprise * 0.49
	_parts.ArmRight.rotation.z = surprise * 0.49
	if not is_clerk:
		_greet_left = maxf(0.,_greet_left-delta)
		var nod := smoothstep(.0,.38,_greet_left)*(1.-smoothstep(.56,.93,_greet_left))
		if _greet_left > 0.:
			_parts.Gasp.hide()
			_parts.Smile.show()
			_parts.Eyes.scale.y = minf(_parts.Eyes.scale.y,1.-nod*.84)
		if GameProfile.setting("reduce_motion",false):
			nod = 0.
		var duck := smoothstep(0.,.6,_yield_left) if not GameProfile.setting("reduce_motion",false) else 0.
		_parts.Head.rotation.y -= _duck_side*duck*.53
		_parts.Head.rotation.x = nod*.43+duck*.21
		_parts.ArmLeft.rotation.z -= duck*.54
		_parts.ArmRight.rotation.z += duck*.54
		_parts.ArmRight.rotation.z += nod*1.78
		_parts.ArmRight.rotation.x += nod*(1.04+sin(_greet_left*22.)*.35)
	# A short look away, then a much faster look back. Only the neck and
	# brows animate, so the authoritative cone does not swing with the gag.
	if _glance_left > 0.:
		if _serving or GameProfile.setting("reduce_motion",false):
			_glance_left = 0.
		else:
			_glance_left = maxf(0.,_glance_left-delta)
			var age := .72-_glance_left
			var look := smoothstep(.06,.25,age) - smoothstep(.26,.37,age)
			var check := sin(clampf((age-.37)/.35,0.,1.)*TAU)*_glance_left
			_parts.Head.rotation.y += _glance_side*(look*.49-check*.60)
			_parts.Head.rotation.z += _glance_side*(look*.12+check*.28)
			_parts.Brows.position.y += .034*look
			_parts.Eyes.scale.y *= 1.-.84*smoothstep(.84,1.,look)
			_parts.ArmRight.rotation.x += .49*look
	if is_clerk:
		var shake := sin((1.0 - _review_reject) * TAU * 2.5) * _review_reject
		_parts.Head.rotation.y += 0.25 * _review_reach + 0.29 * shake
		_parts.Head.rotation.x = -0.14 * _review_reach + _review_reject * 0.09
		_parts.Brows.rotation.z += 0.12 * _review_reject
		_parts.ArmLeft.rotation.x += _review_reach * (1.84 + 0.06 * sin(_time * 6.0))
		_parts.ArmLeft.rotation.z += _review_reach * 0.59
		_parts.ArmRight.rotation.x += _review_reach * 1.50
		_parts.ArmRight.rotation.z -= _review_reach * 0.29
		if _review_reject > 0.20:
			_parts.Smile.visible = false
			_parts.Gasp.visible = true


func _build_sight_fan() -> void:
	var radius: float = view_distance
	var half: float = deg_to_rad(view_half_angle_deg)
	var segs: int = 20
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	uvs.append(Vector2(0.5, 0.0))
	for i in range(segs + 1):
		var a: float = lerpf(-half, half, float(i) / float(segs))
		verts.append(Vector3(sin(a) * radius, 0.0, -cos(a) * radius))
		uvs.append(Vector2(float(i) / float(segs), 1.0))
	for i in range(segs):
		idx.append_array(PackedInt32Array([0, i + 1, i + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.86, 0.36);
uniform float alert = 0.0;
varying vec2 xz;
varying vec2 origin;
void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	origin = MODEL_MATRIX[3].xz;
}
bool crosses_shelf(vec2 center_xz) {
	vec2 dir = xz - origin;
	vec2 inv = mix(vec2(-1.0), vec2(1.0), step(vec2(0.0), dir)) / max(abs(dir), vec2(0.0001));
	vec2 a = (center_xz - vec2(0.78, 2.75) - origin) * inv;
	vec2 b = (center_xz + vec2(0.78, 2.75) - origin) * inv;
	vec2 lo = min(a, b);
	vec2 hi = max(a, b);
	return max(0.0, max(lo.x, lo.y)) < min(1.0, min(hi.x, hi.y));
}
void fragment() {
	if (crosses_shelf(vec2(-5.8,-4.1)) || crosses_shelf(vec2(0.0,-4.1)) || crosses_shelf(vec2(5.8,-4.1))) {
		discard;
	}
	float r = clamp(UV.y, 0.0, 1.0);
	float side = 1.0 - smoothstep(0.30, 0.5, abs(UV.x - 0.5));
	float body = pow(1.0 - r, 1.3) * (0.16 + 0.20 * alert);
	float scan = (1.0 - smoothstep(0.01, 0.06, abs(fract(r * 3.0 - TIME * (0.35 + alert)) - 0.5))) * (1.0 - r) * 0.12;
	float rim = (1.0 - smoothstep(0.0, 0.022, abs(r - 0.98))) * 0.14;
	ALBEDO = col;
	ALPHA = (body + scan + rim) * mix(0.55, 1.0, side) * smoothstep(0.0, 0.05, r);
}"""
	_fan_mat = ShaderMaterial.new()
	_fan_mat.shader = sh
	var fan := MeshInstance3D.new()
	fan.mesh = mesh
	fan.position = Vector3(0.0, 0.05, 0.0)
	fan.layers = 16
	fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fan.material_override = _fan_mat
	add_child(fan)


func set_review_pose(reach: float, reject: float, serving: bool) -> void:
	_review_reach = reach
	_review_reject = reject
	_serving = serving


func _process(delta: float) -> void:
	# Only the clerk is processed here. Inspection remains animated even if
	# the host suspends patrol/suspicion evaluation while awaiting a verdict.
	if not is_clerk:
		return
	_time += delta
	_hop = maxf(0.0, _hop - delta * 2.6)
	_animate(delta)


func evaluate_player(player_pos: Vector3, face_weirdness: float, suspicious_hands: bool, delta: float) -> Dictionary:
	if not is_clerk:
		_time += delta
	_spark_cd = maxf(0.0, _spark_cd - delta)
	_yield_left = maxf(0.,_yield_left-delta)
	_update_patrol(delta)

	_step_pulse_timer -= delta
	if _is_walking and _step_pulse_timer <= 0.0:
		_step_pulse_timer = 0.42
		_step_side = -_step_side
		footstep_vibration.emit(global_position, false, rotation.y, _step_side)
	elif is_clerk and _step_pulse_timer <= 0.0:
		_step_pulse_timer = 1.9
		footstep_vibration.emit(global_position, true, rotation.y, 0.0)

	var to_player: Vector3 = player_pos - global_position
	to_player.y = 0.0
	var dist: float = to_player.length()

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	var in_sight: bool = false
	var effective_dist: float = 5.4 if is_clerk else view_distance
	if dist < effective_dist and dist > 0.01:
		var dir: Vector3 = to_player / dist
		var cos_ang: float = forward.dot(dir)
		if cos_ang > cos(deg_to_rad(view_half_angle_deg)) or dist < 2.6:
			in_sight = true
			var eye := global_position + Vector3.UP * 1.68
			for obstacle in sight_blockers:
				if obstacle.intersects_segment(eye, eye + to_player) != null:
					in_sight = false
					break
	is_looking = in_sight

	var suspicion_rate: float = 0.0
	if in_sight:
		if face_weirdness > 0.15:
			suspicion_rate += 10.0 + face_weirdness * 22.0
		if suspicious_hands:
			suspicion_rate += 9.5

	if suspicion_rate > 0.5:
		alert_level = minf(1.0, alert_level + delta * 1.55)
		if not is_clerk:
			var target_yaw: float = atan2(-to_player.x, -to_player.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 3.6))
		if alert_level > 0.60 and _spark_cd <= 0.0 and get_parent() != null:
			_spark_cd = 1.45
			VfxManager.spawn_alert_sparks(get_parent() as Node3D, global_position + Vector3(0.0, 2.25, 0.0))
	else:
		alert_level = maxf(0.0, alert_level - delta * 1.15)

	var now_alert: bool = alert_level > 0.62
	if now_alert and not _was_alert:
		if not _serving:
			_hop = 1.0
			_glance_left = .72
			_glance_side = -1. if to_player.dot(global_basis.x) > 0. else 1.
		became_alert.emit(self)
	_was_alert = now_alert

	if not is_clerk:
		_hop = maxf(0.0, _hop - delta * 2.6)
		_animate(delta)
	_update_visual_feedback(in_sight, suspicion_rate > 0.5, delta)
	return {
		"suspicion_rate": suspicion_rate,
		"looking_at_player": in_sight,
		"dist": dist,
		"alert": alert_level,
	}


func _update_patrol(delta: float) -> void:
	_is_walking = false
	if is_clerk or waypoints.size() < 2:
		return
	# Stop while suspicious or letting a rolling melon pass.
	if alert_level > 0.25 or _yield_left > 0.:
		return

	if _wait_timer > 0.0:
		_wait_timer -= delta
		return

	var target: Vector3 = waypoints[_wp_idx]
	var diff: Vector3 = target - global_position
	diff.y = 0.0
	if diff.length() < 0.35:
		_wp_idx = (_wp_idx + 1) % waypoints.size()
		_wait_timer = 1.05
		return

	_is_walking = true
	var dir: Vector3 = diff.normalized()
	global_position += dir * move_speed * delta
	var desired_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, delta * 5.2))


func _animate(delta: float) -> void:
	if _visual == null:
		return
	var hop_y: float = sin((1.0 - _hop) * PI) * 0.34 * _hop
	var target_scale := Vector3.ONE
	var target_y: float = 0.0
	var target_roll: float = 0.0
	var target_lean: float = 0.0
	_animate_crew(delta)
	if _is_walking:
		var step: float = absf(sin(_time * 7.4))
		target_y = step * 0.09
		target_roll = sin(_time * 7.4) * 0.085
		target_scale = Vector3(1.0 - step * 0.04, 1.0 + step * 0.06, 1.0 - step * 0.04)
	else:
		var breathe: float = sin(_time * 2.6) * 0.02
		target_scale = Vector3(1.0 - breathe * 0.5, 1.0 + breathe, 1.0 - breathe * 0.5)
		if is_clerk:
			target_roll = sin(_time * 1.3) * 0.025
	# curious lean toward whatever looks off
	target_lean = -alert_level * 0.20
	if is_clerk:
		target_lean = lerpf(target_lean, -0.14, _review_reach)
		_visual.position.z = -0.07 * _review_reach + 0.06 * _review_reject
		_visual.rotation.y = 0.075 * _review_reach
	if _hop > 0.0:
		target_scale = Vector3(1.0 - _hop * 0.10, 1.0 + _hop * 0.16, 1.0 - _hop * 0.10)
	var k: float = minf(1.0, delta * 14.0)
	_visual.position.y = lerpf(_visual.position.y, target_y + hop_y, k)
	_visual.rotation.z = lerpf(_visual.rotation.z, target_roll, k)
	_visual.rotation.x = lerpf(_visual.rotation.x, target_lean, minf(1.0, delta * 6.0))
	_visual.scale = _visual.scale.lerp(target_scale, k)


func _update_visual_feedback(looking: bool, is_spotting: bool, delta: float) -> void:
	# The scan moves in the shader. Only the alert transition needs new uniforms.
	if is_clerk:
		return
	if _fan_mat != null and _fan_alert != alert_level:
		_fan_alert = alert_level
		var col: Color = Color(1.0, 0.86, 0.36).lerp(Color(1.0, 0.34, 0.26), clampf(alert_level * 1.4, 0.0, 1.0))
		_fan_mat.set_shader_parameter("col", col)
		_fan_mat.set_shader_parameter("alert", alert_level)

	# Once both indicators have faded, skip the camera query and label layout.
	if not looking and not is_spotting and _badge_pop == 0. and alert_level <= .20:
		if _status_label and not _status_label.text.is_empty():
			_status_label.text = ""
		return
	# At arm's length the usual 3D billboard would cover most of the screen.
	var cam: Camera3D = get_viewport().get_camera_3d()
	var dist: float = global_position.distance_to(cam.global_position) if cam != null else 8.0
	var scale_limit: float = clampf((dist - 1.85) / 2.5, 0.0, 1.0)
	if _badge != null:
		var want: float = 1.0 if looking or is_spotting else 0.0
		_badge_pop = lerpf(_badge_pop, want, minf(1.0, delta * 10.0))
		if want == 0. and _badge_pop < .00001:
			_badge_pop = 0.
		var s: float = _badge_pop * (1.0 + sin(_time * 9.0) * 0.08 * alert_level + alert_level * 0.35)
		_badge.visible = s * scale_limit > 0.02
		if _badge.visible:
			_badge.scale = Vector3.ONE * maxf(0.01, s * scale_limit)
			_badge.position.y = 2.42 + hop_offset()

	if _status_label == null:
		return
	_status_label.visible = scale_limit > 0.08
	_status_label.scale = Vector3.ONE * maxf(0.01, scale_limit)
	if alert_level > 0.65:
		_status_label.text = "!"
		_status_label.modulate = Color(1.0, 0.32, 0.26)
		_status_label.position.y = 2.56 + sin(_time * 24.0) * 0.04 + hop_offset()
	elif alert_level > 0.20:
		_status_label.text = "?"
		_status_label.modulate = Color(1.0, 0.86, 0.26)
		_status_label.position.y = 2.52 + hop_offset()
	else:
		_status_label.text = ""


func hop_offset() -> float:
	return sin((1.0 - _hop) * PI) * 0.34 * _hop


func celebrate() -> void:
	_hop = 1.0
