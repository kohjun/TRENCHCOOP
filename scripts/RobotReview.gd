extends PanelContainer

## This display intentionally knows no product data. The host only provides the
## verdict when the scanner has finished the same sequence for every offering.
const UI = preload("res://scripts/Sticker.gd")
const INK := Color("#251935f7")
# Leave the final beat empty. Even at 100% we still need the host's reply.
const HOLD := .84
const CELLS := 12
const BURST := .54

var face: TextureRect
var title: Label
var detail: Label
var meter: HBoxContainer
var step := 0
var remaining := 0.
var waiting := false
var _seal: Control
var _scan := 0.
var _elapsed := 0.
var _yes := false
var _reduced := false


func _ready() -> void:
	var row := UI.row(self,10)
	face = UI.image(row,"judge_wait",76)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seal = Control.new()
	face.add_child(_seal)
	_seal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seal.draw.connect(_draw_seal)
	var col := UI.column(row,2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	title = UI.label(col,"",31,UI.YELLOW,true)
	detail = UI.label(col,"",19,UI.PAPER)
	meter = UI.row(col,5)
	meter.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in CELLS:
		var pill := Panel.new()
		pill.custom_minimum_size = Vector2(11,19 if i%3==2 else 14)
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.add_child(pill)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node in find_children("*","Control",true,false):
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func _frame(color: Color, key: String) -> void:
	_elapsed = 0.
	_reduced = GameProfile.setting("reduce_motion",false)
	var bg := UI.box(INK,28,3,7,3)
	bg.content_margin_right = 20
	bg.border_color = color
	add_theme_stylebox_override("panel",bg)
	face.texture = VisualAssets.get_texture("res://assets/icons/judge_"+key+".svg")
	title.add_theme_color_override("font_color",color)
	scale = Vector2.ONE
	rotation = 0.
	face.rotation = 0.
	face.pivot_offset = face.custom_minimum_size*.5
	detail.visible = key == "no"
	meter.visible = waiting
	accessibility_name = tr(title.text) + ("  " + detail.text if detail.visible else "")
	_seal.queue_redraw()
	queue_redraw()
	show()
	_align()


func begin() -> void:
	waiting = true
	_yes = false
	_scan = 0.
	remaining = 0.
	title.text = "주문 대조 중"
	detail.text = ""
	step = -1
	_frame(UI.YELLOW,"wait")
	progress(0.)


func progress(fraction: float) -> void:
	if not waiting:
		return
	var phase := clampf(fraction/HOLD,0.,1.)
	# The motor speeds up, then waits with one tooth still unlit.
	var scan := phase*(.65+.35*phase)
	var next := mini(CELLS-1,int(scan*CELLS))
	if next != step:
		if next > 0 and phase < 1. and (next % 3 == 0 or next > 9):
			SoundFX.play_review_tick(next)
		step = next
		for i in CELLS:
			var fill := UI.YELLOW if i < next else Color("#6e5d82")
			if i == next-1:
				fill = UI.PAPER
			meter.get_child(i).add_theme_stylebox_override("panel",UI.box(fill,5,0,0))
	if not _reduced and _scan != scan:
		_scan = scan
		face.rotation = .11*sin(scan*TAU*2.) if phase < 1. else 0.
		_seal.queue_redraw()


func announce(mismatch: int, training := false) -> void:
	waiting = false
	remaining = 3.2
	_yes = mismatch == -1
	title.text = "주문 일치" if _yes else "주문 불일치"
	var retry := "%s 재확인" if training else "%s 재확인    ·    의심 +18%"
	detail.text = "결제 완료" if _yes else tr(retry).replace("%s", tr(["포장","촉감","상품 소리"][mismatch]))
	_frame(UI.MINT if _yes else UI.CORAL,"yes" if _yes else "no")
	if not _yes:
		remaining = 4.


func _align() -> void:
	reset_size()
	pivot_offset = size*.5
	position = Vector2(roundf((get_parent().size.x - size.x)*.5),23 if waiting else 92)


func _draw_seal() -> void:
	if waiting:
		if _reduced or _scan >= 1.:
			return
		var y := 37.-9.*cos(_scan*TAU*2.)
		_seal.draw_line(Vector2(11,y),Vector2(65,y),Color(UI.YELLOW,.34),7.,true)
		_seal.draw_line(Vector2(9,y),Vector2(67,y),UI.PAPER,2.,true)
		return
	# Shape reinforces colour even in reduced motion or a desaturated view.
	var at := Vector2(64,61)
	_seal.draw_circle(at,17.,UI.INK,true,-1.,true)
	_seal.draw_circle(at,14.,UI.MINT if _yes else UI.CORAL,true,-1.,true)
	if _yes:
		_seal.draw_polyline(PackedVector2Array([at+Vector2(-8,-1),at+Vector2(-2,6),at+Vector2(8,-7)]),UI.INK,4.,true)
	else:
		for s in [-1,1]:
			_seal.draw_line(at+Vector2(-6,6*s),at+Vector2(6,-6*s),UI.INK,4.,true)


func _draw() -> void:
	if waiting or _reduced or _elapsed >= BURST:
		return
	# Keep the impact marks just outside the ticket and clear of the counter.
	var t := _elapsed/BURST
	var color := Color(UI.MINT if _yes else UI.CORAL,1.-t*t)
	for side in [-1,1]:
		var edge := Vector2(size.x if side==1 else 0.,size.y*.5)
		for ray in [-1,0,1]:
			var dir := Vector2(side,.56*ray).normalized()
			var start := edge+dir*(9.+32.*t)
			var end := start+dir*(1.-t)*(36. if ray==0 else 22.)
			draw_line(start,end,UI.INK,7.*(1.-t),true)
			draw_line(start,end,color,4.*(1.-t),true)


func _process(delta: float) -> void:
	if not visible:
		return
	_align()
	if waiting:
		return
	remaining -= delta
	if remaining <= 0.:
		hide()
	elif not _reduced and _elapsed < BURST:
		_elapsed = minf(BURST,_elapsed+delta)
		var t := _elapsed/BURST
		var falloff := (1.-t)*(1.-t)
		var stamp := .22*cos(t*TAU*1.5)*falloff
		scale = Vector2(1.+stamp,1.+stamp*.65)
		rotation = (.045 if _yes else .08)*sin(t*TAU*2.)*falloff
		queue_redraw()
