extends Node

## One host simulates the stack. A client only sends an edge for its own seat.
## A new attempt keeps the order / destination and deals a fresh incident deck.
const Cue = preload("res://scripts/MishapCue.gd")
const Props = preload("res://scripts/MishapProps.gd")
const RELAY := 0
const CROSSING := 1
const TUG := 2
const ALL := 7
const REACTIONS := ["sneeze","splat","slip","slip","bump","splat","float","splat","float"]
const COLORS := ["fdb851","ff6267","e7ad57","c6f9ff","60bef9","99ebfb","f8a9fa","ffd248","c29afa"]
const LABELS := [
	["Pepper sneeze","후추 재채기"],["Runaway melon","수박 대탈주"],["Sticky tape","끈끈한 테이프"],
	["Brain freeze","이가 덜덜"],["Loose cooler","냉장 상자 폭주"],["Rogue air hose","폭주하는 호스"],
	["Space hiccups","우주 딸꾹질"],["Duck!","우주 오리 출몰"],["Tractor beam","견인 광선"]]
var game
var cue: Control
var props: Node3D
var card := -1
var last_result := 0
var serial := 0
var seat_order := [0,1,2]
var mask := 0
var age := 0.
var duration := 0.
var banner := ""
var banner_left := 0.
var earned := 0
var saves := 0
var tumbles := 0
var dodges := 0
var side := 1.
var origin := Vector3.ZERO
var axis := Vector3.RIGHT
var _rng := RandomNumberGenerator.new()
var _deck: Array[int] = []
var _last_card := -1
var _first_for_stage := [-1,-1,-1]
var _opening := true
var _sprint := Vector3.ZERO
var _brake_window := 0.
var _breather := 0.
var skids := 0
var _next := 0.
var _station := 0
var _last_deal := -100.
var _tilt := Vector2.ZERO
var _spin := Vector2.ZERO
var _push := Vector3.ZERO
var _remote_tilt := Vector2.ZERO
var _sync := 0.
var _prev_speed := Vector3.ZERO
var _stumble := 0.
var _sequence := 0
var _received := 0
var _previous_point := Vector3.ZERO
var _previous_player := Vector3.ZERO
var _fresh := false
var _ripples := 0.
var practice_drill := false
# Optional local QA log. No player identifiers, voice, chat or network addresses.
var _report := OS.get_cmdline_user_args().has("--crew-report")
var _response_ms := [-1,-1,-1]


func setup(owner_game) -> void:
	game = owner_game
	name = "Mishaps"
	game.add_child(self)
	cue = Cue.new()
	cue.setup(self)
	game.hud._layer.add_child(cue)
	props = Props.new()
	game.add_child(props)


func reset() -> void:
	props.cancel_flight()
	card = -1
	serial = 0
	_sequence = 0
	_received = 0
	mask = 0
	earned = 0
	saves = 0
	tumbles = 0
	dodges = 0
	banner_left = 0.
	_sync = 0.
	_prev_speed = Vector3.ZERO
	_stumble = 0.
	_deck.clear()
	_last_card = -1
	_opening = true
	skids = 0
	_breather = 0.
	_rng.seed = game.match_seed ^ 0x6541A75
	_station = 0
	_last_deal = -100.
	_next = _rng.randf_range(1.18,1.94) if game.run_stage in [2,3] else _rng.randf_range(2.3,3.9)
	practice_drill = false
	_clear_forces()
	cue.hide()
	props.hide()


func _clear_forces() -> void:
	_brake_window = 0.
	_sprint = Vector3.ZERO
	game.rig.comic_push = Vector3.ZERO
	game.rig.comic_lean = Vector2.ZERO
	_tilt = Vector2.ZERO
	_spin = Vector2.ZERO
	_push = Vector3.ZERO
	_remote_tilt = Vector2.ZERO


func _protected() -> bool:
	if game.training:
		return not practice_drill or game.reviewing or game.paid or game.item_on_belt or game._caught_left > 0. or game.held_item_node == null or game._near_checkout()
	if game.run_stage == 4 or game.reviewing or game.paid or game.item_on_belt or game._caught_left > 0.:
		return true
	if game.mission.active:
		return game.mission.step == 3 or game.mission.inside()
	return game.rig.at_register or game.ground.on_plate(game.rig.position)


func begin_practice_drill() -> void:
	if not NetworkManager.is_host_or_solo() or not game.training or not game.playing or game.match_ended:
		return
	if card >= 0 or game.held_item_node == null or game.item_on_belt or game._near_checkout():
		return
	practice_drill = true
	var seconds := 6.2 if NetworkManager.is_solo else 4.8
	var center: Vector3 = game.rig.position
	var right: Vector3 = game.rig.global_basis.x
	var id: int = game.match_seed
	_start(id,serial+1,0,seconds,0,1,center,right,1.)
	if not NetworkManager.is_solo:
		_start.rpc(id,serial,0,seconds,0,1,center,right,1.)


func _draw_card() -> int:
	if _deck.is_empty():
		var base := (maxi(game.run_stage,1)-1)*3
		_deck.assign([base,base+1,base+2])
		for i in [2,1]:
			var j := _rng.randi_range(0,i)
			var temp := _deck[i]
			_deck[i] = _deck[j]
			_deck[j] = temp
		var avoid: int = _first_for_stage[base/3] if _opening else _last_card
		if _deck.back() == avoid:
			_deck.reverse()
	_last_card = _deck.pop_back()
	if _opening:
		_first_for_stage[_last_card/3] = _last_card
		_opening = false
	return _last_card


func begin_incident(index: int) -> void:
	if not NetworkManager.is_host_or_solo() or not game.playing or game.match_ended or not game.departed or card >= 0 or _protected():
		return
	if index < 0 or index >= LABELS.size() or index/3 != maxi(0,game.run_stage-1):
		return
	var first := _rng.randi_range(0,2)
	var direction := 1 if _rng.randi()%2 else -1
	var sign_x := 1. if _rng.randi()%2 else -1.
	var seconds: float = [2.05,3.6,4.4][index%3] - .15*game.difficulty
	if NetworkManager.is_solo:
		seconds += 1.35
	var center: Vector3 = game.rig.position
	var right: Vector3 = game.rig.global_basis.x*sign_x
	if index%3 == CROSSING:
		# Cross the path *ahead* of the coat. Stopping or changing course works.
		var speed: Vector3 = game.rig.velocity*Vector3(1,0,1)
		var lead := (speed*seconds*.62).limit_length(15.)
		if lead.length_squared() > .04:
			right = speed.normalized().cross(Vector3.UP)*sign_x
			var hit := KinematicCollision3D.new()
			if game.rig.test_move(game.rig.global_transform,lead,hit):
				lead = hit.get_travel()
			center += lead
		center.y = 0.
	var id: int = game.match_seed
	_start(id,serial+1,index,seconds,first,direction,center,right,sign_x)
	if not NetworkManager.is_solo:
		_start.rpc(id,serial,index,seconds,first,direction,center,right,sign_x)


@rpc("authority","call_remote","reliable")
func _start(id: int, number: int, index: int, seconds: float, first: int, direction: int, center: Vector3, right: Vector3, sign_x: float) -> void:
	if not game._in_round(id) or number <= serial:
		return
	serial = number
	_last_deal = game.elapsed_sec
	if game.training:
		practice_drill = true
	card = index
	age = 0.
	duration = seconds
	mask = 0
	origin = center
	axis = right
	side = sign_x
	banner_left = 0.
	_ripples = 0.
	_response_ms.fill(-1)
	if NetworkManager.is_duo():
		seat_order = [0, 2, -1] if first % 2 == 0 else [2, 0, -1]
	else:
		for i in 3:
			seat_order[i] = posmod(first+i*direction,3)
	_previous_point = crossing_point()
	_previous_player = game.rig.position
	props.present(card)
	SoundFX.play_mishap(card)
	if card%3 == RELAY:
		SoundFX.play_call(seat_order[0])
	_spin += Vector2(side,0.)*1.2


func target_mask() -> int:
	return 5 if NetworkManager.is_duo() else ALL


func seat_count() -> int:
	return 2 if NetworkManager.is_duo() else 3


func crossing_point() -> Vector3:
	# Parametric motion lets the clients animate without running a second collision simulation.
	var fraction := clampf(age/maxf(.01,duration),0.,1.)
	return origin + axis*((fraction-.62)*11.)


func count() -> int:
	return (mask&1)+((mask>>1)&1)+((mask>>2)&1)


func can_press(role: int) -> bool:
	if card < 0 or role < 0 or role > 2 or mask & (1<<role):
		return false
	if NetworkManager.is_duo() and role == 1:
		return false
	if card%3 == RELAY:
		return mask != target_mask() and role == seat_order[count()]
	return true


func press() -> void:
	var role := NetworkManager.local_role
	if not NetworkManager.can_view_role(role) or not can_press(role) or game.input_blocked:
		return
	if NetworkManager.is_host_or_solo():
		_accept(role,serial,mask)
	else:
		_request.rpc_id(1,game.match_seed,serial,role,mask)


@rpc("any_peer","call_remote","reliable")
func _request(id: int, number: int, role: int, seen: int) -> void:
	if game._in_round(id) and NetworkManager.remote_owns_role(role):
		_accept(role,number,seen)


func _accept(role: int, number: int, seen: int) -> void:
	if number != serial or not can_press(role) or _protected() or not game._in_round(game.match_seed):
		return
	if card%3 == RELAY and seen != mask:
		return
	_response_ms[role] = roundi(age*1000.)
	var next_age := 0. if card%3 == RELAY else age
	var marks := mask | (1<<role)
	_mark(game.match_seed,serial,marks,role,next_age)
	if not NetworkManager.is_solo:
		_mark.rpc(game.match_seed,serial,marks,role,next_age)
	if mask == target_mask():
		_settle("save")


@rpc("authority","call_remote","reliable")
func _mark(id: int, number: int, marks: int, role: int, seconds: float) -> void:
	if not game._in_round(id) or number != serial or card < 0:
		return
	mask = marks
	age = seconds
	_spin *= .32
	_push *= .6
	game.rig.react_comic("brace")
	SoundFX.play_call(role)
	if card%3 == RELAY and mask != target_mask():
		SoundFX.play_stamp(1)


func _settle(outcome: String) -> void:
	if card < 0:
		return
	var incident := card
	if _report:
		print("CREW ",JSON.stringify({"stage":maxi(1,game.run_stage),"card":card,"attempt":serial,
			"result":outcome,"window_ms":roundi(duration*1000.),"response_ms":_response_ms,
			"elapsed":snappedf(game.elapsed_sec,.01),"solo":NetworkManager.is_solo}))
	_next = _rng.randf_range(8.0,12.5)-game.difficulty*.8
	if outcome == "miss" and not game.training:
		# Use the physical brake, grip and stance. An incident never buys a
		# product, completes a station, changes the verdict or inflicts a timeout.
		var rig = game.rig
		var load := 1.-float(count())*.22
		if rig.height_stance == "low":
			load *= .5
		if rig.arms_tucked:
			load *= .74
		if game.mission.active and game.mission.shield > 0.:
			load *= .25
		var kick := axis
		match incident:
			0: # Pepper sneeze knocks the glasses loose.
				rig.eye_glitch = maxf(rig.eye_glitch,.58*load)
				kick = rig.global_basis.z
			2: # Adhesive grabs the carried parcel.
				kick = -rig.global_basis.x * side
			3: # Cold-shock stutter with a little residual slide.
				kick = (rig.velocity*Vector3(1,0,1)).normalized()+axis*.45
			5: # Hose snaps back on release.
				kick = -axis
			6: # Vacuum hiccup, lurch in the forward direction.
				kick = -rig.global_basis.z
			8:
				kick = (origin-rig.position).normalized() if rig.position.distance_to(origin)>.4 else axis
		var force: float = [2.1,3.5,2.8,3.4,4.6,3.3,3.1,3.8,4.1][incident]
		_push += kick*load*force
		_push = _push.limit_length(4.6)
		_spin += Vector2(side,-.58)*load*7.
		if game.held_item_node and not rig.arms_tucked:
			game.balance = minf(1.,game.balance+load*(.64 if incident==2 else .32))
			game._bump_recovery = .46
			game._sway = side*.86
	elif outcome == "save":
		_push = Vector3.ZERO
		_spin = -_tilt*3.
		if game.held_item_node:
			game.balance *= .32
	_finish(game.match_seed,serial,outcome)
	if not NetworkManager.is_solo:
		_finish.rpc(game.match_seed,serial,outcome)


@rpc("authority","call_remote","reliable")
func _finish(id: int, number: int, outcome: String) -> void:
	if not game._in_round(id) or number != serial or card < 0:
		return
	last_result = card
	banner = outcome
	banner_left = 1.25 if outcome != "clear" else 0.
	var tint := Color(COLORS[card])
	_fresh = false
	match outcome:
		"miss":
			if not game.training:
				game.cover.panel.pose(REACTIONS[card])
				tumbles += 1
				game.rig.react_comic(REACTIONS[card])
				game.rig.impact(.7,side)
				SoundFX.play_wobble()
				VfxManager.spawn_comic_burst(game,game.rig.position+Vector3.UP*1.44-game.rig.global_basis.z*1.1,tint,13)
		"save":
			if card%3 == CROSSING:
				props.deflect(self)
			game.cover.panel.pose("caught")
			if game.training:
				game.journey.coach.report(game.journey.coach.DRILL_SAVED)
			else:
				saves += 1
				_fresh = not NetworkManager.bot_test and not (GameProfile.mishap_stickers() & (1<<card))
				if not NetworkManager.bot_test:
					earned |= 1<<card
					GameProfile.collect_mishap(card)
			game.rig.react_comic("caught")
			SoundFX.play_stamp(5)
			VfxManager.ring_pop(game,game.rig.position+Vector3.UP*1.45-game.rig.global_basis.z*1.76,Color("67efb1"),1.)
		"dodge":
			dodges += 1
			SoundFX.play_focus()
	card = -1
	practice_drill = false
	props.hide()


func jolt(sideways: float) -> void:
	if not NetworkManager.is_host_or_solo() or not game.departed or _protected() or _stumble > 0.:
		return
	_stumble = .64
	_spin += Vector2(sideways,-.8)*5.8
	_next = minf(_next,1.6)


# Sudden stops outside a timed incident are a chance to catch each other.
# A straight look keeps the centre of mass over the boots. A turned head
# sends the top passenger over that shoulder unless a teammate braces.
func _brake(current: Vector3, dt: float) -> void:
	var rig = game.rig
	_breather = maxf(0.,_breather-dt)
	_brake_window = maxf(0.,_brake_window-dt)
	if game.cover.active or card >= 0 or _breather > 0. or _stumble > 0. or game.input_blocked or rig.choosing:
		_brake_window = 0.
		return
	if current.length_squared() > 5.5*5.5:
		_sprint = current.normalized()
		_brake_window = .16
		return
	if _brake_window <= 0. or current.dot(_sprint) > 2.6:
		return
	_brake_window = 0.
	var lean := -sin(rig.head_yaw_offset)
	if absf(lean) < .45 or rig.is_on_wall():
		return
	_breather = 2.1
	var caught: bool = rig.arms_tucked or rig.height_stance == "low" or (game.mission.active and game.mission.shield > 0.)
	if not caught:
		_spin += Vector2(lean,-.74)*5.5
		_push += (_sprint*.58 + rig.global_basis.x*lean)*2.25
		if game.held_item_node:
			game.balance = minf(1.,game.balance+absf(lean)*.36)
			game._bump_recovery = .4
			game._sway = lean
	if _report:
		print("CREW ",JSON.stringify({"stage":maxi(1,game.run_stage),"brake":"caught" if caught else "skid"}))
	_brake_reaction(game.match_seed,caught)
	if not NetworkManager.is_solo:
		_brake_reaction.rpc(game.match_seed,caught)


@rpc("authority","call_remote","reliable")
func _brake_reaction(id: int, caught: bool) -> void:
	if not game._in_round(id):
		return
	game.cover.panel.pose("caught" if caught else "slip")
	if caught:
		game.rig.react_comic("caught")
		SoundFX.play_focus()
	else:
		skids += 1
		game.rig.react_comic("slip")
		SoundFX.play_skid()


func _step_spring(dt: float) -> void:
	var rig = game.rig
	var current: Vector3 = rig.velocity * Vector3(1,0,1)
	# Driven damped oscillator in the coat's local axes. Bends with braking,
	# turning and wall contact. It never moves the collision capsule by teleport.
	var impulse: Vector3 = rig.global_basis.transposed()*(_prev_speed-current)
	_prev_speed = current
	if not game.training:
		_brake(current,dt)
	var scale := 1.25 if game.held_item_node and not rig.arms_tucked else .88
	_spin += Vector2(impulse.x,-impulse.z)*scale
	_spin -= (_tilt*39.+_spin*6.2)*dt
	_tilt = (_tilt+_spin*dt).limit_length(1.)
	_push = _push.move_toward(Vector3.ZERO,dt*7.5)
	_stumble = maxf(0.,_stumble-dt)
	if game.ground._recover > 0. and _stumble == 0.:
		jolt(signf(game.ground._lean))
	if card >= 0:
		var progress := age/duration
		match card%3:
			RELAY:
				match card:
					0:
						_spin.y += dt*(progress*18.-5.)
						_spin.x += sin(age*28.)*dt*progress*22.
					3:
						_spin.x += sin(age*33.)*dt*(.35+progress)*32.
						_spin.y += sin(age*18.)*dt*progress*19.
					6:
						_spin.y += dt*pow(maxf(0.,sin(age*9.)),4.)*progress*46.
			CROSSING:
				var p := crossing_point()
				# Swept relative motion catches fast sprints across the track.
				var a := _previous_point-_previous_player
				var b: Vector3 = p-rig.position
				var d := Geometry2D.get_closest_point_to_segment(Vector2.ZERO,Vector2(a.x,a.z),Vector2(b.x,b.z))
				_previous_player = rig.position
				_previous_point = p
				if d.length_squared() < .96 and age>.4:
					_settle("miss")
			TUG:
				var power := 1.-count()*.29
				var wave := sin(progress*TAU*2.)
				if card == 2:
					wave = -absf(wave)
				elif card == 8:
					wave = cos(progress*TAU*2.)*1.18
				# The face turns left on positive yaw. Lean away from the pull
				# to counter it, or look into it and the coat swings out further.
				var force := side*wave*power
				force *= 1.-sin(rig.head_yaw_offset)*signf(force)*.44
				if rig.arms_tucked:
					force *= .6
				if game.mission.active and game.mission.shield > 0.:
					force *= .25
				# Don't stack a second sideways acceleration on top of a jet hit.
				if card == 8 and game.mission._recovery > 0.:
					force *= .28
				if rig.height_stance == "low":
					force *= .32
				_spin.x += force*dt*29.
				_push += rig.global_basis.x*force*dt*12.
				_push = _push.limit_length(1.6)
	rig.comic_push = _push
	rig.comic_lean = _tilt


func tick(dt: float) -> void:
	if (game.training and not practice_drill and card < 0 and banner_left <= 0.) or game.run_stage == 4 or not game.departed:
		return
	var host := NetworkManager.is_host_or_solo()
	# Work pads cancel a deal. Start on the approach, not the last metre.
	# Short legs following a recent incident get a breather.
	if host and game.mission.active and game.mission.step != _station:
		_station = game.mission.step
		if _station in [1,2] and game.elapsed_sec-_last_deal >= 5.:
			_next = _rng.randf_range(1.24,2.15)
	if _protected():
		if host and card >= 0:
			_settle("clear")
		_clear_forces()
		_prev_speed = game.rig.velocity*Vector3(1,0,1)
		cue.hide()
		props.hide()
		props.cancel_flight()
		banner_left = 0.
		return
	banner_left = maxf(0.,banner_left-dt)
	if card >= 0:
		age += dt
	if host:
		_step_spring(dt)
		if card >= 0 and age >= duration:
			_settle("dodge" if card%3==CROSSING else "miss")
		# Count actual travel, not time spent reading an order or a signal.
		if not game.training and card < 0 and not game.cover.active and not game.input_blocked and not game.rig.choosing and game.rig.velocity.length()>.8:
			_next -= dt*clampf(game.rig.velocity.length()/2.8,.55,1.65)
			if _next <= 0.:
				begin_incident(_draw_card())
		if not NetworkManager.is_solo:
			_sync -= dt
			if _sync <= 0.:
				_sync = .10
				_sequence += 1
				_sample.rpc(game.match_seed,_sequence,serial,mask,age,_tilt)
	else:
		game.rig.comic_lean = game.rig.comic_lean.lerp(_remote_tilt,1.-exp(-dt*22.))
	if card >= 0:
		props.animate(self,dt)
	cue.visible = (card>=0 or banner_left>0.) and not game.input_blocked and not game.hud.inspection.visible
	if cue.visible:
		cue.queue_redraw()


@rpc("authority","call_remote","unreliable_ordered")
func _sample(id: int, sequence: int, number: int, marks: int, seconds: float, tilt: Vector2) -> void:
	if not game._in_round(id) or sequence <= _received:
		return
	_received = sequence
	_remote_tilt = tilt
	if number == serial and mask == marks and card >= 0:
		age = lerpf(age,seconds,.42)


func stop() -> void:
	props.cancel_flight()
	cue.hide()
	props.hide()
	card = -1
	practice_drill = false
	_clear_forces()
