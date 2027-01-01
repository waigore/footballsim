class_name LeagueAfcState
extends RefCounted


class _Pipeline extends ContinentalStagePipeline:
	func all_ids() -> Array:
		return LeagueAfc.IDS

	func active_ids(save: LeagueSave) -> Array:
		return LeagueAfc.active_ids(save)

	func pump_ids(season: LeagueSeason) -> Array:
		return LeagueAfc.active_ids(season.save)

	func round_ids(competition_id: String) -> Array:
		return LeagueAfc.round_ids(competition_id)

	func round_rule(competition_id: String, round_id: String) -> Dictionary:
		return LeagueAfc.round_rule(competition_id, round_id)

	func has_stage(competition_id: String, round_id: String) -> bool:
		return LeagueAfc.has_stage(competition_id, round_id)

	func stage_complete(competition_id: String, round_id: String) -> bool:
		return LeagueAfc.stage_complete(competition_id, round_id)

	func drops(competition_id: String, round_id: String) -> Array:
		return LeagueAfc.drops(competition_id, round_id)

	func entrants(competition_id: String, round_id: String) -> Array:
		return LeagueAfc.entrants(competition_id, round_id)

	func pump_allowed() -> bool:
		return not LeagueAfcDraw.awaiting()

	func ready(competition_id: String, round_id: String) -> bool:
		return LeagueAfcState.ready(competition_id, round_id)

	func draw_round(season: LeagueSeason, competition_id: String, round_id: String) -> bool:
		return LeagueAfcState.draw_stage(season, competition_id, round_id)

	func start(season: LeagueSeason) -> void:
		if season == null or season.save == null or not LeagueAfc.runs(season.save):
			return
		CompetitionProjectionAfcLive.sync_bands(season.save)
		pump(season)


static var _pipeline: _Pipeline = _Pipeline.new()


static func start(season: LeagueSeason) -> void:
	_pipeline.start(season)


static func pump(season: LeagueSeason) -> int:
	return _pipeline.pump(season)


static func ready(competition_id: String, round_id: String) -> bool:
	var ids := LeagueAfc.round_ids(competition_id)
	var at := ids.find(round_id)
	if at > 0:
		var previous := str(ids[at - 1])
		if not LeagueAfc.has_stage(competition_id, previous) \
				or not LeagueAfc.stage_complete(competition_id, previous):
			return false
	for feeder in (LeagueAfc.round_rule(competition_id, round_id).get("feeds", []) as Array):
		if not LeagueAfc.stage_complete(competition_id, str(feeder)):
			return false
	for source in _pipeline.drop_sources(competition_id, round_id):
		if not LeagueAfc.stage_complete(str(source["competition"]), str(source["round"])):
			return false
	return true


static func drop_sources(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for source in _pipeline.drop_sources(competition_id, round_id):
		out.append([str(source["competition"]), str(source["round"])])
	return out


static func draw_stage(season: LeagueSeason, competition_id: String, round_id: String) -> bool:
	var drawn := false
	if round_id == LeagueAfc.LEAGUE_STAGE and competition_id == LeagueAfc.ELITE:
		drawn = LeagueAfcLeaguePhase.draw(season)
	elif round_id == LeagueAfc.GROUP_STAGE and competition_id == LeagueAfc.TWO:
		drawn = LeagueAfcGroups.draw(season)
	else:
		drawn = LeagueAfcKnockout.install(season, competition_id, round_id,
			LeagueAfcKnockout.pairs_for(season, competition_id, round_id))
	if drawn:
		LeagueAfcPrize.round_paid(competition_id, round_id, season.save.current_date())
		if not LeagueTieQuietCache.enabled:
			AfcAccessConstraints.audit()
	return drawn


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	if season == null or season.save == null:
		return
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	if not LeagueAfc.is_afc(competition_id) or round_id == "":
		return
	var date := season.save.current_date()
	var row := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;",
		[str(fixture.get("id", ""))])
	LeagueAfcPrize.fixture(competition_id, row, date)
	if not LeagueAfc.stage_complete(competition_id, round_id):
		return
	LeagueAfcPrize.round_paid(competition_id, round_id, date)
	LeagueContinentalDrops.route(competition_id, round_id,
		LeagueAfc.drops(competition_id, round_id))
	if round_id == LeagueAfc.FINAL:
		var winner := LeagueTieStore.winner_of(competition_id, round_id)
		if winner != "":
			season.save.put_meta(LeagueAfcDraw.WINNER_META % competition_id, winner)
	pump(season)
	rescope_bans()


static func rescope_bans() -> int:
	if not BanScope.available():
		return 0
	var moved := 0
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE kind = 'suspension' "
			+ "AND competition_id IN (?, ?);", LeagueAfc.IDS):
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if BanScopeQuery.remaining(club_id, competition_id) > 0:
			continue
		var target := BanScopeQuery.replacement(club_id, BanScope.KIND_AFC)
		if target == "" or target == competition_id:
			continue
		BanScopeRescope.move(str(row.get("player_id", "")), competition_id, target)
		moved += 1
	return moved


static func simulate_table(season: LeagueSeason, fixture: Dictionary, home_xi: Array,
		away_xi: Array) -> Dictionary:
	if season == null or not LeagueAfc.is_table_fixture(fixture):
		return {}
	return LeagueCupTie.table_score(season, fixture, home_xi, away_xi)


static func record_auto(season: LeagueSeason, fixture: Dictionary, home_goals: int,
		away_goals: int) -> Dictionary:
	if LeagueAfc.is_table_fixture(fixture):
		return {}
	return LeagueCupTie.record_auto(season, fixture, home_goals, away_goals)


static func record_decider(season: LeagueSeason, fixture: Dictionary,
		result: MatchDeciderSheet) -> Dictionary:
	if LeagueAfc.is_table_fixture(fixture):
		return {}
	return LeagueCupTie.record_decider(season, fixture, result)
