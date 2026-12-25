extends RefCounted

const INK := Color("#271934")
const SOFT := Color("#685366")
const PAPER := Color("#fff8e5")
const YELLOW := Color("#ffcd39")
const MINT := Color("#5fe1b0")
const CORAL := Color("#ff7966")
const SKY := Color("#79ceff")
const PURPLE := Color("#784ec8")
const ROLES := ["role_head", "role_torso", "role_legs"]
const PORTRAITS := ["talk_head", "talk_torso", "talk_legs"]
const COLORS := [YELLOW, MINT, SKY]
const FEEL_WORDS := {
	"cold":"차가움", "warm":"따뜻함", "stiff":"빳빳함", "smooth":"매끈함",
	"light":"가벼움", "heavy":"묵직함"
}


static func box(bg: Color, radius := 16, border := 3, pad := 10, depth := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = INK
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if depth:
		s.shadow_size = 1
		s.shadow_offset = Vector2(1, depth)
		s.shadow_color = INK
	return s


static func label(parent: Node, title: String, px := 20, color := INK, center := false) -> Label:
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func image(parent: Node, key: String, w: float, h := 0.0) -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture = VisualAssets.get_texture(key if key.begins_with("res:") else "res://assets/icons/" + key + ".svg")
	rect.custom_minimum_size = Vector2(w, h if h else w)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect


static func btn(parent: Node, title: String, action: Callable, color := PAPER, height := 50, px := 23, icon := "") -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = height
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", px)
	b.add_theme_constant_override("h_separation", 12)
	if icon != "":
		b.expand_icon = true
		b.icon = VisualAssets.get_texture("res://assets/icons/" + icon + ".svg")
		b.add_theme_constant_override("icon_max_width", int(height * 0.66))
	for k in ["font_color","font_focus_color","font_pressed_color","font_hover_color","font_hover_pressed_color"]:
		b.add_theme_color_override(k, INK)
	b.add_theme_color_override("font_disabled_color", SOFT)
	b.add_theme_stylebox_override("normal", box(color,16,3,7,4))
	b.add_theme_stylebox_override("hover", box(color.lightened(.27),16,3,7,5))
	b.add_theme_stylebox_override("pressed", box(color.darkened(.08),16,3,7,1))
	b.add_theme_stylebox_override("disabled", box(Color("#dbd2c2"),16,3,7,1))
	var focus := box(Color.TRANSPARENT,19,3,0)
	focus.border_color = Color("#33bbee")
	focus.set_expand_margin_all(4)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(SoundFX.play_click)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func row(parent: Node, gap := 12) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	parent.add_child(r)
	return r


static func column(parent: Node, gap := 12) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", gap)
	parent.add_child(c)
	return c


static func entry(parent: Node, hint: String, initial: String, length: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = initial
	e.max_length = length
	e.custom_minimum_size.y = 48
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_stylebox_override("normal", box(Color.WHITE,12,2,10))
	e.add_theme_stylebox_override("focus", box(Color("#fff5d0"),12,3,10))
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("font_placeholder_color", SOFT)
	e.add_theme_color_override("caret_color", INK)
	e.add_theme_color_override("selection_color", Color("#7e69b1"))
	parent.add_child(e)
	return e


static func clear(parent: Node) -> void:
	for n in parent.get_children():
		parent.remove_child(n)
		n.queue_free()


static func pop(control: Control) -> void:
	control.pivot_offset = control.size * .5
	control.scale = Vector2.ONE * .91
	control.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(control,"scale",Vector2.ONE,.24)
