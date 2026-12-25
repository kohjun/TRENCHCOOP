extends Node

## Godot --headless --fixed-fps 60 tests/DeflectionFlow.tscn
@onready var game = $Main
@onready var incidents = game.mishaps
@onready var props = incidents.props
var checks := 0
var failed := false


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error("FAIL DeflectionFlow "+reason)


func _start(card: int, side: float) -> void:
	incidents._start(game.match_seed,incidents.serial+1,card,4.,0,1,Vector3(0,0,5),Vector3.RIGHT*side,side)
	incidents.age = 2.35
	props.animate(incidents,0.)


func _finish(outcome: String) -> void:
	incidents._finish(game.match_seed,incidents.serial,outcome)
	_check(not props.visible and incidents.card==-1,"lane disappears")


func _flight(card: int, side: float) -> void:
	_start(card,side)
	var model: MeshInstance3D = props._shape
	var pose := model.global_transform
	_finish("save")
	var flight: MeshInstance3D = props._flight
	_check(is_instance_valid(flight),"flight spawned")
	if not is_instance_valid(flight):
		return
	_check(flight.is_visible_in_tree() and flight.layers==16,"head only")
	_check(flight.mesh==model.mesh and flight.material_override==model.material_override,"original assets")
	_check(flight.global_transform.is_equal_approx(pose),"same intercept")
	await get_tree().create_timer(.2).timeout
	var delta := flight.global_position-pose.origin
	_check(delta.y>1. and delta.x*side < -1.,"travels back and up")
	_check(not flight.global_basis.is_equal_approx(pose.basis),"tumble")
	await get_tree().create_timer(.8).timeout
	_check(not is_instance_valid(flight) and props._flight==null and props._arc==null,"natural expiry")


func _ready() -> void:
	if not GameProfile.temporary or DisplayServer.get_name()!="headless":
		get_tree().quit(1)
		return
	NetworkManager.start_solo(0)
	game.set_process(false)
	game.set_physics_process(false)
	for stage in [1,2,3]:
		game._rpc_begin_match(612+stage,0,stage,0.,45+stage)
		game._depart(game.match_seed)
		var card: int = 1+3*(stage-1)
		for side in [-1.,1.]:
			await _flight(card,side)
		for outcome in ["clear","miss","dodge"]:
			_start(card,1.)
			_finish(outcome)
			_check(props._flight==null,outcome+" has no deflection")
		for role in [1,2]:
			NetworkManager.local_role = role
			_start(card,1.)
			_finish("save")
			_check(props._flight==null,"closed coat")
		NetworkManager.local_role = 0
		game.rig.set_reduce_motion(true)
		_start(card,1.)
		_finish("save")
		_check(props._flight==null,"reduced motion")
		game.rig.set_reduce_motion(false)
		for reason in ["inspection","review","reset","stop"]:
			_start(card,1.)
			_finish("save")
			var flight: MeshInstance3D = props._flight
			_check(is_instance_valid(flight),"precondition "+reason)
			match reason:
				"inspection": game.hud.inspection.show()
				"review": game.reviewing = true
				"reset": incidents.reset()
				"stop": incidents.stop()
			await get_tree().create_timer(.1).timeout
			_check(not is_instance_valid(flight) and props._arc==null,"cancel "+reason)
			game.hud.inspection.hide()
			game.reviewing = false
	if not failed:
		print("PASS DeflectionFlow checks=",checks)
	get_tree().quit(1 if failed else 0)
