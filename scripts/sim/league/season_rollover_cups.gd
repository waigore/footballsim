class_name SeasonRolloverCups
extends RefCounted


static func winners() -> Dictionary:
	var out := _cup_places(true)
	var active := LeagueSeason.active
	if active != null:
		out.merge(EuropePlayoffs.winners(SeasonSettle.stored_payload(active)), true)
	return out


static func runners() -> Dictionary:
	return _cup_places(false)


static func _cup_places(winner: bool) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		if not LeagueCup.is_cup(competition_id) \
				and not LeagueConmebol.IDS.has(competition_id):
			continue
		var club := LeagueCupState.winner(competition_id) if winner \
			else LeagueCupState.runner_up(competition_id)
		if club != "":
			out[competition_id] = club
	return out


static func rebuild_pools(season: LeagueSeason, hemisphere: String, played_index: int,
		winners: Dictionary, runners: Dictionary) -> Variant:
	if hemisphere == "":
		var pools: Variant = LeagueCupPools.rebuild(season, played_index, winners, runners)
		CustomCompetitionCups.refill_after_rollover(season.save, played_index, winners,
			runners)
		for country in ["Turkey", "Australia", "Japan", "South Korea"]:
			CountryCupPools.rebuild(season, country, played_index, winners, runners)
		return pools
	if hemisphere == SeasonHemisphere.EUROPE:
		var written := int(LeagueCupPools.rebuild(season, played_index, winners, runners,
			hemisphere).get("written", 0))
		CustomCompetitionCups.refill_after_rollover(season.save, played_index, winners,
			runners)
		for country in ["Turkey", "Japan"]:
			written += int(CountryCupPools.rebuild(season, country, played_index, winners,
				runners).get("written", 0))
		return written
	if hemisphere == SeasonHemisphere.SOUTH_AMERICA:
		var sourced := LeagueCupPools.rebuild_sourced(season, hemisphere, played_index,
			winners)
		CustomCompetitionCups.refill_after_rollover(season.save, played_index, winners,
			runners)
		return (sourced.get("entries", {}) as Dictionary).size()
	if hemisphere == SeasonHemisphere.AUSTRALIA:
		return int(CountryCupPools.rebuild(season, "Australia", played_index, winners,
			runners).get("ok", false))
	if hemisphere == SeasonHemisphere.KOREA:
		return int(CountryCupPools.rebuild(season, "South Korea", played_index, winners,
			runners).get("ok", false))
	return 0


static func record_honours(season_index: int, winners: Dictionary, runners: Dictionary,
		cups: Array) -> int:
	var binds: Array = []
	for raw in cups:
		var competition_id := str(raw)
		var winner := str(winners.get(competition_id, ""))
		if competition_id == "" or winner == "":
			continue
		binds.append([season_index, competition_id, winner,
			str(runners.get(competition_id, ""))])
	if binds.is_empty():
		return 0
	PLDatabase.update_many(
		"INSERT OR REPLACE INTO cup_honours (season_index, competition_id, "
		+ "winner_club_id, runner_up_club_id) VALUES (?, ?, ?, ?);", binds)
	return binds.size()


static func prepare(season: LeagueSeason, hemisphere: String, label: String) -> void:
	if LeagueAfcDraw.CLOSING.has(hemisphere):
		LeagueMembership.clear_drops()
	else:
		LeagueMembership.clear_drops([LeagueAfc.ELITE, LeagueAfc.TWO])
	if hemisphere != "":
		restart_cups(season, hemisphere, label)


static func restart_cups(season: LeagueSeason, hemisphere: String, label: String) -> int:
	var ids := SeasonHemisphere.cups(season, hemisphere)
	if ids.is_empty():
		return 0
	var binds: Array = []
	for cid in ids:
		_shift_rules(str(cid), label)
		binds.append([str(cid)])
	SeasonArchive.clear_match_events(ids)
	PLDatabase.update_many(
		"DELETE FROM job_fixture_stat WHERE fixture_id IN (SELECT id FROM league_fixture "
		+ "WHERE competition_id = ?);", binds)
	for table in ["cup_tie", "cup_round", "league_fixture", "league_table",
			"league_discipline"]:
		PLDatabase.update_many("DELETE FROM %s WHERE competition_id = ?;" % table, binds)
	PLRepository.shared().invalidate()
	return ids.size()


static func _shift_rules(competition_id: String, label: String) -> void:
	var comp := PLRepository.shared().competition(competition_id)
	var stored: Variant = comp.get("rules", {})
	if not stored is Dictionary or (stored as Dictionary).is_empty():
		return
	var rules: Dictionary = (stored as Dictionary).duplicate(true)
	for key in ["season_start", "season_end"]:
		if rules.has(key):
			rules[key] = _add_year(str(rules[key]))
	var rounds: Array = rules.get("rounds", [])
	for row in rounds:
		if not row is Dictionary:
			continue
		for key in ["date", "second_leg"]:
			if (row as Dictionary).has(key):
				(row as Dictionary)[key] = _add_year(str((row as Dictionary)[key]))
	rules["rounds"] = rounds
	PLDatabase.execute(
		"UPDATE competition SET season_label = ?, rules = ? WHERE id = ?;",
		[label, JSON.stringify(rules), competition_id])


static func _add_year(value: String) -> String:
	var parts := value.substr(0, 10).split("-")
	if parts.size() < 3:
		return value
	var year := int(parts[0]) + 1
	var month := int(parts[1])
	var day := int(parts[2])
	var leap := year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	var limit := 31
	if month == 2:
		limit = 29 if leap else 28
	elif month == 4 or month == 6 or month == 9 or month == 11:
		limit = 30
	return "%04d-%02d-%02d" % [year, month, mini(day, limit)]
