extends PanelContainer

## This display intentionally knows no product data. The host only provides the
## verdict when the scanner has finished the same sequence for every offering.
const UI = preload("res://scripts/Sticker.gd")
const INK := Color("#251935f7")

var face: TextureRect
var title: Label
var detail: Label
var meter: HBoxContainer
var step := 0
var remaining := 0.
var waiting := false


func _ready() -> void:
	var row := UI.row(self,10)
	face = UI.image(row,"judge_wait",64)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col := UI.column(row,2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	title = UI.label(col,"",27,UI.YELLOW)
	detail = UI.label(col,"",19,UI.PAPER)
	meter = UI.row(col,5)
	for i in 12:
		var pill := Panel.new()
		pill.custom_minimum_size = Vector2(9,23 if i%3==2 else 16)
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.add_child(pill)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node in find_children("*","Control",true,false):
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func _frame(color: Color, key: String) -> void:
	var bg := UI.box(INK,28,3,7,3)
	bg.content_margin_right = 20
	bg.border_color = color
	add_theme_stylebox_override("panel",bg)
	face.texture = VisualAssets.get_texture("res://assets/icons/judge_"+key+".svg")
	title.add_theme_color_override("font_color",color)
	face.rotation = 0.
	face.pivot_offset = Vector2(32,32)
	title.visible = not waiting
	detail.visible = key == "no"
	meter.visible = waiting
	accessibility_name = tr(title.text)
	reset_size()
	show()
	if not GameProfile.setting("reduce_motion",false):
		UI.pop(self)


func begin() -> void:
	waiting = true
	remaining = 0.
	title.text = "주문 대조 중"
	step = -1
	_frame(UI.YELLOW,"wait")
	progress(0.)


func progress(fraction: float) -> void:
	if not waiting:
		return
	var next := mini(12,int(fraction * 12.))
	if next != step:
		if next > 0 and next < 12 and (next % 3 == 0 or next > 9):
			SoundFX.play_review_tick(next)
		step = next
		for i in 12:
			var fill := UI.YELLOW if i < next else Color("#6e5d82")
			if i == next-1 and next < 12:
				fill = UI.PAPER
			meter.get_child(i).add_theme_stylebox_override("panel",UI.box(fill,5,0,0))
	if not GameProfile.setting("reduce_motion",false):
		face.rotation = .09*sin(fraction*TAU*3.)


func announce(mismatch: int, training := false) -> void:
	waiting = false
	remaining = 3.2
	var yes := mismatch == -1
	title.text = "주문 일치" if yes else "주문 불일치"
	var retry := "%s 재확인" if training else "%s 재확인    ·    의심 +18%"
	detail.text = "결제 완료" if yes else tr(retry).replace("%s", tr(["포장","촉감","진동 리듬"][mismatch]))
	_frame(UI.MINT if yes else UI.CORAL,"yes" if yes else "no")
	if not yes:
		remaining = 4.


func _process(delta: float) -> void:
	if not visible:
		return
	reset_size()
	position = Vector2(roundf((get_parent().size.x - size.x)*.5),23 if waiting else 92)
	if not waiting:
		remaining -= delta
		if remaining <= 0.:
			hide()
