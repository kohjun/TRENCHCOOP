extends RefCounted

## Transparent 1,000-pt + Co-op Bonus match scoring and F~S grading.
const GRADES := ["F", "D", "C", "B", "A", "S"]
const COLORS := {
	"S": Color("#ffcd39"),
	"A": Color("#5fe1b0"),
	"B": Color("#6cc9ff"),
	"C": Color("#c89bff"),
	"D": Color("#ffb878"),
	"F": Color("#ff6267"),
}
const SUBTITLES_KO := {
	"S": "완벽한 지구인!",
	"A": "베테랑 잠입조",
	"B": "자연스러운 위장",
	"C": "간발의 차 통과",
	"D": "들킬 뻔했어요",
	"F": "위장 해제",
}
const SUBTITLES_EN := {
	"S": "Flawless Earthling!",
	"A": "Veteran Crew",
	"B": "Convincing Disguise",
	"C": "Barely Passed",
	"D": "Close Call",
	"F": "Cover Blown",
}


static func grade_index(grade: String) -> int:
	return GRADES.find(grade)


static func stage_key(stage: int, difficulty: int) -> String:
	if stage == 4:
		return "stage_4"
	if stage == 3:
		return "stage_3"
	if stage == 2:
		return "stage_2"
	return "stage_1_%d" % clampi(difficulty, 0, 3)


static func par_seconds(stage: int, difficulty: int) -> float:
	if stage == 4:
		return 75.0
	if stage == 3:
		return 115.0
	if stage == 2:
		return 105.0
	var pars := [150.0, 115.0, 90.0, 115.0]
	return float(pars[clampi(difficulty, 0, pars.size() - 1)])


static func subtitle(grade: String) -> String:
	var table := SUBTITLES_KO if GameProfile.language == "ko" else SUBTITLES_EN
	return str(table.get(grade, ""))


static func color_for(grade: String) -> Color:
	return COLORS.get(grade, COLORS["F"])


static func evaluate(params: Dictionary) -> Dictionary:
	var victory: bool = bool(params.get("victory", false))
	if not victory:
		return {
			"grade": "F",
			"total": 0,
			"breakdown": [],
			"next_grade": "D",
			"points_to_next": 0,
			"s_blocked_by_error": false,
		}

	var elapsed: float = maxf(0.0, float(params.get("elapsed", 0.0)))
	var stage: int = int(params.get("stage", 0))
	var difficulty: int = int(params.get("difficulty", 0))
	var wrong: int = maxi(0, int(params.get("wrong", 0)))
	var drops: int = maxi(0, int(params.get("drops", 0)))
	var fixes: int = maxi(0, int(params.get("fixes", 0)))
	var peak_sus: float = clampf(float(params.get("peak_suspicion", 0.0)), 0.0, 100.0)
	var impacts: int = maxi(0, int(params.get("impacts", 0)))
	var tumbles: int = maxi(0, int(params.get("tumbles", 0)))
	var skids: int = maxi(0, int(params.get("skids", 0)))
	var saves: int = maxi(0, int(params.get("saves", 0)))

	var field := stage >= 2
	var par := par_seconds(stage, difficulty)
	var over := maxf(0.0, elapsed - par)
	var time_pts := clampi(roundi(500.0 - over * 3.5), 80, 500)

	var acc_pts := 0
	if field:
		acc_pts = clampi(300 - wrong * 85 - impacts * 40, 0, 300)
	else:
		acc_pts = clampi(300 - wrong * 120 - drops * 60, 0, 300)

	var poise_pts := 0
	if field:
		poise_pts = clampi(200 - (tumbles + skids) * 45, 0, 200)
	else:
		poise_pts = clampi(200 - roundi(peak_sus * 1.4) + mini(40, fixes * 12), 0, 200)

	var flawless := wrong == 0 and drops == 0 and impacts == 0
	var coop_pts := mini(150, saves * 40 + (50 if flawless else 0))

	var total := time_pts + acc_pts + poise_pts + coop_pts
	var clean_for_s := (wrong == 0) and (field or drops == 0)
	var s_blocked := total >= 900 and not clean_for_s

	var grade := "D"
	if total >= 900 and clean_for_s:
		grade = "S"
	elif total >= 780:
		grade = "A"
	elif total >= 640:
		grade = "B"
	elif total >= 480:
		grade = "C"

	var next_grade := ""
	var points_to_next := 0
	match grade:
		"D":
			next_grade = "C"
			points_to_next = maxi(0, 480 - total)
		"C":
			next_grade = "B"
			points_to_next = maxi(0, 640 - total)
		"B":
			next_grade = "A"
			points_to_next = maxi(0, 780 - total)
		"A":
			next_grade = "S"
			points_to_next = maxi(0, 900 - total)

	var breakdown: Array[Dictionary] = [
		{"label": "속도", "score": time_pts, "max": 500},
		{"label": "정확도", "score": acc_pts, "max": 300},
		{"label": "균형 유지" if field else "위장 안정", "score": poise_pts, "max": 200},
	]
	if coop_pts > 0:
		breakdown.append({"label": "협동 보너스", "score": coop_pts, "max": 150})

	return {
		"grade": grade,
		"total": total,
		"breakdown": breakdown,
		"next_grade": next_grade,
		"points_to_next": points_to_next,
		"s_blocked_by_error": s_blocked,
	}
