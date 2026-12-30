extends Node3D

## A single winding cold chain. These same solids drive physics and the
## receiver in the suit. Mechanical hazards use shared mission time.
const BOUNDS := [
	Vector4(-13.25,0,.25,13.5),Vector4(13.25,0,.25,13.5),
	Vector4(0,-13.25,13.,.25),Vector4(0,13.25,13.,.25),
	Vector4(-.5,4.5,4.5,8.5),
	Vector4(-12,1.5,1,11.5),Vector4(11.5,1.5,1.5,11.5),
	Vector4(0,-11.5,13,1.5),Vector4(7,12,3,1)
]
const PADS := [Vector3(-8,0,-7),Vector3(7,0,-7),Vector3(7,0,8)]
const FORWARD := Vector3(90,0,0)
const SIDE := Vector3(0,0,90)
const MeshKit = preload("res://scripts/MeshKit.gd")
const SWATCHES := {
	"ice":"9fd3eb","snow":"e6f7fe","frost":"b6dfed","slate":"4679a0",
	"beam":"234666","dark":"192d49","orange":"ff833b","gold":"ffc633",
	"mint":"24bfbc","blue":"348fdf","red":"f54452","grape":"786aba"
}
var d
var _batch := {}
var _lamps: Array[StandardMaterial3D] = []
var _bars: Array[Node3D] = []
var _arrows: Array[Node3D] = []
var _fan_rotors: Array[Node3D] = []
var _markers: Array[Node3D] = []
var _trolley: Node3D
var _hook: Node3D
var _crate: Node3D
var _wheel: Node3D
var _needle: Node3D
var _charge: Node3D
var _piston: Node3D
var _press_color: StandardMaterial3D
var _steam: Node3D
var _vent_color: StandardMaterial3D
var _slide: Node3D
var _parcel: Node3D
var _shutter: Node3D
var _moving := true
var _state := Vector3i(-1,-1,-1)
var _press_down := false
var _actuator: Tween
var _machine: Tween


func build(decor) -> void:
	d = decor
	_moving = not GameProfile.setting("reduce_motion",false)
	for key in SWATCHES:
		d._mats[key] = VisualAssets.toon(Color(SWATCHES[key]),.56)
	d._mats["floor_frost"] = VisualAssets.toon(Color.WHITE, .54, {"tex":"res://assets/textures/frost_floor.png", "uv":Vector2(.35,.35), "triplanar":true, "rim":0.0})
	(d._mats["floor_frost"] as ShaderMaterial).set_shader_parameter("finish", 4)
	d._mats["strip"] = VisualAssets.glow(Color("caffff"),1.5)
	d._mats["guide"] = VisualAssets.glow(Color("ffae36"),1.33)
	d._mats["rime"] = VisualAssets.glow(Color("93ecff"),1.24)
	d.collide(Vector3(0,-.28,0),Vector3(27,.56,27))
	for footprint in BOUNDS:
		d.collide(Vector3(footprint.x,3.7,footprint.y),Vector3(footprint.z*2.,7.4,footprint.w*2.))
	_shell()
	_storage()
	_ice_belt()
	_air_curtain()
	_press()
	_stations()
	_crane()
	_pump()
	_dock()
	_hero_props()
	_flush()
	VfxManager.spawn_frost_flakes(self)
	sync(0,0,0.,false,false,0.)


func _place_glb(res_path: String, at: Vector3, rot_deg := Vector3.ZERO, sc := Vector3.ONE) -> Node3D:
	var inst: Node3D = VisualAssets.instantiate_glb(res_path)
	if not inst:
		return null
	VisualAssets.cartoon_cast(inst)
	inst.position = at
	inst.rotation_degrees = rot_deg
	inst.scale = sc
	add_child(inst)
	return inst


func _contact_shadow(at: Vector3, radius: float) -> void:
	var pad := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	pad.mesh = plane
	pad.position = Vector3(at.x, 0.018, at.z)
	pad.layers = 16
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = MeshKit.sprite_tex("soft")
	mat.albedo_color = Color(0.08, 0.14, 0.28, 0.52)
	pad.material_override = mat
	add_child(pad)


func _frost_window(at: Vector3, yaw: float) -> void:
	var holder := _group(at, yaw)
	var pane_mat := VisualAssets.glow(Color("b6f0ff"), 1.08)
	d.box(Vector3.ZERO, Vector3(3.6, 1.48, 0.18), d.M("beam"), 0.05, Vector3.ZERO, holder)
	var glass: MeshInstance3D = d.box(Vector3(0, 0, 0.06), Vector3(3.26, 1.18, 0.06), pane_mat, 0.02, Vector3.ZERO, holder)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mx in [-0.82, 0.82]:
		d.box(Vector3(mx, 0, 0.09), Vector3(0.11, 1.24, 0.09), d.M("beam"), 0.02, Vector3.ZERO, holder)
	d.box(Vector3(0, 0, 0.09), Vector3(3.32, 0.10, 0.09), d.M("beam"), 0.02, Vector3.ZERO, holder)
	_ice(holder.to_global(Vector3(0, -0.74, 0.18)), 3.2, absf(yaw) < 45.0)
	var sh: Shader = VisualAssets.get_shader("res://shaders/sunbeam.gdshader")
	if sh != null:
		var bmat := ShaderMaterial.new()
		bmat.shader = sh
		bmat.set_shader_parameter("beam_color", Color(0.68, 0.92, 1.0))
		bmat.set_shader_parameter("intensity", 0.065)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.85
		cm.bottom_radius = 1.45
		cm.height = 5.4
		cm.radial_segments = 16
		cm.cap_top = false
		cm.cap_bottom = false
		var beam := MeshInstance3D.new()
		beam.mesh = cm
		beam.position = Vector3(0.0, -2.0, 1.9)
		beam.rotation_degrees = Vector3(-38.0, 0.0, 0.0)
		beam.layers = 16
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.material_override = bmat
		holder.add_child(beam)


func _hero_props() -> void:
	# High frosted arctic clerestory windows break up the cold-room walls with natural icy shafts.
	for wspec in [
		[Vector3(-12.96, 5.42, -5.4), 90.0],
		[Vector3(-12.96, 5.42, 2.7), 90.0],
		[Vector3(12.96, 5.42, -5.4), -90.0],
		[Vector3(12.96, 5.42, 2.7), -90.0],
	]:
		_frost_window(wspec[0], float(wspec[1]))
	# Wall-mounted cryo turbines high along the corridor walls (above player clearance).
	for spec in [
		[Vector3(-12.92, 4.35, -3.5), Vector3(0, 90, 0), Vector3.ONE * 0.92],
		[Vector3(-12.92, 4.35, 5.5), Vector3(0, 90, 0), Vector3.ONE * 0.92],
		[Vector3(12.92, 4.35, -3.5), Vector3(0, -90, 0), Vector3.ONE * 0.92],
		[Vector3(12.92, 4.35, 4.5), Vector3(0, -90, 0), Vector3.ONE * 0.92],
	]:
		_place_glb("res://assets/models/frost_turbine.glb", spec[0], spec[1], spec[2])
	# Sculpted cryo-storage canisters in non-walkable corner equipment alcoves + grounding contact shadows.
	for spec in [
		[Vector3(-10.8, 0.0, -9.85), Vector3(0, 28, 0), Vector3.ONE * 0.95],
		[Vector3(10.1, 0.0, -9.85), Vector3(0, -28, 0), Vector3.ONE * 0.95],
		[Vector3(-10.8, 0.0, 11.15), Vector3(0, 150, 0), Vector3.ONE * 0.92],
		[Vector3(10.1, 0.0, 11.15), Vector3(0, -150, 0), Vector3.ONE * 0.92],
	]:
		_place_glb("res://assets/models/frost_cryo_pod.glb", spec[0], spec[1], spec[2])
		_contact_shadow(spec[0], 0.95)
	# Framed vector-ink safety signs along the cold-room walls & central spine.
	var sign_mat: StandardMaterial3D = VisualAssets.make_poster_mat("res://assets/textures/poster_frost_warn.png")
	for pspec in [
		[Vector3(-3.6, 2.55, -11.12), 0.0, 1.55],
		[Vector3(2.4, 2.55, -11.12), 0.0, 1.55],
		[Vector3(-3.58, 2.55, 0.4), -90.0, 1.45],
		[Vector3(2.58, 2.55, 4.2), 90.0, 1.45],
	]:
		var holder := _group(pspec[0], float(pspec[1]))
		var sz: float = float(pspec[2])
		d.box(Vector3.ZERO, Vector3(sz + 0.14, sz + 0.14, 0.06), d.M("beam"), 0.03, Vector3.ZERO, holder)
		var qm := QuadMesh.new()
		qm.size = Vector2(sz, sz)
		var face: MeshInstance3D = d.prim(qm, Vector3(0, 0, 0.036), sign_mat, Vector3.ZERO, Vector3.ONE, holder)
		face.layers = 16
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Repeated geometry is submitted in batches. Moving parts use individual
# nodes so switches, hooks and gauges never need per-frame mesh rebuilds.
func _group(at: Vector3, yaw := 0., parent: Node3D = null) -> Node3D:
	var group := Node3D.new()
	(parent if parent else self).add_child(group)
	group.position = at
	group.rotation_degrees.y = yaw
	return group


func _stamp(key: String, pos: Vector3, size: Vector3, rot: Vector3, shape := "cube") -> void:
	var tag := key+"_"+shape
	if not _batch.has(tag):
		var mesh: Mesh
		match shape:
			"pill":
				var cylinder := MeshKit.cyl(1.,1.,28)
				cylinder.rings = 0
				mesh = cylinder
			"oval": mesh = MeshKit.sphere(1.,24)
			"spike": mesh = MeshKit.cyl(.03,1.,8,1.)
			"soft": mesh = MeshKit.rounded_box(Vector3.ONE,.055,1)
			_: mesh = BoxMesh.new()
		_batch[tag] = [mesh,d.M(key),[]]
	var basis := Basis.from_euler(rot*PI/180.) * Basis.from_scale(size)
	_batch[tag][2].append(Transform3D(basis,pos))


func _flush() -> void:
	for group in _batch.values():
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = group[0]
		instances.instance_count = group[2].size()
		for i in instances.instance_count:
			instances.set_instance_transform(i,group[2][i])
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.layers = 1
		batch.material_override = group[1]
		add_child(batch)
	_batch.clear()


func _box(at: Vector3,size: Vector3,ink: String,rot := Vector3.ZERO) -> void:
	_stamp(ink,at,size,rot)


func _soft(at: Vector3,size: Vector3,ink: String,rot := Vector3.ZERO) -> void:
	_stamp(ink,at,size,rot,"soft")


func _pipe(at: Vector3,r: float,h: float,ink: String,rot := Vector3.ZERO) -> void:
	_stamp(ink,at,Vector3(r,h,r),rot,"pill")


func _ring(at: Vector3,radius: float,width: float,mat: Material,rot := Vector3.ZERO,parent: Node3D = null) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = radius-width*.5
	torus.outer_radius = radius+width*.5
	torus.rings = 64 if radius>.45 else 48
	torus.ring_segments = 12 if width>.1 else 8
	d.prim(torus,at,mat,rot,Vector3.ONE,parent if parent else self)


func get_bounds() -> Array:
	return BOUNDS


func _shell() -> void:
	_box(Vector3(0,-.155,0),Vector3(27,.25,27),"beam")
	var floor_plate := BoxMesh.new()
	floor_plate.size = Vector3(26.95,.08,26.95)
	d.prim(floor_plate,Vector3(0,-.04,0),d.M("floor_frost"),Vector3.ZERO,Vector3.ONE,self)
	_box(Vector3(0,7.68,0),Vector3(27,.3,27),"slate")
	for s in [-1.,1.]:
		_box(Vector3(13.25*s,3.8,0),Vector3(.5,7.6,27),"frost")
		_box(Vector3(0,3.8,13.25*s),Vector3(26,7.6,.5),"frost")
	for i in range(-2,3):
		var at := 5.4*i
		for h in [6.48,7.31]:
			_box(Vector3(0,h,at),Vector3(26,.18,.3),"beam")
		for j in range(-9,10):
			_box(Vector3(j*1.36,6.9,at),Vector3(1.6,.124,.13),"slate",Vector3(0,0,29*(-1 if j%2 else 1)))
		for x in [-8.,-.5,7.]:
			_box(Vector3(x,6.28,at),Vector3(3.48,.22,.52),"beam")
			_box(Vector3(x,6.16,at),Vector3(3.19,.073,.38),"strip")
		for x in [-10.2,-5.83,4.83,9.2]:
			_pipe(Vector3(x,5.92,at),.245,.24,"orange",FORWARD)
			_box(Vector3(x,6.19,at),Vector3(.11,.61,.14),"dark")
	for x in [-10.2,-5.83,4.83,9.2]:
		_pipe(Vector3(x,5.92,0),.18,26,"ice",FORWARD)
	for x in [-8.,7.]:
		for z in [-7.,1.,8.]:
			d.omni(Vector3(x,4.0,z),Color("b6f2ff"),1.24,7.6)
		for s in [-1.,1.]:
			for z in [-2.6,1.5,5.6,9.7]:
				_box(Vector3(x+s*2.68,.006,z),Vector3(.17,.012,4.),"slate")
				_box(Vector3(x+s*2.68,.013,z),Vector3(.069,.005,3.92),"snow")
	for s in [-1.,1.]:
		_box(Vector3(-.5,.009,-7.+2.6*s),Vector3(9.,.018,.11),"slate")
	for i in 3:
		var tint := VisualAssets.glow(Color("305679"),1.)
		_lamps.append(tint)
		var stride: Vector3 = [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK][i]
		for m in [2.42,3.24,4.06]:
			var p: Vector3 = PADS[i]-stride*m+Vector3.UP*.026
			for s in [-1.,1.]:
				var span: Vector3 = Vector3(-stride.z,0,stride.x)*s
				var leg: MeshInstance3D = d.box(p+span*.27-stride*.18,Vector3(.73,.025,.14),tint,.008,Vector3(0,-34.*s-90.*i,0),self)
				leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ice(at: Vector3, width: float, along_x := true) -> void:
	var axis := Vector3.RIGHT if along_x else Vector3.BACK
	var count := ceili(width*4.)
	_soft(at,Vector3(width,.16,.45) if along_x else Vector3(.45,.16,width),"snow")
	for i in count:
		var r := .09+.057*sin(2.*i)
		var h := .16+absf(sin(i*4.4))*.30+(.32 if i%4==0 else 0.)
		var p := at+axis*width*((i+.5)/count-.5)
		_stamp("snow",p-Vector3.UP*h*.5,Vector3(r,h,r),Vector3.ZERO,"spike")


func _storage() -> void:
	# All machinery faces the actual route. The two faces of the central
	# spine are independent banks separated by a pipe chase.
	_box(Vector3(-.5,2.5,4.7),Vector3(6.1,5.,16.6),"beam")
	_box(Vector3(-.5,2.5,-11.68),Vector3(25.,5.0,1.02),"slate")
	for x in [-11.92,-4.08,3.08,10.92]:
		var yaw := 90. if x in [-11.92,3.08] else -90.
		var outward := Vector3.RIGHT if yaw>0 else Vector3.LEFT
		var start_z := -8. if absf(x)>8 else -2.
		var count := 7 if absf(x)>8 else 5
		for column in count:
			var origin := Vector3(x,0,start_z+column*3.)
			_box(origin-outward*.87+Vector3.UP*2.69,Vector3(.13,5.38,3.05),"slate")
			for side in [-1.,1.]:
				_box(origin+outward*.79+Vector3(0,2.65,side*1.45),Vector3(.22,5.3,.098),"beam")
				_box(origin+outward*.79+Vector3(0,.307,side*1.45),Vector3(.29,.61,.135),"gold")
			for level in 3:
				var p := origin+Vector3.UP*(.18+level*1.68)
				_box(p,Vector3(1.75,.20,3.),"beam")
				_box(p+outward*.88,Vector3(.052,.11,2.68),"orange")
				if column%4==2 and level!=0:
					for n in [-1,0,1]:
						var barrel := p+Vector3(0,.78,n*.86)
						_pipe(barrel,.381,1.34,"mint" if level==1 else "gold")
						for h in [-.58,0.,.58]:
							_pipe(barrel+Vector3.UP*h,.404,.073,"dark")
						_pipe(barrel+Vector3.UP*.649,.391,.049,"steel")
						_pipe(barrel+Vector3.UP*.51,.387,.047,"ice")
				else:
					for n in [-1,1]:
						var crate := p+Vector3(0,.82,n*.681)
						var tint: String = ["blue","snow","slate","mint","orange"][(level+column*3+n+7)%5]
						_soft(crate,Vector3(1.47,1.32,1.31),tint)
						# Lid lip, weather seal and buckles share the rack's instance batches.
						_box(crate+Vector3.UP*.49,Vector3(1.49,.052,1.305),"beam")
						_box(crate+Vector3.UP*.537,Vector3(1.485,.045,1.3),"frost")
						for m in [-1.,1.]:
							_box(crate+Vector3(0,0,m*.462),Vector3(1.52,1.37,.083),"beam")
							var clasp := crate+outward*.766+Vector3(0,.32,m*.462)
							_box(clasp,Vector3(.062,.195,.153),"steel")
							_box(clasp+outward*.038,Vector3(.026,.088,.088),"dark")
						_box(crate+outward*.737,Vector3(.044,.313,.565),"snow")
						_box(crate+outward*.763,Vector3(.023,.164,.417),"dark")
						_box(crate+outward*.788+Vector3.UP*.056,Vector3(.059,.071,.409),"steel")
						for j in [-1.,1.]:
							_box(crate+outward*.734+Vector3(0,-.385+j*.067,0),Vector3(.026,.044,.62),"beam")
						_box(crate-Vector3.UP*.674,Vector3(1.56,.095,1.32),"steel")
			_box(origin+Vector3.UP*5.21,Vector3(1.76,.24,3.),"beam")
			if column%2==0:
				_ice(origin+outward*.75+Vector3.UP*5.34,2.94,false)
	for x in [-3.28,3.28]:
		_fan(Vector3(x,3.39,-10.6),0.,1.)
		_fan(Vector3(x-.5,3.4,-3.39),180.,.92)
	_fan(Vector3(-8.,3.42,12.49),180.,1.5)
	_box(Vector3(-8.,.87,12.8),Vector3(5.9,1.74,.39),"slate")
	_box(Vector3(-.5,2.31,-3.76),Vector3(8.9,4.62,.55),"slate")


func _fan(at: Vector3,yaw: float,scale_factor: float) -> void:
	var unit := _group(at,yaw)
	unit.scale = Vector3.ONE*scale_factor
	d.box(Vector3.ZERO,Vector3(2.65,2.69,.36),d.M("beam"),.2,Vector3.ZERO,unit)
	d.cyl(Vector3(0,0,.18),1.15,.21,d.M("dark"),FORWARD,-1.,unit)
	_ring(Vector3(0,0,.42),1.12,.1,d.M("rime"),FORWARD,unit)
	var rotor := _group(Vector3(0,0,.32),0.,unit)
	_fan_rotors.append(rotor)
	for i in 6:
		var angle := i*TAU/6.
		var blade: MeshInstance3D = d.ball(Vector3(cos(angle),sin(angle),0)*.665,1.,d.M("frost"),Vector3(.411,.20,.065),rotor)
		blade.rotation.z = angle+.31
	d.cyl(Vector3(0,0,.4),.27,.18,d.M("orange"),FORWARD,-1.,unit)


func _ice_belt() -> void:
	var at := Vector3(-8,0,4.5)
	_soft(at,Vector3(6,.041,3.),"dark")
	_slide = _group(at)
	for s in [-1.,1.]:
		_box(at+Vector3(0,.02,1.43*s),Vector3(5.9,.032,.13),"snow")
		for i in 15:
			_box(at+Vector3((i-7)*.375,.044,1.43*s),Vector3(.21,.012,.13),"blue",Vector3(0,-28,0))
	for i in 18:
		var x := (i-8.5)*.328
		_box(at+Vector3(x,.028,0),Vector3(.31,.026,2.67),"slate" if i%2 else "blue")
		for s in [-1.,1.]:
			_box(at+Vector3(x,.044,s*1.23),Vector3(.2,.015,.075),"rime")
	for i in 7:
		for s in [-1.,1.]:
			d.box(Vector3((i-3)*.85,.046,s*.53),Vector3(.24,.036,1.35),d.M("rime"),.014,Vector3(0,-34*s,0),_slide)
	# The insulated overhead sign is also the first transverse girder.
	for x in [-9.55,-6.45]:
		_pipe(Vector3(x,5.48,3),.065,2.18,"beam")
	_soft(Vector3(-8,4.05,3),Vector3(5.14,1.08,.35),"beam")
	_soft(Vector3(-8,4.05,3.19),Vector3(4.95,.91,.073),"snow")
	_soft(Vector3(-8,4.05,3.24),Vector3(4.8,.80,.052),"blue")
	d._lettering(self,Vector3(-7.77,4.045,3.276),"냉동 물류센터",.58,Color("fff7cf"))
	_flake(self,Vector3(-10,4.05,3.287),.28)
	VfxManager.spawn_cooler_mist(self,at+Vector3(0,.27,-1.45),5.6)


func _flake(parent: Node3D,at: Vector3,r: float) -> void:
	for i in 3:
		var a := i*PI/3.
		d.box(at,Vector3(r*.215,2*r,.043),d.M("strip"),.019,Vector3(0,0,60*i),parent)
		for s in [-1.,1.]:
			d.ball(at+Vector3(-sin(a),cos(a),0)*r*s,r*.176,d.M("strip"),Vector3.ONE,parent)


func _air_curtain() -> void:
	var at := Vector3(0,0,-7)
	_box(at,Vector3(4.,.04,6.),"beam")
	_steam = _group(at)
	_vent_color = VisualAssets.glow(Color("a0eaff"),1.1)
	for i in 11:
		_box(at+Vector3((i-5)*.36,.021,0),Vector3(.31,.018,5.94),"slate")
	for s in [-1.,1.]:
		d.box(at+Vector3(1.936*s,.034,0),Vector3(.11,.029,5.94),_vent_color,.01,Vector3.ZERO,self)
		_soft(at+Vector3(0,1.6,3.45*s),Vector3(4.29,3.14,.87),"beam")
		_pipe(at+Vector3(0,3.29,3.35*s),.19,4.28,"orange",SIDE)
		_ice(at+Vector3(0,3.48,3.22*s),4.26)
		for x in [-1.53,-.51,.51,1.53]:
			_pipe(at+Vector3(x,1.60,3.28*s),.11,2.71,"steel")
			_pipe(at+Vector3(x,2.26,3.10*s),.42,.20,"blue",FORWARD)
			_pipe(at+Vector3(x,2.26,3.013*s),.31,.16,"dark",FORWARD)
			_ring(at+Vector3(x,2.26,2.912*s),.35,.064,_vent_color,FORWARD)
		for h in [.24,1.26,2.94]:
			_box(at+Vector3(0,h,3.02*s),Vector3(4.32,.09,.19),"ice")
		for i in 22:
			_box(at+Vector3((i-10.5)*.18,.82,3.*s),Vector3(.063,.59,.05),"slate",Vector3(0,0,-23))
	for x in [-1.53,-.51,.51,1.53]:
		# High jets stay at face level and visibly leave a gap underneath.
		var mist := GPUParticles3D.new()
		_steam.add_child(mist)
		mist.position = Vector3(x,2.26,-2.9)
		mist.amount = 56
		mist.lifetime = 1.12
		mist.preprocess = 1.12
		mist.visibility_aabb = AABB(Vector3(-.67,-.8,-.5),Vector3(1.34,1.62,7))
		var pm: ParticleProcessMaterial = VfxManager._process_mat(2.4,5.22,5.46,Vector3(0,-.14,0),.48,1.37,Color(.72,.92,1.,.53))
		pm.direction = Vector3.BACK
		mist.process_material = pm
		mist.draw_pass_1 = VfxManager._sprite_quad("puff",.69)
		mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.layers = 16
	_ice(at+Vector3(0,5.24,0),6.,false)
	_box(at+Vector3(0,5.52,0),Vector3(.42,.48,6.29),"blue")
	var baffle := _group(at+Vector3(0,4.18,0),-90.)
	d.box(Vector3.ZERO,Vector3(2.52,1.26,.29),d.M("dark"),.17,Vector3.ZERO,baffle)
	_flake(baffle,Vector3(-.58,0,.17),.388)
	for s in [-1.,1.]:
		d.box(Vector3(.58+s*.21,-.13,.2),Vector3(.64,.146,.09),_vent_color,.048,Vector3(0,0,39*s),baffle)
	d.box(Vector3(.58,.07,.2),Vector3(.16,.63,.074),_vent_color,.037,Vector3.ZERO,baffle)


func _press() -> void:
	var at := Vector3(7,0,.5)
	_box(at,Vector3(6,.046,3.),"dark")
	_press_color = VisualAssets.glow(Color("43fba4"),1.2)
	_piston = _group(at)
	for s in [-1.,1.]:
		for i in 18:
			_box(at+Vector3((i-8.5)*.312,.03,1.21*s),Vector3(.15,.015,.48),"gold",Vector3(0,28,0))
		d.box(at+Vector3(0,.036,s*1.54),Vector3(5.92,.026,.106),_press_color,.006,Vector3.ZERO,self)
		_soft(at+Vector3(s*3.14,2.68,0),Vector3(.36,5.36,3.25),"orange")
		_soft(at+Vector3(s*2.98,2.48,0),Vector3(.18,4.92,.88),"beam")
		_pipe(at+Vector3(s*2.84,2.48,0),.088,4.89,"steel")
		_pipe(at+Vector3(s*1.93,5.15,0),.55,2.6,"orange")
		_pipe(at+Vector3(s*1.93,4.27,0),.591,.22,"beam")
		d.cyl(Vector3(s*1.93,2.5,0),.32,4.,d.M("steel"),Vector3.ZERO,-1.,_piston)
		for z in [-1.52,1.52]:
			d.box(at+Vector3(s*2.96,2.34,z),Vector3(.14,3.67,.16),_press_color,.052,Vector3.ZERO,self)
	_soft(at+Vector3(0,4.84,0),Vector3(6.27,.77,3.59),"beam")
	for i in range(-3,4):
		d.box(at+Vector3(i*.79,4.86,-1.81),Vector3(.59,.21,.11),_press_color,.048,Vector3.ZERO,self)
	d.box(Vector3(0,.52,0),Vector3(5.6,1.,2.93),d.M("gold"),.17,Vector3.ZERO,_piston)
	d.box(Vector3(0,.15,0),Vector3(5.42,.29,2.76),d.M("beam"),.1,Vector3.ZERO,_piston)
	for s in [-1.,1.]:
		for i in range(-5,6):
			d.box(Vector3(i*.46,.57,s*1.477),Vector3(.23,.53,.04),d.M("dark"),.01,Vector3(0,0,27),_piston)
		d.box(Vector3(0,.46,s*1.536),Vector3(1.24,.81,.136),d.M("dark"),.086,Vector3.ZERO,_piston)
		for k in [-1.,1.]:
			d.box(Vector3(.218*k,.46,s*1.625),Vector3(.665,.14,.068),_press_color,.039,Vector3(0,0,-k*34),_piston)


func _stations() -> void:
	for i in 3:
		var station := _group(PADS[i],180. if i==2 else 0.)
		var lamp := _lamps[i]
		d.prim(MeshKit.cyl(1.7,.038,72),Vector3(0,.013,0),d.M("slate"),Vector3.ZERO,Vector3.ONE,station)
		_ring(Vector3(0,.045,0),1.64,.088,lamp,Vector3.ZERO,station)
		_ring(Vector3(0,.042,0),1.31,.028,d.M("ice"),Vector3.ZERO,station)
		for j in 12:
			var segment := _group(Vector3.ZERO,30.*j,station)
			d.box(Vector3(0,.047,1.468),Vector3(.30,.018,.089),lamp,.008,Vector3.ZERO,segment)
		var arrow := _group(Vector3(0,3.46,-2.21),0.,station)
		_arrows.append(arrow)
		for s in [-1.,1.]:
			d.box(Vector3(.17*s,0,0),Vector3(.53,.19,.17),lamp,.065,Vector3(0,0,s*37.),arrow)
			d.box(Vector3(0,0,.17*s),Vector3(.17,.19,.53),lamp,.065,Vector3(-s*37.,0,0),arrow)
		d.box(Vector3(0,.43,-3.605),Vector3(5.9,.86,1.13),d.M("slate"),.11,Vector3.ZERO,station)
		d.box(Vector3(0,.43,-3.036),Vector3(5.73,.77,.109),d.M("beam"),.09,Vector3.ZERO,station)
		d.box(Vector3(0,.37,-2.951),Vector3(2.14,.39,.074),d.M("dark"),.05,Vector3.ZERO,station)
		var bar := _group(Vector3(-.978,.37,-2.902),0.,station)
		_bars.append(bar)
		d.box(Vector3(.978,0,0),Vector3(1.96,.26,.088),lamp,.046,Vector3.ZERO,bar)
		d.box(Vector3(0,4.46,-3.67),Vector3(5.65,.96,.35),d.M("dark"),.15,Vector3.ZERO,station)
		d.box(Vector3(0,4.46,-3.449),Vector3(5.38,.71,.13),d.M("snow"),.077,Vector3.ZERO,station)
		d._lettering(station,Vector3(0,4.46,-3.365),"0"+str(i+1),.65,Color("20416a"))
		for s in [-1.,1.]:
			d.box(Vector3(2.16*s,4.46,-3.361),Vector3(.71,.36,.052),lamp,.053,Vector3.ZERO,station)
			d.box(Vector3(s*2.69,2.14,-3.65),Vector3(.31,4.28,.42),d.M("beam"),.035,Vector3.ZERO,station)
			d.box(Vector3(s*2.69,2.14,-3.422),Vector3(.081,3.97,.06),lamp,.02,Vector3.ZERO,station)
		var strip := _group(Vector3(0,.78,-2.856),0.,station)
		d.box(Vector3.ZERO,Vector3(2.76,.471,.221),d.M("dark"),.14,Vector3.ZERO,strip)
		for j in 3:
			d.cyl(Vector3((j-1)*.85,0,.11),.146,.073,d.M("slate"),FORWARD,-1.,strip)
		var dot := _group(Vector3(0,0,.163),0,strip)
		d.cyl(Vector3.ZERO,.142,.056,lamp,FORWARD,-1.,dot)
		_markers.append(dot)
		d.omni(station.to_global(Vector3(0,2.34,-2.10)),Color("c2f2ff"),.61,4.82)
		for s in [-1.,1.]:
			_ice(station.to_global(Vector3(1.78*s,5.01,-3.57)),1.49)
			# Air return louvers flank the progress strip on all three stations.
			var vent := station.transform * Vector3(2.06*s,.424,-2.976)
			var front := station.basis.z
			_box(vent,Vector3(1.11,.49,.068),"dark")
			for j in 4:
				_box(vent+front*.048+Vector3.UP*(j-1.5)*.109,Vector3(1.,.051,.059),"slate")
			for y in [-.203,.203]:
				_pipe(vent+front*.035+Vector3(.595*s,y,0),.041,.067,"ice",FORWARD)


func _freight(parent: Node3D) -> void:
	d.box(Vector3.ZERO,Vector3(1.37,1.12,1.12),d.M("blue"),.094,Vector3.ZERO,parent)
	d.box(Vector3(0,.44,0),Vector3(1.418,.16,1.16),d.M("frost"),.036,Vector3.ZERO,parent)
	d.box(Vector3(0,-.47,0),Vector3(1.431,.148,1.163),d.M("dark"),.036,Vector3.ZERO,parent)
	for x in [-.51,.51]:
		d.box(Vector3(x,0,0),Vector3(.117,1.17,1.18),d.M("gold"),.03,Vector3.ZERO,parent)
		d.box(Vector3(x,.14,.611),Vector3(.214,.24,.06),d.M("dark"),.024,Vector3.ZERO,parent)
		d.box(Vector3(x,.14,.651),Vector3(.135,.113,.037),d.M("steel"),.012,Vector3.ZERO,parent)
	_flake(parent,Vector3(0,-.052,.59),.27)


func _crane() -> void:
	var p := PADS[0]
	_box(p+Vector3(0,1.97,-4.807),Vector3(5.2,3.78,.35),"beam")
	# Use the rear wall as a recessed, ribbed cold-room liner.
	_box(p+Vector3(0,2.33,-4.157),Vector3(4.59,2.89,.055),"beam")
	for i in range(-2,3):
		var panel := p+Vector3(i*.9,2.33,-4.11)
		_soft(panel,Vector3(.875,2.74,.084),"slate")
		_box(panel+Vector3(-.391,0,.048),Vector3(.024,2.49,.017),"ice")
		for j in 3:
			_box(panel+Vector3(0,1.14-.119*j,.046),Vector3(.56,.047,.035),"beam")
	_soft(p+Vector3(0,3.82,-3.83),Vector3(5.42,.26,.63),"orange")
	_box(p+Vector3(0,3.79,-3.47),Vector3(4.91,.085,.084),"dark")
	for s in [-1.,1.]:
		_soft(p+Vector3(s*2.39,2.41,-3.87),Vector3(.28,3.18,.59),"orange")
		_box(p+Vector3(s*2.39,2.33,-3.56),Vector3(.14,2.38,.10),"dark")
		for y in [1.42,3.22]:
			_box(p+Vector3(s*2.39,y,-3.505),Vector3(.245,.319,.069),"beam")
			_pipe(p+Vector3(s*2.39,y,-3.46),.078,.06,"frost",FORWARD)
	for i in range(-8,9):
		_pipe(p+Vector3(i*.26,1.03,-3.86),.116,1.53,"steel",FORWARD)
	_trolley = _group(p+Vector3(0,0,-3.72))
	d.box(Vector3(0,3.59,0),Vector3(1.31,.52,.88),d.M("gold"),.115,Vector3.ZERO,_trolley)
	for x in [-.41,.41]:
		d.cyl(Vector3(x,3.76,.42),.173,.22,d.M("dark"),FORWARD,-1.,_trolley)
		d.cyl(Vector3(x,3.76,.55),.088,.04,d.M("steel"),FORWARD,-1.,_trolley)
		d.cyl(Vector3(x*.61,2.96,0),.045,1.16,d.M("dark"),Vector3.ZERO,-1.,_trolley)
	_hook = _group(Vector3(0,2.37,0),0,_trolley)
	# A little polar-bear magnet with orange ear defenders.
	d.box(Vector3.ZERO,Vector3(1.39,.81,1.002),d.M("snow"),.24,Vector3.ZERO,_hook)
	for s in [-1.,1.]:
		d.ball(Vector3(s*.441,.363,.066),.185,d.M("snow"),Vector3.ONE,_hook)
		d.ball(Vector3(s*.441,.363,.19),.086,d.M("coral"),Vector3.ONE,_hook)
		d.ball(Vector3(s*.29,.071,.495),.079,d.M("dark"),Vector3(.83,1.33,.34),_hook)
		d.ball(Vector3(s*.29-.016,.112,.521),.021,d.M("snow"),Vector3.ONE,_hook)
		d.ball(Vector3(s*.38,-.071,.48),.069,d.M("coral"),Vector3(1.58,.63,.38),_hook)
		d.cyl(Vector3(s*.695,0,0),.291,.184,d.M("orange"),SIDE,-1.,_hook)
		d.box(Vector3(s*.731,-.565,0),Vector3(.115,.524,.71),d.M("gold"),.036,Vector3.ZERO,_hook)
	d.ball(Vector3(0,-.084,.496),.15,d.M("ice"),Vector3(1.42,1.,.68),_hook)
	d.ball(Vector3(0,-.033,.59),.093,d.M("dark"),Vector3(1.23,.81,.68),_hook)
	d.ball(Vector3(-.036,-.009,.646),.024,d.M("ice"),Vector3(1.39,.63,.62),_hook)
	for s in [-1.,1.]:
		d.box(Vector3(.045*s,-.139,.599),Vector3(.108,.03,.022),d.M("beam"),.009,Vector3(0,0,s*21.),_hook)
	_crate = _group(Vector3(0,1.745,0),0,_trolley)
	_freight(_crate)
	VfxManager.spawn_cooler_mist(self,p+Vector3(0,1.14,-3.09),3.96)


func _pump() -> void:
	var p := PADS[1]
	for s in [-1.,1.]:
		var tank: Vector3 = p+Vector3(1.79*s,2.31,-3.815)
		_pipe(tank,.61,2.94,"mint")
		for h in [-1.42,1.42]:
			_stamp("mint",tank+Vector3.UP*h,Vector3(.612,.39,.612),Vector3.ZERO,"oval")
		for h in [-1.16,-.6,.63,1.16]:
			_pipe(tank+Vector3.UP*h,.65,.128,"beam")
			_pipe(tank+Vector3.UP*(h+.063),.658,.032,"steel")
			for side in [-1.,1.]:
				_pipe(tank+Vector3(side*.362,h,.538),.051,.067,"ice",FORWARD)
		_soft(tank+Vector3(0,-.033,.62),Vector3(.34,1.91,.12),"dark")
		_box(tank+Vector3(0,-.035,.695),Vector3(.166,1.73,.055),"rime")
		for j in range(-4,5):
			_box(tank+Vector3(-s*.13,j*.18-.037,.689),Vector3(.082 if j%2==0 else .048,.029,.029),"snow")
		_pipe(tank+Vector3(0,2.787,0),.123,2.72,"gold")
		_pipe(tank+Vector3(0,2.89,0),.184,.183,"dark")
		_pipe(tank+Vector3(-1.76*s,3.356,.09),.126,3.66,"orange",SIDE)
		_flake(self,tank+Vector3(0,1.03,.69),.192)
	_pipe(p+Vector3(0,2.13,-3.61),1.14,.58,"dark",FORWARD)
	_ring(p+Vector3(0,2.13,-3.29),1.11,.08,d.M("rime"),FORWARD)
	_pipe(p+Vector3(0,2.13,-3.21),.67,.22,"slate",FORWARD)
	_wheel = _group(p+Vector3(0,2.13,-3.049))
	_ring(Vector3.ZERO,.844,.211,d.M("red"),FORWARD,_wheel)
	for a in [0,60,120]:
		d.box(Vector3.ZERO,Vector3(1.619,.12,.112),d.M("red"),.036,Vector3(0,0,a),_wheel)
	d.cyl(Vector3(0,0,.06),.255,.177,d.M("gold"),FORWARD,-1.,_wheel)
	d.prim(MeshKit.cyl(.158,.077,6),Vector3(0,0,.167),d.M("beam"),FORWARD,Vector3.ONE,_wheel)
	d.prim(MeshKit.cyl(.087,.027,24),Vector3(0,0,.207),d.M("steel"),FORWARD,Vector3.ONE,_wheel)
	d.cyl(Vector3(0,.83,.118),.153,.26,d.M("snow"),FORWARD,-1.,_wheel)
	var meter := p+Vector3(0,3.49,-3.463)
	_pipe(meter,.572,.45,"dark",FORWARD)
	_pipe(meter+Vector3.BACK*.22,.454,.06,"snow",FORWARD)
	for i in range(-6,7):
		var a := i*PI/12.
		_box(meter+Vector3(.37*sin(a),.37*cos(a),.257),Vector3(.03,.097 if i%3==0 else .055,.012),
			"beam",Vector3(0,0,-rad_to_deg(a)))
	_needle = _group(meter+Vector3.BACK*.29)
	d.box(Vector3(0,.18,0),Vector3(.073,.439,.04),d.M("red"),.024,Vector3.ZERO,_needle)
	d.cyl(Vector3.ZERO,.078,.087,d.M("beam"),FORWARD,-1.,_needle)
	_charge = _group(p+Vector3(0,1.43,-3.08))
	for s in [-1.,1.]:
		d.box(Vector3(1.79*s,.843,0),Vector3(.18,1.68,.07),d.M("guide"),.025,Vector3.ZERO,_charge)


func _dock() -> void:
	var p := PADS[2]
	_soft(p+Vector3(0,2.23,4.83),Vector3(5.59,4.45,.23),"beam")
	_box(p+Vector3(0,2.33,4.698),Vector3(4.52,2.83,.09),"dark")
	for s in [-1.,1.]:
		var side: Vector3 = p+Vector3(s*2.39,2.28,3.8)
		_soft(side,Vector3(.52,3.41,1.26),"blue")
		_soft(side+Vector3(0,0,-.641),Vector3(.32,2.987,.18),"rime")
		for j in 5:
			_box(side+Vector3(0,j*.286-.61,-.741),Vector3(.335,.104,.064),"beam",Vector3(0,0,-21*s))
	_soft(p+Vector3(0,3.81,3.81),Vector3(5.,.412,1.22),"orange")
	_ice(p+Vector3(0,3.96,3.25),4.29)
	for i in 9:
		_pipe(p+Vector3(0,.95,3.092+i*.191),.089,4.42,"steel",SIDE)
	_shutter = _group(p+Vector3(0,2.32,4.44))
	preload("res://scripts/LocationDetails.gd").new().install(_shutter,"shutter")
	for i in 8:
		d.box(Vector3(0,(i-3.5)*.32,0),Vector3(4.24,.313,.17),d.M("slate" if i%2 else "ice"),.041,Vector3.ZERO,_shutter)
	_parcel = _group(p+Vector3(0,1.626,3.581),180.)
	_freight(_parcel)
	VfxManager.spawn_cooler_mist(self,p+Vector3(0,1.15,3.),3.82)


func sync(step:int, setting:int, load_ratio:float, vent:bool, press:bool, clock:float) -> void:
	var t := clock if _moving else 0.
	for i in 3:
		var active := i == step
		var color := Color("ffda39") if active else (Color("45f6b7") if i<step else Color("3c6483"))
		_lamps[i].albedo_color = color*(1.11+.17*sin(4.*t) if active else 1.)
		_arrows[i].visible = active
		_arrows[i].position.y = 3.406+.106*sin(t*4.)
		_bars[i].scale.x = clampf(load_ratio if active else (1. if i<step else 0.),.002,1.)
		_markers[i].position.x = (setting-1)*.85 if active else 0.
	for rotor in _fan_rotors:
		rotor.rotation.z = t*1.4
	_slide.position.x = -8.+fposmod(t*1.49,.85)-.425
	_steam.visible = vent
	_vent_color.albedo_color = Color("ff934d") if vent else Color("65ffaf")
	_press_color.albedo_color = Color("ff4646") if press else Color("65ffaf")
	if press != _press_down or _state.x==-1:
		_press_down = press
		if _actuator:
			_actuator.kill()
		var y := .18 if press else 3.391
		if _moving and _state.x!=-1:
			_actuator = create_tween()
			_actuator.tween_property(_piston,"position:y",y,.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			_piston.position.y = y
	var next := Vector3i(step,setting,roundi(load_ratio*3.))
	if next!=_state:
		_machinery(step,setting,load_ratio)
		_state = next


func _machinery(step:int, setting:int, ratio:float) -> void:
	if _machine:
		_machine.kill()
	_machine = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	var duration := .21 if _moving and _state.x>=0 else 0.
	# Only echo the operator's current selector, never a hidden target.
	if step==0:
		_crate.visible = true
		_machine.tween_property(_trolley,"position:x",-8.+(setting-1)*1.35,duration)
		_machine.tween_property(_hook,"position:y",2.847-.59*ratio,duration)
		_machine.tween_property(_crate,"position:y",1.745+maxf(0.,ratio-.5)*.41,duration)
	elif _state.x==0:
		# The gripper lifts the load, then feeds it into the transfer hatch.
		_machine.tween_property(_hook,"position:y",3.02,duration)
		_machine.tween_property(_crate,"position:y",2.177,duration)
		_machine.tween_property(_crate,"scale",Vector3.ONE*.01,duration).set_delay(duration)
		_machine.tween_callback(_crate.hide).set_delay(duration*2.)
	if step==1:
		_machine.tween_property(_wheel,"rotation:z",(1-setting)*2.14,duration)
		_machine.tween_property(_needle,"rotation:z",(1-setting)*1.03,duration)
	var level := ratio if step==1 else (1. if step>1 else .02)
	_machine.tween_property(_charge,"scale:y",maxf(.02,level),duration)
	if step==2:
		_parcel.visible = true
		_machine.tween_property(_parcel,"position:x",7.-(setting-1)*1.31,duration)
		_machine.tween_property(_shutter,"position:y",2.32+ratio*2.24,duration)
	elif step==3:
		_machine.tween_property(_parcel,"position:z",12.5,duration*1.45)
		_machine.tween_property(_shutter,"position:y",2.32,duration).set_delay(duration)
		_machine.tween_callback(_parcel.hide).set_delay(duration*1.45)
	else:
		_parcel.visible = false
