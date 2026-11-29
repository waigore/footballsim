class_name LeagueStatsView
extends RefCounted


static func build(screen: Object, state: Dictionary) -> Dictionary:
	var season = screen.season
	var filters: Dictionary = screen.state.stats_filter
	var days: Array = _days(season, filters)
	return {"name": state.get("name", ""), "complete": bool(state.get("complete", false)),
		"reports": days, "interests": state.get("interests", []),
		"played": int(state.get("played", 0)),
		"competitions": state.get("competitions", []), "filters": filters,
		"leaders": _leaders(season, filters), "touch": bool(screen.touch)}


static func _days(season: LeagueSeason, filters: Dictionary) -> Array:
	var days: Array = []
	if season == null:
		return days
	for date in season.record.fixtures.dates():
		if str(filters.get("month", "")) != "" and not date.begins_with(str(filters["month"])):
			continue
		var rows: Array = season.record.fixtures.on(date, str(filters.get("league", "")))
		var done: int = 0
		var leagues: Array = []
		for fx in rows:
			if str(fx["status"]) != "played":
				continue
			if not _team_matches(fx, str(filters.get("team", ""))):
				continue
			done += 1
			var cid := str(fx.get("competition_id", ""))
			if not leagues.has(cid):
				leagues.append(cid)
		if done > 0:
			days.append({"date": date, "label": FixtureCalendar.day_label(date),
				"played": done, "matchday": int((rows[0] as Dictionary).get("matchday", 1)),
				"leagues": leagues})
	return days


static func _team_matches(fx: Dictionary, query: String) -> bool:
	var q := query.strip_edges().to_lower()
	if q == "":
		return true
	for key in ["home_club_id", "away_club_id"]:
		var club := PLRepository.shared().club(str(fx.get(key, "")))
		var hay := "%s %s" % [str(club.get("name", "")), str(club.get("abbr", ""))]
		if hay.to_lower().find(q) >= 0:
			return true
	return false


static func _leaders(season: LeagueSeason, filters: Dictionary) -> Array:
	if season == null:
		return []
	var q := str(filters.get("team", "")).strip_edges().to_lower()
	var teams: Array = []
	if q != "":
		teams = _matching_clubs(q)
		if teams.is_empty():
			return []
	var rows := PLRepository.shared().sim_leaders(8, str(filters.get("league", "")),
		str(filters.get("stat", "goals")), teams)
	var stat := "assists" if str(filters.get("stat", "goals")) == "assists" else "goals"
	for row in rows:
		row["stat_value"] = int(row.get(stat, 0))
	return rows


static func _matching_clubs(query: String) -> Array:
	var teams: Array = []
	for cid in PLCompetitions.active_ids():
		for id in PLRepository.shared().club_ids(str(cid)):
			var club := PLRepository.shared().club(str(id))
			var hay := "%s %s" % [str(club.get("name", "")), str(club.get("abbr", ""))]
			if hay.to_lower().find(query) >= 0:
				teams.append(str(id))
	return teams
