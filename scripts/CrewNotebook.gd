extends RefCounted

## The handbook only describes controls. Illustrations are examples, never a
## sample of the current order or of the item inside the coat.
const UI = preload("res://scripts/Sticker.gd")
const Missions = preload("res://scripts/MissionGuide.gd")
const Sketch = preload("res://scripts/GuideSketch.gd")
const PAPER := Color("#fff8e5")
const RULE := Color("#d9caa9")
const SECONDARY := Color("#473751")
const TABS := ["1   상품 찾기","2   계산과 탈출","3   기호","4   협동"]
const ART := [
	["heights","look","grip"], ["belt","face","brake"],
	["temperature","weight","surface"], ["ping","shake","listen"]
]

static func _market(page: int, en: bool, training: bool) -> Dictionary:
	var title: String
	var rows: Array
	var tip: String
	match page:
		0:
			title = "Find the one that looks, feels and sounds right." if en else "포장과 감촉, 소리가 모두 맞는 걸 찾아요"
			rows = [
				[2,"Which shelf? Talk me through it.","WASD move & strafe, mouse turns (keyboard mode in Settings).","Scroll wheel (or C / Space) sets bottom, middle or top row."],
				[0,"Hang on, let me check the back.","Press E (or click) to inspect, drag to rotate, E / Esc to close.","Match the front logo, side extra ingredient and back LOT."],
				[1,"I’ve got it! Give me a second.","Hold left click (or E) to grab, then let go.","Feel it through the gloves. Press G to put it back."]
			] if en else [
				[2,"어느 칸이야? 길 좀 알려 줘.","WASD로 걷고 옆걸음, 마우스로 방향을 돌려요(설정에서 키보드 전환).","마우스 휠(또는 C / Space)로 아래·중간·위칸 높이를 맞춰요."],
				[0,"잠깐, 뒷면도 볼게!","E(또는 좌클릭)로 열어 드래그로 돌리고, E / Esc로 닫아요.","앞면 로고와 옆면 재료, 뒷면 LOT 번호를 주문과 맞춰 봐요."],
				[1,"잡았다! 나도 한번 만져 볼게.","좌클릭(또는 E)을 꾹 눌러 집고 버튼을 떼세요.","다른 걸 만져 보려면 G로 먼저 돌려놓아요."]
			]
			tip = "Only Legs can hear it. Ask Arms to give it a shake." if en else "상품 소리는 다리만 들어요. 몸통에게 흔들어 달라고 해 보세요."
		1:
			title = "Let’s see what the robot says." if en else "제발 맞아라… 로봇의 대답을 기다려요"
			rows = [
				[1,"Easy now. Don’t drop it.","Hold Shift to tuck it away on the walk to the register.","Let go of Shift, then press E to set it on the belt."],
				[0,"My face is slipping!","Watch the disguise while the clerk scans the package.","Right-click or press F to fix each red glitch in order."],
				[2,"I’ll stop the belt.","After the scan, left-click or press E at the counter to stop the belt.","Once the face is fixed, Arms presses E (or left-click) to hand it over."]
			] if en else [
				[1,"살살 가자. 떨어뜨리겠어!","계산대까지 가는 동안 Shift를 눌러 손을 숨겨요.","계산대 앞에서 Shift를 놓고 E로 벨트에 올려요."],
				[0,"앗, 내 얼굴!","점원이 바코드를 읽는 동안 빨갛게 표시된 곳을 고쳐요.","우클릭이나 F를 누를 때마다 고장 난 부위가 차례대로 고쳐져요."],
				[2,"벨트는 내가 멈출게.","스캔이 끝나면 계산대 앞에서 좌클릭 / E로 벨트를 멈춰요.","변장까지 다 고치면 몸통이 E(또는 좌클릭)로 건네요."]
			]
			if training:
				tip = "Approved? Take the green door to the market. Otherwise, try again." if en else "통과하면 초록 문으로 나가요. 틀렸다면 진열대에서 다시 골라 봐요."
			else:
				tip = "Approved? Head for the green exit. Wrong item? Back to the shelf." if en else "승인되면 초록 출구로 가요. 틀렸다면 진열대에서 다시 골라요."
		2:
			title = "What do the gloves tell you?" if en else "장갑을 잘 봐요. 손끝에 단서가 있어요"
			rows = [
				[1,"Hold the right mouse button","Blue frost and shivers mean cold. A slow orange pulse","means warm. Drag up to squeeze harder, down to ease off."],
				[1,"Drag up with the left button","Does it float right up? It’s light.","If the wrists droop under it, it’s heavy."],
				[1,"Drag sideways with the left button","A smooth surface slides. A stiff one catches.","Roll the wheel to turn it. Tap the right button to knock."]
			] if en else [
				[1,"오른쪽 버튼을 꾹 눌러 봐요","차가우면 푸른 서리가 끼고 손끝이 잘게 떨려요.","따뜻하면 주황빛이 천천히 뛰어요. 위로 끌면 더 세게 쥐어요."],
				[1,"왼쪽 버튼으로 위로 끌어 봐요","가벼우면 쑥 올라갔다가 사뿐히 내려와요.","무거우면 조금 들리다 손목이 아래로 처져요."],
				[1,"왼쪽 버튼으로 옆으로 쓸어 봐요","매끈하면 쓱 미끄러지고 빳빳하면 손끝이 걸려요.","휠을 굴려 돌려 보고 오른쪽 버튼을 톡 눌러 두드려 봐요."]
			]
			tip = "Shake it back and forth with the left button so Legs can listen." if en else "왼쪽 버튼을 누르고 빠르게 왕복해 보세요. 다리가 소리를 들어 볼 수 있어요."
		3:
			title = "What should I tell the others?" if en else "친구한테 뭘 알려 주면 될까요?"
			rows = [
				[0,"See the one I’m pointing at?","Tap Q or middle-click to point. Hold and flick the mouse","to pick a reply, then release. Warn Legs about turns and carts."],
				[1,"Ready? I’ll shake it now.","With the left button down, move quickly back and forth.","Pause so Legs can hear what’s moving inside."],
				[2,"Can you do that again?","Right-click to hear the order. Compare it with the shake.","Left-click or E stomps to check your surroundings."]
			] if en else [
				[0,"내가 짚은 거 보여?","Q나 휠클릭으로 짚어요. 꾹 누른 채 마우스로 방향을 골라","의견을 보내요. 모퉁이나 카트가 보이면 미리 말해 주세요."],
				[1,"잘 들어 봐. 지금 흔들게!","왼쪽 버튼을 누른 채 마우스를 빠르게 앞뒤로 움직여요.","잠깐 멈추면 다리가 안에서 나는 소리를 듣기 좋아요."],
				[2,"한 번만 더 흔들어 줄래?","우클릭으로 주문 소리를 듣고 몸통이 흔들 때 나는 소리와 비교해요.","좌클릭이나 E로 발을 굴리면 주변 위치를 알 수 있어요."]
			]
			tip = "Enter to chat. Using push-to-talk? Hold V to speak." if en else "Enter로 채팅해요. ‘눌러서 말하기’ 모드에선 V를 꾹 눌러요."
	if NetworkManager.is_solo and not NetworkManager.bot_test and page == 0:
		tip = "Playing solo? Switch with 1 for Head, 2 for Arms, 3 for Legs." if en else "혼자라면 1로 머리, 2로 몸통, 3으로 다리를 맡아 보세요."
	if NetworkManager.bot_test and (page in [0,3] or (page == 2 and NetworkManager.local_role == 1)):
		if NetworkManager.local_role == 1:
			tip = "G puts it back. Click the wheel to go to the register." if en else "G로 돌려놓으면 다음 칸으로 가요. 휠을 누르면 계산대로 출발해요."
		else:
			tip = "Press R to pick this one or N to try another." if en else "이 물건을 고르려면 R, 다음 후보를 보려면 N을 눌러요."
	elif NetworkManager.is_solo and page == 3:
		tip = "Playing solo? Shake as Arms, then switch to Legs with 3 to listen." if en else "혼자라면 몸통으로 흔든 뒤, 그대로 3을 눌러 다리로 들어 봐요."
	return {"title":"작전 수첩","headline":title,"rows":rows,"footer":tip}


static func fill(book: VBoxContainer, page: int, stage: int, training: bool, playing: bool, turn: Callable, close: Callable) -> void:
	var en := GameProfile.language == "en"
	var field := stage > 1
	var info := Missions.pages(stage,en) if field else _market(page,en,training)
	var header := UI.row(book,16)
	UI.image(header,"menu_guide",44)
	UI.label(header,info.title,27,UI.YELLOW).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if field:
		UI.label(header,"WASD   Move/Strafe      Mouse   Turn      Wheel/C/Space   Height      Shift   Run/Shield" if en else "WASD   이동·옆걸음      마우스   회전      휠/C/Space   높이      Shift   달리기·방어",19,PAPER)
	else:
		for i in 4:
			var caption: String = TABS[i]
			if i == 2:
				caption = "3   Touch" if en else "3   기호와 촉감"
			var button := UI.btn(header,caption,turn.bind(i),UI.YELLOW,46,22)
			button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			button.custom_minimum_size.x = 154
			var active := i == page
			for state in ["normal","pressed","hover"]:
				var ink := UI.INK if active or state != "normal" else PAPER
				var bg := UI.YELLOW if active else (Color.TRANSPARENT if state == "normal" else UI.MINT)
				button.add_theme_stylebox_override(state,UI.box(bg,10,0,8))
				button.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",ink)
			button.add_theme_color_override("font_focus_color",UI.INK if active else PAPER)
	var sheet := PanelContainer.new()
	var page_style := UI.box(PAPER,13,0,16)
	page_style.content_margin_left = 30
	page_style.content_margin_right = 24
	sheet.add_theme_stylebox_override("panel",page_style)
	book.add_child(sheet)
	var body := UI.column(sheet,8)
	UI.label(body,info.headline,34)
	for i in 3:
		var row: Array = info.rows[i]
		var seat: int = row[0]
		var art: String = ("stage%d_%d"%[stage,i]) if field else ART[page][i]
		var rule := ColorRect.new()
		rule.color = RULE
		rule.custom_minimum_size.y = 2
		body.add_child(rule)
		var line := UI.row(body,20)
		var badge := UI.column(line,0)
		badge.alignment = BoxContainer.ALIGNMENT_CENTER
		badge.custom_minimum_size.x = 78
		if not field and page == 2:
			var mouse := preload("res://scripts/GestureMark.gd").new()
			mouse.motion = art
			mouse.on_paper = true
			mouse.custom_minimum_size = Vector2(78,76)
			badge.add_child(mouse)
		else:
			var focus := playing and seat == NetworkManager.local_role
			var portrait := PanelContainer.new()
			portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			portrait.add_theme_stylebox_override("panel",UI.box(UI.COLORS[seat],35,3 if focus else 0,3))
			badge.add_child(portrait)
			UI.image(portrait,UI.PORTRAITS[seat],57)
			var name := book.tr(NetworkManager.ROLE_SHORT[seat])
			if NetworkManager.is_solo and not NetworkManager.bot_test:
				name = str(seat+1)+"  "+name
			UI.label(badge,name,20,UI.INK,true)
		var copy := UI.column(line,2)
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.label(copy,row[1],27,Color("#4f318c"))
		UI.label(copy,row[2]+"\n"+row[3],22,SECONDARY)
		if art == "look":
			var sample := UI.row(line,0)
			sample.custom_minimum_size.x = 176
			sample.alignment = BoxContainer.ALIGNMENT_CENTER
			sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			preload("res://scripts/PackInspection.gd").draw_list(sample,[56])
			continue
		var diagram := Sketch.new()
		diagram.kind = art
		diagram.custom_minimum_size = Vector2(176,94)
		diagram.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(diagram)
	if not field and page == 3:
		var help := UI.row(body,20)
		help.alignment = BoxContainer.ALIGNMENT_CENTER
		if not training:
			UI.label(help,"Portrait flashing? Press Space to balance." if en else "내 얼굴이 깜빡이면 Space로 균형을 잡아요.",21,UI.INK)
		if NetworkManager.is_solo and not NetworkManager.bot_test:
			UI.label(help,"Tab switches who can walk — Legs or everyone." if en else "Tab으로 다리만 걸을지, 모두 걸을지 바꿔요.",21,UI.INK)
	var bottom := UI.row(book,14)
	UI.image(bottom, "hand_grab" if not field and page == 2 else "menu_crew",42)
	var note := UI.label(bottom,info.footer,22,PAPER)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var done := UI.btn(bottom,"확인",close,UI.MINT,48,23)
	done.custom_minimum_size.x = 126
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
