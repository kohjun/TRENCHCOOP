extends Node

## Isolated HUD regression. No verdict data is sent to the panel during the
## timed scan or the extended wait for a delayed host.
const Review = preload("res://scripts/RobotReview.gd")
var checks := 0
var failed := false


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error("FAIL ReviewBeat "+reason)


func _ready() -> void:
	if not GameProfile.temporary or DisplayServer.get_name()!="headless":
		get_tree().quit(1)
		return
	var screen := Control.new()
	screen.theme = GameProfile.ui_theme
	screen.size = Vector2(1366,768)
	add_child(screen)
	var panel := Review.new()
	screen.add_child(panel)
	panel.set_process(false)
	for language in ["ko","en"]:
		GameProfile.set_language(language,false)
		for reduced in [false,true]:
			GameProfile.set_option("reduce_motion",reduced)
			for verdict in [-1,0,1,2]:
				var practice: bool = verdict==2
				SoundFX.clear_event_stats()
				panel.begin()
				await get_tree().process_frame
				var pending := panel.face.texture
				_check(panel.visible and panel.title.visible and panel.meter.visible,"checking visible")
				_check(panel.detail.text.is_empty() and not panel.detail.visible,"no prior detail")
				_check(panel.accessibility_name==tr("주문 대조 중"),"translated pending")
				_check(panel.scale==Vector2.ONE and panel.rotation==0.,"reset transform")
				for i in 169:
					panel.progress(i/168.)
					panel._process(1./60.)
					if i==32 and not reduced:
						_check(absf(panel.face.rotation)>.01,"scan pose")
					if reduced or i>=142:
						_check(panel.face.rotation==0.,"static end beat")
				_check(panel.waiting and panel.step==11,"last tooth unlit")
				_check(SoundFX.event_stats().review_tick.requested==5,"five neutral ticks")
				_check(panel.size.y<=100. and panel.position.y==23.,"clear sightline")
				panel._process(14.)
				panel.progress(1.)
				_check(panel.waiting and panel.visible and panel.face.texture==pending,"hold for late message")
				_check(SoundFX.event_stats().review_tick.requested==5,"no repeated ticks")
				panel.announce(verdict,practice)
				await get_tree().process_frame
				panel._process(.03)
				_check(not panel.waiting and not panel.meter.visible and panel.face.texture!=pending,"verdict")
				_check(panel.title.text==("주문 일치" if verdict==-1 else "주문 불일치"),"result text")
				_check(panel.detail.visible==(verdict>=0),"only failure needs a hint")
				_check(panel.detail.text.contains("18%")== (verdict>=0 and not practice),"training has no penalty")
				_check((panel.scale==Vector2.ONE)==reduced,"motion setting")
				panel._process(.65)
				_check(panel.scale==Vector2.ONE and panel.rotation==0.,"reaction settles")
				_check(panel.position.y==92. and panel.size.y<=100.,"no lower overlay")
				_check(Rect2(Vector2.ZERO,screen.size).encloses(panel.get_rect()),"fits")
				panel._process(4.)
				_check(not panel.visible,"expires")
			print("REVIEW language=",language," reduced=",reduced," verdicts=4")
	if not failed:
		print("PASS ReviewBeat checks=",checks)
	get_tree().quit(1 if failed else 0)
