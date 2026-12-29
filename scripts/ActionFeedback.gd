extends Control

## Camera-space accents for the actual, host-validated interaction candidate.
## Never read an item's visual attributes here. Even the radius is constant.
const UI = preload("res://scripts/Sticker.gd")
const Team = preload("res://scripts/AisleTeam.gd")
const Ground = preload("res://scripts/Footwork.gd")
const TRAY := Color("#20172ff5")
var state := {}
var _last_marks := 0
var _last_slot := -1
var _last_action := -1
var _time := 0.
var _age := 5.
var _center := Vector2.ZERO
var _accent := UI.YELLOW
var _quiet := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func reset() -> void:
	_age = 5.
	_last_marks = 0
	_last_action = -1
	_last_slot = -1
	state = {}
	_quiet = GameProfile.setting("reduce_motion",false)
	queue_redraw()


func refresh(s: Dictionary) -> void:
	var phase := 3 if s.paid else (2 if s.item_on_belt else (1 if s.holding else 0))
	if _last_action >= 0 and (phase != _last_action or s.marks > _last_marks):
		_age = 0.
		_center = s.focus_uv*size if s.focus_uv.x >= 0. else size*Vector2(.5,.52)
		_accent = UI.CORAL if phase == 0 and _last_action > 0 else (UI.MINT if s.marks == 5 else UI.COLORS[s.role])
	if s.shelf_slot != _last_slot and s.shelf_slot >= 0 and _last_action == 0 and s.departed:
		SoundFX.play_focus()
	_last_slot = s.shelf_slot
	_last_marks = s.marks
	_last_action = phase
	state = s
	_quiet = GameProfile.setting("reduce_motion",false)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_age += delta


func _draw() -> void:
	if state.is_empty():
		return
	var role: int = state.role
	var pulse := .5 if _quiet else .5+.5*sin(_time*4.5)
	if state.has("shelf"):
		_team_signals(state.shelf)
		if role == 2:
			_pressure(state.shelf,state.footwork)
	if state.focus_uv.x >= 0. and role != 2 and not (role == 1 and state.arms_tucked):
		var center: Vector2 = state.focus_uv * size
		var tint: Color = UI.COLORS[role]
		var radius := 53.+pulse*4.
		for i in 4:
			var angle := PI*.5*i + PI*.25
			draw_arc(center,radius,angle-.19,angle+.19,12,UI.INK,7.,true)
			draw_arc(center,radius,angle-.19,angle+.19,12,tint,3.5,true)
		if (role == 1 or (NetworkManager.is_duo() and role == 0)) and state.touch > 0.:
			_contact_ring(center,state.touch)
	if state.holding:
		_balance_meter()
	if state.suspicion >= 68.:
		var level := smoothstep(68.,100.,state.suspicion)*(.60+.20*pulse)
		for i in 6:
			draw_rect(Rect2(Vector2.ONE*i*4.,size-Vector2.ONE*8.*i),Color(UI.CORAL,level*(6-i)*.06),false,5.)
	if _age < .46 and not _quiet:
		var t := _age/.46
		for i in 13:
			var dir := Vector2.UP.rotated(TAU*i/13.+.14)
			var p := _center+dir*(65.+(1.-pow(1.-t,3.))*(56.+(i%4)*11.))
			# Draw a fixed local polygon, never a degenerating subpixel one.
			draw_set_transform(p,dir.angle(),Vector2.ONE*maxf(.05,1.-t))
			draw_colored_polygon(PackedVector2Array([Vector2(14,0),Vector2(0,5),Vector2(-14,0),Vector2(0,-5)]),Color(_accent if i%2 else UI.PAPER,1.-t))
		draw_set_transform(Vector2.ZERO)


func _contact_ring(center: Vector2, progress: float) -> void:
	# The sweep times the hold only. The grip does not identify a pack.
	var end := -PI*.5+TAU*clampf(progress,0.,1.)
	draw_circle(center,46.,UI.INK,false,8.,true)
	draw_circle(center,46.,Color("79698b"),false,4.,true)
	draw_arc(center,46.,-PI*.5,end,72,UI.YELLOW,4.,true)
	var tip := center+Vector2.RIGHT.rotated(end)*46.
	draw_circle(tip,6.,UI.INK,true,-1.,true)
	draw_circle(tip,4.,UI.PAPER,true,-1.,true)


func _pill(center: Vector2,span: float,height: float,color: Color) -> void:
	var axis := Vector2.RIGHT*maxf(0.,span-height)*.5
	draw_line(center-axis,center+axis,color,height,true)
	draw_circle(center-axis,height*.5,color,true,-1.,true)
	if span > height:
		draw_circle(center+axis,height*.5,color,true,-1.,true)


func _caption(at: Vector2,copy: String,hue := UI.PAPER,px := 18,span := 160) -> void:
	draw_string(GameProfile.font,at+Vector2(-span*.5,px*.33),copy,HORIZONTAL_ALIGNMENT_CENTER,span,px,hue)


func _keycap(at: Vector2,key: String,hue := UI.PAPER) -> void:
	var rect := Rect2(at-Vector2(16,16),Vector2(32,30))
	draw_style_box(UI.box(hue.darkened(.27),9,0,0),Rect2(rect.position+Vector2(0,3),rect.size))
	draw_style_box(UI.box(hue,9,0,0),rect)
	_caption(at-Vector2(0,1),key,UI.INK,20,32)


func _icon(key: String,at: Vector2,span: float) -> void:
	var texture := VisualAssets.get_texture("res://assets/icons/"+key+".svg")
	draw_texture_rect(texture,Rect2(at-Vector2.ONE*span*.5,Vector2.ONE*span),false)


func _opinion(at: Vector2,op: int,color: Color) -> void:
	draw_circle(at,12.,color if op >= 0 else Color("493d56"),true,-1.,true)
	match op:
		0:
			draw_circle(at,4.,UI.INK,true,-1.,true)
		1:
			draw_polyline(PackedVector2Array([at+Vector2(-6,0),at+Vector2(-1,5),at+Vector2(6,-5)]),UI.INK,3.,true)
		2:
			_caption(at,"?",UI.INK,17)
		3:
			for d in [-1,1]:
				draw_line(at+Vector2(-5,5*d),at+Vector2(5,-5*d),UI.INK,3.,true)


func pin_rect() -> Rect2:
	if state.is_empty() or state.shelf.notes.is_empty():
		return Rect2()
	var top := 144. if state.role == 2 and state.shelf.bay >= 0 else 103.
	var width := 336. if NetworkManager.is_duo() else 416.
	return Rect2(19,top,width,36+30*state.shelf.notes.size())


func _team_signals(s: Dictionary) -> void:
	var panel := pin_rect()
	if panel.has_area():
		# A stable column for each role keeps opinions separate from the
		# stamps that unlock grabbing. Empty votes have no implied answer.
		var y := panel.position.y
		var title_x := panel.position.x+82
		var first_x := panel.position.x+202
		var cols: Array[int] = [0, 2] if NetworkManager.is_duo() else [0, 1, 2]
		draw_style_box(UI.box(TRAY,16,2,0,2),panel)
		_caption(Vector2(title_x,y+17),tr("팀 의견"),UI.PAPER,18)
		for ci in cols.size():
			var r: int = cols[ci]
			_caption(Vector2(first_x+83*ci,y+17),tr(NetworkManager.role_label(r)),UI.COLORS[r],18,82)
		y += 47.
		for note in s.notes:
			if note.active:
				draw_style_box(UI.box(Color("#524369"),11,0,0),Rect2(panel.position.x+5,y-14,panel.size.x-10,28))
			_caption(Vector2(title_x,y),note.tag,UI.PAPER,17,154)
			for ci in cols.size():
				var r: int = cols[ci]
				var vote: int = note.votes[r]
				var word := tr(Team.TOKENS[vote]) if vote >= 0 else "–"
				_caption(Vector2(first_x+83*ci,y),word,UI.PAPER if vote >= 0 else Color("#a997b5"),17,82)
			if note.uv.x >= 0. and s.choice < 0:
				var pos: Vector2 = note.uv*size - Vector2(0,68 if note.active else 29)
				draw_circle(pos,15.,UI.INK,true,-1.,true)
				_opinion(pos,note.votes[note.who],UI.COLORS[note.who])
			y += 30.
	if s.choice >= 0:
		var mid := size*Vector2(.5,.56)
		var ring_r := 82.
		draw_circle(mid,ring_r+40.,Color(TRAY.r,TRAY.g,TRAY.b,.88),true,-1.,true)
		draw_arc(mid,ring_r+40.,0.,TAU,64,UI.INK,3.,true)
		var neutral: bool = s.choice == 0
		draw_circle(mid,28.,UI.PAPER if neutral else Color("#3b2c52"),true,-1.,true)
		_caption(mid,tr("핀"),UI.INK if neutral else Color("#c9bedc"),17,48)
		var wv: Vector2 = s.get("wheel_vec",Vector2.ZERO)
		if wv.length() > 6.:
			var ptr := mid + wv.normalized()*minf(wv.length(),44.)
			draw_line(mid,ptr,UI.YELLOW,4.,true)
			draw_circle(ptr,5.,UI.YELLOW,true,-1.,true)
		var offsets := [Vector2(-108,16),Vector2(0,-76),Vector2(108,16)]
		for i in 3:
			var selected: bool = s.choice == i+1
			var hue: Color = [UI.MINT,UI.YELLOW,UI.CORAL][i]
			var p: Vector2 = mid + offsets[i]
			_pill(p,126.,42.,UI.PAPER if selected else Color("#3c2d54"))
			_opinion(p-Vector2(42,0),i+1,hue)
			_caption(p+Vector2(14,0),tr(Team.TOKENS[i+1]),UI.INK if selected else UI.PAPER,18,92)
		_pill(mid+Vector2(0,92),318,34,TRAY)
		_caption(mid+Vector2(0,91),tr("마우스로 고르고 놓기  ·  중앙=일반 핀"),UI.PAPER,17,304)


func _pressure(s: Dictionary,foot: Dictionary) -> void:
	var c := size*Vector2(.5,.45)
	if s.bay >= 0 and s.row < 0:
		var pos := Vector2(61,120)
		_pill(pos,84,35,TRAY)
		_icon("foot_plate",pos-Vector2(18,0),30.)
		_caption(pos+Vector2(18,0),Team.RACKS[s.bay],UI.PAPER,18,22)
	# A hazard takes priority over shelf alignment. Never stack both cues.
	if foot.warning == Ground.STUMBLE:
		_pill(c,196.,52.,TRAY)
		var dial := c-Vector2(69,0)
		draw_arc(dial,13,0,TAU,36,Color("655275"),5.,true)
		draw_arc(dial,13,-PI*.5,TAU*clampf(1.-foot.recover/.62,0.,1.)-PI*.5,36,UI.MINT,5.,true)
		_caption(c+Vector2(16,0),tr("균형 회복"),UI.PAPER,20,146)
	elif foot.warning == Ground.CART:
		_pill(c,160.,58.,UI.CORAL)
		_pill(c,154.,52.,TRAY)
		_icon("foot_cart",c-Vector2(43,0),48.)
		_caption(c+Vector2(25,0),tr("멈춰요"),UI.PAPER,23,90)
	elif foot.warning == Ground.WET and not is_zero_approx(foot.lean):
		_steer(c,foot.lean,false,true)
	elif s.bay >= 0 and s.row >= 0:
		_steer(c,-s.offset*2.,s.centered,false)


func _steer(c: Vector2,offset: float,centered: bool,sliding: bool) -> void:
	# Let the player settle in the middle before the host confirms the stop.
	var correcting := sliding or (not centered and absf(offset)*69. > 30.)
	var classic := bool(state.get("classic_legs",false))
	if centered:
		_pill(c,176.,34.,TRAY)
	else:
		_pill(c,256.,68. if sliding else 52.,TRAY)
		for side in [-1,1]:
			var at := c+Vector2(side*99.,0)
			var key := ("Q" if side<0 else "E") if classic else ("A" if side<0 else "D")
			if correcting and side*offset<0.:
				_keycap(at,key,UI.YELLOW)
			else:
				_caption(at,key,Color("ada1c7"),19,32)
	if sliding:
		_icon("foot_skid",c-Vector2(0,11),42.)
	var rail := c+Vector2(0,17 if sliding else 0)
	_pill(rail,146,6,Color("706185"))
	_pill(rail,24 if sliding else 60,10,Color("2ea699"))
	var needle := rail+Vector2(clampf(offset,-1.,1.)*69.,0)
	draw_circle(needle,11.,UI.INK,true,-1.,true)
	draw_circle(needle,8.,UI.MINT if centered else UI.YELLOW,true,-1.,true)


func _balance_meter() -> void:
	# Leave the center checkout prompt clear even while the gloves are tucked.
	var actor := NetworkManager.arms_actor_role()
	var p := Vector2(size.x*.5,162. if state.role == actor and state.near_checkout else 106.)
	var safe: bool = state.arms_tucked
	var danger: float = state.balance
	if danger < .055 and absf(state.sway) < .08:
		return
	var hue := UI.MINT if safe or danger < .28 else (UI.YELLOW if danger < .55 else UI.CORAL)
	var warning: bool = state.role != actor and not safe and danger >= .48
	_pill(p+Vector2(0,5 if warning else 10),252.,51. if warning else 31.,TRAY)
	if warning:
		_caption(p-Vector2(0,5),tr("멈춰요!  상체 Shift" if NetworkManager.is_duo() else "멈춰요!  몸통 Shift"),UI.PAPER,18,232)
	var bar := p+Vector2(0,16 if warning else 10)
	_pill(bar,218.,8.,Color("675876"))
	var remaining := 218.*(1.-danger)
	if remaining > 0.:
		_pill(bar-Vector2(109.*danger,0),maxf(8.,remaining),8.,hue)
	var needle := bar+Vector2(105.*clampf(state.sway,-1.,1.),0)
	draw_circle(needle,9.,UI.INK,true,-1.,true)
	draw_circle(needle,6.,UI.PAPER,true,-1.,true)
