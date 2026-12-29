class_name TestSeasonMint
extends RefCounted


const PRISTINE := "_pristine.sqlite"


static func _build_pristine(stem: String, seed: int, competitions: Array, save_dir: String,
		uefa: bool = false, conmebol: bool = false, afc: bool = false) -> bool:
	var boot: Script = load("res://scripts/sim/league/league_season_boot.gd")
	if boot == null:
		return false
	var built: Variant = boot.create(stem, "generated", "", seed, competitions, false, [],
		uefa, conmebol, "", [], afc)
	if built == null:
		return false
	snapshot(built, save_dir)
	built.close()
	return true


static func snapshot(season: LeagueSeasonCore, save_dir: String, name: String = PRISTINE) -> void:
	if season == null or season.save == null:
		return
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(save_dir.path_join(name), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


static func restore(save_dir: String, target_slug: String, name: String = PRISTINE,
		previous: LeagueSeasonCore = null) -> LeagueSeasonReport:
	if previous != null:
		previous.close()
	LeagueSeasonCore.active = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(save_dir.path_join(name))
	var dest := save_dir.path_join(target_slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	if out == null or bytes.is_empty():
		return null
	out.store_buffer(bytes)
	out.close()
	return LeagueSeasonReport.open(target_slug)


static func mark_finished(season: LeagueSeasonCore) -> void:
	if season == null or season.save == null:
		return
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture WHERE status <> 'played';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	season.save.set_status("complete")
	season.save.reload()


static func fast_advance(season: LeagueSeasonCore) -> void:
	if season == null or season.save == null or season.save.status() == "complete":
		return
	var date := season.save.current_date()
	var pending: Array = season.record.fixtures.pending_upto(date)
	var league: Array = []
	var special: Array = []
	for fx in pending:
		var cid := str(fx.get("competition_id", ""))
		if LeagueCup.is_cup(cid) or LeagueUefa.is_continental(cid):
			special.append(fx)
		else:
			league.append(fx)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for fx in league:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(fx["id"])])
	if not league.is_empty():
		season.record.standings.recompute()
	for fx in special:
		_force_special(season, fx)
	if not special.is_empty():
		PLRepository.shared().invalidate()
	PLDatabase.transaction("COMMIT;")
	var assert_breach := MarketConstraints.assert_on_breach
	MarketConstraints.assert_on_breach = false
	if season.record.fixtures.unplayed() == 0:
		season.save.set_status("complete")
		SeasonSettle.apply(season)
	else:
		var next := season.record.fixtures.next_date(date)
		if next == "":
			season.save.set_status("complete")
			SeasonSettle.apply(season)
		else:
			LeagueClock.move(season, date, next)
	MarketConstraints.assert_on_breach = assert_breach


static func _force_special(season: LeagueSeasonCore, fx: Dictionary) -> void:
	var cid := str(fx.get("competition_id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var hg := 2
	var ag := 1
	if LeagueUefa.is_continental(cid):
		var stage := str(fx.get("stage", ""))
		if stage == LeagueUefa.LEAGUE_STAGE:
			season.record.report.save_result(fixture_id, hg, ag, home, away,
				season.record.standings, cid)
		else:
			var tie := LeagueUefaState.record_auto(season, fx, hg, ag)
			season.record.report.save_result(fixture_id, hg, ag, home, away, null, cid,
				_pens(tie, "x"), _pens(tie, "y"), bool(tie.get("extra_time", false)),
				str(tie.get("winner", "")))
		LeagueUefaState.after_played(season, fx)
		return
	var cup_tie := LeagueCupTie.record_auto(season, fx, hg, ag)
	season.record.report.save_result(fixture_id, hg, ag, home, away, null, cid,
		_pens(cup_tie, "x"), _pens(cup_tie, "y"), bool(cup_tie.get("extra_time", false)),
		str(cup_tie.get("winner", "")))
	LeagueCupState.after_played(season, fx)


static func _pens(tie: Dictionary, axis: String) -> int:
	var pens: Variant = tie.get("pens", Vector2i(-1, -1))
	if not pens is Vector2i:
		return -1
	return int((pens as Vector2i).x) if axis == "x" else int((pens as Vector2i).y)
