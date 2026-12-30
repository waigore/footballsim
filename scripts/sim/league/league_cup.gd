class_name LeagueCup
extends RefCounted


static func rules(competition_id: String) -> Dictionary:
	return CompetitionRules.rules(competition_id)


static func kind(competition_id: String) -> String:
	return CompetitionRules.kind(competition_id)


static func is_cup(competition_id: String) -> bool:
	return CompetitionRules.is_cup(competition_id)


static func is_cup_fixture(fixture: Dictionary) -> bool:
	return CompetitionRules.is_cup_fixture(fixture)


static func detail_of(save: LeagueSave, competition_id: String) -> String:
	if save == null or competition_id == "":
		return "full"
	var row := PLRepository.shared().competition(competition_id)
	var country := str(row.get("country", ""))
	if country == "":
		return "full"
	var full := save.full_actives()
	for league_id in LeagueTiers.chain(country):
		if full.has(str(league_id)):
			return "full"
	return "fast"


static func active_ids(save: LeagueSave) -> Array:
	var out: Array = []
	if not cups_enabled(save):
		return out
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		var country := str(row.get("country", ""))
		if not country_cups_enabled(save, country):
			continue
		if _active(save, cid, row, country):
			out.append(cid)
	return out


static func _active(save: LeagueSave, cup_id: String, row: Dictionary, country: String) -> bool:
	var rules: Variant = row.get("rules", {})
	var held: Dictionary = rules if rules is Dictionary else {}
	var full := save.full_actives()
	if not CupEntrantSources.sources(cup_id, held).is_empty():
		return CupEntrantSources.active(full, cup_id, held)
	for league_id in LeagueTiers.chain(country):
		if full.has(str(league_id)):
			return true
	return false


static func cups_enabled(save: LeagueSave) -> bool:
	return save != null and str(save.meta.get("cups", "off")) == "on"


static func country_cups_enabled(save: LeagueSave, country: String) -> bool:
	if not cups_enabled(save):
		return false
	var off := str(save.meta.get("cups_off", ""))
	return ("," + off + ",").find("," + country + ",") < 0


static func countries() -> Array:
	return CompetitionRules.countries()


static func rounds(competition_id: String) -> Array:
	return CompetitionRules.rounds(competition_id)


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	return CompetitionRules.round_rule(competition_id, round_id)


static func round_index(competition_id: String, round_id: String) -> int:
	return CompetitionRules.round_index(competition_id, round_id)


static func next_round(competition_id: String, round_id: String) -> String:
	return CompetitionRules.next_round(competition_id, round_id)


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueMembership.members(competition_id, round_id)


static func tier_of(club_id: String) -> int:
	var tier := LeagueTiers.tier_of(PLRepository.competition_of(club_id))
	if tier >= 0:
		return tier + 1
	return 9


static func region_of(club_id: String) -> String:
	if LeagueTieQuietCache.enabled:
		return "south"
	var club := PLRepository.shared().club(club_id)
	var region := str(club.get("region", ""))
	return region if region != "" else "south"


static func name_of(club_id: String) -> String:
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id


static func abbr_of(club_id: String) -> String:
	var found := PLRepository.shared().club_abbr(club_id)
	return found if found != "" else club_id


static func host_order(competition_id: String, round_id: String, a: String, b: String) -> Array:
	return CupHosting.host_order(competition_id, round_id, a, b)


static func is_neutral(competition_id: String, round_id: String) -> bool:
	return str(round_rule(competition_id, round_id).get("host", "draw")) == "neutral"


static func venue_of(competition_id: String, round_id: String) -> String:
	return str(round_rule(competition_id, round_id).get("venue", ""))


static func stage_of(competition_id: String) -> String:
	var open := ""
	for row in rounds(competition_id):
		var rid := str((row as Dictionary).get("id", ""))
		if not has_round(competition_id, rid):
			return open if open != "" else rid
		if not round_complete(competition_id, rid):
			return rid
		open = rid
	return open


static func has_round(competition_id: String, round_id: String) -> bool:
	var key := "has|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM cup_round WHERE competition_id = ? AND round_id = ?;",
		[competition_id, round_id])
	var found := not row.is_empty()
	LeagueTieQuietCache.put(key, found)
	return found


static func round_complete(competition_id: String, round_id: String) -> bool:
	var key := "complete|" + competition_id + "|" + round_id
	var cached: Variant = LeagueTieQuietCache.lookup(key)
	if cached != null:
		return bool(cached)
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ?;",
		[competition_id, round_id])
	var done := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '';", [competition_id, round_id])
	var complete := int(total.get("n", 0)) > 0 \
		and int(done.get("n", 0)) == int(total.get("n", 0))
	LeagueTieQuietCache.put(key, complete)
	return complete
