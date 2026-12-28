extends Node

## The host starts the walk after rehearsal. Its round ID prevents an old
## cutscene from advancing the next attempt.
const Walk = preload("res://scripts/StageWalk.gd")
const Coach = preload("res://scripts/RehearsalCoach.gd")
const NAMES := ["지구마트","냉동 물류센터","궤도 우주항"]
var game
var walk: Walk
var coach := Coach.new()


func _ready() -> void:
	coach.name = "RehearsalCoach"
	coach.game = game
	add_child(coach)


func reset() -> void:
	coach.game = game
	coach.reset()
	game.walking = false
	if is_instance_valid(walk):
		walk.hide()
		walk.queue_free()
		walk = null


func depart() -> void:
	if not NetworkManager.is_host_or_solo() or not game.playing or not game.training or not game.paid:
		return
	if not NetworkManager.is_solo:
		_begin_walk.rpc(game.match_seed)
	_begin_walk(game.match_seed)


@rpc("authority","call_remote","reliable")
func _begin_walk(round_id: int) -> void:
	if not game._in_round(round_id) or not game.training or not game.paid:
		return
	GameProfile.set_option("training_done",true)
	start_walk()


func start_walk() -> void:
	game.walking = true
	game.playing = false
	game.input_blocked = true
	game.rig.active = false
	game.hud.story.clear()
	game.hud.inspection.clear()
	game.hud.hide()
	walk = Walk.new()
	add_child(walk)
	walk.finished.connect(_arrive.bind(game.match_seed),CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	var style: int = game.CoatStyle.selected() if NetworkManager.is_solo else NetworkManager.coat_style
	walk.begin(style,1)


func _arrive(round_id: int) -> void:
	if game.walking and game.match_seed == round_id and NetworkManager.is_host_or_solo():
		game._start_run()


# Read only this seat's HUD snapshot. These cues can suggest the next
# conversation without ever querying the SKU, answer or other seats' clues.
func guide(s: Dictionary, heard_shake := false) -> String:
	if s.shelf.choice >= 0 or NetworkManager.bot_test:
		return ""
	var en := GameProfile.language == "en"
	var solo := NetworkManager.is_solo
	var steer := NetworkManager.can_control_role(2)
	var classic := bool(s.get("classic_legs",false))
	var strafe := "Q / E" if classic else "A / D"
	var stomp := "F" if classic else ("LMB / E" if en else "좌클릭 / E")
	if not s.training:
		if s.departed:
			return ""
		if steer:
			if classic:
				return "Walk to a shelf with W / S. Turn with A / D." if en else "W / S로 진열대까지 걸어가요. 방향은 A / D로 돌려요."
			return "Walk with WASD and steer with the mouse." if en else "WASD로 걷고 마우스로 방향을 돌려 진열대까지 가요."
		if solo:
			return "Press 3 to walk as Legs." if en else "3을 눌러 다리로 바꿔야 걸을 수 있어요."
		return ["Pick an aisle and guide Legs to it.","Ask Legs to stop close enough to reach."][s.role] if en else ["통로를 고르고 다리에게 길을 알려 주세요.","손이 닿게 진열대 가까이 세워 달라고 해요."][s.role]
	if s.paid:
		return "Follow the green arrow to the market." if en else "초록 화살표를 따라 마트로 나가요."
	if game.mishaps.practice_drill and game.mishaps.card >= 0:
		if game.mishaps.can_press(s.role):
			return "Practice drill! Your turn — press Space to steady the coat." if en else "연습 돌발! 지금 차례예요 — Space를 눌러 버텨요!"
		return "Practice drill! Wait for the lit teammate to press Space." if en else "연습 돌발! 불이 켜진 동료가 Space를 누르길 기다려요."
	if s.item_on_belt:
		if not s.belt_scanned:
			return "Give the clerk a moment to scan it." if en else "점원이 바코드를 읽고 있어요. 잠깐만요!"
		if not s.near_checkout:
			return ""
		if solo:
			if not s.tuned and s.role != 2:
				return ("Press 3, then %s to stop the belt." % stomp) if en else ("3으로 다리가 된 뒤 %s로 벨트를 멈춰요." % stomp)
			if s.tuned and not s.face_clear and s.role != 0:
				return "Press 1 to fix the disguise." if en else "1을 눌러 머리로 바꾸고 변장을 고쳐요."
			if s.tuned and s.face_clear and s.role != 1:
				return "Press 2, then E to hand it over." if en else "2로 몸통이 된 뒤 E로 점원에게 건네요."
		if s.role == 0 and not s.face_clear:
			return "Right-click or press F to fix each red disguise glitch." if en else "우클릭이나 F를 눌러 빨간 표정을 차례대로 고쳐요."
		return ""
	if s.holding:
		if s.near_checkout:
			if solo and s.role != 1:
				return "Press 2, then E to put it on the belt." if en else "2로 몸통이 된 뒤 E로 벨트에 올려요."
			return ""
		if s.role == 2:
			if solo and not heard_shake:
				return "Press 2 to shake it as Arms, then 3 to listen." if en else "2로 몸통이 돼서 흔든 다음 3을 눌러 들어 봐요."
			if solo:
				return "Right-click to compare with the order sound. Sounds right? Follow the yellow arrow." if en else "우클릭으로 주문 소리와 비교해요. 맞는 것 같으면 노란 화살표를 따라가요."
			return "Ask Arms to shake it. Right-click to compare with the order sound." if en else "몸통에게 흔들어 달라고 해요. 우클릭으로 주문 소리와 비교해 봐요."
		if s.role == 0:
			if not coach.has(Coach.CARRY_TUCK):
				return "Guide toward the yellow counter. Tell Arms to hold Shift past the guard cutout!" if en else "노란 계산대로 안내해요. 경비 판넬 앞에서 몸통에게 Shift로 손을 숨기라 해요!"
			return "Guide the crew to the yellow checkout sign." if en else "노란 계산대 표시를 보고 길을 알려 줘요."
		if s.role == 1 and s.arms_tucked:
			return "Hands tucked! Walk past the guard cutout to the counter." if en else "손 숨김 완료! 경비 판넬을 지나 계산대로 이동해요."
		return ""
	if s.role == 1 and s.arms_tucked:
		return "Let go of Shift to reach out." if en else "Shift를 놓고 손을 꺼내요."
	if s.at_shelf:
		# The shelf prompt is anchored to the reachable item.
		return ""
	if s.shelf.bay >= 0:
		if s.role == 2 and not coach.has(Coach.LEGS_LISTEN):
			return ("Right-click to hear the target sound, then %s to feel the shelf." % stomp) if en else ("먼저 우클릭으로 주문 소리를 듣고, %s로 발판 위치를 확인해요." % stomp)
		if s.role == 2 and not s.shelf.sampled:
			return ("Press %s to feel where you’re standing." % stomp) if en else ("%s로 발을 굴려 지금 서 있는 위치를 확인해요." % stomp)
		if solo and s.role != 2:
			return ("Switch to Legs with 3. Use %s to line up." % strafe) if en else ("3을 눌러 다리로 바꾸고 %s로 칸을 맞춰요." % strafe)
		if steer:
			return ("Face the shelf. Sidestep with %s to line up." % strafe) if en else ("진열대를 정면으로 보고 %s로 옆 칸에 맞춰요." % strafe)
		return "Ask Legs to face the shelf and step closer." if en else "다리에게 진열대를 보고 한 걸음 다가가 달라고 해요."
	if not s.departed and not coach.beat_done(0):
		if s.role == 0 and not coach.has(Coach.HEAD_READY):
			return "Warmup: right-click or press F to test face fix, then guide Legs to pad A or B." if en else "워밍업: 우클릭 / F로 표정 연습 후 다리를 A·B 발판으로 안내해요."
		if s.role == 1 and not coach.has(Coach.ARMS_TUCK):
			return "Warmup: hold Shift once to tuck your hands, then head to pad A or B." if en else "워밍업: Shift로 손을 한 번 숨겨 본 뒤 A·B 발판으로 가요."
		if s.role == 2 and (not coach.has(Coach.LEGS_STOMP) or not coach.has(Coach.LEGS_STANCE)):
			return ("Warmup: press %s to stomp and scroll wheel (or Space / C) for height, then walk to pad A or B." % stomp) if en else ("워밍업: %s 발 구르기와 휠(또는 Space / C) 높이 조절 후 A·B 발판으로 가요." % stomp)
	if steer:
		if classic:
			return "Walk to pad A or B with W / S. Turn with A / D." if en else "W / S로 A나 B 발판까지 걸어가요. 방향은 A / D로 돌려요."
		return "Walk to pad A or B with WASD and steer with the mouse." if en else "WASD로 걷고 마우스로 방향을 돌려 A나 B 발판으로 가요."
	if solo:
		return "Press 3 to walk to pad A or B." if en else "3을 눌러 다리로 바꾼 뒤 A나 B 발판으로 가요."
	if s.role == 0:
		return "Guide Legs to pad A or B." if en else "다리에게 A나 B 발판까지 길을 알려 줘요."
	return "Ask Legs to stop close to a shelf." if en else "진열대에 손이 닿게 가까이 세워 달라고 해요."
