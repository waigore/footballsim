class_name AcademyGradeEffects
extends RefCounted


const DEFAULT_GRADE := 3
const MIN_GRADE := 1
const MAX_GRADE := 5
const BASELINE_GRADE := 3
const AXES := ["facilities", "coaching", "mentoring"]
const WORDS := {1: "Poor", 2: "Basic", 3: "Average", 4: "Good", 5: "Elite"}
const DESCRIPTIONS := {
	"facilities": "Training ground quality. Adds to Coaching to lift youth starting ratings, potential, and whole-squad growth.",
	"coaching": "Coaching staff quality. Counts equally with Facilities; the two grades are added together.",
	"mentoring": "How much a senior mentor speeds up a developing teammate. Only helps players who have a mentor.",
}
const MENTOR_RULE := "A mentor is another teammate aged 26+ in the same position group (GK, FB, CB, CM/DM, Wing, CAM or ST) rated 75+, or 3+ above him."
const MENTOR_ESTIMATE_NOTE := "Developing count uses average peak ages until a save starts."
const EFFECT_LABELS := ["Growth speed", "Decline after peak", "New youth potential",
	"Mentor boost", "Players with a mentor now"]


static func grade(grades: Dictionary, key: String) -> int:
	if not grades.has(key) or grades[key] == null or str(grades[key]) == "":
		return DEFAULT_GRADE
	return clampi(int(grades[key]), MIN_GRADE, MAX_GRADE)


static func word(value: int) -> String:
	var clamped := clampi(value, MIN_GRADE, MAX_GRADE)
	return str(WORDS.get(clamped, "Average"))


static func description(key: String) -> String:
	return str(DESCRIPTIONS.get(key, ""))


static func wizard_value(grades: Dictionary, key: String) -> String:
	var value := grade(grades, key)
	return "%d · %s" % [value, word(value)]


static func dashboard_value(grades: Dictionary, key: String) -> String:
	var value := grade(grades, key)
	return "%d / %d · %s" % [value, MAX_GRADE, word(value).to_upper()]


static func defaults_summary(grades: Dictionary) -> String:
	var parts: Array = []
	for key in AXES:
		var value := grade(grades, key)
		parts.append("%s %d/%d (%s)" % [str(key).capitalize(), value, MAX_GRADE, word(value)])
	return " · ".join(parts)


static func defaults_note() -> String:
	return ("Grades run 1 (Poor) to 5 (Elite). Facilities and Coaching shape youth "
		+ "intake ratings, potential and whole-squad growth or decline; Mentoring boosts "
		+ "developing players with a senior mentor. Edit each grade on Step 8 (Academy).")


static func percent(value: float) -> String:
	var rounded := snappedf(value, 0.01)
	if absf(rounded) < 0.005:
		rounded = 0.0
	var text := "%.2f" % rounded
	while text.ends_with("0"):
		text = text.substr(0, text.length() - 1)
	if text.ends_with("."):
		text = text.substr(0, text.length() - 1)
	return text


static func growth_speed(grades: Dictionary) -> String:
	var facilities := grade(grades, "facilities")
	var coaching := grade(grades, "coaching")
	var delta := (DevelopmentCurve.env_up(facilities, coaching)
		- DevelopmentCurve.env_up(BASELINE_GRADE, BASELINE_GRADE)) * 100.0
	if absf(delta) < 0.005:
		return "Average"
	return "%s%% %s than average" % [percent(absf(delta)),
		"faster" if delta > 0.0 else "slower"]


static func decline_after_peak(grades: Dictionary) -> String:
	var facilities := grade(grades, "facilities")
	var coaching := grade(grades, "coaching")
	var delta := (DevelopmentCurve.env_down(facilities, coaching)
		- DevelopmentCurve.env_down(BASELINE_GRADE, BASELINE_GRADE)) * 100.0
	if absf(delta) < 0.005:
		return "Average"
	return "%s%% %s than average" % [percent(absf(delta)),
		"slower" if delta < 0.0 else "faster"]


static func new_youth_potential(grades: Dictionary) -> String:
	var outlook := DevelopmentSeed.youth_potential_outlook(
		grade(grades, "facilities"), grade(grades, "coaching"))
	return "Usually +%d to +%d above start (~%.1f%% chance of a rare elite prospect, cap 99)" % [
		int(outlook["low"]), int(outlook["high"]), float(outlook["elite_pct"])]


static func what_changes() -> String:
	var lift := int(round(YouthIntake.START_GRADE_LIFT))
	return ("Facilities and Coaching shape the whole squad plus new youth starting "
		+ "ratings and potential (up to +%d starting rating from Poor to Elite). "
		+ "How many youth arrive each season still depends on club reputation.") % lift


static func mentor_boost(grades: Dictionary) -> String:
	var gain := (DevelopmentCurve.mentor(grade(grades, "mentoring"), true)
		- DevelopmentCurve.MENTOR_BASE) * 100.0
	return "Mentored players improve %s%% faster" % percent(gain)


static func players_with_mentor(players: Array, estimated: bool = false,
		day: String = "", club_id: String = "") -> Dictionary:
	var rows := _scoped_players(players, club_id)
	var eligible := DevelopmentTick.mentor_index(rows)
	var developing := 0
	var mentored := 0
	for raw in rows:
		var row: Dictionary = raw
		var role := str(row.get("role", ""))
		var peak := DevelopmentSeed.mean_peak_age(role) if estimated \
			else float(row.get("peak_age", 0.0))
		if peak <= 0.0:
			peak = DevelopmentSeed.mean_peak_age(role)
		var age := player_age(row, day)
		if DevelopmentCurve.band(age, peak) != "GROWING":
			continue
		developing += 1
		if bool(eligible.get(str(row.get("id", "")), false)):
			mentored += 1
	var text := "0 developing players"
	if developing > 0:
		text = "%d of %d developing players" % [mentored, developing]
		if estimated:
			text += " (est.)"
	return {"mentored": mentored, "developing": developing, "text": text}


static func _scoped_players(players: Array, club_id: String) -> Array:
	if club_id == "":
		return players
	var out: Array = []
	for raw in players:
		var row: Dictionary = (raw as Dictionary).duplicate()
		if str(row.get("club_id", "")) == "":
			row["club_id"] = club_id
		out.append(row)
	return out


static func effect_rows(grades: Dictionary, players: Array = [],
		estimated: bool = false, day: String = "", club_id: String = "") -> Array:
	var values := [growth_speed(grades), decline_after_peak(grades),
		new_youth_potential(grades), mentor_boost(grades),
		str(players_with_mentor(players, estimated, day, club_id).get("text", ""))]
	var out: Array = []
	for i in range(EFFECT_LABELS.size()):
		out.append({"label": str(EFFECT_LABELS[i]), "value": str(values[i])})
	return out


static func mentor_note(estimated: bool) -> String:
	return MENTOR_RULE + " " + MENTOR_ESTIMATE_NOTE if estimated else MENTOR_RULE


static func player_age(row: Dictionary, day: String = "") -> float:
	var dob := str(row.get("date_of_birth", ""))
	if dob == "":
		dob = str(row.get("dob_fallback", ""))
	if dob != "" and day != "":
		return float(FixtureCalendar.days_from(day) - FixtureCalendar.days_from(dob)) / 365.25
	return float(int(row.get("age", 24)))
