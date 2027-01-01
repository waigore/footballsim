class_name LeagueUefaState
extends RefCounted


class _Pipeline extends ContinentalStagePipeline:
	func all_ids() -> Array:
		return LeagueUefa.IDS

	func active_ids(save: LeagueSave) -> Array:
		return LeagueUefa.active_ids(save)

	func round_ids(competition_id: String) -> Array:
		return LeagueUefa.round_ids(competition_id)

	func round_rule(competition_id: String, round_id: String) -> Dictionary:
		return LeagueUefa.round_rule(competition_id, round_id)

	func has_stage(competition_id: String, round_id: String) -> bool:
		return LeagueUefa.has_stage(competition_id, round_id)

	func stage_complete(competition_id: String, round_id: String) -> bool:
		return LeagueUefa.stage_complete(competition_id, round_id)

	func drops(competition_id: String, round_id: String) -> Array:
		return LeagueUefa.drops(competition_id, round_id)

	func entrants(competition_id: String, round_id: String) -> Array:
		return LeagueUefa.entrants(competition_id, round_id)

	func ready(competition_id: String, round_id: String) -> bool:
		if round_id == LeagueUefa.LEAGUE_STAGE:
			return LeagueUefaState.ready_for_league_phase(competition_id)
		return super.ready(competition_id, round_id)

	func draw_round(season: LeagueSeason, competition_id: String, round_id: String) -> bool:
		if round_id == LeagueUefa.LEAGUE_STAGE:
			return LeagueUefaState.draw_league_phase(season, competition_id)
		return super.draw_round(season, competition_id, round_id)

	func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
			pool: Array) -> bool:
		return LeagueUefaState.draw_stage(season, competition_id, round_id, pool)


static var _pipeline: _Pipeline = _Pipeline.new()


static func start(season: LeagueSeason) -> void:
	_pipeline.start(season)


static func resume(season: LeagueSeason, competition_id: String) -> void:
	_pipeline.resume(season, competition_id)


static func pump(season: LeagueSeason) -> int:
	return _pipeline.pump(season)


static func advance(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		_seed_knockout(season, competition_id)
		return
	LeagueContinentalDrops.route(competition_id, round_id,
		LeagueUefa.drops(competition_id, round_id))
	pump(season)


static func ready_for_league_phase(competition_id: String) -> bool:
	for feeder in _feeder_rounds(competition_id):
		if not LeagueUefa.has_stage(competition_id, feeder):
			return false
		if LeagueUefa.stage_complete(competition_id, feeder):
			continue
		if _pool_for(competition_id, feeder).size() >= 2:
			return false
	return true


static func _feeder_rounds(competition_id: String) -> Array:
	return LeagueUefaLeaguePhase._feeder_rounds(competition_id)


static func _pool_for(competition_id: String, round_id: String) -> Array:
	return LeagueContinentalDrops.pool(competition_id, round_id,
		LeagueUefa.round_rule(competition_id, round_id),
		LeagueUefa.entrants(competition_id, round_id))


static func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
		pool: Array) -> bool:
	if season == null or season.save == null:
		return false
	return LeagueEuropeDraws.draw_stage(season, competition_id, round_id, pool)


static func draw_league_phase(season: LeagueSeason, competition_id: String) -> bool:
	return LeagueUefaLeaguePhase.draw(season, competition_id)


static func _seed_knockout(season: LeagueSeason, competition_id: String) -> void:
	LeagueUefaKnockout.seed(season, competition_id)


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueAfc.is_afc(competition_id):
		LeagueAfcState.after_played(season, fixture)
		return
	if LeagueContinental.confederation_of(competition_id) == LeagueContinental.CONMEBOL:
		LeagueConmebolState.after_played(season, fixture)
		return
	if not LeagueUefa.is_continental(competition_id):
		return
	var round_id := str(fixture.get("stage", ""))
	if round_id == "" or not LeagueUefa.stage_complete(competition_id, round_id):
		return
	var date := season.save.current_date()
	if round_id == LeagueUefa.LEAGUE_STAGE:
		LeaguePrizeSettle.uefa_place(competition_id, date)
		advance(season, competition_id, round_id)
		return
	LeaguePrizeSettle.uefa_round(competition_id, round_id, date)
	LeagueUefaKnockout.after_round(season, competition_id, round_id)
	advance(season, competition_id, round_id)


static func record_auto(season: LeagueSeason, fixture: Dictionary,
		home_goals: int, away_goals: int) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueAfc.is_afc(competition_id):
		return LeagueAfcState.record_auto(season, fixture, home_goals, away_goals)
	if LeagueContinental.confederation_of(competition_id) == LeagueContinental.CONMEBOL:
		return LeagueConmebolState.record_auto(season, fixture, home_goals, away_goals)
	if not LeagueUefa.is_continental(competition_id):
		return {}
	return LeagueCupTie.record_auto(season, fixture, home_goals, away_goals)


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		engine: MatchEngine) -> Dictionary:
	return record_decider(season, fixture, engine.decider_result())


static func record_decider(season: LeagueSeason, fixture: Dictionary,
		result: MatchDeciderSheet) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	if LeagueAfc.is_afc(competition_id):
		return LeagueAfcState.record_decider(season, fixture, result)
	if LeagueContinental.confederation_of(competition_id) == LeagueContinental.CONMEBOL:
		return LeagueConmebolState.record_decider(season, fixture, result)
	if not LeagueUefa.is_continental(competition_id) or round_id == LeagueUefa.LEAGUE_STAGE:
		return {}
	return LeagueCupTie.record_decider(season, fixture, result)
