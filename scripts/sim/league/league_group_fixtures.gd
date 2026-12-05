class_name LeagueGroupFixtures
extends RefCounted


const STAGE := "GS"


static func install(competition_id: String, groups: Array, fixtures: Array) -> void:
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return
	var season_index := save.season_index()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, STAGE])
	PLDatabase.execute("DELETE FROM group_member WHERE competition_id = ?;", [competition_id])
	var values: Array = []
	var bindings: Array = []
	for fx in fixtures:
		values.append("(?, ?, ?, ?, ?, ?, ?, 'pending', 0, 0, ?, 0, ?)")
		bindings.append_array([
			str(fx["id"]), competition_id, int(fx["matchday"]), str(fx["kickoff"]),
			str(fx.get("kickoff_time", "")), str(fx["home"]), str(fx["away"]), STAGE,
			season_index,
		])
	if not values.is_empty():
		PLDatabase.execute(
			"INSERT INTO league_fixture (id, competition_id, matchday, kickoff, kickoff_time, "
			+ "home_club_id, away_club_id, status, watched, suggested, stage, leg, season_index) "
			+ "VALUES " + ", ".join(values) + ";", bindings)
	for g in range(groups.size()):
		for club in (groups[g] as Array):
			PLDatabase.execute(
				"INSERT OR REPLACE INTO group_member (competition_id, group_id, club_id) "
				+ "VALUES (?, ?, ?);", [competition_id, _letter(g), str(club)])
	PLDatabase.transaction("COMMIT;")
	LeagueInterest.note_install()
	LeagueInterest.resync()
	FixtureScheduler.apply(save)
	FixturesConstraints.scan("fixtures")


static func _letter(index: int) -> String:
	return char(65 + (index % 26))


static func groups(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT group_id FROM group_member WHERE competition_id = ? ORDER BY group_id;",
			[competition_id]):
		out.append(str(row["group_id"]))
	return out


static func clubs(competition_id: String, group_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM group_member WHERE competition_id = ? AND group_id = ? "
			+ "ORDER BY club_id;", [competition_id, group_id]):
		out.append(str(row["club_id"]))
	return out


static func table(competition_id: String, group_id: String) -> Array:
	var clubs := clubs(competition_id, group_id)
	var acc := {}
	for club in clubs:
		acc[club] = {"club_id": club, "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0}
	var rules := {"win_points": 3, "draw_points": 1}
	var rankings := _rankings()
	for fx in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
			+ "WHERE competition_id = ? AND stage = ? AND status = 'played';",
			[competition_id, STAGE]):
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if not acc.has(home) or not acc.has(away):
			continue
		_tally(acc, home, int(fx["home_goals"]), int(fx["away_goals"]), rules)
		_tally(acc, away, int(fx["away_goals"]), int(fx["home_goals"]), rules)
	var rows: Array = acc.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		var gd_a := int(a["gf"]) - int(a["ga"])
		var gd_b := int(b["gf"]) - int(b["ga"])
		if gd_a != gd_b:
			return gd_a > gd_b
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		var ra := float(rankings.get(str(a["club_id"]), 0.0))
		var rb := float(rankings.get(str(b["club_id"]), 0.0))
		if not is_equal_approx(ra, rb):
			return ra > rb
		return str(a["club_id"]) < str(b["club_id"]))
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


static func _rankings() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT club_id, score FROM conmebol_club_ranking;"):
		out[str(row["club_id"])] = float(row["score"])
	return out


static func _tally(acc: Dictionary, club_id: String, gf: int, ga: int,
		rules: Dictionary) -> void:
	var s: Dictionary = acc[club_id]
	s["played"] += 1
	s["gf"] += gf
	s["ga"] += ga
	s["points"] += LeagueRules.points(gf, ga, rules)
	if gf > ga:
		s["won"] += 1
	elif gf == ga:
		s["drawn"] += 1
	else:
		s["lost"] += 1
