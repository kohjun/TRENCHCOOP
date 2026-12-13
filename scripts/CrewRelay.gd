extends RefCounted

## Rules shared by the shop, input, and the role-specific displays. Only the
## host rolls the cashier's challenge. A guest receives just their own clue.
const HEAD := 1
const LEGS := 4
const PAIR := HEAD | LEGS
const LEVELS := ["여유롭게","마감 임박","야간 특근","연속 작전"]
const SECONDS := [0,240,150]
const GLYPHS := ["별","달","해"]
const KEYS := [KEY_J,KEY_K,KEY_L]
const REVIEW_SECONDS := 2.8
const FEEL := ["temp_key","texture_key","weight_key"]

var candidate := ""
var stamps := 0
var slots: Array = []
var symbols: Array = []
var entered: Array = []
var solved := false
var tuned := false
var revision := 0
var errors := 0
var _rng := RandomNumberGenerator.new()


func clear_shelf() -> void:
	candidate = ""
	stamps = 0


# Compare the actual clues, never an item's internal ID, display name or trap flag.
# Report only the role that should look again, without giving away a value.
static func discrepancy(order: Dictionary, offering: Dictionary) -> int:
	if offering.get("recipe", "") not in order.get("recipes", []):
		return 0
	for key in FEEL:
		if not offering.has(key) or offering[key] != order.get(key):
			return 1
	if not offering.has("pattern_id") or offering.pattern_id != order.get("pattern_id"):
		return 2
	return -1


func reset_checkout() -> void:
	clear_shelf()
	slots = []
	symbols = []
	entered = []
	tuned = false
	solved = false
	# Invalidate any in-flight message but retain this round's mistake total.
	revision += 1


func mark(id: String, role: int) -> void:
	if role != 0 and role != 2:
		return
	if id != candidate:
		stamps = 0
		candidate = id
	stamps |= 1 << role


func ready(id: String) -> bool:
	return id == candidate and stamps == PAIR


func _permutation() -> Array:
	var first := _rng.randi_range(0,2)
	var second := (first + _rng.randi_range(1,2)) % 3
	return [first,second,3-first-second]


func roll() -> void:
	var prior := answer() if slots.size() == 2 and symbols.size() == 3 else []
	if revision == 0:
		_rng.randomize()
	slots = _permutation().slice(0,2)
	symbols = _permutation()
	if answer() == prior:
		symbols.append(symbols.pop_front())
	revision += 1
	tuned = false
	entered.clear()
	solved = false


func answer() -> Array:
	return [symbols[slots[0]],symbols[slots[1]]]


func private_clue(role: int) -> Array:
	match role:
		0: return symbols.duplicate()
		2: return slots.duplicate()
	return []


func receive(role: int, clue: Array, version: int) -> void:
	tuned = false
	symbols = clue if role == 0 else []
	slots = clue if role == 2 else []
	solved = false
	entered.clear()
	revision = version


func enter(glyph: int) -> bool:
	if not tuned or solved or glyph < 0 or glyph > 2 or revision == 0:
		return false
	entered.append(glyph)
	if entered.size() == 2:
		if entered == answer():
			solved = true
		else:
			errors += 1
			roll()
	return true


func face_clear(rig: Node3D) -> bool:
	return maxf(rig.mustache_glitch,maxf(rig.eye_glitch,rig.mouth_glitch)) <= .15
