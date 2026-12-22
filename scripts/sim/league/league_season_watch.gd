class_name LeagueSeasonWatch
extends RefCounted


static func start(season: LeagueSeason, fixture_id: String) -> Dictionary:
	if season == null or season.record == null or fixture_id == "" or season.finishing:
		return {}
	var fx := season.record.fixtures.one(fixture_id)
	if fx.is_empty():
		return {}


	JobCareer.stamp(fixture_id, str(fx["home_club_id"]), str(fx["away_club_id"]))
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	LineupSelection.apply(str(fx["home_club_id"]), cid, stage)
	LineupSelection.apply(str(fx["away_club_id"]), cid, stage)
	PLRepository.shared().invalidate()
	var sizes := LeagueFloor.sizes(str(fx["home_club_id"]), str(fx["away_club_id"]),
		cid, stage)
	if LeagueFloor.short_of(sizes):
		var settled := LeagueFloor.resolve(season, fx, sizes)
		return {"fixture_id": fixture_id, "home": str(fx["home_club_id"]),
			"away": str(fx["away_club_id"]), "competition_id": cid,
			"competition": PLRepository.shared().competition_name(cid),
			"short": true, "report": settled}
	season.watching_fixture = fixture_id
	season.captured = []
	var staged := conditions(season, fx)
	MatchBenchRules.pending_conditions = staged.duplicate(true)
	return {
		"fixture_id": fixture_id,
		"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
		"competition_id": cid,
		"competition": PLRepository.shared().competition_name(cid),
		"conditions": staged,
	}


static func conditions(season: LeagueSeason, fixture: Dictionary) -> Dictionary:
	if season == null or fixture.is_empty():
		return {}
	return LeagueCupTie.conditions_for(season, fixture)


static func cancel(season: LeagueSeason) -> void:
	if season == null or season.finishing:
		return
	season.watching_fixture = ""
	season.captured = []
	season.state_changed.emit()


static func settle_as_auto(season: LeagueSeason, fixture_id: String) -> Dictionary:
	if season == null or season.record == null or season.finishing:
		return {}
	if fixture_id == "" or season.watching_fixture != fixture_id:
		return {}
	var fx := season.record.fixtures.one(fixture_id)
	if fx.is_empty() or str(fx.get("status", "")) == "played":
		return {}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var report := LeagueSeasonSim.fixture(season, fx)
	PLDatabase.transaction("COMMIT;")
	season.watching_fixture = ""
	season.captured = []
	MatchBenchRules.pending_conditions = {}
	season.state_changed.emit()
	return report


static func capture(season: LeagueSeason, pack: Dictionary) -> void:
	if season == null or season.watching_fixture == "" or pack.is_empty():
		return
	season.captured.append(pack)

static func record_engine(season: LeagueSeason, engine: MatchEngine) -> void:
	_record(season, engine.decider_result(), engine)


static func record_decider(season: LeagueSeason, result: MatchDeciderSheet) -> Dictionary:
	return _record(season, result, null)


static func _record(season: LeagueSeason, result: MatchDeciderSheet,
		engine: MatchEngine = null) -> Dictionary:
	if season == null:
		return {}
	var fixture_id := season.watching_fixture
	if fixture_id == "":
		return {}
	season.watching_fixture = ""
	season.finishing = false
	var fx := season.record.fixtures.one(fixture_id)
	if fx.is_empty():
		return {}
	var home := int(result.score[0])
	var away := int(result.score[1])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var cup := LeagueCup.is_cup_fixture(fx) or LeagueFinalsRules.is_fixture(fx)
	var uefa := LeagueUefa.is_continental(cid)
	var events: Array = []
	if engine != null:
		events = LeagueHighlights.engine_events(engine, fixture_id)
	if Friendlies.is_friendly(cid):
		if engine == null:
			return {}
		FriendlyWatchSim.record_engine(season, fx, engine, events)
		season.state_changed.emit()
		season.match_recorded.emit(season.report(fixture_id))
		return {}
	var table: LeagueStandings = null if cup else season.record.standings
	if LeagueUefa.is_continental(cid) and stage != LeagueUefa.LEAGUE_STAGE:
		table = null
	var pens := result.shootout_pens()
	if pens.x >= 0:
		KnockoutConstraints.scan("shootout", result.shootout_state())
	var extra_time := result.extra_time_played()
	var tie_winner := ""
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if uefa and stage == LeagueUefa.LEAGUE_STAGE:
		LeaguePrizeSettle.uefa_win(cid, fixture_id, str(fx["home_club_id"]),
			str(fx["away_club_id"]), home, away, season.save.current_date())
	if cup:
		tie_winner = str(LeagueCupTie.record_decider(season, fx, result).get("winner", ""))
	elif uefa and stage != LeagueUefa.LEAGUE_STAGE:
		tie_winner = str(LeagueUefaState.record_decider(season, fx, result).get("winner", ""))
	var abandoned_kind := LeagueReport.abandoned_kind(bool(result.abandoned),
		str(result.abandon_reason))
	season.record.report.save_result(fixture_id, home, away,
		str(fx["home_club_id"]), str(fx["away_club_id"]), table, cid,
		pens.x, pens.y, extra_time, tie_winner, abandoned_kind)
	if engine != null:
		season.record.report.add_events(events)
		_record_appearances(season.record, fixture_id, cid, engine)
		SeasonCondition.apply_engine(engine)
		LeagueSettle.watch(season.record, engine, events, int(season.rng.seed),
			str(fx["kickoff"]), int(fx["matchday"]), cid, fixture_id)
		LeagueHighlights.store_watch(season.record, int(season.rng.seed), fixture_id,
			season.captured, str(fx["home_club_id"]), str(fx["away_club_id"]))
	JobTick.after_fixture(season.save, fixture_id, str(fx["home_club_id"]),
		str(fx["away_club_id"]), home, away, abandoned_kind,
		str(fx["kickoff"]))
	season.captured = []
	PLDatabase.transaction("COMMIT;")
	if cup:
		LeagueCupState.after_played(season, fx)
		LeagueFinalsSeries.after_played(season, fx)
	elif uefa:
		LeagueUefaState.after_played(season, fx)
	LeagueSplits.maybe_apply(season)
	LeagueSplits.settle(season)

	PLRepository.shared().invalidate()


	season.state_changed.emit()
	season.match_recorded.emit(season.report(fixture_id))
	return {"fixture_id": fixture_id, "pens": pens, "extra_time": extra_time,
		"winner": tie_winner}


static func _record_appearances(record: LeagueRecord, fixture_id: String,
		competition_id: String, engine: MatchEngine) -> void:
	if not LeagueCup.is_cup(competition_id) and not LeagueUefa.is_continental(competition_id):
		return
	if LeagueCup.kind(competition_id) == "supercup":
		return
	var by_club := {}
	for raw in engine.appeared:
		var p = raw
		var club := str(engine.teams[int(p.team)]["id"])
		if not by_club.has(club):
			by_club[club] = []
		(by_club[club] as Array).append(str(p.key))
	for club in by_club:
		record.report.record_appearances(fixture_id, str(club), by_club[club])
