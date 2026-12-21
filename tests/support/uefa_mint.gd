class_name TestUefaMint
extends RefCounted


static func create(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonReport:
	return LeagueSeasonReport.create(name, calendar_mode, advance_mode, seed, competitions,
		cups, cup_countries, uefa, conmebol, season_start)


static func open(slug: String) -> LeagueSeasonReport:
	return LeagueSeasonReport.open(slug)


static func active() -> LeagueSeasonCore:
	return LeagueSeasonCore.active


static func until_stage(season: LeagueSeasonCore, competition_id: String, round_id: String) -> void:
	var guard := 0
	while guard < 120 and not LeagueUefa.has_stage(competition_id, round_id):
		guard += 1
		if not _step(season):
			break


static func until_league_phases(season: LeagueSeasonCore) -> void:
	var guard := 0
	while guard < 160 and not _league_phases_ready():
		guard += 1
		if not _step(season):
			break


static func until_winners(season: LeagueSeasonCore) -> void:
	until_league_phases(season)
	var guard := 0
	while guard < 120 and not _all_crowned():
		guard += 1
		if not _step(season):
			break


static func finish_season(season: LeagueSeasonCore) -> void:
	until_winners(season)
	TestCupMint.finish_open_fixtures(season)


static func force(season: LeagueSeasonCore, fx: Dictionary) -> void:
	if season == null:
		return
	var cid := str(fx.get("competition_id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var stage := str(fx.get("stage", ""))
	if stage == LeagueUefa.LEAGUE_STAGE:
		season.record.report.save_result(fixture_id, 2, 1, home, away,
			season.record.standings, cid)
		LeagueUefaState.after_played(season, fx)
		return
	var tie := LeagueUefaState.record_auto(season, fx, 2, 1)
	season.record.report.save_result(fixture_id, 2, 1, home, away, null, cid,
		_pens(tie, "x"), _pens(tie, "y"), bool(tie.get("extra_time", false)),
		str(tie.get("winner", "")))
	LeagueUefaState.after_played(season, fx)


static func _step(season: LeagueSeasonCore) -> bool:
	if play_open(season) > 0:
		return true
	return LeagueUefaState.pump(season) > 0


static func play_open(season: LeagueSeasonCore) -> int:
	if season == null or season.save == null:
		return 0
	var pending: Array = PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE status = 'pending' "
		+ "AND competition_id IN ('UCL', 'UEL', 'UECL') ORDER BY kickoff, id;")
	if pending.is_empty():
		return 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for fx in pending:
		force(season, fx)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return pending.size()


static func _league_phases_ready() -> bool:
	for cid in LeagueUefa.IDS:
		if not LeagueUefa.has_stage(str(cid), LeagueUefa.LEAGUE_STAGE):
			return false
	return true


static func _all_crowned() -> bool:
	for cid in LeagueUefa.IDS:
		var final := PLDatabase.row(
			"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = 'F' "
			+ "AND winner_club_id <> '' LIMIT 1;", [str(cid)])
		if final.is_empty():
			return false
	return true


static func _pens(tie: Dictionary, axis: String) -> int:
	var pens: Variant = tie.get("pens", Vector2i(-1, -1))
	if not pens is Vector2i:
		return -1
	return int((pens as Vector2i).x) if axis == "x" else int((pens as Vector2i).y)
