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
	"practice":"StudioValance", "mart":"AisleCaps", "depot":"CoolantManifold", "orbit":"SolarOutriggers"
}
var _cube := BoxMesh.new().get_mesh_arrays()
var _round := Kit.cyl(.5,1.,16).get_mesh_arrays()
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
		"depot": _depot()
		"orbit": _orbit()
		_: return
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
	var basis := Basis.from_euler(rotation)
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
			for row in 4:
				for col in 3:
					var p := wing+Vector3(-.13*side,(row-1.5)*.69,(col-1)*1.0)
					_box(p,Vector3(.056,.64,.95),Color("515fb4") if (row+col)%2 else Color("4566b6"))
					_box(p+Vector3(-.037*side,.195,0),Vector3(.025,.025,.918),ICE)
