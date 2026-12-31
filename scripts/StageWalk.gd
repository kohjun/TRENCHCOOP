extends CanvasLayer

## A private corridor. Only the player-facing transition owns the clock here.
## The host still owns the actual launch and removes the black frame on entry.
signal finished

const UI = preload("res://scripts/Sticker.gd")
const MeshKit = preload("res://scripts/MeshKit.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const LENGTH := 6.20
const GATE := 2.96
const KO := ["지구마트","냉동 물류센터","궤도 우주항"]
const TRIM := [Color("13aeae"),Color("5fbfff"),Color("9970f4")]
const POP := [Color("ffb23c"),Color("7fffea"),Color("ff809d")]

var _time := 0.
var _index := 0
var _running := false
var _reduced := false
var _cover: ColorRect
var _film: TextureRect
var _overlay: Control
var _world: SubViewport
var _cam: Camera3D
var _trio: Node3D
var _joint := {}
var _doors: Array[Node3D] = []
var _paints := {}
var _step := 0
var _ding := false


func begin(style: int, destination: int) -> void:
	if _cover:
		return
	layer = 22
	_index = clampi(destination,1,3)-1
	_reduced = GameProfile.setting("reduce_motion",false)
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	add_child(_cover)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		_world = SubViewport.new()
		_world.own_world_3d = true
		_world.size = VisualAssets.stage_pixels()
		_world.msaa_3d = Viewport.MSAA_4X
		_world.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		add_child(_world)
		_cam = Camera3D.new()
		_cam.fov = 45.
		_world.add_child(_cam)
		preload("res://scripts/SceneGrade.gd").portrait(_cam,"walk")
		VisualAssets.attach_outline_postprocess(_cam,1)
		_set_up(style)
		_film = TextureRect.new()
		_film.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_film.texture = _world.get_texture()
		_cover.add_child(_film)
		_overlay = Control.new()
		_film.add_child(_overlay)
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay.draw.connect(_frame)
		_cover.resized.connect(_fit)
		get_window().size_changed.connect(_fit)
		_fit()
		_pose()
	_running = true
	SoundFX.foley.play("rustle")


func _fit() -> void:
	_world.size = VisualAssets.stage_pixels()
	_film.size = Vector2(16.,9.)*minf(_cover.size.x/16.,_cover.size.y/9.)
	_film.position = (_cover.size-_film.size)*.5


func finish() -> void:
	if not _running:
		return
	_running = false
	if _film:
		_film.hide()
	finished.emit()


func _process(delta: float) -> void:
	if not _running:
		return
	_time += delta
	if _time >= LENGTH:
		finish()
		return
	if _film:
		_pose()
	if not _ding and _time >= 3.75:
		_ding = true
		SoundFX.foley.play("restore")
		SoundFX.play_ping()


func _box(parent: Node, at: Vector3, dims: Vector3, color: Color, bevel := .035) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = MeshKit.rounded_box(dims,bevel,2)
	if not _paints.has(color):
		_paints[color] = VisualAssets.cartoon_paint(color)
	part.material_override = _paints[color]
	parent.add_child(part)
	part.position = at
	return part


func _model(key: String, at: Vector3, scale_factor := 1.) -> Node3D:
	var node := VisualAssets.instantiate_glb("res://assets/models/"+key+".glb")
	_world.add_child(node)
	if key.begins_with("mart_"):
		var vinyl := VisualAssets.cartoon_paint(Color.WHITE,true)
		for part in node.find_children("*","MeshInstance3D",true,false):
			part.material_override = vinyl
	else:
		VisualAssets.cartoon_cast(node)
	node.position = at
	node.scale = Vector3.ONE*scale_factor
	return node


func _set_up(style: int) -> void:
	var trim: Color = TRIM[_index]
	var accent: Color = POP[_index]
	_trio = _model("disguise",Vector3.ZERO)
	Style.dress_trio(_trio,style)
	for key in ["Coat","Captain","BootL","BootR","Wave","Carry"]:
		_joint[key] = _trio.find_child(key,true,false)
	var shadow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = .94
	disc.bottom_radius = .94
	disc.height = .001
	shadow.mesh = disc
	shadow.material_override = VisualAssets.glow(Color("301138"),1.,.5)
	_trio.add_child(shadow)
	shadow.position.y = .010
	shadow.scale.z = .77

	_model("dressing_room",Vector3(0,0,-8.6))
	var floor_a: Color = [Color("fff2da"), Color("d8f3ff"), Color("343764")][_index]
	var floor_b: Color = [Color("ffd9ba").lerp(trim, .15), Color("a7dbf5"), Color("26264d")][_index]
	var ceiling_col: Color = [Color("ffe8ca"), Color("bfe6f8"), Color("1c1a3a")][_index]
	var wall_col: Color = [trim.lightened(.54), Color("b8e2f6"), Color("2d2b57")][_index]
	_box(_world,Vector3(0,-.11,5),Vector3(18,.20,30),floor_b)
	for i in range(-2,13):
		for j in range(-4,5):
			var tile: Color = floor_a if (i+j)%2 == 0 else floor_b
			_box(_world,Vector3(j*1.44,-.05,i*1.44),Vector3(1.432,.10,1.432),tile,.01)
	_box(_world,Vector3(0,6,4),Vector3(18,.18,32),ceiling_col)
	_box(_world,Vector3(0,3,16),Vector3(18,6,.15),wall_col)
	for side in [-1,1]:
		_box(_world,Vector3(side*6.15,3,4),Vector3(.25,6,32),wall_col)
		_box(_world,Vector3(side*1.76,.003,3),Vector3(.14,.006,16),trim)
		for z in [-3.,.5,4.,7.5,11.,14.5]:
			_box(_world,Vector3(side*2.2,5.81,z),Vector3(2.,.20,.47),UI.INK)
			_box(_world,Vector3(side*2.2,5.70,z),Vector3(1.94,.08,.42),UI.PAPER).material_override = VisualAssets.glow(accent if _index == 2 else UI.PAPER,1.35)
		_aisle(side,trim,accent)
		_gate(side,trim,accent)
	_box(_world,Vector3(0,5.26,GATE),Vector3(12.3,1.6,.45),trim)
	_box(_world,Vector3(0,4.44,GATE),Vector3(5.7,.23,.67),UI.INK,.07)
	_box(_world,Vector3(0,4.32,GATE),Vector3(5.1,.07,.42),UI.PAPER)
	_box(_world,Vector3(0,4.94,GATE-.29),Vector3(4.,.78,.32),UI.INK,.13)
	var sign := Label3D.new()
	sign.font = GameProfile.font
	sign.text = tr(KO[_index])
	sign.font_size = 116
	sign.pixel_size = .0048
	sign.outline_size = 0
	sign.modulate = UI.YELLOW
	sign.rotation.y = PI
	_world.add_child(sign)
	sign.position = Vector3(0,4.94,GATE-.46)
	preload("res://scripts/LocationDetails.gd").new().install(_world,"walk",trim,accent)


func _gate(side: int, trim: Color, accent: Color) -> void:
	var wall_fill: Color = [trim.lightened(.58), Color("bce4f7"), Color("2e2c58")][_index]
	_box(_world,Vector3(side*4.28,2.24,GATE),Vector3(3.7,4.48,.26),wall_fill)
	_box(_world,Vector3(side*4.28,.71,GATE-.19),Vector3(3.7,1.42,.17),trim)
	_box(_world,Vector3(side*4.28,1.40,GATE-.30),Vector3(3.7,.14,.22),accent)
	_box(_world,Vector3(side*2.49,2.23,GATE),Vector3(.3,4.46,.57),UI.INK,.08)
	_box(_world,Vector3(side*2.49,2.23,GATE-.31),Vector3(.16,4.35,.098),trim)
	# Keep 1:1 square frame so 512x512 stage posters never stretch vertically.
	var poster := _box(_world,Vector3(side*3.72,2.87,GATE-.2),Vector3(1.86,1.86,.11),UI.INK)
	var picture := _box(poster,Vector3(0,0,-.067),Vector3(1.72,1.72,.03),UI.PAPER,.005)
	var poster_names: Array = [
		["no_aliens", "sale"],
		["frost_warn", "no_aliens"],
		["orbit_dock", "no_aliens"],
	][_index]
	var poster_key: String = poster_names[0 if side < 0 else 1]
	picture.material_override = VisualAssets.icon_mat("res://assets/textures/poster_" + poster_key + ".png")
	picture.rotation.y = PI
	var door := Node3D.new()
	_world.add_child(door)
	_doors.append(door)
	door.position.z = GATE+.22
	_box(door,Vector3(0,2.16,0),Vector3(2.4,4.32,.13),trim.darkened(.25))
	_box(door,Vector3(0,2.7,-.08),Vector3(2.09,2.78,.15),UI.INK,.07)
	_box(door,Vector3(0,2.7,-.16),Vector3(1.96,2.63,.10),trim.lightened(.59),.05)
	_box(door,Vector3(0,1.59,-.24),Vector3(2.30,.27,.12),accent)
	for i in [-1,1]:
		_box(door,Vector3(0,2.78+i*.17,-.26),Vector3(.64,.19,.09),UI.PAPER).rotation.z = -side*i*.65
	for i in _index+1:
		_box(door,Vector3(0,.87-.18*i,-.09),Vector3(1.43,.085,.06),UI.INK)


func _aisle(side: int, trim: Color, accent: Color) -> void:
	if _index == 1:
		# Stage 2 Frost Depot corridor: cryo racks, sculpted cryo canisters & wall turbines.
		for bay in 3:
			var z := 5.8 + 3.1 * bay
			_box(_world, Vector3(side * 3.85, 1.35, z), Vector3(1.4, 2.7, 2.4), Color("234666"), .08)
			_box(_world, Vector3(side * 3.12, 2.55, z), Vector3(.12, .18, 2.5), Color("ff833b"), .04)
			var pod := _model("frost_cryo_pod", Vector3(side * 2.58, 0.0, z - 0.55), 0.74)
			if pod:
				pod.rotation.y = PI * 0.5 * (-side)
			if bay == 1:
				var turb := _model("frost_turbine", Vector3(side * 5.85, 3.35, z), 0.76)
				if turb:
					turb.rotation.y = -side * PI * 0.5
		return
	if _index == 2:
		# Stage 3 Orbit Dock corridor: glowing docking pylons & thruster pods along neon deck.
		for bay in 3:
			var z := 5.7 + 3.1 * bay
			var pylon := _model("orbit_beacon_pylon", Vector3(side * 2.72, 0.0, z), 0.85)
			if pylon:
				pylon.rotation.y = -side * 0.45
			_box(_world, Vector3(side * 4.4, 1.15, z), Vector3(1.1, 2.3, 2.2), Color("303154"), .10)
			_box(_world, Vector3(side * 3.82, 1.95, z), Vector3(.08, .16, 2.0), accent, .03)
			if bay == 1:
				var pod := _model("orbit_thruster_pod", Vector3(side * 3.35, 0.0, z - 0.2), 0.78)
				if pod:
					pod.rotation.y = PI if side > 0 else 0.0
		return
	# Stage 1 Earth Mart corridor: grocery shelves & vinyl mascots.
	for bay in 3:
		var shelf := Node3D.new()
		_world.add_child(shelf)
		shelf.position = Vector3(side*3.19,0,5.9+3.05*bay)
		_box(shelf,Vector3(0,1.34,0),Vector3(.24,2.66,3.),trim)
		for tier in 4:
			_box(shelf,Vector3(0,.23+tier*.76,0),Vector3(1.36,.15,3.),UI.PAPER)
			_box(shelf,Vector3(-side*.68,.23+tier*.76,0),Vector3(.05,.14,3.),accent)
			if tier == 3:
				continue
			for j in 6:
				var color: Color = [trim,accent,UI.CORAL,UI.MINT,UI.YELLOW][(tier+bay+floori(j/2.))%5]
				_box(shelf,Vector3(-side*.4,.57+tier*.76,j*.48-1.2),Vector3(.41,.51,.42),color)
		var mascot: String = ["mart_penguin","mart_toast","mart_soda"][(bay+_index)%3]
		_model(mascot,shelf.position+Vector3(0,2.61,-.7)).rotation.y = PI+side*.48


func _pose() -> void:
	_film.modulate.a = smoothstep(0.,.32,_time)*(1.-smoothstep(5.67,LENGTH,_time))
	var distance := 1.60*_time
	var z := -5.9+distance
	_trio.position.z = z
	var phase := distance/.60
	var swing := sin(PI*phase)
	_joint.Coat.rotation.z = -.028*swing
	_joint.Captain.rotation = Vector3(-.04+.026*cos(TAU*phase),.22*sin(_time*2.4),swing*.046)
	_joint.Captain.position.y = 1.109+.043*absf(swing)
	_joint.Wave.rotation = Vector3(-.28*cos(PI*phase),0.,.10+.11*sin(_time*5.))
	_joint.Carry.rotation.x = .30*cos(PI*phase)
	# Each boot stays planted in world space for half a gait cycle. Swing
	# it forward exactly two steps and set the sole down on the next beat.
	for i in 2:
		var shoe: Node3D = _joint.BootL if i == 0 else _joint.BootR
		var cycle := fposmod(phase+i,2.)
		var lift := maxf(0.,sin(PI*cycle))
		shoe.position.z = .063 + .60*(2.*smoothstep(0.,1.,cycle)-cycle-.5)
		shoe.position.y = .145 + .19*lift
		shoe.rotation.x = .31*lift*cos(PI*cycle)
		_doors[i].position.x = (-1. if i == 0 else 1.) * (1.19+2.63*smoothstep(3.73,4.69,_time))
	if int(phase) > _step:
		_step = int(phase)
		SoundFX.play_step()
	# A frontal tracking shot, then a cut on the sixth footfall to the doors.
	if _reduced:
		_cam.position = Vector3(1.28,2.5,-10.03)
		_cam.look_at(Vector3(.4,1.95,1.))
	elif phase < 6.:
		_cam.fov = 51.
		_cam.position = Vector3(1.74-.41*_time,1.25+.39*_time,z+4.94-.23*_time)
		_cam.look_at(Vector3(0,1.65,z))
	else:
		_cam.fov = 45.
		var t := smoothstep(2.25,5.87,_time)
		_cam.position = Vector3(-1.73+t*1.67,2.17+.26*t,z-6.20-.62*t)
		_cam.look_at(Vector3(.41*(1.-t),2.39-.40*smoothstep(3.85,5.4,_time),z))
	_overlay.queue_redraw()


func _frame() -> void:
	var c := _overlay
	var font := GameProfile.font
	var ko := GameProfile.language == "ko"
	c.draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*c.size.x/1366.)
	for y in [0.,714.]:
		c.draw_rect(Rect2(0,y,1366,55),Color.BLACK)
	if NetworkManager.is_host_or_solo():
		c.draw_string(font,Vector2(980,749),"Space    "+tr("건너뛰기"),HORIZONTAL_ALIGNMENT_RIGHT,330,19,UI.PAPER)
	var alpha := smoothstep(2.25,2.62,_time)*(1.-smoothstep(5.23,5.65,_time))
	if alpha <= 0.:
		return
	var title := tr(KO[_index])
	var strip := ("스테이지 " if ko else "STAGE ") + str(_index+1)
	var x := 69. if _reduced else 69.-44.*pow(1.-alpha,2.)
	var edge := Color(UI.INK,alpha)
	c.draw_set_transform(Vector2(x,565),-.046)
	c.draw_style_box(UI.box(Color(POP[_index],alpha),4,0,0),Rect2(-3,-32,159,42))
	c.draw_string(font,Vector2(4,0),strip,HORIZONTAL_ALIGNMENT_CENTER,144,28,edge)
	c.draw_string_outline(font,Vector2(0,96),title,HORIZONTAL_ALIGNMENT_LEFT,-1,82,18,edge)
	c.draw_string(font,Vector2(0,96),title,HORIZONTAL_ALIGNMENT_LEFT,-1,82,Color(UI.PAPER,alpha))
