extends "res://scripts/MartDecor.gd"

## A walkable continuation of the costume room. The cooler, counter, reader,
## clerk and green door use exactly the same transforms as in the supermarket.
const OBSTACLES := [
	Vector4(-4.5,-10.25,3.45,1.25), # cooler
	Vector4(7.4,5.2,.75,2.3), Vector4(10.2,5.4,.25,1.7), # counter and back bar
	Vector4(6.35,11.75,4.15,.25), Vector4(-6.35,11.75,4.15,.25), # storefront
	Vector4(.95,-11.75,9.8,.25), Vector4(-8.60,0,.25,11.5), Vector4(10.75,0,.25,11.5),
	Vector4(4.48,-11.07,5.1,.35), # backstage mural
	Vector4(.91,-10.27,1.08,.81), # costume rack
	Vector4(8.07,-10.58,1.1,.48), # stage door
	Vector4(7.55,-8.94,.58,.47), # citrus crate
]


class DoorCard extends Label3D:
	var gate := false
	var drill := false

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
			localize()

	func localize() -> void:
		var ko := GameProfile.language == "ko"
		if drill:
			text = "경비 연습 · Shift" if ko else "Guard Drill · Shift"
		elif gate:
			text = "1단계" if ko else "Stage 1"
		else:
			text = "연습실" if ko else "Training"
		var face := font if font != null else ThemeDB.fallback_font
		var width := face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		var span := 1.65 if drill else (1.0 if gate else 2.39)
		pixel_size = minf(.0041 if gate or drill else .0054,span/maxf(1.,width))


func build_room() -> void:
	_studio()
	_storefront()
	_beyond_the_doors()
	_cooler()
	for bay in 2:
		_vibration_plate(bay)
	_checkout()
	_flush_stock()
	_directions()
	_cardboard_guard()


func _studio() -> void:
	collide(Vector3(0,-.25,0),Vector3(32,.5,38))
	box(Vector3(.95,-.25,0),Vector3(19.7,.5,23.6),M("floor"),.01)
	box(Vector3(.95,4.85,0),Vector3(19.7,.3,23.6),M("ceiling"),.01)
	for i in range(5,OBSTACLES.size()):
		var o: Vector4 = OBSTACLES[i]
		var h := 4.7 if i < 8 else (.86 if i == 11 else 3.45)
		var center := Vector3(o.x,h*.5,o.y)
		var extent := Vector3(o.z*2.,h,o.w*2.)
		collide(center,extent)
		if i < 8:
			box(center,extent,M("wall"),.02)
	for x in [-8.35,10.5]:
		var side := signf(x)
		for y in [.18,3.66]:
			box(Vector3(x-side*.05,y,0),Vector3(.15,.32,23.),M("wood_dark"))
			box(Vector3(x-side*.12,y+.075,0),Vector3(.06,.065,23.),M("mustard"))
		for z in [-7.,-3.,1.,5.,9.]:
			box(Vector3(x-side*.07,1.98,z),Vector3(.14,3.34,.17),M("wood"))
		for i in 3:
			var z := -5.+i*4.
			box(Vector3(x-side*.09,2.18,z),Vector3(.08,1.89,1.58),M("navy"))
			box(Vector3(x-side*.15,2.18,z),Vector3(.08,1.75,1.45),M("cream"))
			var group := ["head","torso","legs"] if x < 0. else ["legs","torso","head"]
			icon_quad("res://assets/icons/talk_"+group[i]+".svg",Vector3(x-side*.21,2.18,z),1.26,-90.*side,null,false).layers = 16
	for z in [-6.,.6,7.7]:
		box(Vector3(.98,4.53,z),Vector3(19.42,.26,.34),M("wood"))
		for x in [-4.5,1.,6.5]:
			cyl(Vector3(x,4.15,z),.033,.59,M("navy"))
			cyl(Vector3(x,3.85,z),.52,.18,M("pine"),Vector3.ZERO,.24)
			cyl(Vector3(x,3.73,z),.53,.075,M("mustard"))
			ball(Vector3(x,3.70,z),.21,M("bulb"),Vector3(1,.54,1))
			omni(Vector3(x,3.39,z),Color("ffe4b4"),.88,7.5)
	var set_piece := VisualAssets.instantiate_glb("res://assets/models/dressing_room.glb")
	if set_piece:
		set_piece.name = "WardrobeStage"
		b.add_child(set_piece)
		# The exported floor tops at -.039, with the rug sewn just above it.
		set_piece.position = Vector3(4.48,.05,-8.8)
		VisualAssets.cartoon_cast(set_piece)
	_marquee(Vector3(4.48,2.12,-10.66),0.,"지구마트",.91)


func _beyond_the_doors() -> void:
	# A glimpse of the destination beyond the glass, instead of a street.
	box(Vector3(0,-.27,14.3),Vector3(28,.5,5.6),M("floor"))
	box(Vector3(0,2.5,17.),Vector3(30,5.,.35),M("wall"))
	for i in range(-7,8):
		box(Vector3(i*1.74,3.42,16.25),Vector3(1.74,.18,1.5),M("coral") if i%2 == 0 else M("cream"),.064,Vector3(14,0,0))
	_marquee(Vector3(0,2.26,16.5),180.,"지구마트",1.16)
	for side in [-1.,1.]:
		for i in 4:
			box(Vector3(side*(3.5+1.87*i),1.37,16.31),Vector3(1.74,2.74,.28),M("mint" if i%2 else "teal"),.10)


func _lettering(parent: Node3D, pos: Vector3, caption: String, cap_height: float, ink: Color = Color("362033")) -> Label3D:
	if caption != "출구":
		return super._lettering(parent,pos,caption,cap_height,ink)
	return _route_card(parent,pos,true)


func _route_card(parent: Node3D,pos: Vector3,gate: bool) -> Label3D:
	var card := DoorCard.new()
	card.gate = gate
	card.position = pos
	card.layers = 16
	card.double_sided = false
	card.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.font = GameProfile.font
	card.font_size = 100
	card.outline_modulate = Color("231936")
	card.outline_size = 9
	parent.add_child(card)
	card.localize()
	return card


func _aisle_sign(center: Vector3, _color: String, _number: String, _title: String, _icon: String) -> void:
	# Use the suspended cooler sign for training. Keep the A/B shelf tags.
	for side in [-1.,1.]:
		cyl(center+Vector3(side*1.05,.66,0),.029,.69,M("navy"))
	box(center,Vector3(3.68,.93,.24),M("navy"),.11)
	box(center+Vector3(0,0,.10),Vector3(3.56,.81,.16),M("mustard"),.08)
	box(center+Vector3(0,0,.17),Vector3(3.4,.66,.085),M("pine"),.04)
	_route_card(b,center+Vector3(0,0,.23),false)
	for side in [-1.,1.]:
		icon_quad("res://assets/icons/seal_0.svg",center+Vector3(1.42*side,0,.24),.45,0,null,false).layers = 16


func _trail(parent: Node3D,start: Vector3,finish: Vector3,color: String) -> void:
	var offset := finish-start
	var yaw := rad_to_deg(atan2(offset.x,offset.z))
	var basis := Basis(Vector3.UP,deg_to_rad(yaw))
	var count := maxi(2,roundi(offset.length()/.93))
	for i in count:
		var p := start.lerp(finish,float(i)/count)
		for side in [-1.,1.]:
			var arm := box(p+basis*Vector3(.143*side,0,0),Vector3(.371,.012,.104),M(color),.005,Vector3(0,yaw+32.*side,0),parent)
			arm.layers = 16
			arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _directions() -> void:
	for i in 3:
		var trail := Node3D.new()
		trail.name = ["ToCooler","ToCheckout","ToStageOne"][i]
		b.add_child(trail)
		b.practice_paths.append(trail)
		trail.visible = i == 0
	# The two approaches are intentionally identical, even after a wrong order.
	for x in [-5.98,-3.02]:
		_trail(b.practice_paths[0],Vector3(x,.017,-5.12),Vector3(x,.017,-7.3),"marine")
	_trail(b.practice_paths[1],Vector3(-4.5,.017,-6.75),Vector3(4.9,.017,4.52),"mustard")
	_trail(b.practice_paths[2],Vector3(4.72,.017,5.8),Vector3(0,.017,10.33),"pine")


func _cardboard_guard() -> void:
	# Decorative standee off the checkout corridor (zero collision, not in staff_npcs)
	# so Head sees a sight-cone practice zone along the yellow carry path.
	var standee := Node3D.new()
	standee.name = "CardboardGuard"
	standee.position = Vector3(2.85,0.,-2.55)
	standee.rotation_degrees = Vector3(0.,-132.,0.)
	b.add_child(standee)
	box(Vector3(0,.04,0),Vector3(.92,.08,.76),M("wood_dark"),.01,Vector3.ZERO,standee)
	for side in [-1.,1.]:
		box(Vector3(.30*side,.86,-.18),Vector3(.07,1.68,.07),M("wood"),.01,Vector3(12.,0.,0.),standee)
	box(Vector3(0,.98,0),Vector3(.96,1.64,.08),M("cream"),.02,Vector3.ZERO,standee)
	box(Vector3(0,.98,-.03),Vector3(1.04,1.72,.05),M("navy"),.02,Vector3.ZERO,standee)
	var eye := icon_quad("res://assets/icons/alert_eye.svg",Vector3(0,1.44,.065),.44,0.,standee,false)
	eye.layers = 16
	var head := icon_quad("res://assets/icons/talk_head.svg",Vector3(0,.88,.065),.62,0.,standee,false)
	head.layers = 16
	var card := DoorCard.new()
	card.drill = true
	card.position = Vector3(0,2.04,.06)
	card.layers = 16
	card.double_sided = false
	card.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.font = GameProfile.font
	card.font_size = 96
	card.outline_modulate = Color("231936")
	card.outline_size = 9
	standee.add_child(card)
	card.localize()
	# Painted floor sight-zone stripes sweeping toward the carry trail.
	for i in 4:
		var dist := .95 + i * .78
		var span := .72 + i * .58
		var stripe := box(Vector3(0,.015,dist),Vector3(span,.008,.18),M("mustard" if i%2==0 else "coral"),.004,Vector3.ZERO,standee)
		stripe.layers = 16
		stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
