extends "res://tests/CoopFlow.gd"

## Run via tests/mishaps.ps1. Real ENet seats, ordinary stack actions and B input.
## Only the incident deal and the end of the first attempt are staged.
@onready var incident = main.mishaps
var _old_round := 0


func _host() -> void:
	await _step("ready")
	incident._report = true
	NetworkManager.start_multiplayer_match()
	await _assemble(["host","guest2","guest3"],2)
	await _step("start")
	_check(not incident._protected(),"starting lane outside safety zones")
	_depart()
	incident.begin_incident(0)
	_check(incident.card==0 and incident.serial==1,"host deal")
	var order: Array = incident.seat_order.duplicate()
	_check(order.has(0) and order.has(1) and order.has(2),"three roles in relay")
	await _probe("invalid",order[0])
	await _verify(0,0,0,0,0)
	var bits := 0
	for next in order:
		await _probe("double",next)
		bits |= 1 << next
		var complete := int(bits==7)
		await _verify(-1 if complete else 0,bits,complete,0,complete)
	# Two people brace. The unoccupied role cannot be filled by a duplicate.
	var start: Vector3 = rig.position
	incident.begin_incident(2)
	_check(incident.serial==2 and incident.card==2,"tug begins")
	await _probe("invalid",-1)
	await _verify(2,0,1,0,1)
	await _probe("pair",0)
	await _verify(2,3,1,0,1)
	await _until(func(): return incident.tumbles==1,"tape timeout",7)
	await _wait(.4)
	_check(rig.position.distance_to(start)>.08,"physical slide after incomplete rescue")
	await _verify(-1,3,1,1,1)
	print("SLIDE distance=",rig.position.distance_to(start)," position=",rig.position)
	# This time the same three actors all respond on a shared frame.
	incident.begin_incident(2)
	_check(incident.serial==3 and incident.card==2,"second tug begins")
	await _probe("all",-1)
	await _verify(-1,7,2,1,5)
	await _probe("late",-1)
	await _verify(-1,7,2,1,5)
	await _brakes()
	_old_round = main.match_seed
	main._finish_match(false)
	await _step("lost")
	main._restart_match()
	await _assemble(["guest3","host","guest2"],1)
	await _step("reset")
	_check(main.match_seed!=_old_round and NetworkManager.local_role==1,"new round and host role")
	await _verify(-1,0,0,0,0,5)
	_depart()
	incident.begin_incident(2)
	await _probe("old",-1)
	await _verify(2,0,0,0,0,5)
	await _probe("all",-1)
	await _verify(-1,7,1,0,4,5)
	print("PASS MishapPeers relay, invalid owner, duplicate, stale, missed tug, rescue, restack")
	await _step("leave")
	await _until(func(): return not main.playing,"disconnect")


func _brakes() -> void:
	# Host drives, one guest turns the face while the other guest can
	# brace the shoulders. Move back down the same lane on the second run.
	_check(NetworkManager.local_role==2,"leg driver")
	await _probe("look",-1)
	await _until(func(): return rig.head_yaw_offset>.98,"head leaned",3)
	await _probe("hold",-1)
	for catch in [false,true]:
		if catch:
			await _probe("tuck",-1)
			await _until(func(): return rig.arms_tucked,"remote brace",3)
		var move := KEY_S if catch else KEY_W
		_key(move,true)
		_key(KEY_SHIFT,true)
		await _until(func(): return rig.velocity.length()>5.6,"driver sprint",3)
		var x: float = rig.position.x
		_key(move,false)
		_key(KEY_SHIFT,false)
		await _wait(.45)
		var drift := absf(rig.position.x-x)
		print("BRAKE tucked=",catch," drift=",drift," skids=",incident.skids)
		_check(drift<.02 if catch else drift>.13,"head and arms change trajectory")
		await _probe("check_skid",-1)
		if not catch:
			await _wait(1.85)
	await _probe("release",-1)


func _depart() -> void:
	main._depart(main.match_seed)
	main._depart.rpc(main.match_seed)


func _probe(action: String, selected: int) -> void:
	acknowledgements.clear()
	_act.rpc(action,selected,main.match_seed,_old_round,incident.serial,incident.seat_order)
	await _until(func(): return acknowledgements.size()==3,action,4)


@rpc("authority","call_local","reliable")
func _act(action: String, selected: int, seed_now: int, old: int, serial: int, order: Array) -> void:
	_check(main.departed and main.match_seed==seed_now and incident.serial==serial,"event identity")
	_check(incident.seat_order==order and not main.input_blocked,"same seat sequence")
	var role := NetworkManager.local_role
	var guest := not multiplayer.is_server()
	match action:
		"look","hold":
			if role==0:
				_key(KEY_J,action=="look")
		"tuck","release":
			if role==1:
				_key(KEY_SHIFT,action=="tuck")
		"check_skid":
			_check(incident.skids==1,"one shared skid")
		"invalid":
			if selected >= 0 and role != selected:
				_press(KEY_B)
			if guest:
				# Foreign role, old serial, and stale seen mask cannot advance a relay.
				var other := selected if selected >= 0 and role!=selected else (role+1)%3
				incident._request.rpc_id(1,seed_now,serial,other,incident.mask)
				incident._request.rpc_id(1,seed_now,serial-1,role,incident.mask)
				if selected >= 0:
					incident._request.rpc_id(1,seed_now,serial,role,7)
		"double":
			if role==selected:
				_press(KEY_B)
				_press(KEY_B)
				if guest:
					incident._request.rpc_id(1,seed_now,serial,role,incident.mask)
		"pair":
			if role!=2:
				_press(KEY_B)
				_press(KEY_B)
		"all":
			_press(KEY_B)
		"late":
			if guest:
				incident._request.rpc_id(1,seed_now,serial,role,0)
		"old":
			if guest:
				incident._request.rpc_id(1,old,serial,role,0)
			# Even if this old host update is delivered, it cannot award a sticker.
			incident._finish(old,serial,"save")
	_ack.rpc_id(1,[])


func _verify(card: int, mask: int, saves: int, slips: int, earned: int, album := -1) -> void:
	acknowledgements.clear()
	_observe.rpc(card,mask,saves,slips,earned,album if album>=0 else earned,rig.position)
	await _until(func(): return acknowledgements.size()==3,"three matching states",4)


@rpc("authority","call_local","reliable")
func _observe(card: int, mask: int, saves: int, slips: int, earned: int, album: int, at: Vector3) -> void:
	_check(incident.card==card and incident.mask==mask,"card and ownership mask")
	_check(incident.saves==saves and incident.tumbles==slips and incident.earned==earned,"incident totals")
	_check(GameProfile.mishap_stickers()==album,"per-device sticker album")
	_check(not main.paid and not main.reviewing and not main.match_ended,"separate from mission")
	if slips==1 and card<0:
		await _wait(.1)
		_check(rig.position.distance_to(at)<.28,"same recovery pose")
	print("MISHAP role=",NetworkManager.local_role," serial=",incident.serial," card=",card,
		" mask=",mask," saves=",saves," tumbles=",slips," earned=",earned," album=",album)
	_ack.rpc_id(1,[])
