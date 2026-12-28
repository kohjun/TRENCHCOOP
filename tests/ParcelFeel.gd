extends "res://tests/GloveFlow.gd"

const Cloud = preload("res://scripts/MysteryCloud.gd")
const Materials = preload("res://scripts/ParcelMaterial.gd")
var heard := []
var actions := []


func tick(sense, frames: int) -> void:
	for i in frames:
		sense.update(1./60.,false)


func state(sense) -> Array:
	return [sense.squash,sense.slide,sense.sweep,sense.friction,sense.trail,
		sense.flutter,sense.sway,sense.squeeze,sense.turn,sense.lift,sense.pulse,
		sense.contact_heat,sense.strain]


func _advance(sense: Sense, seconds: float, hz: int, quiet: bool) -> void:
	# End at the same elapsed time, even when the interval spans a partial frame.
	for i in ceili(seconds*hz):
		sense.update(minf(1./hz,seconds-float(i)/hz),quiet)


func _cue_size(sense: Sense) -> float:
	return maxf(absf(sense.contact_heat),maxf(absf(sense.lift),absf(sense.strain)))


func temperature_and_weight(hz: int, quiet: bool) -> void:
	var sense := Sense.new()
	var hidden_peak := 0.
	var min_heat := INF
	var max_residue := 0.
	var min_light := INF
	var max_heavy := -INF
	var min_strain := INF
	var light_strain := 0.
	var after_reset := 0.
	# Cross both temperatures with both loads so neither cue can stand in for the other.
	for sku in 72:
		for pair in 4:
			var cold := pair%2 == 0
			var heavy := pair >= 2
			sense.equip({"sku":sku,"echo_id":sku%6,"texture_key":"stiff",
				"temp_key":"cold" if cold else "warm","weight_key":"heavy" if heavy else "light"})
			# Sample every frame of a stationary grip and a short tap, including release.
			for button in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
				sense.button(button,true)
				var frames := roundi(.9*hz) if button == MOUSE_BUTTON_LEFT else ceili(Sense.HOLD_TIME*hz)-1
				for frame in frames:
					sense.update(1./hz,quiet)
					hidden_peak = maxf(hidden_peak,_cue_size(sense))
				sense.button(button,false)
				hidden_peak = maxf(hidden_peak,_cue_size(sense))

			sense.button(MOUSE_BUTTON_RIGHT,true)
			_advance(sense,.68,hz,quiet)
			min_heat = minf(min_heat,-sense.contact_heat if cold else sense.contact_heat)
			sense.button(MOUSE_BUTTON_RIGHT,false)
			_advance(sense,.7,hz,quiet)
			max_residue = maxf(max_residue,absf(sense.contact_heat))

			sense.button(MOUSE_BUTTON_LEFT,true)
			sense.move(Vector2(0,-80))
			_advance(sense,.65,hz,quiet)
			if heavy:
				max_heavy = maxf(max_heavy,sense.lift)
				min_strain = minf(min_strain,sense.strain)
			else:
				min_light = minf(min_light,sense.lift)
				light_strain = maxf(light_strain,absf(sense.strain))
			sense.button(MOUSE_BUTTON_LEFT,false)
			_advance(sense,1.25,hz,quiet)
			max_residue = maxf(max_residue,_cue_size(sense))

			# Interrupt an active lift and squeeze.
			sense.button(MOUSE_BUTTON_LEFT,true)
			sense.move(Vector2(0,-80))
			_advance(sense,.3,hz,quiet)
			sense.button(MOUSE_BUTTON_RIGHT,true)
			_advance(sense,.68,hz,quiet)
			sense.reset()
			after_reset = maxf(after_reset,_cue_size(sense))
	var mode := "%dHz reduced=%s" % [hz,quiet]
	print("PARCEL CUES ",mode," packs=72x4 idle=",hidden_peak," heat_min=",min_heat,
		" light_min=",min_light," heavy_max=",max_heavy," strain_min=",min_strain,
		" light_strain=",light_strain," residue=",max_residue," reset=",after_reset)
	check(hidden_peak==0.,mode+" grip and tap reveal no heat or load")
	check(min_heat>.7,mode+" sustained pressure conveys signed temperature")
	check(min_light>.14 and max_heavy<.07,mode+" same stroke separates loads")
	check(min_strain>.7 and light_strain==0.,mode+" only heavy loads strain the wrists")
	check(max_residue<.01 and after_reset==0.,mode+" release settles and reset clears cues")


func flick_and_release() -> void:
	var sense := Sense.new()
	for weight in ["heavy","light"]:
		sense.equip({"sku":12,"echo_id":1,"temp_key":"cold","weight_key":weight})
		sense.button(MOUSE_BUTTON_LEFT,true)
		sense.move(Vector2(0,-80))
		sense.button(MOUSE_BUTTON_LEFT,false)
		tick(sense,25)
		check(sense.strain>.75 if weight=="heavy" else sense.lift>.16,"single-frame flick retains weight")
		check(sense.contact_heat==0. and sense.pulse==0.,"no thermal or motor tail on flick")
		tick(sense,85)
		check(_cue_size(sense)<.01,"flick decays on its own")


func profiles() -> void:
	var sense := Sense.new()
	var baseline := state(sense)
	var shape := Cloud.make_held()
	add_child(shape)
	var mat: ShaderMaterial = shape.get_meta(Cloud.RESPONSE)
	var fingerprints := {}
	var softest := 0.
	var firmest := 1.
	sense.gesture.connect(func(action,_strength,_pitch): actions.append(action))
	for sku in 72:
		var spec := {"sku":sku,"echo_id":sku%2,"weight_key":"heavy","texture_key":"stiff","temp_key":"cold"}
		var m := Materials.for_sku(sku)
		sense.equip(spec)
		actions.clear()
		sense.button(MOUSE_BUTTON_LEFT,true)
		tick(sense,90)
		Cloud.respond(shape,sense)
		check(state(sense)==baseline and actions.is_empty(),"neutral until deliberate action")
		check(mat.get_shader_parameter("pressure")==Vector4.ZERO and mat.get_shader_parameter("contact")==Vector4.ZERO,"neutral material")
		sense.move(Vector2(75,0))
		tick(sense,4)
		check(sense.friction>0. and sense.trail>0. and not actions.has("shake"),"single stroke is a rub")
		sense.move(Vector2(-73,0))
		tick(sense,5)
		check(actions.count("shake")==1 and sense.sway.length()>.1,"quick reversal moves contents")
		var shift: float = sense.sway.x
		sense.button(MOUSE_BUTTON_LEFT,false)
		tick(sense,45)
		sense.button(MOUSE_BUTTON_RIGHT,true)
		tick(sense,8)
		sense.button(MOUSE_BUTTON_RIGHT,false)
		check(actions.has("tap") and not actions.has("press") and sense.squeeze<.45,"tap has no pressure cue")
		sense.button(MOUSE_BUTTON_RIGHT,true)
		tick(sense,44)
		var compression: float = sense.squash
		check(actions.has("press") and absf(compression-.78*(1.-.95*m.hardness))<.022,"resistance follows package")
		softest = maxf(softest,compression)
		firmest = minf(firmest,compression)
		sense.move(Vector2(0,-90))
		tick(sense,36)
		check(sense.squash>compression,"additional pressure")
		sense.button(MOUSE_BUTTON_RIGHT,false)
		tick(sense,6)
		fingerprints[Vector3(compression,sense.squash,shift)] = true
		check(actions.has("release"),"elastic recovery")
		tick(sense,130)
		check(absf(sense.squash)<.001 and sense.sway.length()<.003,"settles")
		sense.button(MOUSE_BUTTON_WHEEL_UP,true)
		check(actions.has("turn"),"wheel")
		sense.reset()
	shape.queue_free()
	print("PARCEL FEEL neutral=72 responses=",fingerprints.size()," indent range=",firmest,"..",softest)
	check(fingerprints.size()==72 and softest>firmest*6.,"72 distinct responses under identical deliveries")


func _ready() -> void:
	GameProfile.temporary = true
	profiles()
	flick_and_release()
	for hz in [30,60,120]:
		for quiet in [false,true]:
			temperature_and_weight(hz,quiet)
	await dt(3)
	NetworkManager.start_solo(1)
	await dt(4)
	game._rpc_begin_match(84736,0,1,0.,84736)
	game._depart(game.match_seed)
	game.dev_freeze_suspicion = true
	game.parcel.foley.triggered.connect(func(action,started):
		if started:
			heard.append(action))
	var item = game.mart.shop_items[50]
	rig.position = game.mart.stand_for(item)
	rig.rotation.y = -PI*.5
	rig.dev_force_stance = -1
	await dt(26)
	click(MOUSE_BUTTON_LEFT,true)
	await dt(58)
	check(game.held_item_node==item and rig._lining.visible,"hold inside lining")
	check(rig._glove_paint.get_shader_parameter("contact_heat")==0.,"unmarked cotton on pickup")
	click(MOUSE_BUTTON_RIGHT,true)
	await dt(43)
	var heat: float = rig._glove_paint.get_shader_parameter("contact_heat")
	check(heat<-.8 if item.temp_key=="cold" else heat>.8,"temperature follows the actual pack")
	click(MOUSE_BUTTON_RIGHT,false)
	await dt(27)
	check(rig._glove_paint.get_shader_parameter("contact_heat")==0.,"no stale glove tint")
	drag(72,0)
	await dt(3)
	drag(-78,0)
	await dt(3)
	click(MOUSE_BUTTON_LEFT,false)
	check(heard.is_empty() and rig._touch.flutter>0.,"silent Arms, moving load")
	key(KEY_1,true)
	key(KEY_1,false)
	await dt(2)
	check(heard.is_empty(),"silent Head")
	key(KEY_3,true)
	key(KEY_3,false)
	await dt(2)
	check(heard==["shake"],"solo carries one sample to Legs")
	game.parcel.foley.stop_all()
	key(KEY_X,true)
	key(KEY_X,false)
	await dt(1)
	check(heard==["shake","reference"],"X reference for Legs")
	key(KEY_2,true)
	key(KEY_2,false)
	key(KEY_G,true)
	key(KEY_G,false)
	await dt(3)
	check(not rig._lining.visible and game.held_item_node==null,"liner clears")
	check(not game.parcel.foley._players[0].playing,"no audio tail")
	game._return_to_lobby()
	check(not SoundFX.private_world,"no leak into lobby")
	# The dummy mixer runs on wall time even when fixed physics ticks finish
	# immediately. Give both stopped WAV playbacks time to leave the mix.
	var until := Time.get_ticks_msec()+120
	while Time.get_ticks_msec()<until:
		await get_tree().process_frame
		OS.delay_msec(4)
	if failures==0:
		print("PASS ParcelFeel checks=",checks)
	get_tree().quit(1 if failures else 0)
