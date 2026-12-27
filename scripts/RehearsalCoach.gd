extends Node

## Synchronized 4-beat onboarding tracker for the practice studio.
## Non-blocking by design: veteran teams or automated walks can advance freely
## while first-time 3-player crews see each role's live milestones light up.
const HEAD_READY := 1 << 0
const ARMS_TUCK := 1 << 1
const LEGS_STOMP := 1 << 2
const LEGS_STANCE := 1 << 3

const HEAD_BACK := 1 << 4
const ARMS_FEEL := 1 << 5
const ARMS_SHAKE := 1 << 6
const LEGS_LISTEN := 1 << 7

const CARRY_TUCK := 1 << 8
const DRILL_SAVED := 1 << 9

const BELT_LOCK := 1 << 10
const FACE_CLEAR := 1 << 11
const PAID := 1 << 12

const BEAT_MASKS := [
	HEAD_READY | ARMS_TUCK | LEGS_STOMP | LEGS_STANCE,
	HEAD_BACK | ARMS_FEEL | ARMS_SHAKE | LEGS_LISTEN,
	CARRY_TUCK | DRILL_SAVED,
	BELT_LOCK | FACE_CLEAR | PAID,
]

var game
var flags := 0
var drill_started := false
var shake_ping_left := 0.
var _tactile_mask := 0
var _completed_beats := 0


func reset() -> void:
	flags = 0
	drill_started = false
	shake_ping_left = 0.
	_tactile_mask = 0
	_completed_beats = 0


func has(bit: int) -> bool:
	return (flags & bit) != 0


func beat_done(index: int) -> bool:
	if index < 0 or index >= BEAT_MASKS.size():
		return false
	if index == 3:
		return has(PAID)
	return (flags & BEAT_MASKS[index]) == BEAT_MASKS[index]


func active_beat() -> int:
	if game == null or not game.training:
		return 0
	if game.paid or game.item_on_belt:
		return 3
	if game.held_item_node != null and (game.rig.position.z > -4.6 or has(ARMS_SHAKE)):
		return 2
	if game.mart.plate_at(game.rig.position) >= 0 or game.held_item_node != null or beat_done(0):
		return 1
	return 0


func report(bit: int) -> void:
	if game == null or not game.training or not game.playing or game.match_ended:
		return
	if bit <= 0 or (flags & bit) == bit:
		return
	if NetworkManager.is_host_or_solo():
		_apply(game.match_seed, flags | bit)
	else:
		flags |= bit
		_rpc_report.rpc_id(1, game.match_seed, bit)


func record_tactile(action: String) -> void:
	if game == null or not game.training or not game.playing:
		return
	var idx := ["press", "lift", "rub"].find(action)
	if idx >= 0:
		_tactile_mask |= 1 << idx
		report(ARMS_FEEL)
	elif action == "shake":
		report(ARMS_SHAKE)


func notify_shake_heard() -> void:
	if game == null or not game.training or not game.playing:
		return
	shake_ping_left = 2.6
	if not NetworkManager.is_solo and NetworkManager.is_host_or_solo():
		_rpc_shake_heard.rpc(game.match_seed)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_report(round_id: int, bit: int) -> void:
	if game == null or not game.training or not game._in_round(round_id):
		return
	var allowed := (1 << 13) - 1
	bit &= allowed
	if bit == 0:
		return
	_apply(round_id, flags | bit)


func _apply(round_id: int, next_flags: int) -> void:
	if game == null or not game._in_round(round_id) or next_flags == flags:
		return
	_set_flags(round_id, next_flags)
	if not NetworkManager.is_solo and NetworkManager.is_host_or_solo():
		_rpc_sync.rpc(round_id, flags)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync(round_id: int, next_flags: int) -> void:
	_set_flags(round_id, next_flags)


@rpc("authority", "call_remote", "reliable")
func _rpc_shake_heard(round_id: int) -> void:
	if game != null and game._in_round(round_id):
		shake_ping_left = 2.6


func _set_flags(round_id: int, next_flags: int) -> void:
	if game == null or not game._in_round(round_id):
		return
	flags = next_flags
	for i in BEAT_MASKS.size():
		if beat_done(i) and not (_completed_beats & (1 << i)):
			_completed_beats |= 1 << i
			if game.playing and not game.reviewing:
				SoundFX.play_stamp(1)


func tick(delta: float) -> void:
	if game == null or not game.training or not game.playing or game.match_ended:
		return
	shake_ping_left = maxf(0., shake_ping_left - delta)
	if not NetworkManager.is_host_or_solo():
		return
	var next := flags
	if game.rig.arms_tucked:
		next |= ARMS_TUCK
		if game.held_item_node != null:
			next |= CARRY_TUCK
	if game.rig.height_stance != "mid":
		next |= LEGS_STANCE
	if game.item_on_belt and game.belt_scanned and game.relay.tuned:
		next |= BELT_LOCK
	if game.item_on_belt and game.belt_scanned and game.relay.face_clear(game.rig):
		next |= FACE_CLEAR
	if game.paid:
		next |= PAID
	if next != flags:
		_apply(game.match_seed, next)
	if not drill_started and game.held_item_node != null and not game.item_on_belt and not game._near_checkout():
		var pos: Vector3 = game.rig.position
		if pos.z > -3.5 and pos.x > -2.0:
			drill_started = true
			game.mishaps.begin_practice_drill()
