extends Node3D

## Four free-standing moorings. Every edge rail is both a physics wall and
## the source of sonar samples, so a slide under thrust cannot skip a corner.
const Kit = preload("res://scripts/MeshKit.gd")
const FRONT := Vector3(90,0,0)
const SIDE := Vector3(0,0,90)
const PADS := [Vector3(-10,0,0),Vector3(10,0,0),Vector3(0,0,-11)]
const DEVICES := [
	Vector4(-12.78,0,.78,1.06),Vector4(12.78,0,.78,1.06),Vector4(0,-13.78,1.18,.74)
]
const MIDDLE := [Vector2(6.15,0),Vector2(0,6.15),Vector2(-6.15,0),Vector2(0,-6.8)]
const QUARTER := [
	Vector2(13.8,0),Vector2(13.8,1.58),Vector2(11.58,3.8),Vector2(10.1,3.8),
	Vector2(3.8,10.1),Vector2(3.8,11.58),Vector2(1.58,13.8),Vector2(0,13.8)
]
static var BOUNDS := _sonar_bounds()

var _decor
var _reduced := false
var _batch := {}
var _cylinders := {}
var _globes := {}
var _rings := {}
var _antennas: Array[Node3D] = []
var _pointers: Array[Node3D] = []
var _pads: Array[StandardMaterial3D] = []
var _markers: Array[Node3D] = []
var _jet_streams: Array[Node3D] = []
var _gyros: Array[Node3D] = []
var _satellites: Array[Node3D] = []
var _ship: Node3D
var _exhaust: Node3D
var _core: Node3D
var _jet_mat: StandardMaterial3D
var _phase := -1
var _launch_time := 0.


static func _rails() -> Array:
	var sections := []
	for i in 4:
		sections.append([MIDDLE[i],MIDDLE[(i+1)%4]])
	for side in [-1.,1.]:
		for z in [-1.,1.]:
			var previous: Vector2
			for i in QUARTER.size():
				var p: Vector2 = QUARTER[i] * Vector2(side,z)
				if z < 0.:
					if i >= 4:
						p.y -= 1.
					elif i == 3:
						p.x += side*.14
				if i:
					sections.append([previous,p])
				previous = p
	return sections


static func _sonar_bounds() -> Array[Vector4]:
	var bounds: Array[Vector4] = []
	bounds.assign(DEVICES)
	for side in [-1,1]:
		for z in [-1,1]:
			var mid := Vector3(side*5.,0,5. if z>0 else -5.5)
			var normal := Vector3(side*(1.1 if z<0 else 1.),0,z).normalized()
			for j in [-1,0,1]:
				var p: Vector3 = mid-normal*2.42+Vector3(-normal.z,0,normal.x)*j*.91
				bounds.append(Vector4(p.x,p.z,.50,.50))
	for section in _rails():
		var a: Vector2 = section[0]
		var b: Vector2 = section[1]
		var count := 1 if a.x == b.x or a.y == b.y else ceili(a.distance_to(b)/.8)
		var half := (b-a).abs()/(2.*count) + Vector2(.1,.1)
		for i in count:
			var center := a.lerp(b,(i+.5)/count)
			bounds.append(Vector4(center.x,center.y,half.x,half.y))
	return bounds


func get_bounds() -> Array:
	return BOUNDS


func build(decor) -> void:
	_decor = decor
	_reduced = GameProfile.setting("reduce_motion",false)
	var palette := {
		"hull":"303154", "blackout":"242041", "slate":"555a8b", "panel":"797db4",
		"ice":"b3dcff", "magenta":"ed4a96", "ocean":"17b4bc", "sun":"ffb743",
		"cockpit":"244583", "corona":"fc847c", "berry":"ab56cc", "moon":"628cf0"
	}
	for key in palette:
		decor._mats[key] = VisualAssets.toon(Color(palette[key]),.57)
	decor._mats["deck_tex"] = VisualAssets.toon(Color.WHITE, .54, {"tex":"res://assets/textures/orbit_deck.png", "uv":Vector2(.42,.42), "triplanar":true, "rim":0.0})
	(decor._mats["deck_tex"] as ShaderMaterial).set_shader_parameter("finish", 5)
	var emitters := {"rose":"ff66be","aqua":"56fbfd","gold":"ffcd59","beam":"98bbff"}
	for key in emitters:
		var color: String = emitters[key]
		decor._mats[key] = VisualAssets.glow(Color(color),1.22)
	_jet_mat = VisualAssets.glow(Color("ff9958"))
	decor._mats["vent"] = _jet_mat
	_space()
	_reactor()
	_deck()
	for i in 3:
		_work_pad(i)
	_dish(0)
	_dish(1)
	_launch_bay()
	_hero_props()
	_flush()
	VfxManager.spawn_orbit_stardust(self)
	sync(0,-1,0.,false,false,0.)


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
	mat.albedo_color = Color(0.08, 0.05, 0.20, 0.56)
	pad.material_override = mat
	add_child(pad)


func _hero_props() -> void:
	# Docking guidance pylons outside perimeter rails flanking the mooring islands.
	for spec in [
		[Vector3(-12.75, 0.0, 2.75), Vector3(0, 35, 0), Vector3.ONE * 0.96],
		[Vector3(12.75, 0.0, 2.75), Vector3(0, -35, 0), Vector3.ONE * 0.96],
		[Vector3(-3.35, 0.0, -13.65), Vector3(0, 15, 0), Vector3.ONE * 1.05],
		[Vector3(3.35, 0.0, -13.65), Vector3(0, -15, 0), Vector3.ONE * 1.05],
	]:
		_place_glb("res://assets/models/orbit_beacon_pylon.glb", spec[0], spec[1], spec[2])
		_contact_shadow(spec[0], 0.92)
	# Spaceport magnetic-boot safety signage flanking the launch bay entrance.
	var sign_mat: StandardMaterial3D = VisualAssets.make_poster_mat("res://assets/textures/poster_orbit_dock.png")
	for pspec in [
		[Vector3(-2.85, 2.35, -14.2), 18.0, 1.48],
		[Vector3(2.85, 2.35, -14.2), -18.0, 1.48],
	]:
		var holder := _node(self, pspec[0], deg_to_rad(float(pspec[1])))
		var sz: float = float(pspec[2])
		_decor.box(Vector3.ZERO, Vector3(sz + 0.14, sz + 0.14, 0.07), _decor.M("hull"), 0.03, Vector3.ZERO, holder)
		var qm := QuadMesh.new()
		qm.size = Vector2(sz, sz)
		var face: MeshInstance3D = _decor.prim(qm, Vector3(0, 0, 0.04), sign_mat, Vector3.ZERO, Vector3.ONE, holder)
		face.layers = 16
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _node(parent: Node3D, at: Vector3, yaw := 0.) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	node.rotation.y = yaw
	return node


# Static rails, ties and floor inlays use a single instanced draw per
# material and shape. Moving assemblies have independent local transforms.
func _part(mesh: Mesh, pos: Vector3, tone: String, rot: Vector3, parent: Node3D, scale_factor := Vector3.ONE) -> void:
	if parent and parent != self:
		_decor.prim(mesh,pos,_decor.M(tone),rot,scale_factor,parent)
		return
	if not _batch.has(mesh):
		_batch[mesh] = {}
	if not _batch[mesh].has(tone):
		_batch[mesh][tone] = []
	var basis := Basis.from_euler(rot*PI/180.).scaled_local(scale_factor)
	_batch[mesh][tone].append(Transform3D(basis,pos))


func _flush() -> void:
	for mesh: Mesh in _batch:
		for tone: String in _batch[mesh]:
			var data: Array = _batch[mesh][tone]
			var group := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = data.size()
			for i in data.size():
				mm.set_instance_transform(i,data[i])
			group.multimesh = mm
			group.material_override = _decor.M(tone)
			if group.material_override is StandardMaterial3D:
				group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(group)
	_batch.clear()


func _box(pos: Vector3, size: Vector3, tone: String, rot := Vector3.ZERO, parent: Node3D = null, radius := .035) -> void:
	_part(Kit.rounded_box(size,radius,1 if radius <= .04 else 3),pos,tone,rot,parent)


func _tube(pos: Vector3, radius: float, h: float, tone: String, rot := Vector3.ZERO, parent: Node3D = null, top := -1., n := 20) -> void:
	if maxf(radius,top)>.42:
		n = maxi(n,56 if radius>1. else 40)
	var key := Vector4(radius,h,top,n)
	if not _cylinders.has(key):
		var drum := Kit.cyl(radius,h,n,top)
		drum.rings = 0
		_cylinders[key] = drum
	_part(_cylinders[key],pos,tone,rot,parent)


func _orb(pos: Vector3, radii: Vector3, tone: String, parent: Node3D = null, rot := Vector3.ZERO) -> void:
	# Size by cross-section so narrow jet plumes do not cost as much as planets.
	var span := sqrt(radii[radii.max_axis_index()]*radii[radii.min_axis_index()])
	var n := 56 if span>2. else (32 if span>.62 else 18)
	if not _globes.has(n):
		_globes[n] = Kit.sphere(1.,n)
	_part(_globes[n],pos,tone,rot,parent,radii)


func _ring(pos: Vector3, r: float, width: float, tone: String, rot := Vector3.ZERO, parent: Node3D = null) -> void:
	var key := Vector2(r,width)
	if not _rings.has(key):
		var torus := TorusMesh.new()
		torus.outer_radius = r + width*.5
		torus.inner_radius = r - width*.5
		torus.rings = 96 if r>3. else 64
		torus.ring_segments = 10 if width>.12 else 8
		_rings[key] = torus
	_part(_rings[key],pos,tone,rot,parent)


# Local latitude keeps the cloud bands aligned with the planet's tilted rings.
func _gas_bands() -> ShaderMaterial:
	var gas := ShaderMaterial.new()
	gas.shader = Shader.new()
	gas.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec4 berry : source_color;
varying vec3 sphere;
void vertex() { sphere = VERTEX; }
void fragment() {
	vec3 p = normalize(sphere);
	float lat = p.y + .025*sin(7.*p.x + 2.*p.z) + .016*sin(11.*p.z - 3.*p.x);
	float line = sin(lat*25.+.25*sin(13.*p.x));
	float aa = max(.01,fwidth(line));
	vec3 gas = mix(berry.rgb, vec3(.95,.215,.425), .48*smoothstep(-.55,.18,lat));
	gas *= mix(vec3(.74,.65,.97),vec3(1.),smoothstep(-.6-aa,-.6+aa,line));
	gas += vec3(.125,.055,.072)*smoothstep(.87-aa,.87+aa,line);
	gas += vec3(.18,.105,.09)*smoothstep(.55,.86,lat);
	vec3 n = normalize(NORMAL);
	float light = dot(n, normalize(vec3(-.5,.72,.45)));
	float limb = 1.-smoothstep(.06,.5,dot(n,VIEW));
	gas *= mix(vec3(.38,.32,.67),vec3(1.),smoothstep(-.21,-.12,light));
	gas *= .76+.29*smoothstep(.08,.21,light);
	ALBEDO = gas + vec3(.24,.18,.46)*limb;
}"""
	gas.set_shader_parameter("berry",Color("ab56cc"))
	return gas


func _space() -> void:
	# An inside-out gradient shell is local to this stage. Different radii
	# produce parallax for nearby bright stars as the crew crosses a bridge.
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = Shader.new()
	sky_mat.shader.code = """
shader_type spatial;
render_mode cull_front, unshaded, fog_disabled;
varying vec3 p;
void vertex(){ p = VERTEX; }
void fragment(){
	vec3 d = normalize(p);
	float band = d.y + .26 * d.x + .22 * sin(3.0 * d.z);
	float glow = exp(-7.0 * band * band);
	ALBEDO = vec3(.008,.005,.045) + vec3(.042,.013,.072) * glow + vec3(.0,.025,.055) * max(-d.y,0.0);
	float wisp = band - .09*sin(d.x*8. + d.z*4.) - .055*sin(d.z*11. - d.y*3.);
	ALBEDO += vec3(.013,.012,.067) * (1.-smoothstep(.04,.29,abs(wisp)));
	ALBEDO += vec3(.021,.005,.029) * (1.-smoothstep(.03,.17,abs(wisp+d.x*.13)));
}"""
	var sky: MeshInstance3D = _decor.prim(Kit.sphere(50.,40),Vector3.ZERO,sky_mat,Vector3.ZERO,Vector3.ONE,self)
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 53816
	var star := Kit.sphere(1.,6)
	for i in 1240:
		var p := Vector3(rng.randf_range(-1.,1.),rng.randf_range(-.68,.68),rng.randf_range(-1.,1.)).normalized()
		var r := rng.randf_range(.025,.096)
		var tint := ["bulb","beam","aqua","rose"][i%4] as String
		var spot := p*rng.randf_range(34.,47.)
		_part(star,spot,tint,Vector3.ZERO,null,Vector3.ONE*r)
		if i%37 == 0:
			_part(star,spot,tint,Vector3.ZERO,null,Vector3(r*.46,r*5.,r*.46))
			_part(star,spot,tint,Vector3.ZERO,null,Vector3(r*3.,r*.46,r*3.))
	var planet := _node(self,Vector3(-17.,10.,-23.))
	planet.rotation.z = -.29
	planet.rotation.x = .25
	var surface: MeshInstance3D = _decor.prim(Kit.sphere(8.,96),Vector3.ZERO,_gas_bands(),Vector3.ZERO,Vector3.ONE,planet)
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for h in [-3.3,-2.1,2.7,3.5]:
		_ring(Vector3.UP*h,sqrt(64.-h*h)-.18,.82 if h<0 else .46,"magenta" if h<0 else "corona",Vector3.ZERO,planet)
	_ring(Vector3.ZERO,10.9,1.06,"rose",Vector3.ZERO,planet)
	_ring(Vector3.ZERO,12.1,.24,"gold",Vector3.ZERO,planet)
	_orb(Vector3(19.,5.4,-16.8),Vector3.ONE*3.36,"moon")
	_orb(Vector3(15.,8.,-14.),Vector3.ONE*1.17,"ice")
	_orb(Vector3(0.,-12.,26.),Vector3.ONE*16.,"ocean")
	_ring(Vector3(0.,-12.,26.),16.8,.66,"aqua",Vector3(55,0,6))
	for i in 7:
		var position_angle := i*TAU/7.
		var satellite := _node(self,Vector3(24.*cos(position_angle),rng.randf_range(2.9,8.8),24.*sin(position_angle)),position_angle)
		if i == 4:
			satellite.position.y += 6.
		satellite.rotation.z = rng.randf_range(-.63,.63)
		_satellites.append(satellite)
		_box(Vector3.ZERO,Vector3(1.04,1.02,1.36),"sun",Vector3.ZERO,satellite,.14)
		_tube(Vector3.ZERO,.11,5.1,"white",SIDE,satellite)
		_tube(Vector3.UP*.7,.33,.26,"hull",Vector3.ZERO,satellite,.76)
		_orb(Vector3.UP*1.1,Vector3.ONE*.135,"rose",satellite)
		for s in [-1.,1.]:
			var offset: Vector3 = Vector3.RIGHT*s*2.
			_box(offset,Vector3(2.28,1.04,.17),"ice",Vector3.ZERO,satellite)
			for x in [-.71,0.,.71]:
				_box(offset+Vector3.RIGHT*x,Vector3(.65,.91,.2),"cockpit",Vector3.ZERO,satellite)

func _reactor() -> void:
	# The core hangs below eye level so both antenna islands can still see
	# the light on the opposite tower.
	_tube(Vector3.DOWN*4.4,2.,7.1,"blackout",Vector3.ZERO,null,2.5,40)
	for i in 12:
		var angle := i*TAU/12.
		var radial := Vector3(cos(angle),0,sin(angle))
		var rot := Vector3(0,-rad_to_deg(angle),0)
		_box(radial*2.35-Vector3.UP*2.32,Vector3(.62,3.52,.53),"hull",rot)
		_box(radial*2.7-Vector3.UP*2.32,Vector3(.05,2.86,.18),"aqua",rot)
	for height in [-.57,-1.28,-3.94]:
		_ring(Vector3.UP*height,2.64,.21,"ice")
	_ring(Vector3.DOWN*.45,2.45,.15,"aqua")
	_core = _node(self,Vector3.UP*.82)
	_orb(Vector3.ZERO,Vector3.ONE*.82,"aqua",_core)
	_orb(Vector3(.16,.29,.38),Vector3.ONE*.5,"bulb",_core)
	for i in 3:
		var pivot := _node(_core,Vector3.ZERO,i*PI/3.)
		_gyros.append(pivot)
		_ring(Vector3.ZERO,1.22+i*.56,.125,"gold" if i == 1 else "beam",Vector3.ZERO,pivot)
		_orb(Vector3.RIGHT*(1.22+i*.56),Vector3.ONE*.245,"rose",pivot)


func _deck() -> void:
	# One continuous physics plane keeps seams between the elevated pods
	# and the four ramps from catching the character capsule.
	_decor.collide(Vector3(0,-.26,0),Vector3(32,.52,34))
	for o in DEVICES:
		_decor.collide(Vector3(o.x,1.65,o.y),Vector3(2.*o.z,3.3,2.*o.w))
	for i in 4:
		var origin: Vector3 = Vector3(0,0,10) if i == 3 else PADS[i]
		var tint := ["rose","aqua","gold","beam"][i] as String
		_tube(origin-Vector3.UP*.91,3.24,1.31,"blackout",Vector3.ZERO,null,4.06,32)
		_tube(origin-Vector3.UP*.339,4.14,.11,tint,Vector3.ZERO,null,-1.,32)
		_tube(origin-Vector3.UP*.169,4.22,.32,"hull",Vector3.ZERO,null,-1.,32)
		_tube(origin-Vector3.UP*.092,4.02,.184,"deck_tex",Vector3.ZERO,null,-1.,32)
		_ring(origin,3.58,.055,tint)
		_ring(origin,2.43,.045,"blackout")
		for j in 16:
			var a := j*TAU/16.
			var dir := Vector3(cos(a),0,sin(a))
			var rot := Vector3(0,-rad_to_deg(a),0)
			_box(origin+dir*3.,Vector3(1.10,.014,.033),"hull",rot)
			if j%2 == 0:
				_box(origin+dir*2.19,Vector3(.25,.019,.11),tint,rot)
	for side in [-1,1]:
		for z in [-1,1]:
			_bridge(side,z)
	for section in _rails():
		var a := Vector3(section[0].x,0,section[0].y)
		var b := Vector3(section[1].x,0,section[1].y)
		var length := a.distance_to(b)
		var yaw := atan2(a.z-b.z,b.x-a.x)
		var mid := (a+b)*.5
		var rot := Vector3(0,rad_to_deg(yaw),0)
		var inside := mid.length() < 7.
		var rail := "beam" if inside else ("rose" if mid.x < 0. else "aqua")
		var wall: StaticBody3D = _decor.collide(mid+Vector3.UP*1.57,Vector3(length+.12,3.22,.21))
		wall.rotation.y = yaw
		_box(mid+Vector3.UP*.135,Vector3(length+.12,.35,.21),"hull",rot)
		_box(mid+Vector3.UP*.868,Vector3(length+.1,.1,.126),rail,rot)
		_box(mid+Vector3.UP*.538,Vector3(length+.1,.08,.102),"ice",rot)
		var posts := ceili(length/2.37)
		for i in posts:
			var p := a.lerp(b,float(i)/posts)
			_box(p+Vector3.UP*.464,Vector3(.22,.94,.24),"blackout",rot)
			_box(p+Vector3.UP*.93,Vector3(.25,.16,.27),"ice",rot)


func _bridge(side: int, z: int) -> void:
	var north := z < 0
	var a := PADS[2] if north else Vector3(0,0,10)
	var b := Vector3(10*side,0,0)
	var mid := (a+b)*.5
	var normal := Vector3(1.1*side if north else float(side),0,z).normalized()
	var along := Vector3(-normal.z,0,normal.x)
	var yaw := atan2(-normal.z,normal.x)
	var rot := Vector3(0,rad_to_deg(yaw),0)
	var length := a.distance_to(b)-4.72
	var tint := "aqua" if side > 0 else "rose"
	_box(mid-Vector3.UP*.44,Vector3(5.61,.72,length),"blackout",rot)
	for i in 11:
		var c := mid+along*((i-5)*length/11.)
		_box(c-Vector3.UP*.085,Vector3(5.51,.144,length/11.-.015),"deck_tex" if i%2 else "panel",rot)
		for x in [-1.,1.]:
			_box(c+normal*2.28*x-Vector3.UP*.011,Vector3(.085,.028,length/11.-.12),tint,rot)
			_box(c+normal*1.91*x-Vector3.UP*.011,Vector3(.24,.027,.10),"hull",rot)
	# Ladder marks denote the two low-gravity spans. Amber hazard tiles
	# occupy the actual jet volume, with the nozzles always on the inside.
	if north:
		for offset in [-3.34,3.34]:
			for j in [-1,0,1]:
				_box(mid+along*(offset+j*.24),Vector3(1.35-absf(j)*.4,.024,.093),"beam",rot)
	for i in [-1,1]:
		_box(mid+along*1.7*i,Vector3(5.36,.032,.26),"blackout",rot)
		for j in range(-5,6):
			_box(mid+along*1.7*i+normal*j*.46+Vector3.UP*.006,Vector3(.24,.035,.255),"vent",rot+Vector3(0,22,0))
	var stream := _node(self,mid,yaw)
	_jet_streams.append(stream)
	var nozzles: StaticBody3D = _decor.collide(mid-normal*2.42+Vector3.UP*.57,Vector3(.92,1.16,2.74))
	nozzles.rotation.y = yaw
	for j in [-1,0,1]:
		var basis: Vector3 = mid+along*j*.91
		var mouth := basis-normal*2.46+Vector3.UP*.59
		if j == 0:
			_place_glb("res://assets/models/orbit_thruster_pod.glb", basis-normal*2.42, rot, Vector3.ONE * 0.96)
		else:
			_box(mouth,Vector3(.72,1.14,.81),"hull",rot, null,.13)
			_tube(mouth+normal*.40,.348,.19,"sun",rot+SIDE,null,.28)
			_tube(mouth+normal*.53,.237,.086,"vent",rot+SIDE)
		for i in range(-2,3):
			for k in [-1.,1.]:
				_box(basis+normal*i*.85+along*k*.122,Vector3(.10,.032,.36),"vent",rot+Vector3(0,k*-34.,0))
		_orb(Vector3(-.83,.62,j*.91),Vector3(1.13,.145,.145),"gold",stream)
		_orb(Vector3(-1.14,.62,j*.91),Vector3(.78,.17,.17),"bulb",stream)
		VfxManager.spawn_thruster_plume(stream, Vector3(-1.85, .62, j*.91), Vector3.RIGHT)
		for y in [0.,.23]:
			_box(Vector3(.81-2.*y,.57+y,j*.91),Vector3(1.21,.08,.086),"gold",Vector3.ZERO,stream)

func _work_pad(i: int) -> void:
	var origin: Vector3 = PADS[i]
	var tone := "channel"+str(i)
	var light := VisualAssets.glow(Color("797db4"))
	_pads.append(light)
	_decor._mats[tone] = light
	_tube(origin,1.785,.065,"hull",Vector3.ZERO,null,-1.,40)
	_tube(origin+Vector3.UP*.027,1.58,.032,"panel",Vector3.ZERO,null,-1.,40)
	_ring(origin+Vector3.UP*.051,1.70,.105,tone)
	_ring(origin+Vector3.UP*.055,.99,.049,tone)
	for j in 8:
		var p := j*PI*.25
		_box(origin+Vector3(cos(p)*1.29,.059,sin(p)*1.29),Vector3(.35,.035,.14),tone,Vector3(0,-rad_to_deg(p),0))
	var marker := _node(self,Vector3(DEVICES[i].x,4.25,DEVICES[i].y))
	if i == 2:
		marker.position.x = 1.56
	_markers.append(marker)
	_ring(Vector3.ZERO,.45,.07,"gold",FRONT,marker)
	for s in [-1.,1.]:
		_box(Vector3(s*.15,-.05,0),Vector3(.48,.153,.18),"gold",Vector3(0,0,s*38.),marker)
		_box(Vector3(0,-.05,s*.15),Vector3(.18,.153,.48),"gold",Vector3(-s*38.,0,0),marker)


func _instrument(parent: Node3D, at: Vector3, tone: String) -> void:
	# The hand runs clockwise as seen from the player side of the console.
	_tube(at,.754,.21,"blackout",FRONT,parent)
	preload("res://scripts/LocationDetails.gd").new().install(_node(parent,at),"dial")
	_ring(at+Vector3.BACK*.113,.71,.064,tone,FRONT,parent)
	for i in 8:
		var angle := i*PI*.25
		var p := Vector3(sin(angle)*.544,cos(angle)*.544,.124)
		_box(at+p,Vector3(.084,.178,.067),"ice", Vector3(0,0,-i*45),parent)
	var needle := _node(parent,at+Vector3.BACK*.182)
	_pointers.append(needle)
	_orb(Vector3.ZERO,Vector3(.151,.151,.10),"gold",needle)
	_box(Vector3.UP*.251,Vector3(.11,.531,.092),"gold",Vector3.ZERO,needle)
	_orb(Vector3.UP*.538,Vector3(.106,.106,.109),"bulb",needle)


func _dish(i: int) -> void:
	var side := -1. if i == 0 else 1.
	var base := _node(self,Vector3(12.91*side,0,0),-side*PI*.5)
	var tint := "magenta" if i == 0 else "ocean"
	var beacon := "channel"+str(i)
	_tube(Vector3.UP*.127,1.1,.25,"blackout",Vector3.ZERO,base,.91)
	_tube(Vector3.UP*.8,.85,1.26,"white",Vector3.ZERO,base,.53)
	_ring(Vector3.UP*.42,.813,.118,beacon,Vector3.ZERO,base)
	_box(Vector3(0,1.35,.07),Vector3(2.19,1.39,.98),tint,Vector3.ZERO,base,.19)
	_instrument(base,Vector3(0,1.35,.578),beacon)
	for s in [-1.,1.]:
		_box(Vector3(s*.87,1.94,0),Vector3(.26,1.72,.52),"ice",Vector3.ZERO,base,.09)
		_tube(Vector3(s*.889,2.63,0),.24,.42,"blackout",SIDE,base)
		_tube(Vector3(s*1.102,2.63,0),.18,.05,beacon,SIDE,base)
		_box(Vector3(s*.92,1.36,.564),Vector3(.103,.59,.092),beacon,Vector3.ZERO,base)
	_tube(Vector3.UP*2.64,.177,1.92,"hull",SIDE,base)
	var dish := _node(base,Vector3.UP*2.64)
	_antennas.append(dish)
	var bowl := Kit.lathe(PackedVector2Array([Vector2(.001,.032),Vector2(.44,.09),
		Vector2(.95,.25),Vector2(1.32,.53),Vector2(1.61,.82),Vector2(1.58,.93),
		Vector2(1.31,.68),Vector2(.93,.405),Vector2(.42,.26),Vector2(.001,.207)]),72)
	_decor.prim(bowl,Vector3.ZERO,_decor.M("white"),Vector3.ZERO,Vector3.ONE,dish)
	_ring(Vector3.UP*.875,1.6,.142,tint,Vector3.ZERO,dish)
	_ring(Vector3.UP*.437,.943,.094,beacon,Vector3.ZERO,dish)
	_tube(Vector3.UP*.74,.105,1.25,"hull",Vector3.ZERO,dish)
	_tube(Vector3.UP*1.32,.258,.34,tint,Vector3.ZERO,dish,.16)
	_orb(Vector3.UP*1.57,Vector3.ONE*.164,beacon,dish)


func _launch_bay() -> void:
	var base := _node(self,Vector3(0,0,-13.78))
	_box(Vector3.UP*.69,Vector3(2.28,1.38,1.3),"hull",Vector3.ZERO,base,.15)
	_box(Vector3.UP*1.22,Vector3(2.6,.48,1.46),"sun",Vector3.ZERO,base,.13)
	_instrument(base,Vector3(0,1.22,.69),"channel2")
	for s in [-1.,1.]:
		for i in 3:
			_box(Vector3(s*1.,.62+i*.23,.686),Vector3(.30,.092,.058),"channel2",Vector3.ZERO,base)
		_tube(Vector3(s*.98,1.52,0),.16,.13,"rose" if s<0. else "aqua",Vector3.ZERO,base)
		_box(Vector3(s*3.89,-1.,-4.72),Vector3(1.19,8.3,1.15),"hull",Vector3.ZERO,base,.2)
		_box(Vector3(s*3.89,1.28,-4.132),Vector3(.28,3.63,.19),"channel2",Vector3.ZERO,base)
	var gate := _node(base,Vector3(0,3.11,-4.72))
	_ring(Vector3.ZERO,4.,.81,"hull",FRONT,gate)
	_ring(Vector3.ZERO,3.58,.16,"channel2",FRONT,gate)
	for i in 24:
		var angle := i*TAU/24.
		var pos := Vector3(cos(angle)*3.95,sin(angle)*3.95,.38)
		_box(pos,Vector3(.44,.76,.21),"sun" if i%3==0 else "ice",Vector3(0,0,rad_to_deg(angle)),gate)
	_ship = _node(self,Vector3(0,3.08,-17.01))
	_ship.name = "Courier"
	_orb(Vector3.ZERO,Vector3(1.14,.79,2.16),"white",_ship)
	_orb(Vector3(0,.49,-.45),Vector3(.933,.61,1.23),"cockpit",_ship)
	_orb(Vector3(.24,.79,-.6),Vector3(.484,.337,.79),"beam",_ship)
	_box(Vector3(0,.68,1.06),Vector3(.23,1.75,.89),"magenta",Vector3(22,0,0),_ship,.11)
	_tube(Vector3(0,.024,1.90),.541,.25,"sun",FRONT,_ship,.505)
	_tube(Vector3(0,.024,2.103),.446,.15,"cockpit",FRONT,_ship)
	_ring(Vector3(0,.024,2.171),.421,.078,"ice",FRONT,_ship)
	for i in [-1.,1.]:
		_orb(Vector3(i*.127,.079,2.18),Vector3(.057,.103,.028),"aqua",_ship)
		_box(Vector3(i*.057,-.102,2.18),Vector3(.145,.041,.035),"aqua",Vector3(0,0,i*23.),_ship)
	_exhaust = _node(_ship,Vector3.BACK*1.42)
	for s in [-1.,1.]:
		_box(Vector3(s*1.55,0,.42),Vector3(2.62,.266,1.11),"ice",Vector3(0,s*-22,s*7),_ship,.116)
		_box(Vector3(s*2.83,.43,.91),Vector3(.201,.85,.59),"magenta",Vector3(17,0,s*-12),_ship,.081)
		_tube(Vector3(1.68*s,.06,.58),.49,1.75,"sun",FRONT,_ship,.551)
		_orb(Vector3(1.68*s,.06,-.28),Vector3(.49,.49,.46),"white",_ship)
		_tube(Vector3(1.68*s,.06,1.49),.443,.34,"blackout",FRONT,_ship,.401)
		_tube(Vector3(1.68*s,.06,1.69),.333,.086,"channel2",FRONT,_ship)
		_orb(Vector3(1.68*s,.06,.89),Vector3(.248,.248,.74),"aqua",_exhaust)
		_orb(Vector3(1.68*s,.06,.55),Vector3(.266,.266,.39),"bulb",_exhaust)
	_exhaust.hide()


func sync(phase: int, side: int, dial: float, aligned: bool, jets: bool, clock: float) -> void:
	var active := (0 if side<0 else 1) if phase<2 else 2
	var t := 0. if _reduced else clock
	if phase == 3 and _phase != 3:
		_launch_time = clock
	_phase = phase
	for i in 3:
		var current := phase < 3 and i == active
		var done := phase == 3 or (i<2 and not current and phase >= 1)
		_markers[i].visible = current
		if current:
			_markers[i].position.y = (5.24 if i<2 else 2.47)+.11*sin(t*3.)
			_markers[i].rotation.y = .7*t
			_pointers[i].rotation.z = -dial*TAU
		var tint := Color("59639b")
		if done or (current and aligned):
			tint = Color("69ffc1")
		elif current:
			tint = Color("ffcf42")*(1.23+.20*sin(4.*t))
		_pads[i].albedo_color = tint
		if i<2:
			var dish := _antennas[i]
			dish.rotation.x = .46 if done else .67
			dish.rotation.z = sin(dial*TAU)*.41 if current else 0.
			dish.rotation.y = cos(dial*TAU)*.34 if current else 0.
	var warning := smoothstep(4.,4.8,fposmod(clock,4.8))
	_jet_mat.albedo_color = Color("ff5a43")*1.65 if jets else Color("fdb849").lerp(Color("fff4e6"),warning)
	for stream in _jet_streams:
		stream.visible = jets
		stream.scale.x = 1.+.07*sin(15.*t)
	_core.position.y = .71+sin(1.11*t)*.18
	for i in _gyros.size():
		_gyros[i].rotation.x = .54+.32*sin(t+i)
		_gyros[i].rotation.y = i*PI/3.+t*(.67-i*.21)
	for i in _satellites.size():
		_satellites[i].rotation.x = .32*sin(.41*t+i)
	_exhaust.visible = phase == 3
	if phase < 3:
		_ship.position.y = 3.15+.13*sin(2.*t)
		_ship.rotation.z = -.29*sin(dial*TAU) if phase == 2 else .06*sin(t)
	else:
		var flight := clampf(clock-_launch_time,0.,2.)
		_ship.position.z = -17.01-5.*flight*flight
		_ship.position.y = 3.15+flight*flight*.9
		_ship.rotation.z = lerp_angle(_ship.rotation.z,0.,flight*.5)
		_ship.visible = flight<1.94
