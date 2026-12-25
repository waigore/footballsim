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
		if not LeagueCup.is_cup(competition_id):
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
		var written := int(LeagueCupPools.rebuild(season, played_index, winners, runners)
			.get("written", 0))
		CustomCompetitionCups.refill_after_rollover(season.save, played_index, winners,
			runners)
		for country in ["Turkey", "Japan"]:
			written += int(CountryCupPools.rebuild(season, country, played_index, winners,
				runners).get("written", 0))
		return written
	if hemisphere == SeasonHemisphere.AUSTRALIA:
		return int(CountryCupPools.rebuild(season, "Australia", played_index, winners,
			runners).get("ok", false))
	if hemisphere == SeasonHemisphere.KOREA:
		return int(CountryCupPools.rebuild(season, "South Korea", played_index, winners,
			runners).get("ok", false))
	return 0


static func prepare(season: LeagueSeason, hemisphere: String, label: String) -> void:
	if LeagueAfcDraw.CLOSING.has(hemisphere):
		LeagueMembership.clear_drops()
	else:
		LeagueMembership.clear_drops([LeagueAfc.ELITE, LeagueAfc.TWO])
	if hemisphere != "":
		SeasonHemisphereRollover.restart_cups(season, hemisphere, label)
