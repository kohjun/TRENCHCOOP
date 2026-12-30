extends TextureRect

const Style = preload("res://scripts/CoatStyle.gd")
const Alien = preload("res://scripts/AlienStyle.gd")

## A transparent miniature stage for the articulated Blender cast.
var _viewport: SubViewport
var _model: Node3D
var _parts := {}
var _time := 0.0
var _jump := 0.0
var reduce_motion := false
var uncovered := false
const COVER := ["Overcoat","Wave","Carry","Fedora"]
var _inspection_yaw := -.32
var _dragging := false
var _balance := preload("res://scripts/ComicPose.gd").new()
var _flick := 0.


func _fit_portrait() -> void:
	_viewport.size = VisualAssets.stage_pixels(true)


func _ready() -> void:
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_viewport = SubViewport.new()
	_fit_portrait()
	get_window().size_changed.connect(_fit_portrait)
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	texture = _viewport.get_texture()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.86
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	cam.far = 12.0
	cam.environment = env
	_viewport.add_child(cam)
	preload("res://scripts/SceneGrade.gd").portrait(cam,"lobby")
	preload("res://scripts/LocationDetails.gd").new().install(_viewport,"lobby")
	cam.position = Vector3(0, 2.23, 7)
	cam.look_at(Vector3(0, 1.65, 0))
	VisualAssets.attach_outline_postprocess(cam, 1, true)
	_model = VisualAssets.instantiate_glb("res://assets/models/trench_trio.glb")
	if _model == null:
		push_error("Missing trench_trio.glb")
		return
	_viewport.add_child(_model)
	VisualAssets.cartoon_cast(_model)
	reduce_motion = GameProfile.setting("reduce_motion",false)
	Style.dress_trio(_model,Style.selected())
	Alien.dress_trio(_model)
	for key in ["Coat","Wave","Carry","Captain","Picker","Scout","CaptainEyes","PickerEyes","ScoutEyes","Fedora"]:
		_parts[key] = _model.find_child(key,true,false)
	_parts.Overcoat = _model.find_child("Overcoat",true,false)


func set_uncovered(value: bool) -> void:
	if not _parts.get("Overcoat"):
		return
	uncovered = value
	_dragging = false
	_inspection_yaw = -.32
	tooltip_text = "좌우로 드래그해 돌려보기" if uncovered else ""
	for key in COVER:
		_parts[key].visible = not value
	_jump = .94


func set_style(index: int) -> void:
	if _model != null:
		Style.dress_trio(_model,index)
		_jump = 1.0


func refresh_aliens(bounce := true) -> void:
	if _model != null:
		Alien.dress_trio(_model)
		if bounce:
			_jump = 0.72


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = uncovered and event.pressed
		if event.pressed and not uncovered:
			_jump = 1.0
			SoundFX.play_wobble()
	elif event is InputEventMouseMotion and _dragging:
		var turn: float = TAU*event.relative.x/maxf(1,size.x)
		_inspection_yaw = wrapf(_inspection_yaw + turn,-PI,PI)
		_flick = clampf(_flick+turn,-1.,1.)


func _process(delta: float) -> void:
	if _model == null or not is_visible_in_tree():
		return
	_time += delta
	var was_up := _jump > 0.
	_jump = maxf(0, _jump - delta * 1.85)
	if was_up and _jump == 0. and not reduce_motion:
		_balance.start("brace")
	_balance.advance(delta,Vector2(-_flick,0.),Vector2.ZERO,0.)
	_flick = move_toward(_flick,0.,delta*4.)
	var hop := 0.0 if reduce_motion else sin(_jump * PI)
	var motion := 0. if reduce_motion else 1.
	var beat := sin(_time * 2.25)*motion
	var squish := _balance.squash*motion
	var tip := _balance.top.x*motion
	var hips := _balance.hips.x*motion
	var tilt := clampf((get_local_mouse_position().x / maxf(1,size.x)) - .5, -1, 1)
	# Leave room for the lifted hat at the apex of the jump.
	_model.position.y = .035 + hop * .18
	_model.scale = Vector3(1. + hop*.036 + squish*.06, 1. - hop*.071 - squish*.105, 1.+squish*.06)
	var target_yaw := -.13 if reduce_motion else -.13 + sin(_time*1.15)*.12 + tilt*.135
	if uncovered:
		target_yaw = _inspection_yaw
	_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, 1. if reduce_motion else minf(1,delta*(16 if uncovered else 7)))
	_parts.Coat.rotation.z = beat*.016 + hop*.074 + hips*.082
	_parts.Coat.scale.y = 1.0 + cos(_time*3.4)*.012*motion
	_parts.Captain.rotation.z = .08 + cos(_time*1.6)*.09*motion + tip*.26
	_parts.Picker.rotation.z = -.09 + beat*.096 + hips*.16
	_parts.Scout.rotation.z = .11 - beat*.09 - hips*.19
	_parts.Wave.rotation.z = .15 + sin(_time*5)*.16*motion + hop*.43
	_parts.Carry.rotation.x = beat*.1
	_parts.Fedora.position.y = .292 + pow(hop,3.0)*.072
	for i in 3:
		var t := fmod(_time + i*.37, 3.9)
		_parts[["CaptainEyes","PickerEyes","ScoutEyes"][i]].scale.y = clampf(absf(t-.15)*12, .09, 1)*(1.-squish*.85)
