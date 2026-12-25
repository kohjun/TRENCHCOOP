extends RefCounted

## Three independent checks, one shelf address. Only the robot compares
## the submitted object to the order.
const HEAD := 1
const LEGS := 4
const PAIR := HEAD | LEGS
const LEVELS := ["여유롭게","마감 임박","야간 특근","연속 작전"]
const SECONDS := [0,240,150]
const REVIEW_SECONDS := 2.8
const FEEL := ["temp_key","texture_key","weight_key"]

var candidate := ""
var stamps := 0
var felt_id := ""
var solved := false
var tuned := false
var revision := 0


func clear_shelf() -> void:
	candidate = ""
	stamps = 0
	felt_id = ""


# Compare the actual clues, never an item's internal ID, display name or trap flag.
# Report only the role that should look again, without giving away a value.
static func discrepancy(order: Dictionary, offering: Dictionary) -> int:
	if offering.get("recipe", "") not in order.get("recipes", []):
		return 0
	for key in FEEL:
		if not offering.has(key) or offering[key] != order.get(key):
			return 1
	if not offering.has("echo_id") or offering.echo_id != order.get("echo_id"):
		return 2
	return -1


func reset_checkout() -> void:
	clear_shelf()
	tuned = false
	solved = false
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


func face_clear(rig: Node3D) -> bool:
	return maxf(rig.mustache_glitch,maxf(rig.eye_glitch,rig.mouth_glitch)) <= .15
