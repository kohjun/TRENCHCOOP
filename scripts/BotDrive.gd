extends RefCounted

## The bot submits movement axes to the same motor as the player. Plans use
## the sonar footprints, with room for the capsule and some shoulder sway.
const CELL := .2
const CLEARANCE := .67
var game
var drive := Vector2.ZERO
var stance := 0
var _grid: AStarGrid2D
var _walls: Array[AABB] = []
var _corner := Vector3.ZERO
var _destination := Vector3.INF


func reset() -> void:
	brake()
	_destination = Vector3.INF


func brake() -> void:
	drive = Vector2.ZERO
	stance = 0


func _build_grid() -> void:
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(-49,-54,99,110)
	_grid.cell_size = Vector2.ONE*CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for box in game.mart.SONAR_OBSTACLES:
		var size := Vector3(box.z+CLEARANCE,1.,box.w+CLEARANCE)
		var wall := AABB(Vector3(box.x,0.,box.y)-size,size*2.)
		_walls.append(wall)
		var first := Vector2i((Vector2(wall.position.x,wall.position.z)/CELL).ceil())
		var last := Vector2i((Vector2(wall.end.x,wall.end.z)/CELL).floor())
		_grid.fill_solid_region(Rect2i(first,last-first+Vector2i.ONE))


func _cell(point: Vector3) -> Vector2i:
	var cell := Vector2i((Vector2(point.x,point.z)/CELL).round())
	# Knockback can leave the capsule inside the extra planning margin.
	for radius in 4:
		for x in range(cell.x-radius,cell.x+radius+1):
			for z in range(cell.y-radius,cell.y+radius+1):
				if _grid.is_in_bounds(x,z) and not _grid.is_point_solid(Vector2i(x,z)):
					return Vector2i(x,z)
	return cell


func _clear(a: Vector3,b: Vector3) -> bool:
	for wall in _walls:
		if wall.intersects_segment(a,b) != null:
			return false
	return true


func _waypoint(origin: Vector3, goal: Vector3) -> Vector3:
	if _grid == null:
		_build_grid()
	origin.y = 0.
	goal.y = 0.
	if _clear(origin,goal):
		_destination = Vector3.INF
		return goal
	if _destination == goal and origin.distance_to(_corner) > .14 and _clear(origin,_corner):
		return _corner
	_destination = goal
	var path := _grid.get_point_path(_cell(origin),_cell(goal))
	# String-pull to the last unobstructed point to avoid stair-stepping.
	for i in range(path.size()-1,-1,-1):
		_corner = Vector3(path[i].x,0.,path[i].y)
		if _clear(origin,_corner):
			break
	return _corner if not path.is_empty() else goal


func _yaw(point: Vector3) -> float:
	var reach: Vector3 = point-game.rig.global_position
	return wrapf(atan2(-reach.x,-reach.z)-game.rig.rotation.y,-PI,PI)


func face(point: Vector3) -> bool:
	var turn := _yaw(point)
	if NetworkManager.local_role != NetworkManager.Role.LEGS:
		drive.x = clampf(-turn*4.,-1.,1.)
	return absf(turn) < .04


func go_to(point: Vector3, radius: float, height := 0) -> bool:
	var origin: Vector3 = game.rig.global_position
	origin.y = 0.
	point.y = 0.
	var arrived := origin.distance_to(point) <= radius
	if NetworkManager.local_role == NetworkManager.Role.LEGS:
		return arrived
	drive = Vector2.ZERO
	# Walk upright between aisles. Only reach up or crouch on the final
	# approach. Field hazards, in contrast, require a low stance in motion.
	stance = height if game.mission.active or origin.distance_to(point) < 1.3 else 0
	if arrived:
		return true
	var next := point if game.mission.active else _waypoint(origin,point)
	face(next)
	var turn := absf(_yaw(next))
	if turn > .46:
		return false
	if not game.mission.active:
		# Pause on a fresh slick tile until our boots regain traction.
		if game.ground._entered and not game.ground._countered:
			return false
		# Let the moving trolley pass instead of charging into its side.
		var cart: Vector3 = game.ground._cart_position()-origin
		if absf(cart.x) < 1.16 and absf(cart.z) < 1.24 and cart.dot(next-origin) > 0.:
			return false
	var speed: float = game.rig.MOVE_SPEED*(.58 if stance != 0 else 1.)
	drive.y = minf(1.,origin.distance_to(next)*3.7/speed) * (1.-smoothstep(.09,.46,turn))
	return false


func aim_at(point: Vector3) -> bool:
	var rig = game.rig
	var yaw := _yaw(point)
	if NetworkManager.local_role != NetworkManager.Role.HEAD:
		var delta: float = rig.get_physics_process_delta_time()
		var offset: Vector3 = point-rig.cam_head.global_position
		var pitch: float = atan2(offset.y,Vector2(offset.x,offset.z).length())
		rig.head_yaw_offset = move_toward(rig.head_yaw_offset,clampf(yaw,-1.35,1.35),delta*2.1)
		rig.head_pitch = move_toward(rig.head_pitch,clampf(pitch,-.78,.52),delta*1.8)
	return absf(wrapf(yaw-rig.head_yaw_offset,-PI,PI)) < .15
