extends "res://tests/CoopFlow.gd"

## Godot --headless --fixed-fps 60 --path . tests/BootPressureFlow.tscn
func _run() -> void:
	if not GameProfile.temporary or DisplayServer.get_name() != "headless":
		get_tree().quit(1)
		return
	NetworkManager.start_solo(2)
	main._rpc_begin_match(84736,0,1,0.,84736)
	main.dev_freeze_suspicion = true
	main._depart(main.match_seed)
	rig._glitch_trigger_cd = 90.
	await _wait(.12)
	var sole = main.hud._dial._boots
	_check(sole.visible and rig.cam_legs.cull_mask == rig.BOOT_LAYER,"blind legs")
	_check(sole._toe(0).x < sole._toe(1).x,"two distinct boot anchors")
	_key(KEY_W,true)
	await _wait(.44)
	_key(KEY_W,false)
	_check(sole._movement.y < -.5 and sole._landed.min() < .4,"walking and contact")
	await _wait(.72)
	_check(sole._movement.length() < .1,"at rest")
	rig.position = main.mart.stand_for(main.mart.shop_items[50])
	rig.rotation.y = -PI*.5
	rig.velocity = Vector3.ZERO
	await _wait(.25)
	_check(sole._plate and not sole._planted,"on plate before stomp")
	var belt_age: float = sole._age
	_press(KEY_F)
	await _wait(.22)
	_check(sole._planted and rig._stomp_time < .5 and main.team._sample_lock > 0.,"footfall marks footing")
	var shelf: Dictionary = main.team.state(null,2)
	_check(shelf.sampled and not shelf.has("pattern") and not shelf.has("listening"),"no floor code")
	await _wait(1.16)
	_check(sole._planted and main.team._sample_lock == 0. and sole._age == belt_age,"steady contact without timed beats")
	_press(KEY_1)
	await _wait(.1)
	_check(not sole.visible and not sole._planted,"no head readout")
	_press(KEY_2)
	await _wait(.1)
	_check(not sole.visible,"no arm readout")
	_press(KEY_3)
	await _wait(.1)
	_check(sole.visible and sole._planted,"leg contact restored")
	rig.bump_vibration.emit(rig.global_position+rig.global_basis.x*.5)
	_check(sole._hit==0. and sole._side.x>.99,"right impact")
	rig.set_reduce_motion(true)
	await _wait(.1)
	_check(sole._quiet and sole._planted,"reduced motion retains contact")
	# Only the belt state drives the checkout cue, with no code payload.
	var belt := {"role":2,"shelf":{"bay":-1,"sampled":false},"item_on_belt":true,
		"paid":false,"solved":false,"tuned":false}
	sole.read_sole(belt)
	_check(not sole._belt_steady,"belt moving")
	belt.tuned = true
	sole.read_sole(belt)
	_check(sole._belt_steady and sole._age==0.,"boots plant together")
	sole._age = .7
	sole.read_sole(belt)
	_check(sole._age==.7,"repeated snapshots do not restart the cue")
	belt.solved = true
	sole.read_sole(belt)
	_check(not sole._belt_steady,"hide belt after handoff")
	main._return_to_lobby()
	await _wait(.1)
	_check(not sole.visible,"hidden after play")
	if not finished:
		print("PASS blind legs, boot projection, stride, spatial stomp, no floor code, role privacy, collision, checkout, reduced motion, lobby")
		get_tree().quit()
