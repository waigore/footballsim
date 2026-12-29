class_name CompetitionProjectionDomestic
extends RefCounted


const PLAYOFF_ENTRY := {
	"segunda_four_two_leg": "SEMI-FINALS",
	"primera_fed_eight": "QUARTER-FINALS",
	"segunda_fed_twenty": "QUARTER-FINALS",
	"serie_b_six": "PRELIMINARY ROUND",
	"serie_c_twelve": "ROUND 1",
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
	var parent_tiers := {}
	if LeagueTiers.country_of(competition_id) == "Italy" and LeagueGroups.grouped(rules) \
			and season != null and season.save != null:
		parent_tiers = LeagueItalyPyramid.parent_tiers(season, season.save.actives)
	var plan := promotion_plan(rules, rows, competition_id, parent_tiers)
	var size: int = int(rules.get("clubs", rows.size())) if LeagueGroups.grouped(rules) \
		else rows.size()
	var context := _outcome_context(season, competition_id, rules, size, plan, parent_tiers)
	var out: Array = []
	for index in range(rows.size()):
		out.append(_banded_row(rows[index], index, context))
	return out


static func _outcome_context(season: LeagueSeason, competition_id: String, rules: Dictionary,
		size: int, plan: Dictionary, parent_tiers: Dictionary) -> Dictionary:
	var lower := LeagueTiers.below(competition_id)
	var linked: bool = lower != "" and season != null and season.save != null \
		and season.save.actives.has(lower)
	var above := LeagueTiers.above(competition_id)
	var above_table: Array = []
	var above_rules := {}
	if above != "" and season != null and season.save != null \
			and season.save.actives.has(above):
		above_table = CompetitionProjectionTables.table(season, above)
		above_rules = season.save.rules_for(above)
	return {
		"automatic": plan["automatic"],
		"playoff": plan["playoff"],
		"last_by_group": plan["last_by_group"],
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
		"above_down": int(above_rules.get("relegation_places", 0)),
		"above_playout": int(above_rules.get("playout_places", 0)),
		"italy": LeagueTiers.country_of(competition_id) == "Italy",
		"parent_tiers": parent_tiers,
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
	_classify(entry, row, context)
	return entry


static func _classify(entry: Dictionary, row: Dictionary, context: Dictionary) -> void:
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
	elif _filial_skipped(entry, context):
		_filial_fill(entry, row, context)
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
	var drop := cohabitation(row, str(context["above"]), context["above_table"],
		int(context["above_down"]), int(context["above_playout"]))
	if drop != "":
		fill(entry, "cohabitation", "COHABITATION DROP",
			"SENIOR CLUB %s IS IN THE RELEGATION ZONE ABOVE" % drop)


static func _filial_skipped(entry: Dictionary, context: Dictionary) -> bool:
	var at := int(entry["position"])
	return bool(entry["filial"]) \
		and at <= int((context["last_by_group"] as Dictionary).get(str(entry["group"]), 0))


static func _filial_fill(entry: Dictionary, row: Dictionary, context: Dictionary) -> void:
	if not bool(context["italy"]):
		fill(entry, "filial", "FILIAL · NO PROMOTION",
			"FILIAL SKIPPED, THE PLACE PASSES TO THE NEXT ELIGIBLE CLUB")
		return
	var senior := str(row.get("club_reserve_of", ""))
	var parent_tier := str((context["parent_tiers"] as Dictionary).get(senior, ""))
	fill(entry, "filial", "U23 · NO PROMOTION",
		LeagueItalyPyramid.promotion_block_reason(str(entry["club_id"]), parent_tier))


static func fill(entry: Dictionary, band: String, label: String, reason: String) -> void:
	entry["band"] = band
	entry["label"] = label
	entry["reason"] = reason


static func promotion_plan(rules: Dictionary, rows: Array,
		competition_id: String = "", parent_tiers: Dictionary = {}) -> Dictionary:
	if LeagueGroups.grouped(rules):
		return _grouped_plan(rules, rows, competition_id, parent_tiers)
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
	var last_by_group := {}
	_note_last(rows, automatic_indexes, last_by_group)
	_note_last(rows, playoff_indexes, last_by_group)
	return {"automatic": automatic, "playoff": playoff,
		"last_by_group": last_by_group, "window": up + up_playoff}


static func _grouped_plan(rules: Dictionary, rows: Array,
		competition_id: String, parent_tiers: Dictionary = {}) -> Dictionary:
	var up := int(rules.get("promotion_places", 0))
	var up_playoff := int(rules.get("promotion_playoff_places", 0))
	var italy := LeagueTiers.country_of(competition_id) == "Italy"
	var target := LeagueTiers.above(competition_id)
	var groups: Array = []
	for raw in rows:
		var group := str((raw as Dictionary).get("group", ""))
		if not groups.has(group):
			groups.append(group)
	var automatic: Array = []
	var playoff: Array = []
	var last_by_group := {}
	for group in groups:
		var eligible: Array = []
		for index in range(rows.size()):
			var row: Dictionary = rows[index]
			if str(row.get("group", "")) != str(group):
				continue
			var club := str(row.get("club_id", ""))
			if italy:
				var senior := str(row.get("club_reserve_of", ""))
				var parent_tier: String = str(parent_tiers.get(senior, "")) \
					if senior != "" else ""
				if not LeagueItalyPyramid.eligible(club, target, parent_tier):
					continue
			elif is_filial(row):
				continue
			eligible.append(index)
		var auto_indexes: Array = eligible.slice(0, up)
		var playoff_indexes: Array = []
		if playoff_open(rules, rows):
			playoff_indexes = eligible.slice(up, up + up_playoff)
		automatic.append_array(club_ids(rows, auto_indexes))
		playoff.append_array(club_ids(rows, playoff_indexes))
		_note_last(rows, auto_indexes, last_by_group)
		_note_last(rows, playoff_indexes, last_by_group)
	return {"automatic": automatic, "playoff": playoff,
		"last_by_group": last_by_group, "window": up + up_playoff}


static func _note_last(rows: Array, indexes: Array, out: Dictionary) -> void:
	for raw in indexes:
		var index := int(raw)
		var row: Dictionary = rows[index]
		var group := str(row.get("group", ""))
		var position := int(row.get("position", index + 1))
		out[group] = maxi(int(out.get(group, 0)), position)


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


static func cohabitation(row: Dictionary, above: String, table: Array, down: int,
		playout: int = 0) -> String:
	var senior := str(row.get("club_reserve_of", ""))
	if senior == "" or above == "" or down + playout <= 0 or table.is_empty():
		return ""
	var zone := down + playout
	for raw in table:
		var entry: Dictionary = raw
		if str(entry.get("club_id", "")) != senior:
			continue
		var position := int(entry.get("position", 0))
		if position <= 0:
			return ""
		var size := table.size()
		var group := str(entry.get("group", ""))
		if group != "":
			size = 0
			for other in table:
				var other_row: Dictionary = other
				if str(other_row.get("group", "")) == group:
					size = maxi(size, int(other_row.get("position", 0)))
		if position > size - zone:
			return LeagueUefa.club_name(senior)
		return ""
	return ""


static func notes(competition_id: String, rules: Dictionary) -> Array:
	return CompetitionProjectionNotes.notes(competition_id, rules)
