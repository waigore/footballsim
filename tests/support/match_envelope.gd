class_name TestMatchEnvelope
extends RefCounted


static func finish_active(seed_in: int, home: String, away: String,
		home_goals: int, away_goals: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.score = [home_goals, away_goals]
	eng.phase = "full_time"
	LeagueSeason.engine_finished(eng)
	return {"score": [int(eng.score[0]), int(eng.score[1])]}


static func finish_late(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.half = 2
	eng.clock = 5399.5
	eng.added[1] = 0.0
	var zero_budget := eng.run_to_full_time(0)
	var completed := eng.run_to_full_time()
	var facts := {
		"zero_budget": zero_budget,
		"completed": completed,
		"phase": str(eng.phase),
		"score": [int(eng.score[0]), int(eng.score[1])],
	}
	LeagueSettle.record_match(eng)
	return facts


static func finish_substituted_goals(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	var scorer := _outfield(eng, 0)
	var away_scorer := _outfield(eng, 1)
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	eng.ball.last_touch_id = away_scorer.id
	eng.ball.last_touch_team = 1
	eng._score_goal(0)
	var facts := {
		"score": [int(eng.score[0]), int(eng.score[1])],
		"bench": eng._bring_on(0, scorer, false, false, {}),
		"scorer_key": str(scorer.key),
		"away_key": str(away_scorer.key),
		"before_line": LeagueLedger.player_line(str(scorer.key)),
	}
	LeagueSeason.engine_finished(eng)
	return facts


static func finish_skipped_goal(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.half = 2
	eng.clock = 5399.5
	eng.added[1] = 0.0
	var scorer := _outfield(eng, 0)
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	var bench := eng._bring_on(0, scorer, false, false, {})
	for i in range(650):
		eng._emit("pass", "pass %d" % i, 0, eng.players[0])
	var completed := eng.run_to_full_time()
	LeagueSettle.record_match(eng)
	return {"completed": completed, "bench": bench, "scorer_key": str(scorer.key)}


static func finish_assisted_goal(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	var scorer: MatchPlayer = null
	var helper: MatchPlayer = null
	for p in eng.players:
		if p.team != 0 or p.is_gk:
			continue
		if scorer == null:
			scorer = p
		else:
			helper = p
			break
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng.ball.assist_id = helper.id
	eng.ball.assist_time = eng.clock
	eng._score_goal(1)
	eng.phase = "full_time"
	LeagueSeason.engine_finished(eng)
	return {"helper_key": str(helper.key), "helper_name": str(helper.name)}


static func finish_shootout(season: LeagueSeason, seed_in: int, home: String, away: String,
		pens_home: int, pens_away: int, winner: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.score = [1, 1]
	eng.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	eng.shootout_score = [pens_home, pens_away]
	eng.winner = winner
	eng.phase = "full_time"
	season.record_engine(eng)
	return {"pens": [int(eng.shootout_score[0]), int(eng.shootout_score[1])]}


static func finish_recorded(season: LeagueSeason, seed_in: int, home: String, away: String,
		home_goals: int, away_goals: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.score = [home_goals, away_goals]
	eng.phase = "full_time"
	season.record_engine(eng)
	return {"score": [int(eng.score[0]), int(eng.score[1])]}


static func finish_friendly(season: LeagueSeason, seed_in: int, home: String, away: String,
		pens_home: int, pens_away: int, winner: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.tick()
	var hurt = eng.players[0]
	hurt.injured = true
	eng.requires_winner = true
	eng.extra_time_allowed = false
	eng.score = [1, 1]
	eng.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	eng.shootout_score = [pens_home, pens_away]
	eng.winner = winner
	eng.phase = "full_time"
	season.record_engine(eng)
	return {"hurt_key": str(hurt.key)}


static func _engine(seed_in: int, home: String, away: String) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, home, away)
	eng.verbose = false
	return eng


static func _outfield(eng: MatchEngine, team: int) -> MatchPlayer:
	for p in eng.players:
		if p.team == team and not p.is_gk:
			return p
	return null
