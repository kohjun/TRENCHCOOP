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
	var role: int = m.eff_operator()
	var duo := NetworkManager.is_duo()
	var k_tuck := GameProfile.Controls.key_label("defend_tuck")
	var k_low := GameProfile.Controls.key_label("stance_low")
	var k_high := GameProfile.Controls.key_label("stance_high")
	var k_use := GameProfile.Controls.key_label("interact")
	var k_ping := GameProfile.Controls.key_label("ping_wheel")
	if seat == m.shield_role():
		var sp := Vector2(size.x-108,43)
		_plate(sp,186,42,UI.MINT if m.shield > 0. else DARK)
		if m.charge <= 0.:
			var kw := _keycap(Vector2(sp.x - 42., sp.y), k_tuck, UI.YELLOW, 16)
			_text(Vector2(sp.x + kw * .30 + 12., sp.y), m.line("Shield","방어막"), 18, UI.INK if m.shield > 0. else UI.MINT)
		else:
			_text(sp, m.line("Shield","방어막") + "   %d" % ceili(m.charge), 18, UI.PAPER)
	if NetworkManager.is_solo and not NetworkManager.bot_test:
		for i in 3:
			var rp := Vector2(129+i*68,49)
			_plate(rp,63,38,UI.COLORS[i] if seat==i else UI.PAPER)
			_text(rp-Vector2(14,0),str(i+1),18,UI.INK)
			_icon(rp+Vector2(10,0),UI.ROLES[i],26.)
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
			hint = m.line("Hold %s to grip the suds" % k_low,"%s를 눌러 거품을 버텨요" % k_low)
		elif zone == "brush":
			role = m.shield_role()
			hint = m.line("Brush ahead! %s / RMB to shield" % k_tuck,"청소 솔 주의! %s / 우클릭 방어" % k_tuck)
	elif m.step == 1:
		if seat == m.eff_source():
			_plate(p,215,48)
			_text(p,m.localize_ping("wash/%d"%m.wash_value()),22,UI.MINT)
		elif seat == m.eff_operator():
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
		hint = m.line("Hold LMB / %s. Release at the cycle count." % k_use,"좌클릭 / %s 꾹 누르고 원하는 세탁 횟수에서 놓아요" % k_use)
		if seat == m.eff_source():
			role = seat
			hint = m.line("%s / MMB  Tell Upper the cycle count" % k_ping,"%s / 휠클릭  상체에게 세탁 횟수를 알려요" % k_ping) if duo else m.line("%s / MMB  Tell Arms the cycle count" % k_ping,"%s / 휠클릭  몸통에게 세탁 횟수를 알려요" % k_ping)
	elif m.step == 2 and m.phase == 0:
		hint = m.line("Wheel / %s / %s  Height    LMB / %s  Anchor" % [k_low, k_high, k_use],"휠 · %s 아래 · %s 위    좌클릭 / %s  고정" % [k_low, k_high, k_use])
		if seat == m.eff_source():
			_plate(p,202,48)
			_text(p,m.localize_ping("dry/%d"%m.clue_for_seat(seat)),22,UI.MINT)
			role = seat
			hint = m.line("%s / MMB  Tell Lower the height" % k_ping,"%s / 휠클릭  하체에게 높이를 알려요" % k_ping) if duo else m.line("%s / MMB  Tell Legs the height" % k_ping,"%s / 휠클릭  다리에게 높이를 알려요" % k_ping)
		elif seat == m.eff_operator():
			var level := ["low","mid","high"].find(rig.height_stance)
			_plate(p,185,48)
			_text(p,tr(m.HEIGHTS[maxi(0,level)]),22,UI.YELLOW)
	else:
		hint = m.line("LMB / %s  Reel in the sock" % k_use,"좌클릭 / %s  양말 낚기" % k_use) if m.step==0 else m.line("LMB / %s  Shoot for the dryer" % k_use,"좌클릭 / %s  건조기로 발사" % k_use)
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
