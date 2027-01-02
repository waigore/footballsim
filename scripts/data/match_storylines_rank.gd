class_name MatchStorylinesRank
extends RefCounted


const SNAP := 0.001
const SECONDARY_CUPS := ["EFLC", "SLC", "TDL", "LEVC"]
const STAGE_BONUS := {
	"F": 20.0,
	"SF": 14.0,
	"QF": 10.0,
	"R16": 7.0,
	"R5": 7.0,
	"LP": 5.0,
	"GS": 5.0,
	"LS": 5.0,
	"KOPO": 4.0,
	"R3": 4.0,
	"R4": 4.0,
}


static func compare_entries(a: Dictionary, b: Dictionary) -> bool:
	var score_a := float(a.get("headline_score", a.get("weight", 0.0)))
	var score_b := float(b.get("headline_score", b.get("weight", 0.0)))
	if not is_equal_approx(score_a, score_b):
		return score_a > score_b
	var rank_a := int(a.get("rank", 99))
	var rank_b := int(b.get("rank", 99))
	if rank_a != rank_b:
		return rank_a < rank_b
	return str((a.get("fixture", {}) as Dictionary).get("id", "")) \
		< str((b.get("fixture", {}) as Dictionary).get("id", ""))


static func score(fixture: Dictionary, story_signal: Dictionary, ctx: Dictionary,
		phase: String) -> float:
	var facts: Dictionary = story_signal.get("facts", {})
	var total := tag_base(str(story_signal.get("tag", "")), phase, facts)
	total += competition_prestige(str(fixture.get("competition_id", "")), ctx)
	total += stage_bonus(str(fixture.get("stage", "")))
	total += club_stature_bonus(fixture, ctx)
	return snappedf(total, SNAP)


static func tag_base(tag: String, phase: String, facts: Dictionary) -> float:
	if phase == "pre":
		return _pre_base(tag, facts)
	if phase == "post":
		return _post_base(tag, facts)
	return 0.0


static func gap_bonus(facts: Dictionary) -> float:
	var gap := float(facts.get("gap", 0.0))
	var basis := str(facts.get("gap_basis", ""))
	if basis == "tier":
		return 3.0 * (gap - 1.0)
	if basis == "ovr":
		return 0.4 * (gap - 9.0)
	if basis == "reputation":
		return 0.2 * (gap - 25.0)
	return 0.0


static func competition_prestige(cid: String, ctx: Dictionary) -> float:
	if cid == "":
		return 0.0
	var rules: Dictionary = (ctx.get("rules_by", {}) as Dictionary).get(cid, {})
	var override: Variant = rules.get("prestige", null)
	if typeof(override) == TYPE_INT or typeof(override) == TYPE_FLOAT:
		return float(override)
	var kind := str(rules.get("kind", ""))
	if kind == "":
		kind = CompetitionRules.kind(cid)
	var value := 0.0
	if kind == "continental":
		value = 18.0
		match cid:
			"UCL":
				value = 30.0
			"LIB", "ACLE", "REC":
				value = 26.0
			"UEL":
				value = 22.0
			"SUD", "ACL2":
				value = 18.0
			"UECL":
				value = 14.0
	elif kind == "supercup":
		value = 20.0
	elif kind == "cup":
		value = 18.0
		if SECONDARY_CUPS.has(cid) or str(rules.get("cup_tier", "")) == "secondary":
			value = 14.0
	elif kind == "league":
		var tier := LeagueTiers.tier_of(cid) + 1
		if tier < 1:
			tier = 1
		if tier == 1:
			value = 22.0
		elif tier == 2:
			value = 14.0
		elif tier == 3:
			value = 9.0
		elif tier == 4:
			value = 6.0
		else:
			value = 4.0
	return value


static func stage_bonus(stage: String) -> float:
	if STAGE_BONUS.has(stage):
		return float(STAGE_BONUS[stage])
	if stage == "F3" or stage.begins_with("PO"):
		return 2.0
	if stage.begins_with("Q3"):
		return 1.0
	if stage == "F2" or stage.begins_with("Q2"):
		return 0.5
	return 0.0


static func club_stature_bonus(fixture: Dictionary, ctx: Dictionary) -> float:
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var clubs: Dictionary = ctx.get("clubs", {})
	var home_strength := float((clubs.get(home, {}) as Dictionary).get("strength", 0.0))
	var away_strength := float((clubs.get(away, {}) as Dictionary).get("strength", 0.0))
	var total := 0.0
	if home_strength > 0.0 and away_strength > 0.0:
		total += clampf(((home_strength + away_strength) * 0.5 - 55.0) / 35.0, 0.0, 1.0) * 12.0
	else:
		var reps: Dictionary = ctx.get("reps", {})
		var home_rep := float(int(reps.get(home, 0)))
		var away_rep := float(int(reps.get(away, 0)))
		if home_rep > 0.0 and away_rep > 0.0:
			total += clampf(((home_rep + away_rep) * 0.5) / 100.0, 0.0, 1.0) * 12.0
	var cid := str(fixture.get("competition_id", ""))
	if cid == "" or CompetitionRules.kind(cid) != "continental":
		return total
	var confederation := CompetitionRules.confederation(cid)
	if confederation == "UEFA":
		var lift: Dictionary = ctx.get("uefa", {})
		var home_value := float(lift.get(home, 0.0))
		var away_value := float(lift.get(away, 0.0))
		total += clampf(((home_value + away_value) * 0.5) / 35.0, 0.0, 1.0) * 4.0
	elif confederation == "CONMEBOL":
		total += _normalized_lift(ctx.get("conmebol", {}), home, away)
	elif confederation == "AFC":
		total += _normalized_lift(ctx.get("afc", {}), home, away)
	return total


static func _normalized_lift(lift: Dictionary, home: String, away: String) -> float:
	var home_value := float(lift.get(home, 0.0))
	var away_value := float(lift.get(away, 0.0))
	return clampf(((home_value + away_value) * 0.5) / 100.0, 0.0, 1.0) * 4.0


static func _pre_base(tag: String, facts: Dictionary) -> float:
	var bases := {
		"FINAL": 100.0, "SEMI-FINAL": 85.0, "GIANT-KILLING": 72.0, "DERBY": 70.0,
		"KNOCKOUT": 62.0, "RELEGATION": 60.0, "STREAK": 52.0, "HOT SEAT": 48.0,
	}
	if tag == "TITLE RACE":
		return 78.0 - minf(float(facts.get("gap", 0)), 3.0) * 1.5
	if tag == "TOP-4 CLASH":
		var highest := maxi(int(facts.get("home_pos", 0)), int(facts.get("away_pos", 0)))
		return 66.0 - float(highest) * 0.5
	if not bases.has(tag):
		return 0.0
	var value := float(bases[tag])
	if tag == "GIANT-KILLING":
		value += clampf(gap_bonus(facts), 0.0, 8.0)
	elif tag == "STREAK":
		value += clampf(float(int(facts.get("run", 0)) - 5), 0.0, 10.0) * 0.5
	elif tag == "HOT SEAT":
		value += clampf(float(facts.get("pressure", 0.0)) * 4.0, 0.0, 6.0)
	return value


static func _post_base(tag: String, facts: Dictionary) -> float:
	var bases := {
		"SHOOTOUT": 100.0, "EXTRA TIME": 92.0, "FINAL": 88.0, "UPSET": 84.0,
		"LATE WINNER": 78.0, "10-MAN WIN": 74.0, "COMEBACK": 70.0, "HAT-TRICK": 66.0,
		"NEW LEADERS": 64.0, "DERBY": 62.0, "STREAK SNAPPED": 58.0, "STREAK": 52.0,
	}
	if not bases.has(tag):
		return 0.0
	var value := float(bases[tag])
	if tag == "UPSET":
		value += clampf(gap_bonus(facts), 0.0, 8.0)
	elif tag == "LATE WINNER":
		value += (clampf(float(facts.get("minute", 0)), 85.0, 120.0) - 85.0) * 0.2
	elif tag == "HAT-TRICK":
		value += float(maxi(int(facts.get("goals", 0)) - 3, 0)) * 2.0
	elif tag == "STREAK SNAPPED" or tag == "STREAK":
		value += clampf(float(int(facts.get("run", 0)) - 5), 0.0, 10.0) * 0.4
	return value
