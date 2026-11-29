class_name LeagueSeasonWatch
extends RefCounted


static func start(season: LeagueSeason, fixture_id: String) -> Dictionary:
	if season == null or season.record == null or fixture_id == "" or season.finishing:
		return {}
	var fx := season.record.fixtures.one(fixture_id)
	if fx.is_empty():
		return {}


	var cid := str(fx.get("competition_id", ""))
	StrongestXI.apply(str(fx["home_club_id"]), cid)
	StrongestXI.apply(str(fx["away_club_id"]), cid)
	season.watching_fixture = fixture_id
	season.captured = []
	return {
		"fixture_id": fixture_id,
		"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
		"competition_id": cid,
		"competition": PLRepository.shared().competition_name(cid),
	}


static func cancel(season: LeagueSeason) -> void:
	if season == null or season.finishing:
		return
	season.watching_fixture = ""
	season.captured = []
	season.state_changed.emit()


static func capture(season: LeagueSeason, pack: Dictionary) -> void:
	if season == null or season.watching_fixture == "" or pack.is_empty():
		return
	season.captured.append(pack)

static func record_engine(season: LeagueSeason, engine: MatchEngine) -> void:
	if season == null:
		return
	var fixture_id := season.watching_fixture
	if fixture_id == "":
		return
	season.watching_fixture = ""
	season.finishing = false
	var fx := season.record.fixtures.one(fixture_id)
	if fx.is_empty():
		return
	var home := int(engine.score[0])
	var away := int(engine.score[1])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var cup := LeagueCup.is_cup_fixture(fx)
	var uefa := LeagueUefa.is_continental(cid)
	var events := LeagueHighlights.engine_events(engine, fixture_id)
	var table: LeagueStandings = null if cup else season.record.standings
	if LeagueUefa.is_continental(cid) and str(fx.get("stage", "")) != LeagueUefa.LEAGUE_STAGE:
		table = null
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if uefa and str(fx.get("stage", "")) == LeagueUefa.LEAGUE_STAGE:
		LeaguePrizeSettle.uefa_win(cid, fixture_id, str(fx["home_club_id"]),
			str(fx["away_club_id"]), home, away, season.save.current_date())
	season.record.report.save_result(fixture_id, home, away,
		str(fx["home_club_id"]), str(fx["away_club_id"]), table, cid)
	season.record.report.add_events(events)
	if cup:
		LeagueCupTie.record_engine(season, fx, home, away)
	LeagueSettle.watch(season.record, engine, events, int(season.rng.seed),
		str(fx["kickoff"]), int(fx["matchday"]), cid)
	if uefa:
		LeagueUefaState.record_engine(season, fx, home, away)
	LeagueHighlights.store_watch(season.record, int(season.rng.seed), fixture_id, season.captured,
		str(fx["home_club_id"]), str(fx["away_club_id"]))
	season.captured = []
	PLDatabase.transaction("COMMIT;")
	if cup:
		LeagueCupState.after_played(season, fx)
	elif uefa:
		LeagueUefaState.after_played(season, fx)

	PLRepository.shared().invalidate()


	season.state_changed.emit()
	season.match_recorded.emit(season.report(fixture_id))
