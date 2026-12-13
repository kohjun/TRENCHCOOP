extends "res://tests/LocaleFlow.gd"

## Run with -- --profile-test --english, then append --restore to reopen the
## completed collection from disk. This test only writes its own fixture.
const Album = preload("res://scripts/GiftAlbum.gd")
const Catalog = preload("res://scripts/GroceryCatalog.gd")
const SAVE = "res://.shots/album-qa.cfg"


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	if not OS.has_feature("editor") or not OS.get_cmdline_user_args().has("--profile-test"):
		check(false,"Run in the editor build with -- --profile-test.")
		return
	var size := DisplayServer.window_get_size()
	folder = "res://.shots/album_%s_%dx%d" % [GameProfile.language,size.x,size.y]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	GameProfile.save_path = SAVE
	GameProfile.file.clear()
	GameProfile.temporary = false
	get_tree().create_timer(120.).timeout.connect(func(): check(false,"test deadline"))
	run.call_deferred()


func _album() -> Album:
	return lobby._sheet.find_child("GiftAlbum",true,false)


func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event,true)
	await settle()


func _layout(check_images: bool) -> void:
	var a := _album()
	var viewport := Rect2(Vector2.ZERO,lobby._sheet.size)
	check(viewport.encloses(lobby._sheet.get_child(0).get_global_rect()),"panel inside viewport")
	for card in a._grid.get_children():
		var extent: Rect2 = card.get_global_rect()
		for control in card.find_children("*","Control",true,false):
			check(extent.grow(1.).encloses(control.get_global_rect()),"inside "+card.name+" "+control.name+" "+str(control.get_global_rect())+" within "+str(extent))
			if control is Label:
				var text_width: float = control.get_theme_font("font").get_string_size(control.tr(control.text),HORIZONTAL_ALIGNMENT_LEFT,-1,control.get_theme_font_size("font_size")).x
				check(text_width <= control.size.x+1.,"title overflow "+control.text)
			if check_images and control is TextureRect:
				check(control.texture != null,"sticker "+card.name)


func _open() -> void:
	await click(tr("수집 기록"))
	check(lobby._page=="records" and _album()!=null,"open album")


func run() -> void:
	await settle()
	if OS.get_cmdline_user_args().has("--restore"):
		check(GameProfile.file.load(SAVE)==OK,"reopened records")
		await _open()
		check(_album()._page==8 and _album()._totals==[24,24,24,2],"all new gifts and legacy after restart")
		_layout(true)
		await screen("restored")
		await click("Department3")
		await screen("old_records")
		await click("CloseAlbum")
		print("PASS AlbumFlow restore")
		get_tree().quit()
		return
	await _open()
	var a := _album()
	check(a._pages==9 and a._tabs.size()==3 and a._totals==[0,0,0,0],"clean album")
	check(a._grid.find_child("Inspect00",true,false)==null,"unearned stickers stay hidden")
	check(a._prev.disabled and not a._next.disabled,"first page")
	await _key(KEY_LEFT)
	check(a._page==0,"stop at first")
	await screen("empty")
	await click("Department1")
	check(a._page==3 and a._grid.get_child_count()==8,"snack shelves")
	await click("NextPage")
	check(a._page==4,"next page")
	await click("PreviousPage")
	check(a._page==3,"previous page")
	await click("Department2")
	await _key(KEY_RIGHT)
	await _key(KEY_PAGEDOWN)
	await _key(KEY_RIGHT)
	check(a._page==8 and a._next.disabled,"stop at last")
	await _key(KEY_ESCAPE)
	check(lobby._page=="","escape to title")

	GameProfile.record(Album.LEGACY[1][0],81.,true,1)
	GameProfile.record(Album.LEGACY[5][0],53.,false,0)
	await _open()
	a = _album()
	check(a._totals==[0,0,0,2] and a._tabs.size()==4,"old records kept separate")
	await click("Department3")
	check(a._page==9 and a._grid.get_child_count()==6 and a._next.disabled,"archive")
	_layout(true)
	await screen("archive")
	await click("CloseAlbum")

	var key: String = Catalog.ITEMS[71].name
	GameProfile.record(key,69.,true,0)
	GameProfile.record(key,91.,false,2)
	GameProfile.record(key,88.,false,1)
	GameProfile.record_run(246.3,true)
	GameProfile.record_run(307.1,false)
	await _open()
	a = _album()
	check(a._page==8 and a._totals==[0,0,1,2],"latest first and no double counting")
	check(GameProfile.run_best(true)==246.3 and GameProfile.run_best(false)==307.1,"triple run times")
	check(GameProfile.best(key,true)==69. and GameProfile.best(key,false)==88.,"best solo and group times")
	check(GameProfile.file.get_value("perfect",key,false)==true,"crown persists")
	check(a._grid.find_child("Title",true,false).text==tr(key),"visible product name")
	await screen("unlocked")
	await click("Inspect71")
	check(a._zoom!=null,"inspect found sticker")
	await _key(KEY_LEFT)
	check(a._page==8,"arrows do not page through the sheet under the zoom")
	await screen("inspection")
	await _key(KEY_ESCAPE)
	check(a._zoom==null and lobby._page=="records" and a._page==8,"escape closes only zoom")
	await click("CloseAlbum")

	# Populate all pages without 72 writes. Save the last entry normally.
	GameProfile.temporary = true
	for i in 71:
		GameProfile.record(Catalog.ITEMS[i].name,70.+i,true,i%3)
		GameProfile.record(Catalog.ITEMS[i].name,61.+i,false,i%3)
	GameProfile.temporary = false
	GameProfile.record(key,100.,true,1)
	var wins := GameProfile.wins()
	check(not GameProfile.save_error,"write fixture")
	GameProfile.file.clear()
	check(GameProfile.file.load(SAVE)==OK and GameProfile.wins()==wins,"reopen records")
	await _open()
	a = _album()
	check(a._page==8 and a._totals==[24,24,24,2],"complete album")
	await click("Department0")
	for i in 9:
		check(a._page==i and a._grid.get_child_count()==8,"eight stickers per spread")
		_layout(true)
		if i in [0,2,4,8]:
			await screen("page%d"%(i+1))
		if i==2:
			await click("Inspect20")
			await screen("wide")
			await click("DismissSticker")
			check(a._zoom==null and a._page==2,"click close wide sticker")
		if i<8:
			await click("NextPage")
	await click("CloseAlbum")
	check(GameProfile.wins()==wins,"browsing does not change scores")
	if not failed:
		print("PASS AlbumFlow")
		get_tree().quit()
