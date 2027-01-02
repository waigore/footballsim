class_name LeagueCupTie
extends RefCounted


static func simulate(season: LeagueSeason, fixture: Dictionary, home_lineup: Array = [],
		away_lineup: Array = []) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := LeagueTieStore.tie_index_of(str(fixture.get("id", "")))
	var tie := LeagueTieStore.one(competition_id, round_id, tie_index)
	if tie.is_empty():
		if LeagueConmebol.is_table_fixture(fixture):
			return LeagueConmebolState.simulate_table(season, fixture, home_lineup,
				away_lineup)
		return LeagueAfcState.simulate_table(season, fixture, home_lineup, away_lineup)
	var rule := LeagueFinalsRules.rule_for(LeagueCup.round_rule(competition_id, round_id),
		competition_id, round_id)
	var seed := LeagueSeasonSim.seed_for(season, str(fixture.get("id", "")))
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var conditions: Dictionary = conditions_for(season, fixture)
	var home_xi: Array = home_lineup
	if home_xi.is_empty():
		home_xi = LineupSelection.pick(TeamData.get_team(home), competition_id, round_id)
	var away_xi: Array = away_lineup
	if away_xi.is_empty():
		away_xi = LineupSelection.pick(TeamData.get_team(away), competition_id, round_id)
	conditions = PoissonModel.with_short_handicap(conditions, home_xi.size(), away_xi.size())
	var score := _model(competition_id, round_id, seed, home, away, conditions,
		home_xi, away_xi).sample()
	var goals := LeagueTieStore.leg_totals(tie, home, score.x, score.y)
	var goals_home := int(goals[0])
	var goals_away := int(goals[1])
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := false
	var extra := Vector2i.ZERO
	var pens := Vector2i(-1, -1)
	var winner := ""
	if last:
		if goals_home == goals_away and bool(rule.get("extra_time", true)):
			var et := LeagueTie.extra_time_goals(seed, home, away, conditions,
				home_xi, away_xi)
			score += et
			extra = et
			var added := LeagueTieStore.leg_totals(tie, home, score.x, score.y)
			goals_home = int(added[0])
			goals_away = int(added[1])
			extra_time = true
		if goals_home == goals_away:
			var tie_home := str(tie.get("home_club_id", ""))
			var tie_away := str(tie.get("away_club_id", ""))
			pens = LeagueTie.shootout(seed, tie_home, tie_away)
			winner = tie_home if pens.x > pens.y else tie_away
		else:
			winner = str(tie.get("home_club_id", "")) if goals_home > goals_away \
				else str(tie.get("away_club_id", ""))
	LeagueTieStore.store(competition_id, round_id, tie_index, goals_home, goals_away, winner,
		pens, extra_time)
	return {
		"score": score, "extra": extra, "pens": pens, "extra_time": extra_time,
		"winner": winner,
	}


static func table_score(season: LeagueSeason, fixture: Dictionary, home_xi: Array,
		away_xi: Array) -> Dictionary:
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var conditions := conditions_for(season, fixture)
	conditions = PoissonModel.with_short_handicap(conditions, home_xi.size(), away_xi.size())
	var seed := LeagueSeasonSim.seed_for(season, str(fixture.get("id", "")))
	var score := PoissonModel.new(seed, home, away, str(conditions.get("weather", "clear")),
		conditions, {}, home_xi, away_xi).sample()
	return {"score": score, "extra": Vector2i.ZERO, "pens": Vector2i(-1, -1),
		"extra_time": false, "winner": ""}


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		engine: MatchEngine) -> Dictionary:
	return record_decider(season, fixture, engine.decider_result())


static func record_decider(season: LeagueSeason, fixture: Dictionary,
		result: MatchDeciderSheet) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := LeagueTieStore.tie_index_of(str(fixture.get("id", "")))
	var tie := LeagueTieStore.one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	var rule := LeagueFinalsRules.rule_for(LeagueCup.round_rule(competition_id, round_id),
		competition_id, round_id)
	var home := str(fixture.get("home_club_id", ""))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var goals := LeagueTieStore.leg_totals(tie, home, int(result.score[0]),
		int(result.score[1]))
	var goals_home := int(goals[0])
	var goals_away := int(goals[1])
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := result.extra_time_played()
	var pens := result.shootout_pens()
	if pens.x >= 0 and home != tie_home:
		pens = Vector2i(pens.y, pens.x)
	var winner := ""
	if last:
		if goals_home == goals_away:
			winner = result.winner_club()
			if winner != tie_home and winner != tie_away:
				winner = ""
			if winner == "" and pens.x >= 0:
				winner = LeagueShootout.winner_of(pens, tie_home, tie_away)
		else:
			winner = tie_home if goals_home > goals_away else tie_away
	LeagueTieStore.store(competition_id, round_id, tie_index, goals_home, goals_away, winner,
		pens, extra_time)
	return {
		"pens": pens, "extra_time": extra_time, "winner": winner,
		"extra": result.extra_time_goals(),
	}


static func record_auto(season: LeagueSeason, fixture: Dictionary,
		home_goals: int, away_goals: int) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := LeagueTieStore.tie_index_of(str(fixture.get("id", "")))
	var tie := LeagueTieStore.one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	var rule := LeagueFinalsRules.rule_for(LeagueCup.round_rule(competition_id, round_id),
		competition_id, round_id)
	var seed := LeagueSeasonSim.seed_for(season, str(fixture.get("id", "")))
	var home := str(fixture.get("home_club_id", ""))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var goals := LeagueTieStore.leg_totals(tie, home, home_goals, away_goals)
	var goals_home := int(goals[0])
	var goals_away := int(goals[1])
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := false
	var pens := Vector2i(-1, -1)
	var conditions := conditions_for(season, fixture)
	var away_club := str(fixture.get("away_club_id", ""))
	var home_xi := LineupSelection.pick(TeamData.get_team(home), competition_id, round_id)
	var away_xi := LineupSelection.pick(TeamData.get_team(away_club), competition_id,
		round_id)
	conditions = PoissonModel.with_short_handicap(conditions, home_xi.size(), away_xi.size())
	if last and goals_home == goals_away and bool(rule.get("extra_time", true)):
		var et := LeagueTie.extra_time_goals(seed, home, away_club, conditions,
			home_xi, away_xi)
		var added := LeagueTieStore.leg_totals({"home_club_id": tie_home, "home_goals": 0,
			"away_goals": 0}, home, et.x, et.y)
		goals_home += int(added[0])
		goals_away += int(added[1])
		extra_time = true
	if last and goals_home == goals_away:
		pens = LeagueTie.shootout(seed, tie_home, tie_away)
	var winner := ""
	if last:
		if goals_home == goals_away:
			winner = LeagueShootout.winner_of(pens, tie_home, tie_away)
		else:
			winner = tie_home if goals_home > goals_away else tie_away
	LeagueTieStore.store(competition_id, round_id, tie_index, goals_home, goals_away, winner,
		pens, extra_time)
	return {"pens": pens, "extra_time": extra_time, "winner": winner}


static func _model(competition_id: String, round_id: String, seed: int, home: String,
		away: String, conditions: Dictionary, home_xi: Array = [],
		away_xi: Array = []) -> PoissonModel:
	return PoissonModel.new(seed, home, away, str(conditions.get("weather", "clear")),
		conditions, {}, home_xi, away_xi)


static func conditions_for(season: LeagueSeason, fixture: Dictionary) -> Dictionary:
	var seed := int(season.rng.seed)
	var key := str(fixture.get("id", ""))
	var kickoff := str(fixture.get("kickoff", ""))
	var cond := FixtureConditions.of(seed, key, kickoff)
	var neutral := neutral_modifiers(str(fixture.get("competition_id", "")),
		str(fixture.get("stage", "")))
	if neutral.is_empty() and str(fixture.get("venue", "")) != "":
		neutral = {"home": neutral_factor("home"), "away": neutral_factor("away")}
	if not neutral.is_empty():
		cond.merge(neutral, true)
	return cond


static func neutral_modifiers(competition_id: String, round_id: String) -> Dictionary:
	if competition_id == "" or round_id == "":
		return {}
	if not LeagueCup.is_neutral(competition_id, round_id):
		return {}
	return {"home": neutral_factor("home"), "away": neutral_factor("away")}


static func neutral_factor(side: String) -> float:
	var neutral := (PoissonModel.HOME_XG + PoissonModel.AWAY_XG) * 0.5
	if side == "home":
		return neutral / PoissonModel.HOME_XG
	return neutral / PoissonModel.AWAY_XG
