class_name CompetitionProjectionTables
extends RefCounted


static func table(season: LeagueSeason, competition_id: String) -> Array:
	if season == null or season.save == null:
		return []
	var key := CompetitionProjectionMemo.key(season, "%s|table" % competition_id)
	var found := CompetitionProjectionMemo.hit("table", key)
	if not found.is_empty():
		return found["rows"] as Array
	var out: Array = []
	if season.record != null:
		out = season.record.standings.table(competition_id)
	if out.is_empty():
		out = SeasonArchive.table(season.save.season_index(), competition_id)
	return CompetitionProjectionMemo.keep("table", key, {"rows": out})["rows"] as Array


static func association_places(season: LeagueSeason, iso: String, overrides: Dictionary) -> Array:
	var league := str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))
	if league == "":
		return []
	if season == null or season.record == null or season.save == null:
		return []
	if not season.save.actives.has(league):
		return []
	var rows: Array = table(season, league) if LeagueEuropeCalendar.live(season.save, league) \
		else LeagueEuropeCalendar.archived(league)
	var focus := str(overrides.get("club_id", ""))
	var rank := int(overrides.get("rank", 0))
	if focus != "" and rank > 0:
		rows = move(rows, focus, rank)
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary).get("club_id", "")))
	return out


static func ordered(season: LeagueSeason, competition_id: String,
		overrides: Dictionary) -> Array:
	if season == null or season.record == null:
		return []
	var rows: Array = table(season, competition_id)
	var focus := str(overrides.get("club_id", ""))
	var rank := int(overrides.get("rank", 0))
	if focus == "" or rank <= 0:
		return rows
	return move(rows, focus, rank)


static func move(rows: Array, club_id: String, rank: int) -> Array:
	var picked: Dictionary = {}
	var group := ""
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club_id:
			picked = row
			group = str((row as Dictionary).get("group", ""))
			break
	if picked.is_empty():
		return rows
	var band: Array = []
	for row in rows:
		if str((row as Dictionary).get("group", "")) == group:
			band.append(row)
	band.erase(picked)
	band.insert(clampi(rank - 1, 0, band.size()), picked)
	for index in range(band.size()):
		(band[index] as Dictionary)["position"] = index + 1
	if group == "":
		return band
	var out: Array = []
	var emitted := false
	for row in rows:
		if str((row as Dictionary).get("group", "")) != group:
			out.append(row)
			continue
		if emitted:
			continue
		out.append_array(band)
		emitted = true
	return out


static func iso_of(competition_id: String) -> String:
	for iso in LeagueEuropePicks.ASSOCIATION_LEAGUE.keys():
		if str(LeagueEuropePicks.ASSOCIATION_LEAGUE[iso]) == competition_id:
			return str(iso)
	return ""


static func association_league(competition_id: String) -> bool:
	return iso_of(competition_id) != ""
