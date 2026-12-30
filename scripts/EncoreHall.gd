extends Node3D

# Powder-pink laundrette on a moon. The central lost-and-found carousel
# splits the floor into a bubbling left/right bend and a moving scrubber lane.
const LIMITS := [Vector4(-10,0,.25,10.),Vector4(10,0,.25,10.),Vector4(0,-10,10.,.25),
	Vector4(0,10,10.,.25),Vector4(0,0,1.85,1.9),Vector4(0,-9.,3.45,1.14),
	Vector4(-8.92,0,1.02,1.9),Vector4(8.92,0,1.02,1.9)]
const FACE := Vector3(90,0,0)
const Kit = preload("res://scripts/MeshKit.gd")
const Details = preload("res://scripts/LocationDetails.gd")
const PAINT := {"shell":"fff3df","rose":"fd8cbc","sole":"c34273","peach":"f46952","edge":"442556",
	"water":"61cfc9","night":"171938","denim":"3271ac","berry":"8955ad","lime":"ffce4d"}
var d
var _drum_mesh := Kit.cyl(1.33,.27,64)
var _glass_rims := {}
var _washer: Array[Node3D] = []
var _pins: Array[Node3D] = []
var _foam: Node3D
var _brush: Node3D
var _brush_head: Node3D
var _sock: Node3D
var _dryer: Node3D
var _spin: Node3D
var _shield: Node3D
var _reduced := false
var _motion := ""
var _age := 0.
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _speed := Vector3.ZERO


func get_bounds() -> Array:
	return LIMITS


func _group(at: Vector3, parent: Node3D = null) -> Node3D:
	var node := Node3D.new()
	(parent if parent else self).add_child(node)
	node.position = at
	return node


func _rim(holder: Node3D, at: Vector3, r: float, w: float, ink: String, upright := true, segments := 64) -> void:
	var key := Vector3(r,w,segments)
	if not _glass_rims.has(key):
		var rim := TorusMesh.new()
		rim.inner_radius = r-w
		rim.outer_radius = r+w
		rim.rings = segments
		rim.ring_segments = 12 if w>.1 and segments>=64 else 8
		_glass_rims[key] = rim
	var ring: TorusMesh = _glass_rims[key]
	d.prim(ring,at,d.M(ink),FACE if upright else Vector3.ZERO,Vector3.ONE,holder)


func _drum(holder: Node3D, segments := 64) -> Node3D:
	d.prim(_drum_mesh,Vector3.ZERO,d.M("edge"),FACE,Vector3.ONE,holder)
	_rim(holder,Vector3(0,0,.13),1.14,.16,"shell",true,segments)
	_rim(holder,Vector3(0,0,.18),.96,.053,"neon",true,segments)
	var disc := _group(Vector3(0,0,.16),holder)
	for i in 8:
		var angle := PI*.25*i
		d.box(Vector3(cos(angle),sin(angle),0)*.68,Vector3(.28,.13,.08),d.M("denim"),.04,
			Vector3(0,0,45*i+24),disc)
	return disc


func build(decor) -> void:
	d = decor
	_reduced = GameProfile.setting("reduce_motion",false)
	for key in PAINT:
		d._mats[key] = VisualAssets.toon(Color(PAINT[key]),.43)
	d._mats["floor_encore"] = VisualAssets.toon(Color.WHITE, .46, {"tex":"res://assets/textures/encore_tile.png", "uv":Vector2(.45,.45), "triplanar":true, "rim":0.0})
	(d._mats["floor_encore"] as ShaderMaterial).set_shader_parameter("finish", 6)
	d._mats["neon"] = VisualAssets.glow(Color("7fffee"),1.15)
	d._mats["orange"] = VisualAssets.glow(Color("ffd84d"),1.21)
	d._mats["soap"] = VisualAssets.glass(Color("a0f6ff"),.32)
	d._mats["window_glass"] = VisualAssets.glass(Color("e6d4ff"),.13)
	d.collide(Vector3(0,-.2,0),Vector3(20,.4,20))
	for solid in LIMITS:
		d.collide(Vector3(solid.x,3,solid.y),Vector3(solid.z*2,6,solid.w*2))
	d.box(Vector3(0,-.15,0),Vector3(20,.3,20),d.M("floor_encore"))
	for i in 4:
		var wall := _group(Vector3.ZERO)
		wall.rotation.y = i*PI/2.
		d.box(Vector3(0,1.12,-10),Vector3(20,2.24,.5),d.M("rose"),.08,Vector3.ZERO,wall)
		d.box(Vector3(0,2.2,-9.73),Vector3(20,.2,.24),d.M("lime"),.04,Vector3.ZERO,wall)
		d.box(Vector3(0,6.55,-9.8),Vector3(20,.85,.5),d.M("berry"),.06,Vector3.ZERO,wall)
		var pane: MeshInstance3D = d.box(Vector3(0,4.28,-9.90),Vector3(19.2,3.92,.05),d.M("window_glass"),.01,Vector3.ZERO,wall)
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for x in [-9,-6,-3,0,3,6,9]:
			d.box(Vector3(x,4.2,-9.84),Vector3(.18,4.2,.28),d.M("shell"),.04,Vector3.ZERO,wall)
	_lunar_sky()
	for i in 2:
		var s := -1 if i == 0 else 1
		var machine := _group(Vector3(8.93*s,2.15,0))
		machine.rotation.y = -s*PI/2.
		d.box(Vector3.ZERO,Vector3(3.8,4.3,1.93),d.M("sole"),.22,Vector3.ZERO,machine)
		d.box(Vector3(0,0,.87),Vector3(3.65,4.1,.4),d.M("shell"),.13,Vector3.ZERO,machine)
		_washer.append(_drum(_group(Vector3(0,-.18,1.09),machine)))
		d.box(Vector3(0,1.54,1.07),Vector3(3.,.54,.17),d.M("edge"),.08,Vector3.ZERO,machine)
		for j in 4:
			d.cyl(Vector3(-1.+j*.34,1.54,1.17),.115,.09,d.M("neon"),FACE,-1.,machine)
		d._lettering(machine,Vector3(.8,1.54,1.19),"0%d"%(i+1),.34,Color.WHITE)
		_pin(Vector3(6*s,.054,0))
		for j in [-1,1]:
			for k in 3:
				var p := _group(Vector3(9.96*s,1.,j*(3.+2.3*k)))
				p.rotation.y = -s*PI/2.
				p.scale = Vector3.ONE*.65
				d.box(Vector3.ZERO,Vector3(3.2,3,.52),d.M("denim"),.16,Vector3.ZERO,p)
				_drum(_group(Vector3(0,0,.25),p),44)
	d.box(Vector3(0,2.43,-9.1),Vector3(7,4.86,2.1),d.M("berry"),.3)
	d.box(Vector3(0,2.22,-8.05),Vector3(6.36,3.2,.27),d.M("sole"),.35)
	d._lettering(self,Vector3(0,4.24,-8.01),"LUNAR LAUNDRY",.6,Color("fff3cb"))
	_dryer = _group(Vector3(0,2.16,-7.8))
	_drum(_dryer)
	Details.new().install(_dryer,"dryer")
	Details.new().install(self,"laundry")
	_pin(Vector3(0,.055,-4.8))
	d.box(Vector3(0,.52,0),Vector3(3.7,1.04,3.8),d.M("edge"),.28)
	_contact_shadow(Vector3.ZERO, 2.55)
	_spin = _group(Vector3(0,1.3,0))
	d.prim(Kit.cyl(1.83,.52,64),Vector3.ZERO,d.M("peach"),Vector3.ZERO,Vector3.ONE,_spin)
	_rim(_spin,Vector3.UP*.24,1.68,.06,"orange",false)
	for i in 9:
		var a := TAU*i/9.
		d.box(Vector3(1.08*cos(a),.46,1.08*sin(a)),Vector3(.86,.37,.47),d.M(["rose","shell","lime"][i%3]),.13,Vector3(0,-40*i,0),_spin)
	_foam = _group(Vector3(5.94,.02,2.85))
	d.box(Vector3.ZERO,Vector3(7.42,.02,1.68),d.M("denim"),.01,Vector3.ZERO,_foam)
	for i in 35:
		d.ball(Vector3((i%12)*.62-3.33,.07,sin(i*2.43)*.71),.23+(i%4)*.061,d.M("soap"),Vector3.ONE,_foam)
	_brush = _group(Vector3(-4.65,.5,2.85))
	_brush_head = _group(Vector3.ZERO,_brush)
	d.prim(Kit.cyl(.89,.41,48),Vector3.ZERO,d.M("peach"),Vector3.ZERO,Vector3.ONE,_brush_head)
	for i in 12:
		var a := TAU*i/12.
		d.cyl(Vector3(.71*cos(a),-.23,.71*sin(a)),.18,.47,d.M("shell"),Vector3.ZERO,-1.,_brush_head)
	for i in [-1,1]:
		d.ball(Vector3(i*.26,.24,.51),.185,d.M("shell"),Vector3.ONE,_brush)
		d.ball(Vector3(i*.26,.25,.645),.091,d.M("edge"),Vector3.ONE,_brush)
	_shield = _group(Vector3.ZERO)
	_rim(_shield,Vector3.ZERO,.84,.036,"neon",false)
	_sock = _group(Vector3(0,1.6,5))
	d.prim(Kit.sphere(.68,48),Vector3.ZERO,d.M("soap"),Vector3.ZERO,Vector3.ONE,_sock)
	d.cyl(Vector3(0,.12,0),.19,.68,d.M("rose"),Vector3.ZERO,-1.,_sock)
	d.cyl(Vector3(0,.43,0),.228,.14,d.M("shell"),Vector3.ZERO,-1.,_sock)
	d.cyl(Vector3(0,.28,0),.196,.063,d.M("lime"),Vector3.ZERO,-1.,_sock)
	d.ball(Vector3(.12,-.24,0),.21,d.M("rose"),Vector3(1.65,1.,1.),_sock)
	d.ball(Vector3(.38,-.24,0),.165,d.M("lime"),Vector3.ONE,_sock)
	for x in [-.073,.073]:
		d.ball(Vector3(x,.05,.18),.036,d.M("edge"),Vector3.ONE,_sock)
	for part in _sock.find_children("*","GeometryInstance3D",true,false):
		part.layers = 16
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hero_props()
	VfxManager.spawn_laundry_bubbles(self)


func _lunar_sky() -> void:
	# Custom pastel-plum lunar twilight skybox with Milky Way ribbon and twinkling stars.
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = Shader.new()
	sky_mat.shader.code = """
shader_type spatial;
render_mode cull_front, unshaded, fog_disabled;
varying vec3 p;
void vertex(){ p = VERTEX; }
void fragment(){
	vec3 d = normalize(p);
	float horizon = 1.0 - smoothstep(-0.08, 0.52, d.y);
	vec3 col = mix(vec3(0.06, 0.04, 0.16), vec3(0.24, 0.12, 0.34), horizon);
	float ribbon = d.y - 0.24 * d.x + 0.18 * sin(2.6 * d.z);
	col += vec3(0.26, 0.10, 0.24) * exp(-9.0 * ribbon * ribbon);
	col += vec3(0.08, 0.20, 0.28) * exp(-14.0 * (ribbon + 0.16) * (ribbon + 0.16));
	float glow_low = exp(-12.0 * abs(d.y + 0.04));
	col += vec3(0.22, 0.10, 0.18) * glow_low;
	ALBEDO = col;
}"""
	var sky: MeshInstance3D = d.prim(Kit.sphere(52., 44), Vector3.ZERO, sky_mat, Vector3.ZERO, Vector3.ONE, self)
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Dense twinkling starfield + cross-sparkle bright stars
	var rng := RandomNumberGenerator.new()
	rng.seed = 40491
	var star_mesh := Kit.sphere(1., 6)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star_mesh
	mm.instance_count = 320
	for i in 320:
		var dir := Vector3(rng.randf_range(-1., 1.), rng.randf_range(-0.05, 0.92), rng.randf_range(-1., 1.)).normalized()
		var r := rng.randf_range(0.045, 0.12)
		var pos := dir * rng.randf_range(24.0, 38.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * r), pos))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = d.M("orange")
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)
	# Cel-shaded cratered pastel butter-moon + glowing pastel rose ring + distant mint moonlet
	var moon_mat := ShaderMaterial.new()
	moon_mat.shader = Shader.new()
	moon_mat.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
varying vec3 sp;
void vertex(){ sp = normalize(VERTEX); }
void fragment(){
	vec3 n = normalize(NORMAL);
	float ndl = dot(normalize(sp), normalize(vec3(0.45, 0.72, 0.52)));
	vec3 base = mix(vec3(0.95, 0.72, 0.36), vec3(1.0, 0.91, 0.58), smoothstep(-0.12, 0.08, ndl));
	float c1 = 1.0 - smoothstep(0.18, 0.24, length(sp - normalize(vec3(0.35, 0.22, 0.88))));
	float c2 = 1.0 - smoothstep(0.11, 0.16, length(sp - normalize(vec3(-0.32, -0.18, 0.90))));
	float c3 = 1.0 - smoothstep(0.09, 0.13, length(sp - normalize(vec3(0.08, -0.45, 0.86))));
	float crater = clamp(c1 + c2 + c3, 0.0, 1.0);
	base = mix(base, vec3(0.84, 0.56, 0.34), crater * 0.42);
	float limb = 1.0 - smoothstep(0.05, 0.46, dot(n, VIEW));
	ALBEDO = base + vec3(0.28, 0.18, 0.26) * limb;
}"""
	var moon := _group(Vector3(-8.5, 9.2, -26.0))
	var moon_body: MeshInstance3D = d.prim(Kit.sphere(4.2, 64), Vector3.ZERO, moon_mat, Vector3.ZERO, Vector3.ONE, moon)
	moon_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rim(moon, Vector3.ZERO, 6.0, 0.24, "rose", false, 96)
	_rim(moon, Vector3.ZERO, 6.55, 0.09, "neon", false, 96)
	moon.rotation_degrees = Vector3(16.0, 0.0, -18.0)
	var moonlet: MeshInstance3D = d.prim(Kit.sphere(1.65, 36), Vector3(16.5, 7.6, -24.0), d.M("water"), Vector3.ZERO, Vector3.ONE, self)
	moonlet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _contact_shadow(at: Vector3, radius: float) -> void:
	var pad := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	pad.mesh = plane
	pad.position = Vector3(at.x, 0.016, at.z)
	pad.layers = 16
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = Kit.sprite_tex("soft")
	mat.albedo_color = Color(0.22, 0.09, 0.28, 0.48)
	pad.material_override = mat
	add_child(pad)


func _place_glb(res_path: String, at: Vector3, rot_deg := Vector3.ZERO, sc := Vector3.ONE, parent: Node3D = null) -> Node3D:
	var inst: Node3D = VisualAssets.instantiate_glb(res_path)
	if not inst:
		return null
	VisualAssets.cartoon_cast(inst)
	inst.position = at
	inst.rotation_degrees = rot_deg
	inst.scale = sc
	(parent if parent else self).add_child(inst)
	return inst


func _hero_props() -> void:
	# Oversized retro detergent jugs in non-walkable corners + a spinning mini jug on the carousel.
	for spec in [
		[Vector3(-8.45, 0.0, -8.35), Vector3(0, 35, 0), Vector3.ONE * 0.95],
		[Vector3(8.45, 0.0, -8.35), Vector3(0, -140, 0), Vector3.ONE * 0.95],
		[Vector3(-8.45, 0.0, 8.35), Vector3(0, 125, 0), Vector3.ONE * 0.90],
		[Vector3(8.45, 0.0, 8.35), Vector3(0, -55, 0), Vector3.ONE * 0.90],
	]:
		_place_glb("res://assets/models/encore_detergent_jug.glb", spec[0], spec[1], spec[2])
		_contact_shadow(spec[0], 0.95)
	_place_glb("res://assets/models/encore_detergent_jug.glb", Vector3(0, 0.26, 0), Vector3(0, 20, 0), Vector3.ONE * 0.56, _spin)
	# Retro framed laundrette rules posters along north & south walls.
	var sign_mat: StandardMaterial3D = VisualAssets.make_poster_mat("res://assets/textures/poster_laundry_rules.png")
	for pspec in [
		[Vector3(-5.55, 2.95, -9.68), 0.0, 1.55],
		[Vector3(5.55, 2.95, -9.68), 0.0, 1.55],
		[Vector3(0.0, 2.95, 9.68), 180.0, 1.65],
	]:
		var holder := _group(pspec[0])
		holder.rotation_degrees.y = float(pspec[1])
		var sz: float = float(pspec[2])
		d.box(Vector3.ZERO, Vector3(sz + 0.14, sz + 0.14, 0.06), d.M("edge"), 0.03, Vector3.ZERO, holder)
		var qm := QuadMesh.new()
		qm.size = Vector2(sz, sz)
		var face: MeshInstance3D = d.prim(qm, Vector3(0, 0, 0.036), sign_mat, Vector3.ZERO, Vector3.ONE, holder)
		face.layers = 16
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _pin(at: Vector3) -> void:
	var pin := _group(at)
	_rim(pin,Vector3.ZERO,1.65,.07,"orange",false)
	_rim(pin,Vector3.ZERO,1.46,.024,"edge",false)
	_pins.append(pin)


func suds(pos: Vector3) -> void:
	VfxManager.spawn_comic_burst(self,pos+Vector3.UP,Color("9af8ff"),20)
	VfxManager.ring_pop(self,pos+Vector3.UP*.2,Color("c4fff0"),1.74,.35,1,false)


func play_action(m, event: String) -> void:
	_motion = event
	_age = 0.
	_from = _sock.position
	_speed = Vector3.ZERO
	match event:
		"spin": _to = Vector3(7.45*m.side,2,0)
		"finish","miss": _to = _dryer.position+Vector3(1.24*signf(m.aim_error()) if event=="miss" else 0.,0,.16)
		_: _to = _from
	suds(_from)


func animate(m,delta: float) -> void:
	var t: float = m.game.elapsed_sec
	_age += delta
	_foam.position.x = 5.94*m._foam_lane
	_brush.position.x = m.brush_x()
	_shield.visible = m.shield > 0.
	_shield.position = m.game.rig.position + Vector3.UP*.35
	if not _reduced:
		_spin.rotation.y = t*.33
		_brush_head.rotation.y = t*5.
	for i in 2:
		_pins[i].visible = m.step==1
		if not _reduced:
			_washer[i].rotation.z -= delta*(13. if _motion=="spin" and signf(_to.x)==i*2-1 else 1.)
	_pins[2].visible = m.step == 2
	if _motion != "finish" and _motion != "miss":
		_dryer.position.x = m.mouth().x
	if m.step == 0:
		_sock.position = m.loose_sock()
		_sock.rotation.z = .32*sin(t)
		return
	var body = m.game.rig
	var grip: Vector3 = body.position + body.global_basis*Vector3(.61,1.53+body.height_offset,-1.12)
	if _motion in ["finish","miss","spin"]:
		var alpha := minf(1.,_age/.57)
		_sock.position = _from.lerp(_to,alpha)+Vector3.UP*(alpha*(1.-alpha)*3.4)
		_sock.rotation.z = alpha*TAU if not _reduced else .0
		if alpha >= 1.:
			suds(_to)
			_sock.visible = _motion != "finish"
			_motion = ""
		return
	# A damped spring makes the bubble lag the jacket on sharp turns.
	if m.step < 3:
		var dt := minf(delta,1./30.)
		_speed += ((grip-_sock.position)*49.-_speed*10.)*dt
		_sock.position += _speed*dt
		_sock.rotation.z = clampf(_speed.x*.085,-.62,.62) if not _reduced else .0
		_sock.scale = Vector3.ONE*.46
		_motion = ""
