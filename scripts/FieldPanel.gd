extends Control

const UI = preload("res://scripts/Sticker.gd")
const Field = preload("res://scripts/FieldMission.gd")
const DARK := Color("211940f5")
var mission: Field
var seat := 0

func refresh(m: Field, role: int) -> void:
	mission = m
	seat = role
	queue_redraw()


func _text(center: Vector2, message: String, px := 22, ink := UI.PAPER) -> void:
	var font := GameProfile.font
	var t := font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px)
	draw_string(font,center+Vector2(-t.x*.5,(font.get_ascent(px)-font.get_descent(px))*.5),message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)


func _plate(center: Vector2, width: float, height: float, color := DARK) -> void:
	var panel := UI.box(color,mini(19,int(height/2.)),3,0,3)
	draw_style_box(panel,Rect2(center-Vector2(width,height)*.5,Vector2(width,height)))


const GLYPHS := ["seal_0","seal_1","seal_2","seal_planet","crown_overlord","feel_cold","foot_echo","seal_heart"]


func _icon(p: Vector2, key: String, w: float) -> void:
	var tex := VisualAssets.get_texture("res://assets/icons/"+key+".svg")
	draw_texture_rect(tex,Rect2(p-Vector2.ONE*w*.5,Vector2.ONE*w),false)


func _disc(p: Vector2, r: float, fill: Color) -> void:
	draw_circle(p,r+2.,UI.INK,true,-1.,true)
	draw_circle(p,r,fill,true,-1.,true)


func _grip_ring(p: Vector2, radius: float) -> void:
	var stroke := mission.grip_progress()
	if stroke > 0.:
		draw_arc(p,radius,-PI*.5,TAU*stroke-PI*.5,40,UI.MINT,5.,true)


func _draw() -> void:
	var m := mission
	if not m or not m.active:
		return
	var x := size.x*.5
	var gold := UI.YELLOW if m.cold else Color("ff9bdf")
	var left: float = maxf(0.,m.game.Relay.SECONDS[m.game.difficulty]-m.game.elapsed_sec)
	_plate(Vector2(x,43),398,51)
	_text(Vector2(x-158,43),"%d/3" % m.game.run_stage,21,gold)
	_text(Vector2(x-7,43),tr(m.station()),23)
	_text(Vector2(x+148,43),GameProfile.clock(ceilf(left)),22,UI.CORAL if left < 30. else UI.MINT)
	for i in 3:
		var p := Vector2(x+(i-1)*36,69)
		if i<2:
			draw_line(p,p+Vector2(36,0),UI.INK,6.)
		_disc(p,7.,UI.MINT if i<m.step else (gold if i==m.step else UI.SOFT))
	if m.step == 3 or m.game.input_blocked:
		return
	if m.inside():
		var order := [2,1,0] if m.cold else [1,0,2]
		var duo := NetworkManager.is_duo()
		for i in 3:
			var disp_role: int = order[i]
			if duo and disp_role == 1:
				disp_role = 0 if m.cold else 2
			var p := Vector2(x+(i-1)*52,112.)
			_disc(p,20.,UI.MINT if i<m.phase else (UI.COLORS[disp_role] if i==m.phase else UI.PAPER))
			_icon(p,"check_done" if i<m.phase else UI.ROLES[disp_role],29.)
		if m.cold:
			_hydraulics()
		else:
			_receiver()
	else:
		_route()
	_systems()
	if m.game.hud._speech_left > 0. or m.game.lobby.chat_visible() or m.game.hud._bot.visible:
		return
	var hint := _hint()
	var role := m.eff_operator() if m.inside() else seat
	_action_strip(hint,role)


func _keycap(center: Vector2, key_text: String, fill := UI.YELLOW, px := 17) -> float:
	var font := GameProfile.font
	var w := maxf(30., font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16.)
	var h := 28.
	var box := UI.box(fill, 8, 2, 0, 2)
	draw_style_box(box, Rect2(center - Vector2(w, h) * .5, Vector2(w, h)))
	_text(center, key_text, px, UI.INK)
	return w


func _action_strip(hint: String, role: int) -> void:
	var width := GameProfile.font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x+92.
	var x := size.x*.5
	var y := size.y-46.
	_plate(Vector2(x,y),width,54,UI.INK)
	var center := Vector2(x-width*.5+31,y)
	_disc(center,19.,UI.COLORS[role])
	_icon(center,UI.PORTRAITS[role],36.)
	_text(Vector2(x+20,y),hint,23)


func _systems() -> void:
	var m := mission
	var x := size.x-108.
	if m.cold and m.step>0:
		_plate(Vector2(x,43),172,46)
		_icon(Vector2(x-58,43),"feel_warm",29.)
		draw_line(Vector2(x-34,44),Vector2(x+62,44),UI.SOFT,12.)
		draw_line(Vector2(x-34,44),Vector2(x-34+96.*m.heat,44),UI.CORAL if m.heat>.68 else UI.SKY,12.)
	var switches := NetworkManager.is_solo and not NetworkManager.bot_test
	if seat == m.shield_role() or m.shield>0. or (switches and m.cold and m.heat>.62):
		var p := Vector2(x,96. if m.cold and m.step>0 else 43.)
		var key := "냉각" if m.cold else "보호막"
		var cooldown := m.shield if m.shield>0. else m.charge
		var tuck_key := GameProfile.Controls.key_label("defend_tuck")
		_plate(p,192,44,UI.MINT if m.shield>0. else DARK)
		if cooldown <= 0.:
			var kw := _keycap(Vector2(p.x - 42., p.y), tuck_key, UI.YELLOW, 16)
			_text(Vector2(p.x + kw * .32 + 12., p.y), tr(key), 19, UI.INK if m.shield>0. else UI.MINT)
		else:
			_text(p, tr(key) + "   %.1f" % cooldown, 19, UI.INK if m.shield>0. else UI.MINT)
	if switches:
		for i in 3:
			var p := Vector2(129+i*68,49)
			_plate(p,63,38,UI.COLORS[i] if seat==i else UI.PAPER)
			_text(p-Vector2(14,0),str(i+1),18,UI.INK)
			_icon(p+Vector2(10,0),UI.ROLES[i],26.)


func _route() -> void:
	var m := mission
	var rig = m.game.rig
	var delta: Vector3 = rig.to_local(m.waypoint())
	var vec := Vector2(delta.x,delta.z)
	var c := Vector2(size.x*.5,117.)
	_plate(c,142,49)
	_text(c+Vector2(19,0),"%.1f m"%vec.length(),22,UI.MINT)
	var arrow := PackedVector2Array()
	for v in [Vector2(0,-16),Vector2(13,12),Vector2(0,7),Vector2(-13,12)]:
		arrow.append(c+Vector2(-43,0)+v.rotated(vec.angle()+PI*.5))
	draw_colored_polygon(arrow,UI.YELLOW)
	if seat==2:
		_sonar(vec)
	var zone := m.hazard(rig.position,2.8)
	if zone.is_empty():
		return
	var safe: bool = zone != "press" and (rig.height_stance == "low" or (m.shield>0. and zone != "ice"))
	var hot: bool = m.danger(zone) and not safe
	var closing: bool = m.closing(zone) and not safe
	var p := Vector2(size.x*.5,179.)
	var warning: String = {"vapor":"냉기 분출","ice":"미끄럼","press":"압축기","jets":"추진기"}[zone]
	var low_k := GameProfile.Controls.key_label("stance_low")
	var action := tr("통과")
	if hot or closing:
		if zone == "press":
			action = tr("정지")
		elif zone == "jets":
			action = low_k + "  " + tr("고정")
		else:
			action = low_k + "  " + tr("낮추기")
	_plate(p,262.,46.,UI.CORAL if hot else (UI.YELLOW if closing else UI.MINT))
	_text(p,tr(warning)+"   ·   "+action,20,UI.INK)


func _sonar(vec: Vector2) -> void:
	var rig = mission.game.rig
	var c := size*.5
	var unit := 17.
	var radius := 164.
	_disc(c,radius+5.,Color("131729ef"))
	for i in 4:
		draw_arc(c,(i+1)*radius/4.,0,TAU,96,Color("384369"),2.,true)
	var pos: Vector3 = rig.position
	var origin := Vector2(pos.x,pos.z)
	for wall: Vector4 in mission.game.mart.hall.get_bounds():
		var half := Vector2(wall.z,wall.w)
		var v := Vector2(wall.x,wall.y)-origin
		if v.distance_to(v.clamp(-half,half))*unit > radius:
			continue
		var prev := ((v-half)*unit).rotated(rig.rotation.y)
		for corner in [Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
			var end: Vector2 = ((v+corner*half)*unit).rotated(rig.rotation.y)
			var dir := prev.direction_to(end)
			var proj := -prev.dot(dir)
			var d := (prev+proj*dir).length()
			if d<radius:
				var chord := sqrt(radius*radius-d*d)
				var a := maxf(0.,proj-chord)
				var b := minf(prev.distance_to(end),proj+chord)
				if b>a:
					draw_line(c+prev+a*dir,c+prev+b*dir,Color("7fb0fc"),4.,true)
			prev = end
	var dst := c+(vec*unit).limit_length(144.)
	draw_dashed_line(c,dst,Color("78ddcf"),2.5,9.)
	_disc(dst,12.,UI.YELLOW)
	draw_colored_polygon(PackedVector2Array([c+Vector2(0,-17),c+Vector2(12,14),c+Vector2(0,9),c+Vector2(-12,14)]),UI.PAPER)


func _hydraulics() -> void:
	var m := mission
	var p := Vector2(size.x*.5,183)
	var value := m.clue_for_seat(seat)
	if m.eff_source() == seat and value >= 0:
		var labels := ["높이","압력","배관"]
		var clue := tr(m.HEIGHTS[value]) if m.phase == 0 else str(value+1)
		_plate(p,250,60,UI.PAPER)
		_text(p-Vector2(48,0),tr(labels[m.phase]),22,UI.SOFT)
		_text(p+Vector2(37,0),clue,27,UI.INK)
		_icon(p+Vector2(96,0),UI.ROLES[m.eff_operator()],31.)
	if m.eff_operator() != seat:
		return
	p = size*.5
	var count := 5 if m.phase == 1 else 3
	var selected := m.pressure if m.phase == 1 else m.setting
	if m.phase == 0:
		selected = ["low","mid","high"].find(m.game.rig.height_stance)
	_plate(p,count*73.+28.,94.)
	for i in count:
		var pt := p+Vector2((i-(count-1)*.5)*73.,0.)
		var chosen := selected == i
		_disc(pt,30. if chosen else 25.,UI.YELLOW if chosen else UI.PAPER)
		if chosen and m.phase == 1:
			_grip_ring(pt,35.)
		if m.phase == 0:
			_icon(pt,["height_low","height_mid","height_high"][i],38.)
		else:
			_text(pt,str(i+1),27,UI.INK)


func _receiver() -> void:
	var m := mission
	var p := size*.5
	if seat == m.eff_source() and m.phase==0 and m.clue_for_seat(seat)>=0:
		var q := Vector2(p.x,195)
		_plate(q,248,78,UI.PAPER)
		_icon(q-Vector2(80,0),GLYPHS[m.clue_for_seat(seat)],51.)
		_text(q+Vector2(5,0),tr(m.STARS[m.clue_for_seat(seat)]),24,UI.INK)
		_icon(q+Vector2(88,0),UI.ROLES[m.eff_operator()],35.)
	if seat != m.eff_operator():
		return
	_disc(p,156.,DARK)
	draw_arc(p,139.,0,TAU,100,Color("4f517f"),5.,true)
	if m.phase == 0:
		if m.symbols.is_empty():
			return
		for i in 8:
			var q := p+Vector2.UP.rotated(i*TAU/8.)*116.
			_disc(q,32. if i==m.setting else 28.,UI.YELLOW if i==m.setting else UI.PAPER)
			if i == m.setting:
				_grip_ring(q,37.)
			_icon(q,GLYPHS[m.symbols[i]],46.)
		_text(p,tr(m.STARS[m.symbols[m.setting]]),24,UI.MINT)
		return
	for i in 32:
		var dir := Vector2.UP.rotated(TAU*i/32.)
		draw_line(p+dir*(107 if i%4 else 94),p+dir*120,UI.PAPER,2.,true)
	var angle := m.center(seat)*TAU-PI*.5
	draw_arc(p,128.,angle-m.aperture()*TAU,angle+m.aperture()*TAU,42,UI.MINT,21.,true)
	var cursor := p+Vector2.UP.rotated(m.cursor(seat)*TAU)*128.
	draw_line(p,cursor,Color("ffd44077"),4.,true)
	_disc(cursor,13.,UI.YELLOW)
	_disc(p,42.,UI.MINT if m.in_window(seat) else UI.PAPER)
	_text(p,GameProfile.Controls.key_label("interact"),40,UI.INK)


func _hint() -> String:
	var m := mission
	var classic: bool = m.game.rig.classic_legs
	var duo := NetworkManager.is_duo()
	var k_use := GameProfile.Controls.key_label("interact")
	var k_tuck := GameProfile.Controls.key_label("defend_tuck")
	var k_low := GameProfile.Controls.key_label("stance_low")
	var k_high := GameProfile.Controls.key_label("stance_high")
	var k_ping := GameProfile.Controls.key_label("ping_wheel")
	var en := GameProfile.language == "en"
	if not m.inside():
		if seat==2:
			if classic:
				return ("W S Move    A D Turn    Q E Strafe    %s Brace" if en else "W S 이동    A D 회전    Q E 옆걸음    %s 고정") % k_low
			return ("W S Move    A D Strafe    Mouse Turn    %s Brace" if en else "W S 이동    A D 옆걸음    마우스 회전    %s 고정") % k_low
		if seat==1:
			if m.cold:
				return ("%s / RMB  Cool cargo and block the next vent" if en else "%s / 우클릭으로 화물 냉각   ·   분출 전 사용") % k_tuck
			return ("%s / RMB  Shield against jets for 3 seconds" if en else "%s / 우클릭으로 3초간 분사 보호막 켜기") % k_tuck
		if duo and seat == 0:
			if m.cold:
				return ("Guide Lower   ·   %s / RMB  Cool cargo" if en else "하체 안내   ·   %s / 우클릭 화물 냉각") % k_tuck
			return ("Guide Lower   ·   %s / RMB  3s Shield" if en else "하체 안내   ·   %s / 우클릭 3초 보호막") % k_tuck
		return tr("다리에게 다음 회전과 장애물을 알려요")
	var op := m.eff_operator()
	var src := m.eff_source()
	if op != seat:
		if NetworkManager.is_solo and not NetworkManager.bot_test:
			var next := op
			if src >= 0 and seat != src and m.game.hud._ping_left <= 0.:
				next = src
			return tr(["1  머리로 전환","2  몸통으로 전환","3  다리로 전환"][next])
		if src == seat:
			if m.cold:
				if m.phase == 0:
					return ("%s / MMB  Tell Lower the lift height" if en else "%s / 휠클릭으로 하체에게 높이 전달") % k_ping if duo else (("%s / MMB  Tell Legs the lift height" if en else "%s / 휠클릭으로 다리에게 높이 전달") % k_ping)
				if m.phase == 1:
					return ("%s / MMB  Tell Upper the pressure" if en else "%s / 휠클릭으로 상체에게 압력 전달") % k_ping if duo else (("%s / MMB  Tell Arms the pressure" if en else "%s / 휠클릭으로 몸통에게 압력 전달") % k_ping)
				return ("%s / MMB  Send the pipe number to Upper" if en else "%s / 휠클릭으로 상체에게 배관 번호 전달") % k_ping if duo else (("%s / MMB  Send the pipe number to Head" if en else "%s / 휠클릭으로 머리에게 배관 번호 전달") % k_ping)
			return ("%s / MMB  Send the constellation to Lower" if en else "%s / 휠클릭으로 하체에게 별을 알려요") % k_ping if duo else (("%s / MMB  Send the constellation to Arms" if en else "%s / 휠클릭으로 몸통에게 별을 알려요") % k_ping)
		if m.cold:
			return tr(["승강기 제동 대기","압력 조절 대기","배관 연결 대기"][m.phase])
		return tr(["하체가 별을 찾고 있어요" if duo else "몸통이 별을 찾고 있어요","머리의 신호 대기","다리의 추진 신호 대기"][m.phase])
	if m.cold:
		var cold_ops: Array[String] = [
			("Wheel · %s Low · %s High     LMB / %s  Brake" if en else "휠 · %s 아래 · %s 위   좌클릭 / %s 제동") % [k_low, k_high, k_use],
			("Hold LMB / %s. Release at the called pressure." if en else "좌클릭 / %s 꾹 누르고 원하는 압력에서 놓아요") % k_use,
			("Scroll  Select pipe     LMB / %s  Start" if en else "휠로 배관 선택   좌클릭 / %s 가동") % k_use,
		]
		return cold_ops[m.phase]
	var port_ops: Array[String] = [
		("Hold LMB / %s. Release on the called star." if en else "좌클릭 / %s 꾹 누르고 원하는 별에서 놓아요") % k_use,
		("Press LMB / %s in the green arc to lock on" if en else "초록 구간에서 좌클릭 / %s 신호 포착") % k_use,
		("Press LMB / %s in the green arc to thrust" if en else "초록 구간에서 좌클릭 / %s 추진") % k_use,
	]
	return port_ops[m.phase]
