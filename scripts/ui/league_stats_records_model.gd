class_name LeagueStatsRecordsModel
extends RefCounted


const TOP := 5
const RECORDS_NOTE := "No match records in this scope yet."
const STREAKS_NOTE := "No streaks of 2+ matches yet."
const UNAVAILABLE := "NOT AVAILABLE IN THIS SAVE."


static func build(state: Dictionary, _filters: Dictionary, view: Dictionary) -> Dictionary:
	var scope := StatMetricCatalog.resolve_scope(str(state.get("scope", "")),
		"club.season_points", StatMetrics.CLUB)
	state["scope"] = scope
	var block := LeagueStatsTableData.scope_block(state, scope)
	LeagueStatsTableData.fill_scope(view, scope, block)
	var scope_id := str(block.get("scope_id", ""))
	view["hub_query"] = ""
	view["scroll_focus"] = false
	var available := StatCohortIndex.shared().available()
	var played := LeagueStatsTableData.played(scope, scope_id) if available else 0
	var out := {"available": available, "played_matches": played,
		"biggest_wins": [], "highest_scoring": [], "longest_win": [],
		"longest_unbeaten": [], "records_note": "", "streaks_note": ""}
	if not available:
		out["records_note"] = UNAVAILABLE
		out["streaks_note"] = UNAVAILABLE
		return out
	if played > 0:
		out["biggest_wins"] = _matches(
			StatHubRecords.biggest_wins(scope, scope_id, 1))
		out["highest_scoring"] = _matches(
			StatHubRecords.highest_scoring(scope, scope_id, 1))
		var stars := _star_set(view.get("interests", []))
		out["longest_win"] = _streaks(
			StatHubRecords.longest_streaks(scope, scope_id, "win", 1), stars)
		out["longest_unbeaten"] = _streaks(
			StatHubRecords.longest_streaks(scope, scope_id, "unbeaten", 1), stars)
	if (out["biggest_wins"] as Array).is_empty() \
			and (out["highest_scoring"] as Array).is_empty():
		out["records_note"] = RECORDS_NOTE
	if (out["longest_win"] as Array).is_empty() \
			and (out["longest_unbeaten"] as Array).is_empty():
		out["streaks_note"] = STREAKS_NOTE
	return out


static func _matches(slice: Dictionary) -> Array:
	var out: Array = []
	var rows: Array = slice.get("rows", [])
	for i in range(mini(TOP, rows.size())):
		var row: Dictionary = rows[i]
		var comp := str(row.get("competition_id", ""))
		out.append({
			"fixture_id": str(row.get("fixture_id", "")),
			"home_club_id": str(row.get("home_club_id", "")),
			"home_name": str(row.get("home_name", row.get("home_abbr", ""))),
			"away_club_id": str(row.get("away_club_id", "")),
			"away_name": str(row.get("away_name", row.get("away_abbr", ""))),
			"home_goals": int(row.get("home_goals", 0)),
			"away_goals": int(row.get("away_goals", 0)),
			"margin": int(row.get("margin", 0)),
			"total_goals": int(row.get("total_goals", 0)),
			"rank": i + 1,
			"meta": "%s  ·  %s" % [_competition_short(comp), str(row.get("kickoff", ""))],
		})
	return out


static func _streaks(slice: Dictionary, stars: Dictionary) -> Array:
	var out: Array = []
	var rows: Array = slice.get("rows", [])
	for i in range(mini(TOP, rows.size())):
		var row: Dictionary = rows[i]
		var id := str(row.get("id", ""))
		out.append({"id": id, "club_id": id,
			"name": str(row.get("name", row.get("abbr", ""))),
			"streak": int(row.get("streak", 0)), "rank": i + 1,
			"starred": stars.has(id)})
	return out


static func _competition_short(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var row := PLRepository.shared().competition(competition_id)
	return str(row.get("short_name", competition_id))


static func _star_set(list: Array) -> Dictionary:
	var out := {}
	for raw in list:
		out[str(raw)] = true
	return out
