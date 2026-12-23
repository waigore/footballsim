class_name TestAfcMint
extends RefCounted


static func create(name: String, seed: int) -> LeagueSeasonCore:
	var season := TestUefaMint.create(name, "generated", "fixture_days", seed, ["J1L"])
	if season == null:
		return null
	season.save.put_meta("afc", "on")
	LeagueAfcState.start(season)
	return season


static func goals(fixture_id: String, home: bool) -> int:
	var h := absi(fixture_id.hash())
	return (h % 4) if home else ((h / 4) % 3)


static func force(season: LeagueSeasonCore, fx: Dictionary) -> void:
	var cid := str(fx.get("competition_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var hg := goals(fixture_id, true)
	var ag := goals(fixture_id, false)
	if LeagueAfc.is_table_fixture(fx):
		season.record.report.save_result(fixture_id, hg, ag, home, away, null, cid)
	else:
		var tie := LeagueUefaState.record_auto(season, fx, hg, ag)
		var pens: Variant = tie.get("pens", Vector2i(-1, -1))
		var p := pens as Vector2i if pens is Vector2i else Vector2i(-1, -1)
		season.record.report.save_result(fixture_id, hg, ag, home, away, null, cid,
			p.x, p.y, bool(tie.get("extra_time", false)), str(tie.get("winner", "")))
	LeagueUefaState.after_played(season, fx)


static func play_open(season: LeagueSeasonCore, stage: String = "") -> int:
	var sql := "SELECT * FROM league_fixture WHERE status = 'pending' " \
		+ "AND competition_id IN ('ACLE', 'ACL2')"
	var args: Array = []
	if stage != "":
		sql += " AND stage = ?"
		args.append(stage)
	var pending: Array = PLDatabase.rows(sql + " ORDER BY kickoff, leg, id;", args)
	for fx in pending:
		force(season, fx)
	PLRepository.shared().invalidate()
	return pending.size()


static func until(season: LeagueSeasonCore, competition_id: String, round_id: String) -> void:
	var guard := 0
	while guard < 60 and not LeagueAfc.has_stage(competition_id, round_id):
		guard += 1
		if play_open(season) == 0 and LeagueAfcState.pump(season) == 0:
			break


static func finish(season: LeagueSeasonCore) -> void:
	var guard := 0
	while guard < 60:
		guard += 1
		if play_open(season) == 0 and LeagueAfcState.pump(season) == 0:
			break


static func champion(competition_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = 'F' "
		+ "AND winner_club_id <> '' LIMIT 1;", [competition_id])
	return str(row.get("winner_club_id", ""))


static func ties(competition_id: String, round_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? ORDER BY tie_index;",
		[competition_id, round_id])
