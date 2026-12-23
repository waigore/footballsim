class_name SeasonRolloverCups
extends RefCounted


static func winners() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		if not LeagueCup.is_cup(competition_id):
			continue
		var winner := LeagueCupState.winner(competition_id)
		if winner != "":
			out[competition_id] = winner
	var active := LeagueSeason.active
	if active != null:
		out.merge(EuropePlayoffs.winners(SeasonSettle.stored_payload(active)), true)
	return out


static func runners() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		if not LeagueCup.is_cup(competition_id):
			continue
		var runner := LeagueCupState.runner_up(competition_id)
		if runner != "":
			out[competition_id] = runner
	return out


static func rebuild_pools(season: LeagueSeason, hemisphere: String, played_index: int,
		winners: Dictionary, runners: Dictionary) -> Variant:
	if hemisphere == "":
		var pools: Variant = LeagueCupPools.rebuild(season, played_index, winners, runners)
		TurkeyCupPools.rebuild(season, played_index, winners, runners)
		CountryCupPools.rebuild(season, "Australia", played_index, winners, runners)
		CountryCupPools.rebuild(season, "Japan", played_index, winners, runners)
		CountryCupPools.rebuild(season, "South Korea", played_index, winners, runners)
		return pools
	if hemisphere == SeasonHemisphere.EUROPE:
		var written := int(LeagueCupPools.rebuild(season, played_index, winners, runners)
			.get("written", 0))
		written += int(TurkeyCupPools.rebuild(season, played_index, winners, runners)
			.get("written", 0))
		written += int(CountryCupPools.rebuild(season, "Japan", played_index, winners,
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
	PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%';")
	if hemisphere != "":
		SeasonHemisphereRollover.restart_cups(season, hemisphere, label)
