class_name TestKnockoutEnvelope
extends RefCounted


static func _engine(seed_in: int, home: String = "ENG-MUN1", away: String = "ENG-MCI1",
		rules: Dictionary = {}) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, home, away, Callable(), rules)
	eng.verbose = false
	return eng


static func _level(seed_in: int) -> MatchEngine:
	var eng := _engine(seed_in)
	eng.requires_winner = true
	eng.score = [0, 0]
	eng.teams[0]["score"] = 0
	eng.teams[1]["score"] = 0
	return eng


static func shootout_state(seed_in: int = 4702) -> Dictionary:
	var eng := _engine(seed_in)
	eng.requires_winner = true
	eng.extra_time_allowed = false
	eng._begin_shootout()
	var guard := 0
	while not eng.shootout_done and guard < 40:
		guard += 1
		eng._take_shootout_kick()
	return KnockoutConstraints.shootout_state(eng)


static func straight_to_pens(seed_in: int) -> Dictionary:
	var eng := _level(seed_in)
	eng.extra_time_allowed = false
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	return {
		"phase": str(eng.phase),
		"half": int(eng.half),
		"extra_time_event": _has_event(eng, "extra_time"),
		"shootout_start_event": _has_event(eng, "shootout_start"),
	}


static func extra_time_break(seed_in: int) -> Dictionary:
	var eng := _level(seed_in)
	eng.half = 2
	eng.phase = "play"
	eng.clock = 5401.0
	eng.added[1] = 0.0
	eng.tick()
	return {"phase": str(eng.phase)}


static func shootout_order(seed_in: int) -> Dictionary:
	var eng := _level(seed_in)
	eng._begin_shootout()
	var sizes: Array = []
	var last_ids: Array = []
	var keeper_ids: Array = []
	for side in range(2):
		var ids: Array = eng.shootout_ids[side]
		sizes.append(ids.size())
		last_ids.append(int(ids[ids.size() - 1]) if not ids.is_empty() else -1)
		var keeper = eng._gk_of(side)
		keeper_ids.append(int(keeper.id) if keeper != null else -1)
	var fresh := _engine(1)
	return {
		"sizes": sizes,
		"last_ids": last_ids,
		"keeper_ids": keeper_ids,
		"limit": int(eng.shootout_limit),
		"fresh_limit": int(fresh.shootout_limit),
	}


static func short_side_limit(seed_in: int) -> Dictionary:
	var eng := _level(seed_in)
	var left := 0
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			left += 1
			if left > 3:
				p.sent_off = true
	eng._begin_shootout()
	return {"limit": int(eng.shootout_limit)}


static func extra_time_goals(seed_in: int, et_grant_done: bool,
		regulation_score: Array, score: Array) -> Dictionary:
	var eng := _level(seed_in)
	eng.et_grant_done = et_grant_done
	eng.regulation_score = regulation_score.duplicate()
	eng.score = score.duplicate()
	return {
		"played": eng.extra_time_played(),
		"goals": eng.extra_time_goals(),
	}


static func snapshot_keeps_decider(seed_in: int, extra_time_allowed: bool,
		regulation_score: Array) -> Dictionary:
	var eng := _level(seed_in)
	eng.extra_time_allowed = extra_time_allowed
	eng.regulation_score = regulation_score.duplicate()
	var snap := eng.to_dict()
	var other := _engine(2)
	other.from_dict(snap)
	return {
		"extra_time_allowed": bool(other.extra_time_allowed),
		"regulation_score": (other.regulation_score as Array).duplicate(),
	}


static func neutral_edges(seed_in: int, home: String, away: String,
		rules: Dictionary) -> Dictionary:
	var neutral := _engine(seed_in, home, away, rules)
	var plain := _engine(seed_in, home, away)
	return {
		"neutral_home_advantage": float(neutral.home_advantage),
		"neutral_venue": bool(neutral.neutral_venue),
		"venue": str(neutral.venue()),
		"plain_home_advantage": float(plain.home_advantage),
	}


static func record_watched(season: LeagueSeason, seed_in: int, home: String, away: String,
		spec: Dictionary) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.requires_winner = bool(spec.get("requires_winner", false))
	eng.extra_time_allowed = bool(spec.get("extra_time_allowed", true))
	if spec.has("score"):
		eng.score = (spec["score"] as Array).duplicate()
	if spec.has("regulation_score"):
		eng.regulation_score = (spec["regulation_score"] as Array).duplicate()
	eng.et_grant_done = bool(spec.get("et_grant_done", false))
	if spec.has("shootout"):
		eng.shootout = (spec["shootout"] as Array).duplicate(true)
	if spec.has("shootout_score"):
		eng.shootout_score = (spec["shootout_score"] as Array).duplicate()
	eng.winner = int(spec.get("winner", -1))
	eng.phase = str(spec.get("phase", "full_time"))
	season.record_engine(eng)
	return {"phase": str(eng.phase), "score": [int(eng.score[0]), int(eng.score[1])]}


static func uefa_guards(season: LeagueSeason, fx: Dictionary, seed_in: int) -> Dictionary:
	var bare := _engine(seed_in)
	return {
		"null_season": LeagueUefaState.record_engine(null, fx, bare).is_empty(),
		"league_fixture": LeagueUefaState.record_engine(
			season, {"competition_id": "PL"}, bare).is_empty(),
		"league_stage": LeagueUefaState.record_engine(season,
			{"competition_id": "UCL", "stage": LeagueUefa.LEAGUE_STAGE}, bare).is_empty(),
	}


static func _has_event(eng: MatchEngine, kind: String) -> bool:
	for e in eng.events:
		if str((e as Dictionary).get("type", "")) == kind:
			return true
	return false
