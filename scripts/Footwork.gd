extends Node3D

## The cart and slick tiles share the host's simulation clock. The player under
## the hem gets pressure and proximity cues, never a view through the coat.
const Kit := preload("res://scripts/MeshKit.gd")
const TILES := [Rect2(-5.02,-.84,4.18,2.14),Rect2(.85,-.84,3.12,2.14)]
const WET := 1
const CART := 2
const STUMBLE := 3
var game
var cart := Node3D.new()
var _phase := 0.
var _level := 0
var _lean := 0.
var _warning := 0
var _cooldown := 0.
var _recover := 0.
var _entered := false
var _crossing := false
var _countered := false


func configure(main) -> void:
	game = main
	name = "Crossings"
	add_child(cart)
	for tile in TILES:
		var center: Vector2 = tile.get_center()
		var panel := Node3D.new()
		add_child(panel)
		panel.position = Vector3(center.x,.054,center.y)
		var span: float = tile.size.x
		_box(panel,Vector3.ZERO,Vector3(span,.012,tile.size.y),"59b9ce")
		for i in 6:
			_box(panel,Vector3((i-2.5)*span*.133,.013,(i%3-1)*.33),Vector3(.08 if i%2 else .16,.004,.7 if i%2 else .97),"b8f4ee",-.62)
		for side in [-1,1]:
			_box(panel,Vector3(0,.008,side*1.),Vector3(span,.01,.14),"364664")
			for i in int(span/.32):
				_box(panel,Vector3(.2+i*.32-span*.5,.017,side*1.),Vector3(.16,.005,.139),"ffce54",.5)
	cart.name = "RestockCart"
	preload("res://scripts/LocationDetails.gd").new().install(cart,"cart")
	_box(cart,Vector3(0,.26,0),Vector3(1.46,.12,.77),"3a3153")
	for x in [-.53,.53]:
		for z in [-.31,.31]:
			var tire := MeshInstance3D.new()
			cart.add_child(tire)
			tire.mesh = Kit.cyl(.137,.08,28)
			tire.rotation.x = PI*.5
			tire.position = Vector3(x,.156,z)
			tire.material_override = VisualAssets.cartoon_paint(Color("292539"))
	_box(cart,Vector3(0,.525,0),Vector3(1.34,.44,.72),"f7803c")
	for y in [.35,.68]:
		_box(cart,Vector3(0,y,0),Vector3(1.39,.064,.75),"ffc95e")
	for z in [-.31,.31]:
		_box(cart,Vector3(-.674,.72,z),Vector3(.054,.98,.054),"3e3b60")
		for i in 6:
			_box(cart,Vector3(i*.197-.5,.52,signf(z)*.364),Vector3(.105,.14,.022),"ae493e")
	_box(cart,Vector3(-.67,1.22,0),Vector3(.105,.10,.735),"ffc553")
	for i in 3:
		_box(cart,Vector3(.4*i-.39,.895,0),Vector3(.38,.395+i*.08,.55),["e5ae67","76dcae","ffdd96"][i])
		_box(cart,Vector3(.4*i-.39,.9,0),Vector3(.095,.40+i*.08,.56),"fff2d3")
	visible = false


func _box(parent: Node3D,pos: Vector3,dimensions: Vector3,color: String,yaw := 0.) -> void:
	var part := MeshInstance3D.new()
	parent.add_child(part)
	part.position = pos
	part.rotation.y = yaw
	part.mesh = Kit.rounded_box(dimensions,minf(.037,dimensions[dimensions.min_axis_index()]*.36),2)
	part.material_override = VisualAssets.cartoon_paint(Color(color))
	if dimensions.y < .04:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func reset(seed_id: int,level: int) -> void:
	_phase = float(posmod(seed_id,331)) * TAU / 331.
	_level = level
	_lean = 0.
	_recover = 0.
	_warning = 0
	_cooldown = 0.
	_crossing = false
	_entered = false
	_countered = false
	cart.position = _cart_position()


func _cart_position() -> Vector3:
	return Vector3(sin(game.elapsed_sec*(.62+.14*_level)+_phase)*3.44,0,2.42)


func _process(_delta: float) -> void:
	visible = game.playing and not game.training and not game.mission.active and game.mart.visible
	if visible:
		cart.position = _cart_position()


func on_plate(pos: Vector3) -> bool:
	return game.playing and game.held_item_node == null and not game.item_on_belt and not game.paid and game.mart.plate_at(pos) >= 0


func _penalty(seconds: float) -> void:
	_recover = seconds
	_cooldown = seconds + 1.05
	game.suspicion = minf(100.,game.suspicion + [2.,5.,8.][_level])
	if game.held_item_node:
		game.balance = minf(1.,game.balance + (.23 if game.rig.arms_tucked else .57))


func steer(pos: Vector3,want: Vector3,right: Vector3,side: int,dt: float) -> Vector3:
	if not game.playing or game.training or game.reviewing:
		return want
	if game.mission.active:
		return game.mission.steer(pos,want,dt)
	_cooldown = maxf(0.,_cooldown-dt)
	_recover = maxf(0.,_recover-dt)
	var cart_delta := _cart_position() - pos
	var near := absf(cart_delta.x)<1.72 and absf(cart_delta.z)<1.62
	if near and not _crossing:
		SoundFX.play_cart()
	_crossing = near
	var tile := -1
	for i in TILES.size():
		if TILES[i].has_point(Vector2(pos.x,pos.z)):
			tile = i
			break
	if tile >= 0 and not _entered:
		_lean = (1. if tile == 1 else -1.) * (.4+.08*_level)
		_countered = false
		SoundFX.play_skid()
	_entered = tile >= 0
	_warning = WET if _entered else (CART if near else 0)
	if _recover > 0.:
		_warning = STUMBLE
		return want*.16
	if near and absf(cart_delta.x) < 1.02 and absf(cart_delta.z) < .69 and want.dot(cart_delta) > .05:
		if _cooldown <= 0. and want.length() > 2.8:
			_penalty(.62)
		return Vector3.ZERO
	if not _entered:
		_lean = move_toward(_lean,0.,dt*2.)
		return want
	if _countered:
		return want
	# A short opposite step or a full pause takes the load off the sliding foot.
	var counter := side * _lean < 0.
	if counter or want.length() < .3:
		_lean = move_toward(_lean,0.,dt*(2.5 if counter else .79))
		_countered = is_zero_approx(_lean)
		return want*.53
	_lean += signf(_lean)*minf(want.length(),5.8)*dt*(.16+.036*_level)
	if absf(_lean) >= 1. and _cooldown <= 0.:
		_penalty(.52)
		_countered = true
		_lean = 0.
		return Vector3.ZERO
	return want*.53 + right*_lean*.82


func snapshot() -> Vector3:
	return Vector3(_warning,_lean,_recover)


func restore(data: Vector3) -> void:
	if int(data.x) != _warning:
		if int(data.x) == CART:
			SoundFX.play_cart()
		elif int(data.x) == WET:
			SoundFX.play_skid()
	_warning = int(data.x)
	_lean = data.y
	_recover = data.z


func state() -> Dictionary:
	return {"warning":_warning,"lean":_lean,"recover":_recover}
