extends Node3D

## Obstacles live in the head-only world, never in the shuttered boot layer.
## All three meshes share the Blender source and one painted finish.
const Kit = preload("res://scripts/MeshKit.gd")
var _moving: Array[MeshInstance3D] = []
var _trail: Array[MeshInstance3D] = []
var _shape: MeshInstance3D
var _flight: MeshInstance3D
var _arc: Tween
var _tint := StandardMaterial3D.new()
var _mode := -1
var _stripe := StandardMaterial3D.new()
var _dash := Kit.rounded_box(Vector3(.33,.018,.085),.008,1)
var _tape := Kit.rounded_box(Vector3(1.,.032,.155),.014,2)
var _tube := Kit.cyl(.052,1.,14)
var _ring := TorusMesh.new()


func _ready() -> void:
	name = "CrossingProps"
	hide()
	var models := VisualAssets.instantiate_glb("res://assets/models/mishap_props.glb")
	var paint := VisualAssets.cartoon_paint(Color.WHITE,true,.31)
	for key in ["Melon","Cooler","Duck"]:
		var source := models.find_child(key,true,false) as MeshInstance3D
		var part := MeshInstance3D.new()
		add_child(part)
		part.mesh = source.mesh
		part.material_override = paint
		part.name = key
		part.layers = 16
		part.hide()
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_moving.append(part)
	models.free()
	_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stripe.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.inner_radius = .125
	_ring.outer_radius = .158
	_ring.rings = 20
	_ring.ring_segments = 8
	for i in 11:
		var marker := MeshInstance3D.new()
		add_child(marker)
		marker.mesh = _dash
		marker.material_override = _tint
		marker.layers = 16
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_trail.append(marker)


func present(card: int) -> void:
	cancel_flight()
	_mode = card
	for i in _trail.size():
		var dot := _trail[i]
		dot.mesh = {2:_tape,5:_tube,8:_ring}.get(card,_dash)
		dot.material_override = _stripe if card%3==2 and i%3==1 else _tint
		dot.scale = Vector3.ONE
		dot.rotation = Vector3.ZERO
	_stripe.albedo_color = Color("ffe7a5") if card==2 else (Color("224375") if card==5 else Color("ffe0ff"))
	for m in _moving:
		m.hide()
	if card%3 == 1:
		_shape = _moving[card/3]
		_shape.show()
		_shape.scale = Vector3.ONE * [1.08,1.19,1.26][card/3]
	elif card%3 == 0:
		hide()
		return
	show()


func _pose_crossing(state, intensity: float) -> void:
	var t: float = state.age
	var p: Vector3 = state.crossing_point()
	p.y = [.58,.54,1.34][_mode/3]
	if _mode == 1:
		_shape.rotation = Vector3(-.23,0.,-state.side*t*5.)
		p.y += absf(sin(t*5.))*.13*intensity
	elif _mode == 4:
		_shape.rotation = Vector3(0.,state.side*.54,sin(t*15.)*.06*intensity)
	else:
		p.y += sin(t*4.)*.23*intensity
		_shape.rotation = Vector3(-.07,state.side*.36,-.21*state.side+sin(t*7.)*.11*intensity)
	_shape.global_position = p


func _can_fly(game, round_id: int) -> bool:
	return (NetworkManager.local_role == 0 and game._in_round(round_id)
		and not game.rig.reduce_motion and not game.reviewing and not game.hud.inspection.visible)


func deflect(state) -> void:
	cancel_flight()
	if _mode not in [1,4,7] or _mode != state.card or not _can_fly(state.game,state.game.match_seed):
		return
	# A remote save may land between two animation frames. Sample the same
	# crossing at the accepted time, then detach from the vanishing lane.
	_pose_crossing(state,1.)
	_flight = MeshInstance3D.new()
	_flight.name = "Deflection"
	_flight.mesh = _shape.mesh
	_flight.material_override = _shape.material_override
	_flight.layers = 16
	_flight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(_flight)
	_flight.global_transform = _shape.global_transform
	var index := _mode / 3
	var sample := _fly.bind(state.game,state.game.match_seed,_shape.global_transform,-state.axis,index)
	_arc = create_tween()
	_arc.tween_method(sample,0.,1.,[.78,.69,.88][index])
	_arc.finished.connect(cancel_flight)


func _fly(t: float, game, round_id: int, start: Transform3D, back: Vector3, index: int) -> void:
	if not _can_fly(game,round_id):
		cancel_flight()
		return
	# The cooler barely tumbles, the melon rolls backwards, the duck floats.
	var lift: float = [2.24,1.62,2.18][index]
	var travel: float = [5.7,5.,6.2][index]
	var pos := start.origin + back*travel*t + Vector3.UP*4.*lift*t*(1.-t)
	var turn: float = [1.24,.68,1.02][index]*TAU*t
	var spin := Basis((Vector3.UP.cross(back)+Vector3.UP*.15).normalized(),turn)
	var size := 1.-.995*smoothstep(.7,1.,t)
	_flight.global_transform = Transform3D((spin*start.basis).scaled(Vector3.ONE*size),pos)


func cancel_flight() -> void:
	if _arc and _arc.is_running():
		_arc.kill()
	_arc = null
	if is_instance_valid(_flight):
		_flight.hide()
		_flight.queue_free()
	_flight = null


func _exit_tree() -> void:
	cancel_flight()


func animate(state, dt: float) -> void:
	var rig = state.game.rig
	var t: float = state.age
	var intensity := .25 if rig.reduce_motion else 1.
	state._ripples -= dt
	var color := Color(state.COLORS[_mode])
	if _mode%3 == 0:
		if state._ripples <= 0. and not rig.reduce_motion:
			state._ripples = .52
			var p: Vector3 = rig.position + Vector3.UP*1.65 - rig.global_basis.z*.9
			VfxManager.burst(state.game,p,color,5,"star",.055,1.,16,.38,.7)
		return
	show()
	_tint.albedo_color = color
	if _mode%3 == 1:
		_pose_crossing(state,intensity)
		for i in _trail.size():
			var dot := _trail[i]
			dot.global_position = state.origin+state.axis*(i-5)*.61+Vector3.UP*.067
			dot.rotation.y = atan2(-state.axis.z,state.axis.x)
			dot.scale = Vector3.ONE*(1.25 if i==5 else 1.)
	else:
		# A ribbon, a flexible pipe or pulses of light. Link the endpoints
		# so the arc stays continuous under tension, even during a turn.
		var start: Vector3 = rig.position + Vector3.UP*(1.62+rig.height_offset) - rig.global_basis.z*1.03
		var right: Vector3 = rig.global_basis.x*state.side
		var forward: Vector3 = -rig.global_basis.z
		var slack: float = 1.-state.count()*.24
		var a := start + right*.24
		for i in _trail.size():
			var dot := _trail[i]
			var u := (i+1.)/_trail.size()
			var wave := sin(u*9.-t*7.)*sin(u*PI)*intensity*slack
			var b := start + forward*u*1.65 + right*(.24+u*2.3)
			if _mode == 8:
				b.y += u*2.12
				var size := (1.+u*.81+sin(u*11.-t*8.)*.16*intensity)*slack
				dot.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,(b-a).normalized())).scaled(Vector3.ONE*size),b)
			elif _mode == 5:
				b.y += wave*.28+u*.26
				var segment := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
				dot.global_transform = Transform3D(segment*Basis.from_scale(Vector3(1.,a.distance_to(b)+.008,1.)),(a+b)*.5)
			else:
				b.y -= .54*u+wave*.12
				var segment := Basis.looking_at((b-a).normalized(),Vector3.UP)*Basis(Vector3.UP,PI*.5)
				dot.global_transform = Transform3D(segment*Basis.from_scale(Vector3(a.distance_to(b)+.006,1.,1.)),(a+b)*.5)
			a = b
