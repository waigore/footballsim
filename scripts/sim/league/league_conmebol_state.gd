class_name LeagueConmebolState
extends RefCounted


static func start(season: LeagueSeason) -> void:
	if season == null or season.save == null:
		return
	for competition_id in LeagueConmebol.active_ids(season.save):
		resume(season, str(competition_id))


static func resume(season: LeagueSeason, competition_id: String) -> void:
	_open_first_round(season, competition_id)
	pump(season)


static func _open_first_round(season: LeagueSeason, competition_id: String) -> void:
	var first := LeagueConmebol.first_round(competition_id)
	if first == "" or LeagueConmebol.has_stage(competition_id, first):
		return
	draw_stage(season, competition_id, first, LeagueConmebol.entrants(competition_id, first))


static func pump(season: LeagueSeason) -> int:
	if season == null or season.save == null:
		return 0
	var drawn := 0
	var moved := true
	while moved:
		moved = false
		for cid in LeagueConmebol.IDS:
			var competition_id := str(cid)
			for round_id in LeagueConmebol.round_ids(competition_id):
				var rid := str(round_id)
				if LeagueConmebol.has_stage(competition_id, rid):
					continue
				if not _ready(competition_id, rid):
					continue
				var pool := _pool_for(competition_id, rid)
				if pool.size() < 2:
					continue
				if draw_stage(season, competition_id, rid, pool):
					drawn += 1
					moved = true
	return drawn


static func _ready(competition_id: String, round_id: String) -> bool:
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
	var rule := LeagueConmebol.round_rule(competition_id, round_id)
	var ids := LeagueConmebol.round_ids(competition_id)
	var at := ids.find(round_id)
	if at > 0:
		var previous := str(ids[at - 1])
		if LeagueConmebol.has_stage(competition_id, previous) \
				and not LeagueConmebol.stage_complete(competition_id, previous):
			return false
	for feeder in (rule.get("feeds", []) as Array):
		var feeder_id := str(feeder)
		if not LeagueConmebol.has_stage(competition_id, feeder_id):
			return false
		if not LeagueConmebol.stage_complete(competition_id, feeder_id):
			return false
	return true


static func _pool_for(competition_id: String, round_id: String) -> Array:
	if LeagueConmebolKnockout.handles(competition_id, round_id):
		return LeagueConmebolKnockout.pool(competition_id, round_id)
	var rule := LeagueConmebol.round_rule(competition_id, round_id)
	return LeagueContinentalDrops.pool(competition_id, round_id, rule,
		LeagueConmebol.entrants(competition_id, round_id))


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
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var conditions := LeagueCupTie.conditions_for(season, fixture)
	conditions = PoissonModel.with_short_handicap(conditions, home_xi.size(), away_xi.size())
	var seed := LeagueSeasonSim.seed_for(season, str(fixture.get("id", "")))
	var score := PoissonModel.new(seed, home, away, str(conditions.get("weather", "clear")),
		conditions, {}, home_xi, away_xi).sample()
	return {"score": score, "extra": Vector2i.ZERO, "pens": Vector2i(-1, -1),
		"extra_time": false, "winner": ""}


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
