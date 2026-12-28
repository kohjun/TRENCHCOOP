extends "res://scripts/FieldPanel.gd"

# The wet weight belongs only to Arms, the wash tag only to Legs.
func _draw() -> void:
	var m = mission
	if not m or not m.laundry:
		super()
		return
	if not m.active:
		return
	var x := size.x*.5
	var left: float = maxf(0.,m.game.Relay.SECONDS[m.game.difficulty]-m.game.elapsed_sec)
	_plate(Vector2(x,43),385,51)
	_icon(Vector2(x-149,43),"foot_echo",32.)
	_text(Vector2(x-9,43),m.station(),23)
	_text(Vector2(x+136,43),GameProfile.clock(ceilf(left)),22,UI.CORAL if left<30. else UI.MINT)
	for i in 3:
		_disc(Vector2(x+(i-1)*32,69),7.,UI.MINT if i<m.step else (UI.YELLOW if i==m.step else UI.SOFT))
	if m.step == 3 or m.game.input_blocked:
		return
	var p := Vector2(x,116)
	var rig = m.game.rig
	var hint: String
	var role: int = m.operator_role()
	if seat == 1:
		var status: String = "Shift  " + (m.line("Shield","방어막") if m.charge <= 0. else str(ceili(m.charge)))
		_plate(Vector2(size.x-104,43),168,40)
		_text(Vector2(size.x-104,43),status,18,UI.MINT if m.charge <= 0. else UI.PAPER)
	if not m.inside():
		var delta: Vector3 = rig.to_local(m.waypoint())
		var vec := Vector2(delta.x,delta.z)
		_plate(p,148,44)
		_text(p+Vector2(20,0),"%.1f m" % vec.length(),21,UI.MINT)
		var points := PackedVector2Array()
		for v in [Vector2(0,-14),Vector2(13,11),Vector2(0,6),Vector2(-13,11)]:
			points.append(p+Vector2(-43,0)+v.rotated(vec.angle()+PI*.5))
		draw_colored_polygon(points,UI.YELLOW)
		if seat == 2:
			_sonar(vec)
		var zone: String = m.hazard(rig.position,1.6)
		role = 2
		hint = [m.line("Follow the floating sock","떠다니는 양말을 따라가요"),
			m.line("Left or right? Pick a washer","왼쪽이나 오른쪽 세탁기로 가요"),
			m.line("Head for the dryer","건조기로 이동해요")][m.step]
		if zone == "foam":
			hint = m.line("Hold C to grip the suds","C를 눌러 거품을 버텨요")
		elif zone == "brush":
			role = 1
			hint = m.line("Brush ahead! Shift / RMB to shield","청소 솔 주의! Shift / 우클릭 방어")
	elif m.step == 1:
		if seat == 2:
			_plate(p,215,48)
			_text(p,m.localize_ping("wash/%d"%m.wash_value()),22,UI.MINT)
		elif seat == 1:
			_plate(p,245,65)
			for n in 4:
				var tick := p+Vector2((n-1.5)*56,0)
				_disc(tick,20.,UI.YELLOW if n == m.setting else UI.PAPER)
				_text(tick,str(n+1),22,UI.INK)
				if n == m.setting:
					_grip_ring(tick,25.)
		else:
			_plate(p,215,48)
			_text(p,m.localize_ping("wash/%d"%m.setting),22,UI.YELLOW)
		hint = m.line("Hold LMB / E. Release at the cycle count.","좌클릭 / E 꾹 누르고 원하는 세탁 횟수에서 놓아요")
		if seat == 2:
			role = 2
			hint = m.line("Q / MMB  Tell Arms the cycle count","Q / 휠클릭  몸통에게 세탁 횟수를 알려요")
	elif m.step == 2 and m.phase == 0:
		hint = m.line("Wheel / C / Space  Height    LMB / E  Anchor","휠 · C 아래 · Space 위    좌클릭 / E  고정")
		if seat == 1:
			_plate(p,202,48)
			_text(p,m.localize_ping("dry/%d"%m.clue(1)),22,UI.MINT)
			role = 1
			hint = m.line("Q / MMB  Tell Legs the height","Q / 휠클릭  다리에게 높이를 알려요")
		elif seat == 2:
			var level := ["low","mid","high"].find(rig.height_stance)
			_plate(p,185,48)
			_text(p,tr(m.HEIGHTS[maxi(0,level)]),22,UI.YELLOW)
	else:
		hint = m.line("LMB / E  Reel in the sock","좌클릭 / E  양말 낚기") if m.step==0 else m.line("LMB / E  Shoot for the dryer","좌클릭 / E  건조기로 발사")
		if seat == 0:
			var a: float = m.aim_error()
			_plate(p,239,36)
			draw_line(p-Vector2(98,0),p+Vector2(98,0),UI.SOFT,5.)
			draw_line(p-Vector2(17,0),p+Vector2(17,0),UI.MINT,9.)
			var offset: float = 0. if m.aligned() else clampf(-a*85.,-94.,94.)
			_disc(p+Vector2(offset,0),8.,UI.YELLOW)
			if not m.aligned():
				hint = m.line("Move mouse   Line up the yellow dot","마우스로 노란 점을 가운데로")
	if m.game.hud._speech_left > 0. or m.game.lobby.chat_visible() or m.game.hud._bot.visible:
		return
	_action_strip(hint,role)
