extends Node

## Uses two independent profile paths inside a new, disposable work directory.
var failed := false
var checks := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed = true
		print("FAIL profile ",label)


func _ready() -> void:
	if DisplayServer.get_name() != "headless" or not GameProfile.temporary:
		get_tree().quit(1)
		return
	var root := ProjectSettings.globalize_path("res://.tmp/profiles-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		get_tree().quit(1)
		return
	var path := root.path_join("alice.cfg")
	var p := GameProfile
	p.save_path = path
	p.temporary = false
	p._load_profile()
	_check(p.wins()==0 and not p.save_error,"clean profile")

	var old := ConfigFile.new()
	old.set_value("options","music",.6)
	old.set_value("options","style",2)
	old.set_value("options","training_done",true)
	old.set_value("options","name","달 토끼")
	old.set_value("career","wins",4)
	old.set_value("solo","Moon Pie",25.)
	old.set_value("perfect","Moon Pie",true)
	_check(old.save(path)==OK,"legacy fixture")
	p._load_profile()
	_check(p.wins()==4 and p.best("Moon Pie",true)==25. and p.best("Moon Pie",false)==0.,"legacy score")
	_check(p.setting("music",0.)==.6 and p.setting("style",0)==2 and p.setting("training_done",false),"typed options")
	_check(p.setting("style","default")=="default" and p.setting("name","")=="달 토끼","type fallback and unicode")
	_check(p.record("초코",30.,false,0) and not p.save_error,"team record")
	_check(p.record_field(2,28.,false) and not p.save_error,"field record")
	_check(p.record_field(3,20.,false,78.) and not p.save_error,"final record")
	p._load_profile()
	_check(p.wins()==7 and p.run_best(false)==78. and p.run_best(true)==0.,"single committed total")
	_check(p.field_best(2,false)==28. and p.field_best(3,false)==20. and p.field_best(2,true)==0.,"field PBs")
	_check(p.file.get_value("career","last_gift","")=="초코" and p.file.get_value("perfect","Moon Pie",false),"album unchanged")
	var previous := ConfigFile.new()
	_check(previous.load(path+".bak")==OK and previous.get_value("career","wins",0)==6 and not previous.has_section("run"),"win and run committed together")
	_check(previous.load(path)==OK and previous.get_value("career","wins",0)==7,"legacy reader")
	_check(not p.record_field(3,25.,false,80.) and p.field_best(3,false)==20. and p.run_best(false)==78. and p.wins()==8,"slower win")
	print("profile legacy+typed_options, stage and run PBs, one final transaction")

	var snapshot := FileAccess.get_sha256(path)
	for value in [0.,-1.,INF,-INF,NAN]:
		_check(not p.record("Gift",value,true,0) and not p.record_field(2,value,true) and not p.record_run(value,true),"invalid elapsed")
	_check(not p.record_field(3,10.,true,9.) and not p.record_field(3,10.,true,NAN) and not p.record_field(1,10.,true),"invalid total/stage")
	_check(p.wins()==8 and FileAccess.get_sha256(path)==snapshot,"no invalid writes")
	p.file.set_value("dispatch","solo2",NAN)
	p.file.set_value("options","music",INF)
	_check(p.field_best(2,true)==0. and p.setting("music",.75)==.75,"nonfinite read fallback")
	p._load_profile()

	# Force a write failure without permissions tricks or platform-specific ACLs.
	_check(DirAccess.make_dir_absolute(path+".tmp")==OK,"obstruct temporary path")
	p.set_option("music",.2)
	_check(p.save_error and FileAccess.get_sha256(path)==snapshot,"write rollback")
	_check(DirAccess.remove_absolute(path+".tmp")==OK,"remove obstruction")
	p._load_profile()
	_check(p.setting("music",0.)==.6 and not p.save_error,"original survives")
	p.set_option("music",.4)
	_check(not p.save_error and p.setting("music",0.)==.4,"next write works")
	var damaged := FileAccess.get_file_as_string(path).trim_suffix("\n")
	var writer := FileAccess.open(path,FileAccess.WRITE)
	writer.store_string(damaged.left(damaged.length()-3))
	writer.close()
	p._load_profile()
	_check(p.wins()==8 and p.setting("music",0.)==.6 and not p.save_error,"truncated primary recovery")
	_check(FileAccess.get_sha256(path)==snapshot,"primary repaired")
	p.set_option("music",.3)
	_check(DirAccess.remove_absolute(path)==OK,"simulate missing main")
	p._load_profile()
	_check(p.wins()==8 and p.setting("music",0.)==.6 and not p.save_error,"missing primary recovery")
	print("profile invalid times rejected, write failure preserved bytes, corruption+missing recovered")

	p.save_path = root.path_join("bob.cfg")
	p._load_profile()
	_check(p.wins()==0 and p.field_best(3,false)==0. and p.setting("name","")=="","no cross-profile data")
	p.save()
	p._load_profile()
	_check(not p.save_error and p.file.get_sections().is_empty(),"signed empty profile")
	p.set_option("name","Bob")
	var elapsed := 0.
	for i in 860:
		elapsed += 1./60.
	_check(p.record_field(3,elapsed,true,elapsed*3.) and not p.save_error,"fractional frame times")
	p._load_profile()
	_check(is_equal_approx(p.run_best(true),elapsed*3.) and is_equal_approx(p.field_best(3,true),elapsed),"time precision")
	_check(p.setting("name","")=="Bob" and FileAccess.get_sha256(path)==snapshot,"independent saves")
	p.save_path = root.path_join("run.cfg")
	p._load_profile()
	_check(p.record("크림 소다",10.549372555555607,true,1) and not p.save_error,"irregular mart time")
	_check(p.record_field(2,7.833153999999966,true) and not p.save_error,"irregular depot time")
	_check(p.record_field(3,18.299388000000413,true,276.691912555556) and not p.save_error,"irregular dock time")
	p._load_profile()
	_check(p.wins()==3 and is_equal_approx(p.run_best(true),276.691912555556),"replay fixture reopened")
	p.temporary = true
	if not failed:
		print("PASS ProfileFlow checks=%d isolated=%s"%[checks,root])
	get_tree().quit(1 if failed else 0)
