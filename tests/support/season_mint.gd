class_name TestSeasonMint
extends RefCounted


const PRISTINE := "_pristine.sqlite"


static func snapshot(season: LeagueSeason, save_dir: String, name: String = PRISTINE) -> void:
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
		previous: LeagueSeason = null) -> LeagueSeason:
	if previous != null:
		previous.close()
	LeagueSeason.active = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(save_dir.path_join(name))
	var dest := save_dir.path_join(target_slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	if out == null or bytes.is_empty():
		return null
	out.store_buffer(bytes)
	out.close()
	return LeagueSeason.open(target_slug)


static func mark_finished(season: LeagueSeason) -> void:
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


static func fast_advance(season: LeagueSeason) -> void:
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
	if not league.is_empty():
		PLDatabase.transaction("BEGIN TRANSACTION;")
		for fx in league:
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
				+ "WHERE id = ?;", [str(fx["id"])])
		PLDatabase.transaction("COMMIT;")
		season.record.standings.recompute()
	for fx in special:
		_force_special(season, fx)
	if not special.is_empty():
		PLRepository.shared().invalidate()
	var assert_breach := MarketConstraints.assert_on_breach
	MarketConstraints.assert_on_breach = false
	season.roll_clock()
	MarketConstraints.assert_on_breach = assert_breach


static func _force_special(season: LeagueSeason, fx: Dictionary) -> void:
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
			LeagueUefaState.record_engine(season, fx, hg, ag)
			season.record.report.save_result(fixture_id, hg, ag, home, away, null, cid)
		LeagueUefaState.after_played(season, fx)
		return
	LeagueCupTie.record_engine(season, fx, hg, ag)
	season.record.report.save_result(fixture_id, hg, ag, home, away, null, cid)
	LeagueCupState.after_played(season, fx)
