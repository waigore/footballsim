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
	var group_rows: Array = []
	for g in range(groups.size()):
		for club in (groups[g] as Array):
			group_rows.append([competition_id, LeagueGroups.letter(g), str(club)])
	PLDatabase.insert_many("group_member", ["competition_id", "group_id", "club_id"],
		group_rows, "REPLACE")
	PLDatabase.transaction("COMMIT;")
	LeagueInterest.note_install()
	FixtureScheduler.settle(save)


static func groups(competition_id: String) -> Array:
	return LeagueGroups.groups_of(competition_id)


static func clubs(competition_id: String, group_id: String) -> Array:
	return LeagueGroups.members(competition_id, group_id)


static func table(competition_id: String, group_id: String) -> Array:
	var rules := {"win_points": 3, "draw_points": 1}
	var rankings := _rankings()
	var fixtures := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
		+ "WHERE competition_id = ? AND stage = ? AND status = 'played';",
		[competition_id, STAGE])
	var away_gf := {}
	for row in fixtures:
		var away := str(row["away_club_id"])
		away_gf[away] = int(away_gf.get(away, 0)) + int(row["away_goals"])
	return LeagueStandings.table_from_fixtures(clubs(competition_id, group_id), fixtures,
		rules, false,
		func(a: Dictionary, b: Dictionary) -> bool:
			var ao := int(away_gf.get(str(a["club_id"]), 0))
			var bo := int(away_gf.get(str(b["club_id"]), 0))
			if ao != bo:
				return ao > bo
			var ra := float(rankings.get(str(a["club_id"]), 0.0))
			var rb := float(rankings.get(str(b["club_id"]), 0.0))
			if not is_equal_approx(ra, rb):
				return ra > rb
			return LeagueStandings.by_club_id(a, b))


static func _rankings() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT club_id, score FROM conmebol_club_ranking;"):
		out[str(row["club_id"])] = float(row["score"])
	return out
