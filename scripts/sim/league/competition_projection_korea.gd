class_name CompetitionProjectionKorea
extends RefCounted


const LEAGUE := "KL1"
const SECOND := "KL2"
const KOREA_CUP := "KORC"
const BANNER := "ASIAN PLACES ARE DISPLAY ONLY · NO AFC COMPETITION IS PLAYED"
const TIEBREAK := [
	"K LEAGUE · GOALS SCORED BEFORE GOAL DIFFERENCE, THEN WINS",
	"HEAD-TO-HEAD ONLY ONCE EVERY TIED PAIR HAS MET EQUALLY HOME AND AWAY",
	"CALENDAR-YEAR SEASON · FEBRUARY TO NOVEMBER · ROLLS IN DECEMBER",
]


static func applies(competition_id: String) -> bool:
	return competition_id == LEAGUE


static func rule_notes(competition_id: String, rules: Dictionary) -> Array:
	if competition_id != LEAGUE and competition_id != SECOND:
		return []
	var out: Array = TIEBREAK.duplicate()
	var after := int(rules.get("split_after", 0))
	var half := int(rules.get("split_size", 6))
	var clubs := int(rules.get("clubs", half * 2))
	if after > 0:
		out.append("FINAL A 1ST–%s / FINAL B %s–%s AFTER MD %d · ALL POINTS CARRY"
			% [ordinal(half), ordinal(half + 1), ordinal(clubs), after])
		out.append("NO CLUB CROSSES THE SPLIT · FINAL B DECIDES %s AND %s"
			% [ordinal(clubs - 1), ordinal(clubs)])
	var barrage := int(rules.get("relegation_playoff_places", 0))
	if barrage > 0:
		out.append("%s GOES DOWN · %s AND %s PLAY K LEAGUE 2 OVER TWO LEGS" % [ordinal(clubs),
			ordinal(clubs - barrage), ordinal(clubs - 1)])
	var raw: Variant = rules.get("playoff", {})
	var plan: Dictionary = raw if raw is Dictionary else {}
	out.append_array(ladder_notes(plan.get("ladder", {})))
	out.append_array(cross_notes(plan.get("cross_tier", {})))
	return out


static func ladder_notes(ladder: Dictionary) -> Array:
	var pairs: Array = ladder.get("pairs", [])
	if pairs.is_empty():
		return []
	var parts: Array = []
	for pair in pairs:
		parts.append("%s V %s" % [seed_name((pair as Array)[0], "WINNER"),
			seed_name((pair as Array)[1], "WINNER")])
	return ["PLAY-OFFS · %s · ONE LEG AT THE HIGHER SEED" % ", ".join(PackedStringArray(parts)),
		"LEVEL AFTER 90' → HIGHER SEED · NO EXTRA TIME OR PENALTIES"]


static func cross_notes(cross: Dictionary) -> Array:
	var ties: Array = cross.get("ties", [])
	if ties.is_empty():
		return []
	var parts: Array = []
	for pair in ties:
		parts.append("K1 %s V %s" % [ordinal(int((pair as Array)[0])),
			seed_name((pair as Array)[1], "PLAY-OFF WINNER")])
	return ["PROMOTION-RELEGATION · %s" % " · ".join(PackedStringArray(parts)),
		"%d LEGS · %s · EXTRA TIME THEN PENALTIES · FOREIGN CAP %d BOTH SIDES" % [
			int(cross.get("legs", 2)),
			"AWAY GOALS COUNT" if bool(cross.get("away_goals", false)) else "NO AWAY GOALS",
			int(cross.get("foreign_cap", KoreaPlayoff.CROSS_CAP))]]


static func seed_name(ref: Variant, winner: String) -> String:
	var key := str(ref)
	if key.is_valid_int():
		return ordinal(int(key))
	return winner


static func slots(rules: Dictionary) -> Vector2i:
	var raw: Variant = rules.get("afc", {})
	var afc: Dictionary = raw if raw is Dictionary else {}
	return Vector2i(int(afc.get("ACLE", 2)), int(afc.get("ACLE PS", 1)))


static func entries(season: LeagueSeason, rows: Array) -> Dictionary:
	var band := slots(season.save.rules_for(LEAGUE) if season != null else {})
	var order: Array = rows.map(func(row: Dictionary) -> String: return str(row.get("club_id", "")))
	var out: Dictionary = {}
	for place in range(mini(band.x + band.y, order.size())):
		var stage := "LS" if place < band.x else "PS"
		out[order[place]] = {"comp": "ACLE", "round": stage, "kind": "afc", "provisional": false,
			"round_label": "LEAGUE STAGE" if place < band.x else "PRELIMINARY STAGE / ACL2",
			"reason": "K LEAGUE 1 TOP %d" % band.x if place < band.x
				else "K LEAGUE 1 %s · A DEFEAT DROPS TO ACL TWO" % ordinal(place + 1)}
	var acl_two := acl_two_club(order, band.x + band.y, cup_running(season), cup_holder(season))
	if acl_two != "" and not out.has(acl_two):
		out[acl_two] = {"comp": "ACL2", "round": "GS", "round_label": "GROUP STAGE",
			"kind": "afc", "provisional": false,
			"reason": "KOREA CUP WINNER" if acl_two == cup_holder(season)
				else "PASSED DOWN THE TABLE"}
	return out


static func acl_two_club(order: Array, seeded: int, running: bool, holder: String) -> String:
	var next_place := str(order[seeded]) if order.size() > seeded else ""
	if not running:
		return next_place
	if holder == "":
		return ""
	return next_place if order.slice(0, seeded).has(holder) else holder


static func cup_running(season: LeagueSeason) -> bool:
	return season != null and LeagueCupActive.ids(season.save).has(KOREA_CUP)


static func cup_holder(season: LeagueSeason) -> String:
	if not cup_running(season):
		return ""
	return LeagueCupState.winner(KOREA_CUP)


static func notes(season: LeagueSeason, rows: Array) -> Array:
	var band := slots(season.save.rules_for(LEAGUE) if season != null else {})
	var out: Array = [BANNER]
	if not cup_running(season):
		out.append("KOREA CUP OFF · ACL TWO PASSES TO K LEAGUE 1 %s"
			% ordinal(band.x + band.y + 1))
	elif cup_holder(season) == "":
		out.append("ACL TWO · KOREA CUP WINNER TO BE DECIDED")
	elif rows.filter(func(row: Dictionary) -> bool:
			return str(row.get("club_id", "")) == cup_holder(season)).is_empty():
		out.append("ACL TWO · %s · KOREA CUP WINNER" % LeagueUefa.club_name(cup_holder(season)))
	return out


static func ordinal(place: int) -> String:
	var tail := "TH"
	if place % 100 < 11 or place % 100 > 13:
		tail = {1: "ST", 2: "ND", 3: "RD"}.get(place % 10, "TH")
	return "%d%s" % [place, tail]
