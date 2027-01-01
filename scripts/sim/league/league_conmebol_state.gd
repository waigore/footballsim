class_name LeagueConmebolState
extends RefCounted


class _Pipeline extends ContinentalStagePipeline:
	func all_ids() -> Array:
		return LeagueConmebol.IDS

	func active_ids(save: LeagueSave) -> Array:
		return LeagueConmebol.active_ids(save)

	func round_ids(competition_id: String) -> Array:
		return LeagueConmebol.round_ids(competition_id)

	func round_rule(competition_id: String, round_id: String) -> Dictionary:
		return LeagueConmebol.round_rule(competition_id, round_id)

	func has_stage(competition_id: String, round_id: String) -> bool:
		return LeagueConmebol.has_stage(competition_id, round_id)

	func stage_complete(competition_id: String, round_id: String) -> bool:
		return LeagueConmebol.stage_complete(competition_id, round_id)

	func drops(competition_id: String, round_id: String) -> Array:
		return LeagueConmebol.drops(competition_id, round_id)

	func entrants(competition_id: String, round_id: String) -> Array:
		return LeagueConmebol.entrants(competition_id, round_id)

	func ready(competition_id: String, round_id: String) -> bool:
		if LeagueConmebolKnockout.handles(competition_id, round_id):
			var previous := LeagueConmebolKnockout.previous_round(competition_id, round_id)
			if previous == "" or not LeagueConmebol.has_stage(competition_id, previous) \
					or not LeagueConmebol.stage_complete(competition_id, previous):
				return false
			if competition_id == "SUD" and round_id == "KOPO":
				var group := LeagueConmebol.GROUP_STAGE
				if not LeagueConmebol.has_stage("LIB", group) \
						or not LeagueConmebol.stage_complete("LIB", group):
					return false
			return true
		return rounds_ready(competition_id, round_id)

	func pool_for(season: LeagueSeason, competition_id: String, round_id: String) -> Array:
		if LeagueConmebolKnockout.handles(competition_id, round_id):
			return LeagueConmebolKnockout.pool(competition_id, round_id)
		return super.pool_for(season, competition_id, round_id)

	func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
			pool: Array) -> bool:
		return LeagueConmebolState.draw_stage(season, competition_id, round_id, pool)


static var _pipeline: _Pipeline = _Pipeline.new()


static func start(season: LeagueSeason) -> void:
	_pipeline.start(season)


static func resume(season: LeagueSeason, competition_id: String) -> void:
	_pipeline.resume(season, competition_id)


static func pump(season: LeagueSeason) -> int:
	return _pipeline.pump(season)


static func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
		pool: Array) -> bool:
	if season == null or season.save == null:
		return false
	if round_id == LeagueConmebol.GROUP_STAGE:
		var entries: Array = []
		for club in pool:
			entries.append([competition_id, str(club), LeagueConmebol.GROUP_STAGE])
		LeagueMembership.add_roles(entries)
		return LeagueGroupStage.draw(season, competition_id)
	if LeagueConmebolKnockout.handles(competition_id, round_id):
		return LeagueConmebolKnockout.draw(season, competition_id, round_id)
	return LeagueEuropeDraws.draw_stage(season, competition_id, round_id, pool)


static func advance(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	var drops := LeagueConmebol.drops(competition_id, round_id)
	if round_id == LeagueConmebol.GROUP_STAGE and not drops.is_empty():
		LeagueContinentalDrops.route_clubs(drops,
			LeagueConmebolKnockout.place_clubs(competition_id, 3))
	else:
		LeagueContinentalDrops.route(competition_id, round_id, drops)
	pump(season)


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	if season == null or season.save == null:
		return
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueContinental.confederation_of(competition_id) != LeagueContinental.CONMEBOL:
		return
	var round_id := str(fixture.get("stage", ""))
	if round_id == "":
		return
	var date := season.save.current_date()
	var fixture_id := str(fixture.get("id", ""))
	if round_id == LeagueConmebol.GROUP_STAGE:
		var row := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
		var home := str(row.get("home_club_id", fixture.get("home_club_id", "")))
		var away := str(row.get("away_club_id", fixture.get("away_club_id", "")))
		var home_goals := int(row.get("home_goals", fixture.get("home_goals", 0)))
		var away_goals := int(row.get("away_goals", fixture.get("away_goals", 0)))
		LeaguePrizeSettle.conmebol_win(competition_id, fixture_id, home, away,
			home_goals, away_goals, date)
	if not LeagueConmebol.stage_complete(competition_id, round_id):
		return
	LeaguePrizeSettle.conmebol_round(competition_id, round_id, date)
	advance(season, competition_id, round_id)


static func simulate_table(season: LeagueSeason, fixture: Dictionary, home_xi: Array,
		away_xi: Array) -> Dictionary:
	if season == null or not LeagueConmebol.is_table_fixture(fixture):
		return {}
	return LeagueContinental.table_score(season, fixture, home_xi, away_xi)


static func record_auto(season: LeagueSeason, fixture: Dictionary,
		home_goals: int, away_goals: int) -> Dictionary:
	if season == null or season.save == null:
		return {}
	if LeagueContinental.confederation_of(str(fixture.get("competition_id", ""))) \
			!= LeagueContinental.CONMEBOL:
		return {}
	if LeagueConmebol.is_table_fixture(fixture):
		return {}
	return LeagueCupTie.record_auto(season, fixture, home_goals, away_goals)


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		engine: MatchEngine) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueContinental.confederation_of(competition_id) != LeagueContinental.CONMEBOL:
		return {}
	if LeagueConmebol.is_table_fixture(fixture):
		return {}
	return LeagueCupTie.record_engine(season, fixture, engine)


static func record_decider(season: LeagueSeason, fixture: Dictionary,
		result: MatchDeciderSheet) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueContinental.confederation_of(competition_id) != LeagueContinental.CONMEBOL:
		return {}
	if LeagueConmebol.is_table_fixture(fixture):
		return {}
	return LeagueCupTie.record_decider(season, fixture, result)
