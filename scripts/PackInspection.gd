extends Control

## Head temporarily borrows the real printed mesh. The shelf owns its position,
## cloud, stamps and networking throughout. Inspection never takes a purchase.
const UI = preload("res://scripts/Sticker.gd")
const Stock = preload("res://scripts/StockPlan.gd")
const Address = preload("res://scripts/AisleTeam.gd")
const Style = preload("res://scripts/CoatStyle.gd")
const TURN := .010
const TILT := 1.32
const ZOOM_MIN := .78
const ZOOM_MAX := 1.52
const MAX_VIEW_PIXELS := 3840. * 2160.
var subject: Node3D
var _pack: Node3D
var _socket: Node3D
var _view: SubViewport
var _stage: Node3D
var _turntable: Node3D
var _origin: Node3D
var _camera: Camera3D
var _hands: Array[Node3D] = []
var _sleeve: ShaderMaterial
var _tab: PanelContainer
var _address: Label
var _points := PackedVector3Array()
var _scale := 1.
var _lift := 0.
var _yaw := 0.
var _pitch := 0.
var _zoom := 1.
var _dragging := false
var _turned := 0.
var _start := Vector3.ZERO
var seen_side := false
var seen_back := false
signal face_discovered(side_seen: bool, back_seen: bool)


static func draw_list(holder: Control, listed: Array) -> void:
	for run in listed:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel",UI.box(UI.PAPER,14,3,5,3))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(card)
		var col := UI.column(card,1)
		var icon := UI.image(col,Stock.print_path(run,"clue"),124,47)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		UI.label(col,"LOT %02d" % Stock.lot(run),18,UI.INK,true)


func _ready() -> void:
	# Capture drags on the product while leaving the face buttons above it usable.
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	set_process(false)


func _build() -> void:
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.material = ShaderMaterial.new()
	shade.material.shader = VisualAssets.get_shader("res://shaders/inspect_focus.gdshader")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = SubViewport.new()
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_stage = Node3D.new()
	_view.add_child(_stage)
	_turntable = Node3D.new()
	_stage.add_child(_turntable)
	_origin = Node3D.new()
	_turntable.add_child(_origin)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.cull_mask = 16
	_camera.position.z = 2.
	_view.add_child(_camera)
	preload("res://scripts/SceneGrade.gd").portrait(_camera,"inspect")
	var surface := TextureRect.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.texture = _view.get_texture()
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_resize)
	get_window().size_changed.connect(_resize)
	_resize()
	_tab = PanelContainer.new()
	_tab.add_theme_stylebox_override("panel",UI.box(UI.YELLOW,15,3,7,3))
	_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tab)
	_tab.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tab.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tab.offset_top = 71
	var line := UI.row(_tab,6)
	UI.image(line,"inspect",25)
	_address = UI.label(line,"",21,UI.INK,true)

	var cotton := VisualAssets.cartoon_paint(Color.WHITE,true)
	_sleeve = VisualAssets.cartoon_paint(Color.WHITE,true)
	for i in 2:
		var hand := VisualAssets.instantiate_glb("res://assets/models/picker_hand.glb")
		_hand_materials(hand,cotton)
		_stage.add_child(hand)
		_hands.append(hand)


func _resize() -> void:
	var physical := Vector2(get_window().size)
	if physical.x <= 0. or physical.y <= 0.:
		return
	# Full-window overlay. The rounded 1366:768 canvas aspect would put a
	# 4K print a pixel off its target and resample the whole image again.
	var density := maxf(1., 1080. / physical.y)
	density = minf(density, sqrt(MAX_VIEW_PIXELS / (physical.x * physical.y)))
	var pixels := Vector2i((physical * density).round())
	match GameProfile.graphics_preset:
		"low": _view.msaa_3d = Viewport.MSAA_DISABLED
		"medium": _view.msaa_3d = Viewport.MSAA_2X
		_: _view.msaa_3d = Viewport.MSAA_2X if pixels.x * pixels.y > 2560 * 1440 else Viewport.MSAA_4X
	_view.size = pixels
	if visible:
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _hand_materials(hand: Node3D,cotton: ShaderMaterial) -> void:
	for part: MeshInstance3D in hand.find_children("*","MeshInstance3D",true,false):
		part.layers = 16
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_override = _sleeve if part.name.begins_with("TrenchSleeve") else cotton
		var grip := part.find_blend_shape_by_name("Grip")
		if grip >= 0:
			part.set_blend_shape_value(grip,.93)


func lift(item: Node3D) -> void:
	if visible or not item.in_world or item.on_belt:
		return
	if not _view:
		_build()
	subject = item
	_socket = item._mesh_root
	_pack = _socket.get_child(0)
	_pack.reparent(_origin,false)
	_address.text = Address.address(item)
	var outfit := Style.selected() if NetworkManager.is_solo else NetworkManager.coat_style
	_sleeve.set_shader_parameter("dress_up",outfit != 0)
	_sleeve.set_shader_parameter("cloth",Style.CLOTH[outfit])
	_sleeve.set_shader_parameter("lapel",Style.ACCENT[outfit])
	_sleeve.set_shader_parameter("trim",Style.HEM[outfit])
	_measure()
	_start = Vector3(0.,-.12,0.)
	var eye := get_viewport().get_camera_3d()
	var center := item.global_position + Vector3.UP*.18
	if eye and not eye.is_position_behind(center):
		var point := eye.unproject_position(center)/size - Vector2(.5,.5)
		_start = Vector3(point.x*size.x/size.y,-point.y,0.).limit_length(.45)
	_lift = 1. if GameProfile.setting("reduce_motion",false) else 0.
	seen_side = false
	seen_back = false
	_front()
	_pose()
	show()
	set_process(true)
	SoundFX.foley.play("inspect")


func _measure() -> void:
	# Keep the pivot at the actual bounds center, including caps and handles.
	_points.clear()
	for mesh: MeshInstance3D in _pack.find_children("*","MeshInstance3D",true,false):
		var relative := _origin.global_transform.affine_inverse() * mesh.global_transform
		for i in mesh.mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			_points.append_array(relative * vertices)
	var bounds := AABB(_points[0],Vector3.ZERO)
	for point in _points:
		bounds = bounds.expand(point)
	_origin.position = -bounds.get_center()
	_points = Transform3D(Basis.IDENTITY,_origin.position) * _points
	_scale = maxf(bounds.size.y,maxf(bounds.size.x,bounds.size.z)*.80) / .555


func clear(deliberate := false) -> void:
	if not visible:
		return
	if deliberate:
		SoundFX.foley.play("restore")
	hide()
	set_process(false)
	_dragging = false
	if is_instance_valid(_pack):
		if is_instance_valid(_socket):
			_pack.reparent(_socket,false)
		else:
			_pack.queue_free()
	subject = null
	_pack = null
	_socket = null


var on_right_click: Callable


func _front() -> void:
	_turned = 0.
	_yaw = 0.
	_pitch = .035
	_zoom = 1.
	_dragging = false


func reset_view() -> void:
	if not visible:
		return
	if _yaw != 0. or _pitch != .035 or _zoom != 1.:
		SoundFX.foley.play("rustle")
	_front()
	_pose()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	accept_event()
	handle_mouse(event)


func handle_mouse(event: InputEventMouse) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.pressed:
			match event.button_index:
				MOUSE_BUTTON_RIGHT:
					if on_right_click.is_valid() and bool(on_right_click.call()):
						return
					reset_view()
					return
				MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
					var direction := 1. if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.
					var target := clampf(_zoom + direction*.12*event.factor,ZOOM_MIN,ZOOM_MAX)
					if target != _zoom:
						SoundFX.foley.play("zoom",int(direction>0.))
						_zoom = target
	elif event is InputEventMouseMotion and (_dragging or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		_turned += event.relative.x*TURN
		if absf(_turned) >= PI*.5:
			_turned = fmod(_turned,PI*.5)
			SoundFX.foley.play("rustle")
		_yaw = wrapf(_yaw + event.relative.x*TURN,-PI,PI)
		_pitch = clampf(_pitch + event.relative.y*TURN,-TILT,TILT)
		_check_faces()
	else:
		return
	_pose()


func _check_faces() -> void:
	var prev_side := seen_side
	var prev_back := seen_back
	if absf(_yaw) >= .72:
		seen_side = true
	if absf(_yaw) >= 2.05:
		seen_back = true
	if seen_side != prev_side or seen_back != prev_back:
		face_discovered.emit(seen_side,seen_back)
		GameProfile.rumble(0.14, 0.0, 0.05)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear()


func _process(delta: float) -> void:
	var dirty := false
	if _lift < 1.:
		_lift = minf(1.,_lift+delta*5.)
		dirty = true
	if GameProfile.Controls.has_gamepad():
		var stick: Vector2 = GameProfile.Controls.joy_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if stick != Vector2.ZERO:
			var dx := stick.x * delta * 3.1
			var dy := stick.y * delta * 2.4
			_turned += dx
			if absf(_turned) >= PI * .5:
				_turned = fmod(_turned, PI * .5)
				SoundFX.foley.play("rustle")
			_yaw = wrapf(_yaw + dx, -PI, PI)
			_pitch = clampf(_pitch + dy, -TILT, TILT)
			_check_faces()
			dirty = true
		var zoom_in := GameProfile.Controls.joy_trigger(JOY_AXIS_TRIGGER_RIGHT)
		var zoom_out := GameProfile.Controls.joy_trigger(JOY_AXIS_TRIGGER_LEFT)
		var z_delta := (zoom_in - zoom_out) * delta * 0.9
		if absf(z_delta) > 0.002:
			_zoom = clampf(_zoom + z_delta, ZOOM_MIN, ZOOM_MAX)
			dirty = true
	if dirty:
		_pose()


func _pose() -> void:
	# Only the blurred scene behind the hands keeps moving while reading.
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_tab.visible = _zoom <= 1.12
	_camera.size = _scale / _zoom
	var t := 1.-pow(1.-_lift,3.)
	_stage.scale = Vector3.ONE * lerpf(.34,1.,t)
	_stage.position = _scale * _start * (1.-t)
	_turntable.basis = Basis(Vector3.RIGHT,_pitch) * Basis(Vector3.UP,_yaw)
	var rotated := _turntable.transform * _points
	for i in 2:
		var sign_x := -1. if i == 0 else 1.
		var wrist: Basis = Basis(Vector3.UP,sign_x*.05) * Basis(Vector3.RIGHT,.53) * Basis(Vector3.BACK,-sign_x*2.07)
		# Local +Y is the back of the glove, -Z runs from cuff to fingertips.
		# Reposition the palms at the supporting edges as the object turns.
		var normal := wrist.y
		var depth := -INF
		var center := Vector3.ZERO
		for point in rotated:
			var d := point.dot(normal)
			if d > depth:
				depth = d
		var weight := 0.
		for point in rotated:
			var w := maxf(0.,1.-(depth-point.dot(normal))/.046)
			center += point*w
			weight += w
		center /= weight
		var grip := Vector3(sign_x*_scale*.19,-_scale*.21,0.)
		grip += normal * (depth - grip.dot(normal))
		var palm := grip.lerp(center + normal*(depth-center.dot(normal)),.54)
		var hand_scale := clampf(_scale*1.42,.73,1.14)
		_hands[i].transform = Transform3D(wrist.scaled_local(Vector3(sign_x,1.,1.)*hand_scale),
			palm + wrist.z*(.15*hand_scale) + normal*((.023 + (1.-t)*.08)*hand_scale))
