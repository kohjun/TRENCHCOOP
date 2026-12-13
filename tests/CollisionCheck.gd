extends "res://tests/CoopFlow.gd"

# Validate the loaded physics world, including the real door layer. Do not
# substitute the authored sonar or obstacle tables for collision queries.
const CELL := .5
const CLEARANCE := .025
const Dock = preload("res://scripts/OrbitDock.gd")
var body: CollisionShape3D
var query := PhysicsShapeQueryParameters3D.new()
var space: PhysicsDirectSpaceState3D
var reached := {}
var total := 0
var passed := 0
var cells := 0
var contacts := 0
var attempts := 0
var branches := 0
var sweeps := 0
var stands := 0
var rails := 0
var stops := 0


func _verify(ok: bool, reason: String) -> void:
	total += 1
	if ok:
		passed += 1
	elif not finished:
		print("COLLISION FAIL ",reason)
		_check(false,reason)


func _run() -> void:
	if DisplayServer.get_name() != "headless" or not GameProfile.temporary:
		get_tree().quit(1)
		return
	body = rig.find_children("*","CollisionShape3D",true,false).front()
	var capsule := body.shape as CapsuleShape3D
	_verify(capsule != null and not body.disabled,"live collision")
	_verify(is_equal_approx(capsule.radius,.45) and is_equal_approx(capsule.height,2.12),"capsule dimensions")
	_verify(body.position.is_equal_approx(Vector3.UP*1.06),"feet origin")
	print("CAPSULE radius=",capsule.radius," height=",capsule.height," origin=",body.position," mask=",rig.collision_mask)
	query.shape = capsule
	query.collision_mask = rig.collision_mask
	query.exclude = [rig.get_rid()]
	NetworkManager.start_solo(2)
	await _wait(.25)
	for duo in [[-1,49],[1,51],[2,45],[3,47],[3,48]]:
		var stage: int = duo[0]
		var layout: int = duo[1]
		main._rpc_begin_match(1200+layout,maxi(0,stage-1),stage,0.,layout)
		await _wait(.24)
		_press(KEY_3)
		await get_tree().physics_frame
		space = rig.get_world_3d().direct_space_state
		var count := passed
		var hits := contacts
		var before := attempts
		var previous := sweeps
		_verify(main.mart.location == stage and rig.active and rig.is_on_floor(),"spawned on floor")
		_flood(stage)
		_access(main._spawn())
		if stage <= 1:
			await _store(stage)
		elif stage == 2:
			_depot()
		else:
			_port(layout)
		if finished:
			return
		await _sprint(stage)
		print("WORLD stage=",stage," layout=",layout," connected_cells=",reached.size(),
			" traversals=",attempts-before," blocked_edges=",contacts-hits," long_sweeps=",sweeps-previous," checks=",passed-count)
		if finished:
			return
	main._return_to_lobby()
	_verify(stands == 96 and stops == 5 and rails == 64,"coverage counts")
	print("COLLISION passed=",passed,"/",total," cells=",cells," traversals=",attempts,
		" blocked_edges=",contacts," long_sweeps=",sweeps," stands=",stands,
		" rail_segments=",rails," bridge_routes=",branches," sprint_stops=",stops)
	if not finished:
		finished = true
		print("PASS CollisionCheck")
		get_tree().quit()


func _at(p: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY,Vector3(p.x,CLEARANCE,p.z))


func _clear(p: Vector3) -> bool:
	query.transform = _at(p) * body.transform
	return space.intersect_shape(query,1).is_empty()


func _world(p: Vector2i) -> Vector3:
	return Vector3(p.x*CELL,0.,p.y*CELL)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))


func _open(a: Vector3, b: Vector3) -> bool:
	return not rig.test_move(_at(a),_at(b).origin-_at(a).origin)


# Sweep between neighbours, not just discrete occupancy. Reachable samples
# must all stand on a floor and remain inside a closed boundary. Every
# diagonal section of the port is included even where grid lines miss it.
func _flood(stage: int) -> void:
	reached.clear()
	var origin := _cell(main._spawn())
	var queue: Array[Vector2i] = [origin]
	reached[origin] = true
	var cursor := 0
	var ray := PhysicsRayQueryParameters3D.new()
	ray.exclude = query.exclude
	ray.collision_mask = query.collision_mask
	while cursor < queue.size():
		var tile := queue[cursor]
		cursor += 1
		var p := _world(tile)
		var bounds := Vector2(10.5,11.5) if stage <= 1 else (Vector2(13.,13.) if stage == 2 else Vector2(13.8,14.8))
		_verify(absf(p.x) < bounds.x and absf(p.z) < bounds.y,"perimeter breach %s" % p)
		if stage == 3:
			_verify(p.length()>4.3,"reached central void %s" % p)
		_verify(_clear(p),"overlap %s" % p)
		ray.from = p + Vector3.UP*.2
		ray.to = p - Vector3.UP*.1
		var hit := space.intersect_ray(ray)
		_verify(not hit.is_empty() and hit.normal.y > .99,"missing floor %s" % p)
		if finished:
			return
		cells += 1
		for direction in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var neighbour: Vector2i = tile + direction
			if reached.has(neighbour):
				continue
			attempts += 1
			# An exact tangent at the endpoint can have an unrestricted
			# sweep fraction of one. Require free space there as well.
			if _open(p,_world(neighbour)) and _clear(_world(neighbour)):
				queue.append(neighbour)
				reached[neighbour] = true
			else:
				contacts += 1


func _access(p: Vector3) -> void:
	var tile := _cell(p)
	_verify(_clear(p) and reached.has(tile) and _open(_world(tile),p),"inaccessible %s" % p)


func _outward(p: Vector3) -> void:
	# At 60 Hz 25 cm exceeds twice a full sprint step. Keep sweeps in
	# simulation scale rather than teleporting 45 metres in one tick.
	for index in 48:
		var direction := Vector3.FORWARD.rotated(Vector3.UP,TAU*index/48.)
		var blocked := false
		for step in 180:
			if not _open(p+direction*(step*.25),p+direction*((step+1)*.25)):
				blocked = true
				break
		_verify(blocked,"tunneled from %s along %s" % [p,direction])
		sweeps += 1


func _store(stage: int) -> void:
	var mart = main.mart
	_verify(mart.shop_items.size() == (24 if stage == -1 else 72),"inventory")
	for item in mart.shop_items:
		var spot: Vector3 = mart.stand_for(item)
		_access(spot)
		_verify(mart.plate_at(spot) == item.bay_id,"wrong bay")
		stands += 1
	for bay in (2 if stage == -1 else 6):
		var pad: Vector3 = mart.plate_center(bay)
		_outward(pad)
		_verify(not _open(pad,pad+(Vector3.FORWARD if bay < 2 else Vector3.RIGHT)*4.),"shelf bypass")
	_access(mart.checkout_pos)
	_verify(not _open(mart.checkout_pos,mart.checkout_pos+Vector3.RIGHT*3.),"counter bypass")
	_access(mart.exit_pos)
	_outward(mart.exit_pos)
	for opened in [false,true,false]:
		mart.set_exit_doors_open(opened)
		await _wait(.05)
		_verify(_open(mart.exit_pos,mart.exit_pos+Vector3.BACK*2.) == opened,"door layer state")


func _depot() -> void:
	var previous: Vector3 = main._spawn()
	for pad in main.mart.hall.PADS:
		_access(pad)
		_outward(pad)
		_verify(_open(previous,pad),"depot passage")
		previous = pad
	for z in [-3.,0.,4.,8.,10.]:
		_verify(not _open(Vector3(-8,0,z),Vector3(7,0,z)),"crossed storage wall")


func _port(layout: int) -> void:
	_verify(signf(main.mission.target().x) == (1. if layout%2 else -1.),"antenna order")
	for pad in Dock.PADS:
		_access(pad)
		_outward(pad)
		_verify(not _open(pad,Vector3.ZERO),"platform to void")
	for section in Dock._rails():
		for t in [0.,.25,.5,.75,1.]:
			var p: Vector2 = section[0].lerp(section[1],t)
			_verify(not _clear(Vector3(p.x,0,p.y)),"rail seam %s" % p)
		rails += 1
	for antenna in [Dock.PADS[0],Dock.PADS[1]]:
		for from in [main._spawn(),Dock.PADS[2]]:
			_verify(_open(from,antenna) and _open(antenna,from),"bridge seam")
			branches += 1
	_verify(not _open(main._spawn(),Dock.PADS[2]),"shortcut to departure")
	_verify(not _open(Dock.PADS[0],Dock.PADS[1]),"shortcut to opposite antenna")


func _sprint(stage: int) -> void:
	var start := Vector3(0,.03,9.)
	var direction := Vector3.BACK
	var limit := 2.1
	if stage == 2:
		start = Vector3(-8,.03,7.)
		direction = Vector3.RIGHT
		limit = 2.56
	elif stage == 3:
		start = Vector3(0,.03,10.)
		direction = Vector3.FORWARD
		limit = 3.4
	rig.position = start
	rig.velocity = Vector3.ZERO
	rig.rotation.y = atan2(-direction.x,-direction.z)
	await _wait(.1)
	_key(KEY_SHIFT,true)
	_key(KEY_W,true)
	var speed := 0.
	var furthest := 0.
	var wall := false
	for i in 65:
		await get_tree().physics_frame
		var travel: Vector3 = rig.position - start
		furthest = maxf(furthest,travel.dot(direction))
		speed = maxf(speed,rig.velocity.dot(direction))
		wall = wall or rig.is_on_wall()
		_verify(travel.dot(direction) <= limit and absf(rig.position.y) < .05,"sprint penetrated boundary")
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	print("SPRINT stage=",stage," max_speed=",speed," max_distance=",furthest," cap=",limit," wall=",wall)
	_verify(wall and speed > rig.MOVE_SPEED and furthest > 1.8,"real sprint and stop")
	stops += 1
	await _wait(.2)
