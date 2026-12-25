extends RefCounted

## One indexed, vertex-painted surface per set. All details stay on fixtures or
## beyond the walkable floor and have no physics, interaction or clue metadata.
const Kit = preload("res://scripts/MeshKit.gd")
const BRASS := Color("ffbd54")
const LINEN := Color("fff1c8")
const SPRUCE := Color("165466")
const INK := Color("242744")
const JADE := Color("37c3b0")
const ROSE := Color("ee635d")
const ICE := Color("a4e9ff")
const BLUE := Color("45799e")
const NAMES := {
	"lobby":"EnamelPedestal", "prep":"TailorsBraid", "walk":"ArcadePilasters",
	"practice":"StudioValance", "mart":"AisleCaps", "depot":"CoolantManifold", "orbit":"SolarOutriggers",
	"dial":"EnamelDial", "laundry":"LaundryEnamel", "dryer":"DryerWindow", "shutter":"SlatCaps",
	"cart":"CartHardware"
}
var _cube := BoxMesh.new().get_mesh_arrays()
var _round := Kit.cyl(.5,1.,16).get_mesh_arrays()
var _quad := QuadMesh.new().get_mesh_arrays()
var _frame := Transform3D.IDENTITY
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _normals := PackedVector3Array()
var _indices := PackedInt32Array()


func install(parent: Node, room: String, trim := SPRUCE, accent := BRASS) -> void:
	match room:
		"lobby": _podium()
		"prep": _tailor(Vector3.ZERO)
		"walk": _arcade(trim,accent)
		"practice":
			_tailor(Vector3(4.48,.05,-8.8))
			_studio()
		"mart": _market()
		"cart": _cart()
		"depot": _depot()
		"orbit": _orbit()
		"dial": _dial()
		"laundry": _laundry()
		"dryer": _porthole(Vector3.ZERO)
		"shutter": _slats()
		_: return
	if room in ["practice", "mart"]:
		_counter()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node := MeshInstance3D.new()
	node.name = NAMES[room]
	node.mesh = mesh
	node.material_override = VisualAssets.cartoon_paint(Color.WHITE,true)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1 if room in ["lobby","prep","walk"] else 16
	parent.add_child(node)


func _stamp(src: Array, at: Vector3, size: Vector3, paint: Color, rotation := Vector3.ZERO) -> void:
	var v: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var offset := _vertices.size()
	var basis := _frame.basis * Basis.from_euler(rotation)
	at = _frame * at
	var linear := paint.srgb_to_linear()
	for i in v.size():
		_vertices.append(at + basis * (v[i] * size))
		_normals.append(basis * (n[i] / size).normalized())
		_colors.append(linear)
	for i in idx:
		_indices.append(offset + i)


func _box(at: Vector3, size: Vector3, color: Color, roll := 0.) -> void:
	_stamp(_cube,at,size,color,Vector3(0,0,roll))


func _disc(at: Vector3, diameter: float, height: float, color: Color, rotation := Vector3.ZERO) -> void:
	_stamp(_round,at,Vector3(diameter,height,diameter),color,rotation)


func _face(at: Vector3, w: float, h: float, color: Color, roll := 0.) -> void:
	_stamp(_quad,at,Vector3(w,h,1.),color,Vector3(0,0,roll))


# Painted arcs use a single strip of triangles, clockwise from twelve o'clock.
func _arc(at: Vector3, r: float, width: float, start: float, sweep: float, tint: Color) -> void:
	var steps := maxi(4,ceili(absf(sweep)*13.))
	var ink := tint.srgb_to_linear()
	for j in steps+1:
		var a := start + sweep * j / steps
		var axis := Vector3(sin(a),cos(a),0)
		var i := _vertices.size()
		for radius in [r-width*.5,r+width*.5]:
			_vertices.append(_frame * (at + axis*radius))
			_normals.append(_frame.basis.z)
			_colors.append(ink)
		if j:
			_indices.append_array(PackedInt32Array([i-2,i-1,i+1,i-2,i+1,i]))


func _podium() -> void:
	# Restrict the rim to the space beneath the trio's shoes in the portrait.
	var rim := Kit.cyl(.5,1.,48).get_mesh_arrays()
	for tier in [[-.145,2.22,.052,INK],[-.092,2.28,.054,BRASS],[-.046,2.22,.04,SPRUCE],
			[-.021,2.13,.014,JADE],[-.012,1.96,.008,BRASS],[-.006,1.91,.006,SPRUCE]]:
		_stamp(rim,Vector3(0,tier[0],0),Vector3(tier[1],tier[2],tier[1]),tier[3])
	for i in range(-5,6):
		var a := i*.235
		_disc(Vector3(sin(a)*1.015,-.013,cos(a)*1.015),.052,.006,LINEN)


func _tailor(origin: Vector3) -> void:
	# A woven stripe with running stitches links the two pendant fittings.
	_box(origin+Vector3(0,3.61,-2.31),Vector3(9.88,.20,.10),SPRUCE)
	_box(origin+Vector3(0,3.50,-2.31),Vector3(9.88,.034,.11),BRASS)
	for i in range(-17,18):
		_box(origin+Vector3(i*.276,3.61,-2.246),Vector3(.15,.03,.018),LINEN,.19)
	for side in [-1.,1.]:
		var socket := origin+Vector3(1.347*side,3.59,.085)
		_disc(socket,.127,.074,BRASS)
		_disc(socket+Vector3.UP*.074,.09,.075,SPRUCE)
		_disc(socket+Vector3.UP*.128,.127,.034,BRASS)
		var cord := socket + Vector3(.307*side,-.57,0)
		_disc(cord,.017,.40,INK)
		_disc(cord+Vector3.DOWN*.22,.068,.084,BRASS)


func _studio() -> void:
	# Scalloped awning above the practice chiller, clear of the aisle signs.
	var front := Vector3(PI*.5,0,0)
	_box(Vector3(-4.5,4.64,-9.2),Vector3(6.96,.12,1.17),SPRUCE)
	for i in range(-7,8):
		var p := Vector3(-4.5+i*.46,4.49,-8.66)
		var color := ROSE if i%2 == 0 else LINEN
		_box(p,Vector3(.46,.26,.12),color)
		_disc(p+Vector3.DOWN*.115,.46,.118,color,front)
		_disc(p+Vector3(0,-.153,.067),.07,.025,BRASS,front)
	for x in [-8.35,10.5]:
		for z in [-7.,-3.,1.,5.,9.]:
			var p := Vector3(x-signf(x)*.13,3.35,z)
			_box(p,Vector3(.10,.19,.40),SPRUCE)
			_disc(p-Vector3(signf(x)*.064,0,0),.15,.043,BRASS,Vector3(0,0,PI*.5))


func _arcade(trim: Color, accent: Color) -> void:
	_tailor(Vector3(0,0,-8.6))
	for side in [-1.,1.]:
		# The first tracking shot faces back at the wardrobe.
		_box(Vector3(5.99*side,.68,-4.),Vector3(.11,1.36,13.45),trim)
		_box(Vector3(5.95*side,1.37,-4.),Vector3(.17,.097,13.45),accent)
		for z in [-8.,-4.,0.]:
			var sconce := Vector3(5.88*side,2.71,z)
			_box(sconce,Vector3(.30,1.49,.51),INK)
			_disc(sconce-Vector3(.13*side,0,0),.43,1.19,LINEN)
			for h in [-.61,.61]:
				_disc(sconce+Vector3(-.13*side,h,0),.49,.112,accent)
		var post := Vector3(5.26*side,0,2.66)
		_box(post+Vector3.UP*2.2,Vector3(.61,4.4,.32),INK)
		for i in range(-1,2):
			_disc(post+Vector3(i*.163,2.2,-.157),.143,4.16,trim)
		for h in [.16,4.28]:
			_box(post+Vector3.UP*h,Vector3(.76,.27,.53),trim)
			_box(post+Vector3.UP*(h+.10),Vector3(.78,.082,.55),accent)
		var lamp := post+Vector3(0,2.93,-.325)
		_box(lamp,Vector3(.41,1.24,.21),INK)
		_disc(lamp+Vector3.FORWARD*.13,.306,.98,LINEN)
		for h in [-.52,.52]:
			_disc(lamp+Vector3(0,h,-.13),.37,.105,accent)


func _market() -> void:
	for i in 3:
		var enamel: Color = [Color("4c9fd2"),JADE,Color("a877cc")][i]
		for side in [-1.,1.]:
			var cap := Vector3((i-1)*5.8,2.09,-4.1+2.70*side)
			_box(cap,Vector3(1.62,.067,.24),INK)
			_box(cap+Vector3.UP*.051,Vector3(1.56,.04,.23),BRASS)
			_box(cap+Vector3.UP*.124,Vector3(1.42,.11,.205),enamel)
			for j in range(-2,3):
				_box(cap+Vector3(j*.21,.122,.108*side),Vector3(.11,.063,.026),LINEN,-.42)
			for x in [-.69,.69]:
				_disc(cap+Vector3(x,-1.83,0),.183,.35,INK)
				_disc(cap+Vector3(x,-1.73,0),.19,.05,BRASS)


func _counter() -> void:
	# Customer side, facing down the -X axis. Keep the scanner and
	# robot display clear until the existing verdict animation plays.
	var steel := Color("aec3d2")
	for x in [6.67,7.63]:
		_box(Vector3(x,1.206,4.35),Vector3(.016,.004,2.33),LINEN)
		for i in 5:
			var screw := Vector3(x,1.209,3.15+i*.60)
			_disc(screw,.031,.008,INK)
			_disc(screw+Vector3.UP*.004,.019,.005,steel)
	for x in [6.79,7.51]:
		for z in [5.735,6.225]:
			_disc(Vector3(x,1.149,z),.036,.011,INK)
			_disc(Vector3(x,1.155,z),.022,.007,steel)
		_box(Vector3(x,1.149,5.98),Vector3(.021,.01,.32),SPRUCE)
	for z in [5.77,6.19]:
		_box(Vector3(7.15,1.158,z),Vector3(.55,.002,.007),ICE)
	# Brass edging and fasteners across the striped counter front.
	for y in [.35,.89]:
		_box(Vector3(6.628,y,5.2),Vector3(.044,.04,3.95),SPRUCE)
		_box(Vector3(6.602,y,5.2),Vector3(.011,.012,3.9),BRASS)
		for z in [3.34,4.27,5.2,6.13,7.06]:
			_disc(Vector3(6.593,y,z),.037,.012,BRASS,Vector3(0,0,PI*.5))
	# Local coordinates of the register GLB, including its tilted monitor.
	var mount := Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(7.50,1.13,6.92))
	_frame = mount
	_box(Vector3(0,.33,.254)*1.22,Vector3(.424,.017,.015),BRASS)
	for i in 8:
		_box(Vector3(-.229+i*.032,.309,.311),Vector3(.015,.064,.011),SPRUCE)
	_box(Vector3(.165,.318,.311),Vector3(.132,.053,.011),JADE)
	_box(Vector3(0,.099,.319),Vector3(.568,.012,.009),SPRUCE)
	_box(Vector3(0,.109,.328),Vector3(.183,.044,.021),BRASS)
	_frame = mount * Transform3D(Basis(Vector3.RIGHT,deg_to_rad(-14.)),Vector3(-.10,.49,.12)*1.22)
	_box(Vector3(0,0,.085),Vector3(.314,.168,.02),INK)
	_face(Vector3(0,0,.096),.283,.134,SPRUCE)
	for i in 4:
		_face(Vector3(-.084+i*.055,0,.098),.032,.01,ICE)
	# Inset card reader with individual tactile keys.
	_frame = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-25.),-PI*.5,0.)),Vector3(6.88,1.42,6.72))
	_face(Vector3(0,.045,.026),.116,.067,JADE)
	_face(Vector3(-.013,.062,.027),.073,.006,ICE)
	for row in 3:
		for col in 3:
			_box(Vector3((col-1)*.042,-.017-.03*row,.028),Vector3(.032,.021,.01),BRASS if col==2 else LINEN)
	_frame = Transform3D.IDENTITY


func _cart() -> void:
	# One moving batch, parented to the original timed crossing.
	for side in [-1.,1.]:
		for x in [-.53,.53]:
			var axle := Vector3(x,.156,side*.31)
			var rot := Vector3(PI*.5,0,0)
			_disc(axle,.19,.089,JADE,rot)
			_disc(axle,.122,.098,LINEN,rot)
			_disc(axle,.067,.106,INK,rot)
		for i in 6:
			var slot := Vector3(i*.197-.5,.52,side*.378)
			_box(slot,Vector3(.087,.115,.01),Color("763445"))
			_box(slot-Vector3.UP*.064,Vector3(.094,.012,.011),BRASS)
		for x in [-.649,.649]:
			_box(Vector3(x,.52,side*.362),Vector3(.036,.31,.021),BRASS)
		for i in 3:
			var sticker := Vector3(.4*i-.282,.91+i*.023,side*.278)
			_box(sticker,Vector3(.108,.104,.01),LINEN)
			for j in 4:
				_box(sticker+Vector3(-.027+j*.018,0,side*.006),Vector3(.006 if j%2 else .012,.061,.003),INK)
	for i in 7:
		_box(Vector3(-.67,1.22,(i-3)*.068),Vector3(.109,.104,.035),SPRUCE)


func _depot() -> void:
	# Twin heat exchangers mounted between the cold-room fans.
	for z in [-11.02,-3.81]:
		var face := 1. if z < -8. else -1.
		var p := Vector3(-.48,2.72,z)
		_box(p,Vector3(2.72,2.67,.36),INK)
		for i in range(-5,6):
			var y := i*.212
			_box(p+Vector3(0,y,.224*face),Vector3(2.16,.12,.13),BLUE)
			_box(p+Vector3(0,y+.058,.285*face),Vector3(2.12,.033,.072),ICE)
		for side in [-1.,1.]:
			var line := p+Vector3(1.23*side,0,.235*face)
			_disc(line,.216,3.37,BLUE)
			for h in [-1.39,-.76,.76,1.39]:
				_disc(line+Vector3.UP*h,.312,.19,SPRUCE)
				_disc(line+Vector3.UP*h,.327,.075,BRASS)


func _slats() -> void:
	_frame = Transform3D(Basis(Vector3.UP,PI), Vector3.ZERO)
	for row in 8:
		var at := Vector3(0,(row-3.5)*.32,.086)
		_face(at+Vector3.UP*.098,4.12,.03,ICE)
		_face(at-Vector3.UP*.116,4.12,.043,BLUE if row%2==0 else INK)
		for side in [-1.,1.]:
			var cap := at+Vector3(1.914*side,0,.025)
			_box(cap,Vector3(.214,.28,.077),INK)
			_disc(cap+Vector3.BACK*.057,.108,.049,ICE,Vector3(PI*.5,0,0))


func _orbit() -> void:
	# Keep the deployment frames outboard of both moving antenna bowls.
	for side in [-1.,1.]:
		for end in [-1.,1.]:
			var mast := Vector3(15.64*side,0,2.67*end)
			for z in [-.38,.38]:
				_box(mast+Vector3(0,2.58,z),Vector3(.111,5.16,.111),ICE)
			for i in 6:
				var angle := .74 if i%2 else -.74
				_stamp(_cube,mast+Vector3.UP*(.43+i*.86),Vector3(.099,1.15,.099),BLUE,Vector3(angle,0,0))
			var wing := mast+Vector3(0,3.62,2.*end)
			_box(wing,Vector3(.17,2.98,3.19),BRASS)
			_box(wing+Vector3(-.07*side,0,0),Vector3(.087,2.85,3.08),INK)
			_frame = Transform3D(Basis(Vector3.UP,-side*PI*.5),wing)
			# Individual cells with interconnects, two busbars and corner clamps.
			for row in 4:
				for col in 3:
					var p := Vector3(col-1,(row-1.5)*.69,.13)
					_box(p,Vector3(.95,.64,.056),Color("515fb4") if (row+col)%2 else Color("4566b6"))
					for j in range(-2,3):
						_face(p+Vector3(j*.16,0,.031),.022,.64,Color("2d357a"))
					for s in [-1.,1.]:
						_face(p+Vector3(0,s*.166,.034),.95,.026,Color("90b5ec"))
						_face(p+Vector3(.45,s*.166,.036),.061,.066,ICE)
			for x in [-1.,1.]:
				for y in [-1.,1.]:
					var corner := Vector3(x*1.502,y*1.39,.17)
					_box(corner,Vector3(.257,.226,.11),LINEN)
					_disc(corner+Vector3.BACK*.058,.12,.027,INK,Vector3(PI*.5,0,0))
			_frame = Transform3D.IDENTITY


func _dial() -> void:
	# The eight existing luminous marks and the moving hand stay in front.
	_arc(Vector3.BACK*.11,.428,.026,0.,TAU,Color("7080b8"))
	_arc(Vector3.BACK*.111,.272,.23,0.,TAU,Color("394373"))
	_arc(Vector3.BACK*.113,.218,.047,0.,TAU,INK)
	_arc(Vector3.BACK*.114,.648,.017,0.,TAU,Color("8faae1"))
	for i in 32:
		if i%4:
			var a := i*TAU/32.
			_face(Vector3(.585*sin(a),.585*cos(a),.116),.021,.077 if i%2==0 else .044,ICE,-a)
	# The reflection on the enamel follows the edge, away from the needle tip.
	_arc(Vector3.BACK*.118,.365,.037,-1.24,.65,Color("92a9dd"))
	_arc(Vector3.BACK*.118,.365,.037,-.47,.16,Color("92a9dd"))


func _porthole(at: Vector3) -> void:
	# Fixed glass highlights sit just above the rotating paddles.
	_arc(at+Vector3.BACK*.142,.76,.354,0.,TAU,Color("24325f"))
	_arc(at+Vector3.BACK*.145,.526,.05,0.,TAU,Color("493683"))
	_arc(at+Vector3.BACK*.146,.343,.29,0.,TAU,Color("272052"))
	_arc(at+Vector3.BACK*.212,.81,.076,-1.29,.761,ICE)
	_arc(at+Vector3.BACK*.212,.81,.076,-.423,.174,ICE)
	_arc(at+Vector3.BACK*.213,.831,.045,1.934,.64,JADE)
	_arc(at+Vector3.BACK*.298,1.146,.051,-.99,1.88,Color("fffaf3"))
	_arc(at+Vector3.BACK*.298,1.146,.043,2.04,2.2,Color("d9a9c9"))


func _laundry() -> void:
	var plum := Color("653562")
	var pink := Color("e85c8e")
	var cream := Color("fff3df")
	var aqua := Color("89efe3")
	# Diner tilework wraps each wall, with a candy-stripe cornice above the windows.
	for wall in 4:
		_frame = Transform3D(Basis(Vector3.UP,wall*PI*.5),Vector3(0,0,0))
		_box(Vector3(0,.125,-9.689),Vector3(19.57,.25,.128),plum)
		_box(Vector3(0,.266,-9.648),Vector3(19.47,.041,.082),cream)
		for row in 3:
			_face(Vector3(0,.744+row*.47,-9.742),19.5,.029,pink)
		for j in range(-10,11):
			_face(Vector3(j*.92,1.2,-9.74),.027,1.87,pink)
		_box(Vector3(0,6.207,-9.553),Vector3(19.2,.131,.148),cream)
		for j in range(-10,11):
			for dx in [-.13,.13]:
				_face(Vector3(j*.9+dx,6.622,-9.535),.131,.55,pink if dx<0 else plum,-.43)
		for x in [-9.,-6.,-3.,0.,3.,6.,9.]:
			_box(Vector3(x,2.395,-9.69),Vector3(.29,.177,.268),plum)
			_box(Vector3(x,5.983,-9.69),Vector3(.29,.216,.268),pink)
	# The big washers face each other. Hardware stays outside the mission drum.
	for side in [-1.,1.]:
		_frame = Transform3D(Basis(Vector3.UP,-side*PI*.5),Vector3(8.93*side,2.15,0))
		_porthole(Vector3(0,-.18,1.09))
		for s in [-1.,1.]:
			for j in 4:
				var slot := Vector3(1.158*s,-1.56-.093*j,1.081)
				_face(slot,.689,.051,plum)
				_face(slot+Vector3.UP*.024,.689,.017,pink)
			for y in [-.547,.209]:
				var clamp_pos := Vector3(s*1.366,y,1.144)
				_box(clamp_pos,Vector3(.353,.246,.153),plum)
				_box(clamp_pos+Vector3.BACK*.087,Vector3(.259,.141,.069),aqua)
			for y in [1.54,-1.736]:
				_disc(Vector3(s*1.633,y,1.074),.132,.047,plum,Vector3(PI*.5,0,0))
				_face(Vector3(s*1.633,y,1.101),.079,.022,cream,-.5)
			for y in [1.862,1.931]:
				_face(Vector3(0,y,1.082),3.14,.036,pink)
		_box(Vector3(1.46,-.17,1.277),Vector3(.134,.934,.175),pink)
		_box(Vector3(1.46,-.17,1.367),Vector3(.075,.677,.034),cream)
		for i in 4:
			_arc(Vector3(-1.+i*.34,1.54,1.161),.131,.028,0.,TAU,JADE)
	_frame = Transform3D.IDENTITY
	# Metallic tracks frame the sliding dryer without obscuring its travel.
	for y in [.516,3.932]:
		_box(Vector3(0,y,-8.01),Vector3(6.27,.119,.176),plum)
		_box(Vector3(0,y+.023,-7.919),Vector3(5.99,.036,.045),aqua)
	for side in [-1.,1.]:
		for y in [1.16,3.26]:
			for j in 4:
				_face(Vector3(side*2.812,y+.1*j,-7.907),.383,.053,plum)
