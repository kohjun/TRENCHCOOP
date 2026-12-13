extends Node3D

## An acoustic relief map. Only collision footprints, landmark locations and
## wavefronts are represented here. There are no item or character meshes.
const MeshKit = preload("res://scripts/MeshKit.gd")
const COLORS := ["#41b7ff", "#23f7d1", "#bd78ff", "#ffd343", "#67ff8a"]
const HEIGHTS := [0.72,0.72,0.72,0.90,0.54,0.59,0.60,0.60,0.44,0.44,0.40,0.34,0.34,0.34]
const ZONES := [-1,1,2,0,-1,-1,3,3,-1,-1,-1,-1,1,2]
const SYMBOLS := [
	"M70 42L81 35V74 M70 74H93",
	"M69 44Q71 32 83 34Q101 38 90 53L69 74H95",
	"M68 39Q89 26 93 42Q96 51 81 54Q99 55 93 68Q87 81 68 72",
	"M29 38H79L94 63H40Z M40 64V76H95V64H88 M42 26H66V37H42Z M57 56H66 M78 56H79 M55 47H60 M72 47H77",
	"M58 76H36V31H58 M55 54H94 M80 39L95 54L80 69"
]
static var _icons: Array[Texture2D] = []
var _shell: ShaderMaterial
var _pins: Array[Sprite3D] = []
var _door: MeshInstance3D


func build(footprints: Array, targets: Array) -> void:
	_shell = ShaderMaterial.new()
	_shell.shader = VisualAssets.get_shader("res://shaders/sonar_shell.gdshader")
	var horizon := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 18.0
	cylinder.bottom_radius = 18.0
	cylinder.height = 28.0
	cylinder.cap_bottom = false
	cylinder.cap_top = false
	horizon.mesh = cylinder
	horizon.position.y = 13.0
	horizon.layers = 2
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var curtain := ShaderMaterial.new()
	curtain.shader = VisualAssets.get_shader("res://shaders/sonar_horizon.gdshader")
	horizon.material_override = curtain
	add_child(horizon)
	for i in footprints.size():
		_block(footprints[i], HEIGHTS[i], ZONES[i])
	_block(Vector4(0, -11.61, 10.5, 0.12), 1.45, -2)
	for side in [-1, 1]:
		_block(Vector4(10.61 * side, 0, 0.12, 11.5), 1.45, -2)
		_block(Vector4(6.35 * side, 11.61, 4.15, 0.12), 1.45, -2)
	_door = _block(Vector4(0, 11.61, 2.18, 0.12), 0.82, 4)
	for i in targets.size():
		if _icons.size() <= i:
			_icons.append(_make_pin(i))
		var pin := Sprite3D.new()
		pin.layers = 2
		pin.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pin.no_depth_test = true
		pin.shaded = false
		pin.texture = _icons[i]
		pin.pixel_size = 1.0 / 384.0
		pin.position = targets[i]
		pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pin)
		_pins.append(pin)


func _block(o: Vector4, height: float, zone: int) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	block.layers = 2
	block.mesh = MeshKit.rounded_box(Vector3(o.z*2, height, o.w*2), 0.082, 3)
	block.position = Vector3(o.x, height * 0.5 + 0.045, o.y)
	block.material_override = _shell
	block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(block)
	block.set_instance_shader_parameter("shape", Vector4(o.z, height*0.5, o.w, zone))
	return block


func update(player: Vector3, wave: Vector4, guide: int, doors: float) -> void:
	_shell.set_shader_parameter("player", player)
	_shell.set_shader_parameter("echo", wave)
	_shell.set_shader_parameter("guide", guide)
	_door.visible = doors < 0.99
	_door.position.y = 0.455 - doors
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.cull_mask != 2:
		return
	var screen_height := get_viewport().get_visible_rect().size.y
	for i in _pins.size():
		var pin := _pins[i]
		var point := Vector2(pin.position.x, pin.position.z)
		var d := point.distance_to(Vector2(player.x, player.z))
		var emphasis := wave.w * smoothstep(-0.3, 0.0, wave.z - point.distance_to(Vector2(wave.x,wave.y)))
		var focus := i == guide
		var scale_factor := (0.158 if focus else 0.115) * (1.0 + 0.20 * emphasis)
		pin.position.y = minf(1.07, d * 0.24 + 0.31) + sin(Time.get_ticks_msec() * 0.0034 + i) * 0.044
		var depth := (pin.global_position-camera.global_position).dot(-camera.global_basis.z)
		pin.visible = depth > 0.25
		if not pin.visible:
			continue
		# Keep distant badges below the order and role strips, including while
		# standing on tiptoe. Screen-space clamping leaves the bearing intact.
		var screen := camera.unproject_position(pin.global_position)
		if screen.y < screen_height * 0.295:
			screen.y = screen_height * 0.295
			pin.global_position = camera.project_position(screen, depth)
			pin.position.x = point.x
			pin.position.z = point.y
		pin.scale = Vector3.ONE * clampf(depth * scale_factor, 0.26, 3.4)
		pin.modulate = Color.WHITE * (1.0 if focus else 0.83 + 0.17*emphasis)
		pin.modulate.a = smoothstep(0.42, 1.24, d)
		pin.render_priority = 6 if focus else 4


func _make_pin(i: int) -> Texture2D:
	var zero := "M35 46Q35 34 46 34Q57 34 57 46V63Q57 75 46 75Q35 75 35 63Z" if i < 3 else ""
	var icon := """<svg width="128" height="128" xmlns="http://www.w3.org/2000/svg">
	<path fill="%s" stroke="#100d25" stroke-width="9" stroke-linejoin="round"
	d="M64 119L49 102A49 49 0 1 1 79 102Z"/>
	<circle cx="64" cy="55" r="42" fill="none" stroke="#fffae0" stroke-width="4"/>
	<path d="%s %s" fill="none" stroke="#17102c" stroke-width="%d" stroke-linejoin="round" stroke-linecap="round"/>
	</svg>""" % [COLORS[i], zero, SYMBOLS[i], 9 if i < 3 else 7]
	var image := Image.new()
	image.load_svg_from_string(icon, 3.0)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
