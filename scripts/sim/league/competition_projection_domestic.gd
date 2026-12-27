class_name CompetitionProjectionDomestic
extends RefCounted


const PLAYOFF_ENTRY := {
	"segunda_four_two_leg": "SEMI-FINALS",
	"primera_fed_eight": "QUARTER-FINALS",
	"segunda_fed_twenty": "QUARTER-FINALS",
	"serie_b_six": "PRELIMINARY ROUND",
	"six_two_leg": "SEMI-FINALS",
	"six_one_leg": "SEMI-FINALS",
	"four_two_leg": "SEMI-FINALS",
	"dutch_nacompetitie": "QUARTER-FINALS",
	"french_ligue2_ladder": "BARRAGE",
	"portugal_playoff": "SEMI-FINALS",
	"belgium_playoff": "SEMI-FINALS",
	"argentina_apd": "ZONE TABLE",
	"argentina_apn": "REDUCIDO",
	"turkey_playoff": "QUARTER-FINALS",
	"czech_barrage": "BARRAGE",
	"norway_step_ladder": "ROUND 1",
	"poland_pl1": "SEMI-FINALS",
	"sweden_playoff": "TWO-STAGE PLAY-OFF",
	"korea_playoff": "PLAY-OFFS",
	"japan_playoff": "SEMI-FINALS",
	"scottish_lower_playoff": "SEMI-FINALS",
	"swiss_barrage": "BARRAGE",
}

const LADDER_NOTE := "POINTS GAP / PERIOD TITLES / PROMEDIO HELD AS LIVE"


static func outcomes(season: LeagueSeason, competition_id: String, rules: Dictionary,
		rows: Array) -> Array:
	var plan := promotion_plan(rules, rows)
	var context := _outcome_context(season, competition_id, rules, rows.size(), plan)
	var out: Array = []
	for index in range(rows.size()):
		out.append(_banded_row(rows[index], index, context))
	return out


static func _outcome_context(season: LeagueSeason, competition_id: String, rules: Dictionary,
		size: int, plan: Dictionary) -> Dictionary:
	var lower := LeagueTiers.below(competition_id)
	var linked: bool = lower != "" and season != null and season.save != null \
		and season.save.actives.has(lower)
	var above := LeagueTiers.above(competition_id)
	var above_table: Array = []
	if above != "" and season != null and season.save != null \
			and season.save.actives.has(above):
		above_table = CompetitionProjectionTables.table(season, above)
	return {
		"automatic": plan["automatic"],
		"playoff": plan["playoff"],
		"last": int(plan["last"]),
		"entry_label": entry_label(rules),
		"size": size,
		"down": int(rules.get("relegation_places", 0)),
		"floor_places": int(rules.get("floor_places", 0)),
		"playout": int(rules.get("playout_places", 0)),
		"barrage": int(rules.get("relegation_playoff_places", 0)),
		"permanence": int(rules.get("permanence_places", 0)),
		"lower": lower,
		"linked": linked,
		"above": above,
		"above_table": above_table,
	}


static func _banded_row(row: Dictionary, index: int, context: Dictionary) -> Dictionary:
	var entry := {
		"club_id": str(row.get("club_id", "")),
		"position": int(row.get("position", index + 1)),
		"group": str(row.get("group", "")),
		"filial": is_filial(row),
		"band": "",
		"label": "",
		"reason": "",
		"provisional": false,
	}
	_classify(entry, row, index, context)
	return entry


static func _classify(entry: Dictionary, row: Dictionary, index: int,
		context: Dictionary) -> void:
	var club_id := str(entry["club_id"])
	var at := int(entry["position"])
	var size := int(context["size"])
	var down := int(context["down"])
	var permanence := int(context["permanence"])
	var floor_places := int(context["floor_places"])
	var playout := int(context["playout"])
	var barrage := int(context["barrage"])
	var linked := bool(context["linked"])
	var lower := str(context["lower"])
	var automatic: Array = context["automatic"]
	var playoff: Array = context["playoff"]
	if permanence > 0 and at > size - permanence:
		fill(entry, "permanence", "PERMANENCE PLAY-OUT",
			"13TH-PLACED CLUBS COMPARE ACROSS ALL GROUPS")
	elif automatic.has(club_id):
		fill(entry, "promotion", "PROMOTED",
			"%d AUTOMATIC PROMOTION PLACE%s" % [automatic.size(),
				"" if automatic.size() == 1 else "S"])
	elif playoff.has(club_id):
		fill(entry, "playoff", "PROMOTION PLAY-OFF · " + str(context["entry_label"]),
			"%d-PLACE BRACKET, PROJECTED AS ENTRY ONLY" % playoff.size())
	elif bool(entry["filial"]) and index <= int(context["last"]):
		fill(entry, "filial", "FILIAL · NO PROMOTION",
			"FILIAL SKIPPED, THE PLACE PASSES TO THE NEXT ELIGIBLE CLUB")
	elif down > 0 and at > size - down:
		fill(entry, "relegation",
			"RELEGATED" if linked else "RELEGATED · LINKED TIER INACTIVE",
			"BOTTOM %d" % down if linked else "%s INACTIVE, NO SWAP" % lower)
		entry["provisional"] = not linked
	elif floor_places > 0 and at > size - floor_places:
		if linked:
			fill(entry, "relegation", "FLOOR · RELEGATED", "BOTTOM %d" % floor_places)
		elif lower == "":
			fill(entry, "relegation", "RELEGATED",
				"BOTTOM %d · NO LOWER TIER IN PLAY" % floor_places)
		else:
			fill(entry, "relegation", "FLOOR · LINKED TIER INACTIVE",
				"%s INACTIVE" % lower)
		entry["provisional"] = not linked and lower != ""
	elif playout > 0 and at > size - down - playout:
		fill(entry, "playout", "PLAY-OUT",
			"%d-PLACE PLAY-OUT, PROJECTED AS ENTRY ONLY" % playout)
	elif barrage > 0 and at > size - down - barrage:
		fill(entry, "barrage", "RELEGATION BARRAGE",
			"%d-PLACE BARRAGE, PROJECTED AS ENTRY ONLY" % barrage)
		if not linked and lower != "":
			entry["provisional"] = true
			entry["reason"] = "%d-PLACE BARRAGE · LINKED TIER INACTIVE" % barrage
	var drop := cohabitation(row, str(context["above"]), context["above_table"], down)
	if drop != "":
		fill(entry, "cohabitation", "COHABITATION DROP",
			"SENIOR CLUB %s IS IN THE RELEGATION ZONE ABOVE" % drop)


static func fill(entry: Dictionary, band: String, label: String, reason: String) -> void:
	entry["band"] = band
	entry["label"] = label
	entry["reason"] = reason


static func promotion_plan(rules: Dictionary, rows: Array) -> Dictionary:
	var up := int(rules.get("promotion_places", 0))
	var up_playoff := int(rules.get("promotion_playoff_places", 0))
	var eligible: Array = []
	for index in range(rows.size()):
		if is_filial(rows[index]):
			continue
		eligible.append(index)
	var automatic_indexes: Array = eligible.slice(0, up)
	var playoff_indexes: Array = []
	if playoff_open(rules, rows):
		playoff_indexes = eligible.slice(up, up + up_playoff)
	var automatic := club_ids(rows, automatic_indexes)
	var playoff := club_ids(rows, playoff_indexes)
	var last := -1
	if not automatic_indexes.is_empty():
		last = int(automatic_indexes[automatic_indexes.size() - 1])
	if not playoff_indexes.is_empty():
		last = maxi(last, int(playoff_indexes[playoff_indexes.size() - 1]))
	return {"automatic": automatic, "playoff": playoff, "last": last,
		"window": up + up_playoff}


static func club_ids(rows: Array, indexes: Array) -> Array:
	var out: Array = []
	for index in indexes:
		out.append(str((rows[int(index)] as Dictionary).get("club_id", "")))
	return out


static func playoff_open(rules: Dictionary, rows: Array) -> bool:
	var gap := int(rules.get("promotion_skip_gap", 0))
	var at := int(rules.get("promotion_places", 0))
	if gap <= 0 or rows.size() <= at + 1:
		return true
	return int((rows[at] as Dictionary).get("points", 0)) \
		- int((rows[at + 1] as Dictionary).get("points", 0)) < gap


static func eligible_positions(rows: Array, count: int, from: int) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	for index in range(from, rows.size()):
		if out.size() >= count:
			break
		var row: Dictionary = rows[index]
		if is_filial(row):
			continue
		out.append(str(row.get("club_id", "")))
	return out


static func is_filial(row: Dictionary) -> bool:
	if bool(row.get("filial", false)):
		return true
	return str(row.get("club_reserve_of", "")) != ""


static func entry_label(rules: Dictionary) -> String:
	var format := str(rules.get("playoff_format", ""))
	return str(PLAYOFF_ENTRY.get(format, "BRACKET"))


static func cohabitation(row: Dictionary, above: String, table: Array, down: int) -> String:
	var senior := str(row.get("club_reserve_of", ""))
	if senior == "" or above == "" or down <= 0 or table.is_empty():
		return ""
	for index in range(maxi(0, table.size() - down), table.size()):
		if str((table[index] as Dictionary).get("club_id", "")) == senior:
			return LeagueUefa.club_name(senior)
	return ""


static func notes(competition_id: String, rules: Dictionary) -> Array:
	var out: Array = CompetitionProjectionKorea.rule_notes(competition_id, rules)
	if int(rules.get("promotion_skip_gap", 0)) > 0:
		out.append("SERIE B · A %d-POINT GAP SKIPS THE PLAY-OFFS"
			% int(rules["promotion_skip_gap"]))
	if str(rules.get("period_rounds", "")) != "":
		out.append("EERSTE DIVISIE · FOUR PERIOD TITLES SETTLE THE PLAY-OFF FIELD")
	if int(rules.get("promedio_years", 0)) > 0:
		out.append("PRIMERA DIVISIÓN · ANNUAL TABLE PLUS %d-YEAR PROMEDIO"
			% int(rules["promedio_years"]))
	if int(rules.get("groups", 1)) > 1:
		out.append("GROUPED TIER · WHAT-IF MOVES THE CLUB INSIDE ITS OWN GROUP")
	if int(rules.get("permanence_places", 0)) > 0:
		out.append("LL4 · 13TH-PLACED CLUBS INTO A FIVE-GROUP PERMANENCE PLAY-OUT")
	if LeagueTiers.country_of(competition_id) == "Turkey":
		out.append("TFF ART. 9 HEAD-TO-HEAD · NO DECIDER MATCH")
		if str(rules.get("playoff_format", "")) == "turkey_playoff":
			out.append("1. LIG · 3RD–7TH LADDER · FINAL AT ATATÜRK OLYMPIC STADIUM")
	if LeagueTiers.country_of(competition_id) == "Norway":
		out.append("NFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD")
		out.append("CALENDAR-YEAR SEASON · MARCH TO NOVEMBER · ROLLS IN DECEMBER")
		if str(rules.get("playoff_format", "")) == "norway_step_ladder":
			out.append("OBOS-LIGAEN · 3RD–6TH STEP LADDER (5V6 → 4TH → 3RD) "
				+ "· WINNER MEETS ELITESERIEN 14TH OVER TWO LEGS")
	if LeagueTiers.country_of(competition_id) == "Sweden":
		out.append("SVFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD")
		out.append("CALENDAR-YEAR SEASON · APRIL TO NOVEMBER · ROLLS IN DECEMBER")
		out.append("SVFF HEMMAFOSTRADE · MATCHDAY SQUAD MIN 50% HOMEGROWN "
			+ "· MAX 9 NON-HOMEGROWN")
		if competition_id == "ASV":
			out.append("ALLSVENSKAN 14TH PLAYS THE SUPERETTAN PLAY-OFF WINNER OVER TWO LEGS")
		if str(rules.get("playoff_format", "")) == "sweden_playoff":
			out.append("SUPERETTAN · 3RD V 4TH PRELIMINARY → ALLSVENSKAN 14TH FINAL "
				+ "· BOTH TWO-LEGGED")
	if LeagueTiers.country_of(competition_id) == "Poland":
		out.append("PZPN HEAD-TO-HEAD · NO DECIDER MATCH")
		if str(rules.get("playoff_format", "")) == PolishPlayoff.FORMAT:
			out.append("I LIGA · 3RD–6TH SINGLE-LEG PLAY-OFFS · HIGHER SEED HOSTS")
	if LeagueTiers.country_of(competition_id) == "Scotland":
		if str(rules.get("playoff_format", "")) == LeagueLadderPlayoff.SCOTTISH:
			out.append("SPFL PLAY-OFF LADDER · 2ND–4TH · FINAL VS PREMIERSHIP 11TH")
		if competition_id in ["SCH", "SL1", "SL2"]:
			out.append("SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS")
			out.append("SPFL LOWER PLAY-OFF · LOWER WINNER SWAPS WITH UPPER 9TH")
		if competition_id == "SL2":
			out.append("SPFL LEAGUE TWO · CLOSED FLOOR OF 1")
	out.append_array(CompetitionProjectionJapan.rule_notes(competition_id, rules))
	var gap := FixtureBreak.span(rules)
	if not gap.is_empty():
		out.append("WINTER BREAK · %s – %s · NO LEAGUE FIXTURES" % [
			FixtureCalendar.day_label(str(gap[0])), FixtureCalendar.day_label(str(gap[1]))])
	if bool(rules.get("closed", false)):
		out.append("CLOSED LEAGUE · NO PROMOTION OR RELEGATION")
	if LeagueTiers.country_of(competition_id) == "Denmark":
		out.append("6/6 FULL-POINTS SPLIT AFTER M22")
	if LeagueTiers.country_of(competition_id) == "Switzerland":
		if int(rules.get("split_after", 0)) > 0:
			out.append("6/6 FULL-POINTS SPLIT AFTER M33")
			out.append("CHAMPIONSHIP GROUP 1–6 · RELEGATION GROUP 7–12 "
				+ "· BAND-LOCKED FINAL ORDER")
		if str(rules.get("playoff_format", "")) == SwissBarrage.FORMAT:
			out.append("SWISS BARRAGE · SSL 11TH v SCL 2ND · TWO LEGS")
			out.append("SCL 2ND HOSTS LEG 1 · SSL 11TH HOSTS LEG 2")
		if competition_id == "SSL":
			out.append("FC VADUZ (LIE) EXCLUDED FROM SWISS UEFA PLACES · PLACE PASSES DOWN")
			out.append("11TH PLAYS THE BARRAGE OVER TWO LEGS AGAINST SCL 2ND")
		if competition_id == "SCL":
			out.append("10TH READS RELEGATED · CLOSED FLOOR OF 1 · NO LOWER LEAGUE SWAP")
		out.append("FC VADUZ (LIE) · NOT ELIGIBLE FOR THE SWISS CUP OR SWISS UEFA "
			+ "PLACES · UEFA PATH IS THE LIECHTENSTEIN CUP (UECL Q2MP)")
		out.append("SWISS CUP · 64 CLUBS · NO SUPER CUP")
	if LeagueTiers.below(competition_id) != "":
		if LeagueTiers.country_of(competition_id) == "Denmark":
			out.append("2 RELEGATED TO %s" % LeagueTiers.below(competition_id))
		else:
			out.append("RELEGATION HANDS THE BOTTOM PLACES TO %s"
				% LeagueTiers.below(competition_id))
	return out
