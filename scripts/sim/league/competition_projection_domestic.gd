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
}

const LADDER_NOTE := "POINTS GAP / PERIOD TITLES / PROMEDIO HELD AS LIVE"


static func outcomes(season: LeagueSeason, competition_id: String, rules: Dictionary,
		rows: Array) -> Array:
	var plan := promotion_plan(rules, rows)
	var automatic: Array = plan["automatic"]
	var playoff: Array = plan["playoff"]
	var last_alloc := int(plan["last"])
	var size := rows.size()
	var down := int(rules.get("relegation_places", 0))
	var floor_places := int(rules.get("floor_places", 0))
	var playout := int(rules.get("playout_places", 0))
	var barrage := int(rules.get("relegation_playoff_places", 0))
	var permanence := int(rules.get("permanence_places", 0))
	var lower := LeagueTiers.below(competition_id)
	var linked: bool = lower != "" and season != null and season.save != null \
		and season.save.actives.has(lower)
	var above := LeagueTiers.above(competition_id)
	var above_table: Array = []
	if above != "" and season != null and season.save != null \
			and season.save.actives.has(above):
		above_table = CompetitionProjectionTables.table(season, above)
	var out: Array = []
	for index in range(size):
		var row: Dictionary = rows[index]
		var club_id := str(row.get("club_id", ""))
		var at := int(row.get("position", index + 1))
		var filial := is_filial(row)
		var entry := {
			"club_id": club_id,
			"position": at,
			"group": str(row.get("group", "")),
			"filial": filial,
			"band": "",
			"label": "",
			"reason": "",
			"provisional": false,
		}
		if permanence > 0 and at > size - permanence:
			fill(entry, "permanence", "PERMANENCE PLAY-OUT",
				"13TH-PLACED CLUBS COMPARE ACROSS ALL GROUPS")
		elif automatic.has(club_id):
			fill(entry, "promotion", "PROMOTED",
				"%d AUTOMATIC PROMOTION PLACE%s" % [automatic.size(),
					"" if automatic.size() == 1 else "S"])
		elif playoff.has(club_id):
			fill(entry, "playoff", "PROMOTION PLAY-OFF · " + entry_label(rules),
				"%d-PLACE BRACKET, PROJECTED AS ENTRY ONLY" % playoff.size())
		elif filial and index <= last_alloc:
			fill(entry, "filial", "FILIAL · NO PROMOTION",
				"FILIAL SKIPPED, THE PLACE PASSES TO THE NEXT ELIGIBLE CLUB")
		elif down > 0 and at > size - down:
			fill(entry, "relegation",
				"RELEGATED" if linked else "RELEGATED · LINKED TIER INACTIVE",
				"BOTTOM %d" % down if linked else "%s INACTIVE, NO SWAP" % lower)
			entry["provisional"] = not linked
		elif floor_places > 0 and at > size - floor_places:
			if linked:
				fill(entry, "relegation", "FLOOR · RELEGATED",
					"BOTTOM %d" % floor_places)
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
		var drop := cohabitation(row, above, above_table,
			int(rules.get("relegation_places", 0)))
		if drop != "":
			fill(entry, "cohabitation", "COHABITATION DROP",
				"SENIOR CLUB %s IS IN THE RELEGATION ZONE ABOVE" % drop)
		out.append(entry)
	return out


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
	var out: Array = []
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
	if LeagueTiers.below(competition_id) != "":
		out.append("RELEGATION HANDS THE BOTTOM PLACES TO %s"
			% LeagueTiers.below(competition_id))
	return out
