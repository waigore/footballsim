class_name DutchPeriods
extends RefCounted


static func breaks(competition_id: String) -> Array:
	var stored := LeagueRules.read(competition_id)
	var raw := str(stored.get("period_rounds", ""))
	if raw == "":
		return []
	var out: Array = []
	for cell in raw.split(",", false):
		var span := str(cell).split("-", false)
		if span.size() != 2:
			continue
		out.append({"from": int(span[0]), "to": int(span[1])})
	return out


static func table(competition_id: String, first: int, last: int) -> Array:
	var acc := {}
	for club_id in _clubs(competition_id):
		acc[club_id] = {"club_id": club_id, "club_name": _name(club_id),
			"played": 0, "won": 0, "drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0}
	var rules := LeagueRules.read(competition_id)
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
			+ "WHERE competition_id = ? AND status = 'played' AND stage = '' "
			+ "AND matchday >= ? AND matchday <= ?;",
			[competition_id, first, last]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		if not acc.has(home) or not acc.has(away):
			continue
		LeagueStandings.tally(acc, home, int(row["home_goals"]), int(row["away_goals"]), rules)
		LeagueStandings.tally(acc, away, int(row["away_goals"]), int(row["home_goals"]), rules)
	var out: Array = acc.values()
	out.sort_custom(LeagueStandings.rank_order())
	for i in range(out.size()):
		out[i]["position"] = i + 1
	return out


static func honours(competition_id: String) -> Array:
	var spans := breaks(competition_id)
	var out: Array = []
	for index in range(spans.size()):
		var span: Dictionary = spans[index]
		var rows := table(competition_id, int(span["from"]), int(span["to"]))
		for row in rows:
			if int((row as Dictionary).get("played", 0)) <= 0:
				continue
			out.append({
				"period": index + 1,
				"from": int(span["from"]), "to": int(span["to"]),
				"club_id": str((row as Dictionary)["club_id"]),
				"club": str((row as Dictionary)["club_name"]),
				"points": int((row as Dictionary)["points"]),
			})
			break
	return out


static func _clubs(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


static func _name(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))
