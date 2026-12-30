class_name LeagueSeasonSim
extends RefCounted


const FAST_LABEL := "Settling fast-sim fixtures..."

static var fast_budget_usec := 12000


static func fixture(season: LeagueSeason, fx: Dictionary) -> Dictionary:
	var fixture_id := str(fx["id"])
	var seed := seed_for(season, fixture_id)
	var cid := str(fx.get("competition_id", ""))
	if Friendlies.is_friendly(cid):
		return FriendlySim.fixture(season, fx)
	JobCareer.stamp(fixture_id, str(fx["home_club_id"]), str(fx["away_club_id"]))
	if LeagueUefa.is_continental(cid) or LeagueFinalsRules.is_fixture(fx):
		return _uefa_fixture(season, fx, seed)
	if LeagueCup.is_cup_fixture(fx):
		return _cup_fixture(season, fx, seed)
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var stage := str(fx.get("stage", ""))
	var home_xi := LineupSelection.pick(TeamData.get_team(home), cid, stage)
	var away_xi := LineupSelection.pick(TeamData.get_team(away), cid, stage)
	var sizes := [home_xi.size(), away_xi.size()]
	if LeagueFloor.short_of(sizes):
		return LeagueFloor.resolve(season, fx, sizes)
	var conditions := LeagueCupTie.conditions_for(season, fx)
	var mods := PoissonModel.with_short_handicap(conditions, int(sizes[0]), int(sizes[1]))
	var score := PoissonModel.new(seed, home, away, str(conditions["weather"]),
		mods, {}, home_xi, away_xi).sample()
	_record(season, fx, score, seed, Vector2i.ZERO, {}, home_xi, away_xi)
	LeagueSplits.maybe_apply_for(season, cid)
	PLRepository.shared().invalidate()
	return season.report(fixture_id)


static func _cup_fixture(season: LeagueSeason, fx: Dictionary, seed: int) -> Dictionary:
	var fixture_id := str(fx["id"])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var home_xi := LineupSelection.pick(TeamData.get_team(home), cid, stage)
	var away_xi := LineupSelection.pick(TeamData.get_team(away), cid, stage)
	var sizes := [home_xi.size(), away_xi.size()]
	if LeagueFloor.short_of(sizes):
		return LeagueFloor.resolve(season, fx, sizes)
	var sim := LeagueCupTie.simulate(season, fx, home_xi, away_xi)
	if sim.is_empty():
		return {}
	var score: Vector2i = sim["score"]
	_record(season, fx, score, seed, sim.get("extra", Vector2i.ZERO), sim,
		home_xi, away_xi)
	LeagueCupState.after_played(season, fx)
	PLRepository.shared().invalidate()
	return season.report(fixture_id)


static func _uefa_fixture(season: LeagueSeason, fx: Dictionary, seed: int) -> Dictionary:
	var fixture_id := str(fx["id"])
	var stage := str(fx.get("stage", ""))
	var cid := str(fx.get("competition_id", ""))
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var home_xi := LineupSelection.pick(TeamData.get_team(home), cid, stage)
	var away_xi := LineupSelection.pick(TeamData.get_team(away), cid, stage)
	var sizes := [home_xi.size(), away_xi.size()]
	if LeagueFloor.short_of(sizes):
		return LeagueFloor.resolve(season, fx, sizes)
	var score := Vector2i.ZERO
	if stage == LeagueUefa.LEAGUE_STAGE:
		var conditions := LeagueCupTie.conditions_for(season, fx)
		var mods := PoissonModel.with_short_handicap(conditions, int(sizes[0]), int(sizes[1]))
		score = PoissonModel.new(seed, home, away, str(conditions["weather"]),
			mods, {}, home_xi, away_xi).sample()
		_record_league(season, fx, score, seed, Vector2i.ZERO, {}, home_xi, away_xi)
	else:
		var sim := LeagueCupTie.simulate(season, fx, home_xi, away_xi)
		if sim.is_empty():
			return {}
		score = sim["score"]
		_record_league(season, fx, score, seed, sim.get("extra", Vector2i.ZERO), sim,
			home_xi, away_xi)
	LeagueUefaState.after_played(season, fx)
	LeagueFinalsSeries.after_played(season, fx)
	PLRepository.shared().invalidate()
	return season.report(fixture_id)


static func _record_league(season: LeagueSeason, fx: Dictionary, score: Vector2i,
		seed: int, extra: Vector2i = Vector2i.ZERO, sim: Dictionary = {},
		home_xi: Array = [], away_xi: Array = []) -> void:
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var hxi: Array = home_xi
	var axi: Array = away_xi
	var events := _events(fx, score, seed, hxi, axi, extra)
	score = MatchEvents.reduce_score(score, events, home, away)
	var table: LeagueStandings = null
	if stage == LeagueUefa.LEAGUE_STAGE:
		table = season.record.standings
	var wc := str(fx.get("competition_id", ""))
	if stage == LeagueUefa.LEAGUE_STAGE and LeagueUefa.is_continental(wc):
		LeaguePrizeSettle.uefa_win(wc, fixture_id, home, away, score.x, score.y,
			season.save.current_date())
	var pens: Vector2i = sim.get("pens", Vector2i(-1, -1))
	season.record.report.save_result(fixture_id, score.x, score.y, home, away,
		table, cid, pens.x, pens.y, bool(sim.get("extra_time", false)),
		str(sim.get("winner", "")))
	season.record.report.add_events(events)
	_record_appearances(season.record, fixture_id, cid, home, hxi, away, axi)
	LeagueSettle.auto(season.record, fixture_id, home, away, hxi, axi, events, seed,
		str(fx["kickoff"]), int(fx["matchday"]), cid)
	LeagueHighlights.store_auto(season.record, int(season.rng.seed), fixture_id, events,
		home, away)
	JobTick.after_fixture(season.save, fixture_id, home, away, score.x, score.y, "",
		str(fx["kickoff"]))
	NewsIngest.from_match(season, fx, events)


static func _record(season: LeagueSeason, fx: Dictionary, score: Vector2i, seed: int,
		extra: Vector2i = Vector2i.ZERO, sim: Dictionary = {},
		home_xi: Array = [], away_xi: Array = []) -> void:
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var cid := str(fx.get("competition_id", ""))
	var hxi: Array = home_xi
	var axi: Array = away_xi
	var events := _events(fx, score, seed, hxi, axi, extra)
	score = MatchEvents.reduce_score(score, events, home, away)
	var table: LeagueStandings = null
	if not LeagueCup.is_cup(cid) and not Friendlies.is_friendly(cid):
		table = season.record.standings
	var pens: Vector2i = sim.get("pens", Vector2i(-1, -1))
	season.record.report.save_result(fixture_id, score.x, score.y, home, away, table, cid,
		pens.x, pens.y, bool(sim.get("extra_time", false)), str(sim.get("winner", "")))
	season.record.report.add_events(events)
	_record_appearances(season.record, fixture_id, cid, home, hxi, away, axi)
	LeagueSettle.auto(season.record, fixture_id, home, away, hxi, axi, events, seed,
		str(fx["kickoff"]), int(fx["matchday"]), cid)
	LeagueHighlights.store_auto(season.record, int(season.rng.seed), fixture_id, events, home, away)
	JobTick.after_fixture(season.save, fixture_id, home, away, score.x, score.y, "",
		str(fx["kickoff"]))
	NewsIngest.from_match(season, fx, events)


static func _events(fx: Dictionary, score: Vector2i, seed: int, hxi: Array,
		axi: Array, extra: Vector2i = Vector2i.ZERO) -> Array:
	return MatchEvents.with_own_goals(seed, str(fx["id"]), str(fx["home_club_id"]),
		str(fx["away_club_id"]), hxi, axi, score.x, score.y, extra)


static func _record_appearances(record: LeagueRecord, fixture_id: String, competition_id: String,
		home: String, home_xi: Array, away: String, away_xi: Array) -> void:
	if not LeagueCup.is_cup(competition_id) and not LeagueUefa.is_continental(competition_id):
		return
	if LeagueCup.kind(competition_id) == "supercup":
		return
	record.report.record_appearances(fixture_id, home, _ids(home_xi))
	record.report.record_appearances(fixture_id, away, _ids(away_xi))


static func _ids(xi: Array) -> Array:
	var out: Array = []
	for p in xi:
		var id := str((p as Dictionary).get("id", ""))
		if id != "":
			out.append(id)
	return out


static func seed_for(season: LeagueSeason, fixture_id: String) -> int:
	var h := 0
	for i in range(fixture_id.length()):
		h = int((h * 31 + fixture_id.unicode_at(i)) % 2147483647)
	return int(season.rng.seed) + h


static func fast_day_settle_all(season: LeagueSeason, fixtures: Array) -> Array:
	return SeasonFastDay.settle_all(season, fixtures)


static func fast_day_begin(season: LeagueSeason, fixtures: Array) -> Dictionary:
	return SeasonFastDay.begin(season, fixtures)


static func fast_day_step(state: Dictionary, budget_usec: int = 0) -> bool:
	return SeasonFastDay.step(state, budget_usec)


static func fast_day_needs_split(season: LeagueSeason, competition_id: String) -> bool:
	return SeasonFastDay._needs_split(season, competition_id)


static func fast_cache_acquire(save: LeagueSave) -> SeasonFastCache:
	return SeasonFastCache.acquire(save)


static func fast_cache_invalidate(save_path: String = "") -> void:
	SeasonFastCache.invalidate(save_path)


static func fast_cache_reset() -> void:
	SeasonFastCache.reset()

