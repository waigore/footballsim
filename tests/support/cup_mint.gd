class_name TestCupMint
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


static func settle_payload(season: LeagueSeasonCore) -> Dictionary:
	return SeasonSettle.build(season)


static func crown_cups(season: LeagueSeasonCore, competition_ids: Array) -> void:
	if season == null or season.save == null:
		return
	for competition_id in competition_ids:
		_crown_cup(season, str(competition_id))


static func finish_open_fixtures(season: LeagueSeasonCore) -> void:
	if season == null or season.save == null:
		return
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture WHERE status <> 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 2 if home < away else 1
		var ag := 1 if home < away else 2
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	if season.record.fixtures.unplayed() != 0:
		return
	season.save.set_status("complete")
	var assert_breach := MarketConstraints.assert_on_breach
	MarketConstraints.assert_on_breach = false
	SeasonSettle.apply(season)
	MarketConstraints.assert_on_breach = assert_breach
	season.save.reload()


static func force_cup(season: LeagueSeasonCore, fx: Dictionary) -> void:
	if season == null:
		return
	var cid := str(fx.get("competition_id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var cup_tie := LeagueCupTie.record_auto(season, fx, 2, 1)
	season.record.report.save_result(fixture_id, 2, 1, home, away, null, cid,
		_pens(cup_tie, "x"), _pens(cup_tie, "y"), bool(cup_tie.get("extra_time", false)),
		str(cup_tie.get("winner", "")))
	LeagueCupState.after_played(season, fx)


static func _crown_cup(season: LeagueSeasonCore, competition_id: String) -> void:
	for row in LeagueCup.rounds(competition_id):
		var round_id := str(row.get("id", ""))
		var guard := 0
		while guard < 30 and LeagueCupState.winner(competition_id) == "":
			guard += 1
			var fixtures := PLDatabase.rows(
				"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
				+ "AND status = 'pending' ORDER BY id;", [competition_id, round_id])
			if fixtures.is_empty():
				if LeagueCup.round_complete(competition_id, round_id):
					break
				var pool: Array = LeagueCup.entrants(competition_id, round_id)
				if pool.size() < 2:
					break
				if not LeagueCupState.draw_round(season, competition_id, round_id, pool):
					break
				continue
			PLDatabase.transaction("BEGIN TRANSACTION;")
			for fx in fixtures:
				force_cup(season, fx)
			PLDatabase.transaction("COMMIT;")
			PLRepository.shared().invalidate()
			if LeagueCup.round_complete(competition_id, round_id):
				break
		if LeagueCupState.winner(competition_id) != "":
			return


static func _pens(tie: Dictionary, axis: String) -> int:
	var pens: Variant = tie.get("pens", Vector2i(-1, -1))
	if not pens is Vector2i:
		return -1
	return int((pens as Vector2i).x) if axis == "x" else int((pens as Vector2i).y)
