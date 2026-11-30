class_name MatchReportTieChecks
extends RefCounted


static func collect() -> Array:
	var found: Array = []
	found.append_array(_rows())
	found.append_array(_winner())
	return found


static func _rows() -> Array:
	var found: Array = []
	var sql := "SELECT f.id FROM league_fixture f "
	sql += "WHERE f.stage = ? AND f.status = 'played' AND NOT EXISTS ("
	sql += "SELECT 1 FROM match_event e WHERE e.fixture_id = f.id "
	sql += "AND e.kind <> ?) LIMIT 4000;"
	for row in PLDatabase.rows(sql, [TieReports.STAGE, CupTied.APPEARANCE]):
		found.append(breach(MatchReportConstraints.ID_TIE_ROWS,
			"a played tie holds no match events (%s)" % str(row.get("id", ""))))
	return found


static func _winner() -> Array:
	var found: Array = []
	var sql := "SELECT id, home_club_id, away_club_id, tie_winner FROM league_fixture "
	sql += "WHERE stage = ? AND tie_winner <> '' LIMIT 4000;"
	for row in PLDatabase.rows(sql, [TieReports.STAGE]):
		var winner := str(row.get("tie_winner", ""))
		if winner != str(row.get("home_club_id", "")) \
				and winner != str(row.get("away_club_id", "")):
			found.append(breach(MatchReportConstraints.ID_TIE_WINNER,
				"a tie winner is not one of its clubs (%s)" % str(row.get("id", ""))))
	return found


static func breach(id: String, detail: String) -> Dictionary:
	return MatchReportConstraints.breach(id, detail)
