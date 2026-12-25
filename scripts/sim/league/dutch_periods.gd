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
	var rules := LeagueRules.read(competition_id)
	var fixtures := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
		+ "WHERE competition_id = ? AND status = 'played' AND stage = '' "
		+ "AND matchday >= ? AND matchday <= ?;",
		[competition_id, first, last])
	var out := LeagueStandings.table_from_fixtures(_clubs(competition_id), fixtures, rules)
	for row in out:
		(row as Dictionary)["club_name"] = _name(str((row as Dictionary)["club_id"]))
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
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id
