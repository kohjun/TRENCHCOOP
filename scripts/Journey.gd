extends Node

## The host starts the walk after rehearsal. Its round ID prevents an old
## cutscene from advancing the next attempt.
const Walk = preload("res://scripts/StageWalk.gd")
const NAMES := ["지구마트","냉동 물류센터","궤도 우주항"]
var game
var walk: Walk


func reset() -> void:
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
func guide(s: Dictionary) -> String:
	if not s.training or s.shelf.choice >= 0:
		return ""
	if s.paid:
		return "초록 화살표를 따라 1단계 문으로 가요"
	if s.item_on_belt:
		if not s.near_checkout:
			return "계산대 앞으로 돌아오세요"
		if not s.belt_scanned:
			return "점원이 바코드를 읽고 있어요"
		if s.role == 0 and not s.face_clear:
			return "Q 콧수염   E 눈   F 입   ·   빨간 표정을 고쳐요"
		if s.solved:
			return "몸통이 F로 결제를 요청해요" if s.face_clear else "머리가 빨간 표정을 고쳐요"
		if not s.tuned:
			return "다리가 F로 계산대의 두 번호를 읽어요"
		return ["두 번호에 해당하는 문양을 순서대로 불러요","머리가 부른 문양 두 개를 J K L로 입력해요","두 번호를 순서대로 머리에게 알려 줘요"][s.role]
	if s.holding:
		if s.near_checkout:
			return "몸통이 G로 벨트에 올려요"
		return ["노란 화살표를 따라 계산대로 안내해요","계산대에 도착할 때까지 꼭 쥐고 있어요","바늘을 따라 천천히 가요   ·   A D 회전"][s.role]
	if s.role == 1 and s.arms_tucked:
		return "Shift 놓기"
	if not s.at_shelf:
		if s.shelf.bay >= 0:
			return "선반을 정면으로 보고 칸 중앙에 서요"
		return ["다리에게 A 또는 B 발판까지 길을 알려 줘요","구름이 보이면 촉감을 주문과 비교해요","W S 이동   A D 회전   ·   발판에 서요"][s.role]
	if s.role == 0:
		return "Z로 후보를 짚고 촉감과 리듬을 물어봐요" if (s.marks & 1) else "X를 눌러 포장을 돌려 봐요   ·   주문과 같으면 R"
	if s.role == 1:
		if s.marks == game.Relay.PAIR:
			return "촉감이 맞으면 F로 집어요"
		return "촉감을 비교하고 머리와 다리에게 R을 부탁해요"
	if not s.shelf.sampled:
		return "F로 발판을 읽고 주문과 리듬을 비교해요"
	if s.shelf.listening > 0.:
		return "잠시 멈춰서 리듬을 들어요"
	if s.marks & 4:
		return "발을 고정하고 몸통에게 집으라고 알려 줘요"
	if not s.shelf.braced:
		return "Q E로 칸 가운데 맞추기   ·   잠시 멈춰요"
	return "Q E 옆걸음   C 아래   Space 위   ·   R로 고정"
