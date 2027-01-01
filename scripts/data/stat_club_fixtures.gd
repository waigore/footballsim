class_name StatClubFixtures
extends RefCounted


static func league_competitions(clubs: Dictionary) -> Array:
	var seen := {}
	for raw in clubs.keys():
		var comp := str((clubs[raw] as Dictionary).get("competition_id", ""))
		if comp != "":
			seen[comp] = true
	var out: Array = seen.keys()
	out.sort()
	return out


static func raw(competitions: Array) -> Array:
	if competitions.is_empty() or not PLDatabase.table_exists("league_fixture"):
		return []
	return PLDatabase.select_in(
		"SELECT id, competition_id, matchday, kickoff, kickoff_time, home_club_id, "
		+ "away_club_id, home_goals, away_goals, result_kind FROM league_fixture "
		+ "WHERE status = 'played' AND",
		"competition_id", competitions,
		" ORDER BY kickoff, kickoff_time, id;")


static func scan(competitions: Array) -> Dictionary:
	var out := {}
	if competitions.is_empty() or not PLDatabase.table_exists("league_fixture"):
		return out
	var rows := PLDatabase.select_in(
		"SELECT id, competition_id, kickoff, kickoff_time, home_club_id, away_club_id, "
		+ "home_goals, away_goals, result_kind FROM league_fixture WHERE status = 'played' AND",
		"competition_id", competitions,
		" ORDER BY kickoff, kickoff_time, id;")
	var rules_cache := {}
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("result_kind", "")) != "":
			continue
		var cid := str(row.get("competition_id", ""))
		if not rules_cache.has(cid):
			rules_cache[cid] = _points(cid)
		var rules: Vector2i = rules_cache[cid]
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		_apply(out, home, int(row.get("home_goals", 0)), int(row.get("away_goals", 0)),
			rules)
		_apply(out, away, int(row.get("away_goals", 0)), int(row.get("home_goals", 0)),
			rules)
	return out


static func _points(cid: String) -> Vector2i:
	var save := LeagueSave.current
	var rules: Dictionary = {}
	if save != null:
		rules = save.rules_for(cid)
	else:
		rules = CompetitionRules.rules(cid)
	return Vector2i(int(rules.get("win_points", 3)), int(rules.get("draw_points", 1)))


static func _entry(out: Dictionary, club_id: String) -> Dictionary:
	if not out.has(club_id):
		out[club_id] = {
			"clean_sheets": 0, "win_streak": 0, "unbeaten_streak": 0,
			"clean_sheet_streak": 0, "longest_win": 0, "longest_unbeaten": 0,
			"longest_clean_sheet": 0, "form": [], "form_points": 0,
		}
	return out[club_id]


static func _apply(out: Dictionary, club_id: String, gf: int, ga: int,
		rules: Vector2i) -> void:
	if club_id == "":
		return
	var entry := _entry(out, club_id)
	var win := gf > ga
	var draw := gf == ga
	var result: String = "W" if win else ("D" if draw else "L")
	var pts: int = rules.x if win else (rules.y if draw else 0)
	entry["win_streak"] = int(entry["win_streak"]) + 1 if win else 0
	entry["longest_win"] = maxi(int(entry["longest_win"]), int(entry["win_streak"]))
	entry["unbeaten_streak"] = int(entry["unbeaten_streak"]) + 1 if gf >= ga else 0
	entry["longest_unbeaten"] = maxi(int(entry["longest_unbeaten"]),
		int(entry["unbeaten_streak"]))
	if ga == 0:
		entry["clean_sheets"] = int(entry["clean_sheets"]) + 1
		entry["clean_sheet_streak"] = int(entry["clean_sheet_streak"]) + 1
	else:
		entry["clean_sheet_streak"] = 0
	entry["longest_clean_sheet"] = maxi(int(entry["longest_clean_sheet"]),
		int(entry["clean_sheet_streak"]))
	var form: Array = entry["form"]
	form.append([result, pts])
	var points: int = int(entry["form_points"]) + pts
	while form.size() > 5:
		var old: Array = form.pop_front()
		points -= int(old[1])
	entry["form_points"] = points


static func form_letters(entry: Dictionary) -> Array:
	var out: Array = []
	var form: Array = entry.get("form", [])
	for raw in form:
		if raw is Array:
			out.append(str((raw as Array)[0]))
	return out
