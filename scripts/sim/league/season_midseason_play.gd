class_name SeasonMidseasonPlay
extends RefCounted




static func simulate_plain(state: Dictionary, fx: Dictionary) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	var cid := str(fx.get("competition_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	if not cache.attrs.has(home):
		cache.xi(home)
	if not cache.attrs.has(away):
		cache.xi(away)
	var fixture_hash := absi(fixture_id.hash())
	var score := Vector2i.ZERO
	var from_seed := false
	var seed_scores: Dictionary = state["seed_scores"]
	if not seed_scores.is_empty():
		var seed_key := "%s|%s|%s|%s" % [cid, home, away, str(fx.get("kickoff", ""))]
		if seed_scores.has(seed_key):
			var pair: Variant = seed_scores[seed_key]
			if pair is Array and (pair as Array).size() >= 2:
				score = Vector2i(int(pair[0]), int(pair[1]))
				from_seed = true
	if not from_seed:
		score = SeasonMidseasonSampler.sample_hash(state, fixture_hash, home, away)
	var stage := str(fx.get("stage", ""))
	flush.add_fixture(cid, stage, fixture_id, score.x, score.y)
	_attribute(state, fx, score, fixture_hash)
	var kind := _kind_of(state, cid)
	if kind == "continental":
		fixture_prize(state, fx, score)
	var table := false
	if kind == "league":
		table = stage == ""
	elif kind == "continental" and stage == LeagueUefa.LEAGUE_STAGE:
		table = LeagueContinental.confederation_of(cid) == LeagueContinental.UEFA
	if table:
		var points := _table_points(state, cid)
		flush.add_table_match(home, away, cid, score.x, score.y, points.x, points.y)
	count(state, from_seed)


static func simulate_league(state: Dictionary, cid: String, fixture_id: String,
		home: String, away: String, kickoff: String) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	if not cache.attrs.has(home):
		cache.xi(home)
	if not cache.attrs.has(away):
		cache.xi(away)
	var fixture_hash := absi(fixture_id.hash())
	var score := Vector2i.ZERO
	var from_seed := false
	var seed_scores: Dictionary = state["seed_scores"]
	if not seed_scores.is_empty():
		var seed_key := "%s|%s|%s|%s" % [cid, home, away, kickoff]
		if seed_scores.has(seed_key):
			var pair: Variant = seed_scores[seed_key]
			if pair is Array and (pair as Array).size() >= 2:
				score = Vector2i(int(pair[0]), int(pair[1]))
				from_seed = true
	if not from_seed:
		score = SeasonMidseasonSampler.sample_hash(state, fixture_hash, home, away)
	flush.add_fixture(cid, "", fixture_id, score.x, score.y)
	_attribute_fields(state, cid, fixture_id, home, away, kickoff, score, fixture_hash)
	var points := _table_points(state, cid)
	flush.add_table_match(home, away, cid, score.x, score.y, points.x, points.y)
	count(state, from_seed)


static func simulate_tie(state: Dictionary, fx: Dictionary, tie_in: Dictionary) -> Dictionary:
	var season: LeagueSeason = state["season"]
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	var cid := str(fx.get("competition_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var stage := str(fx.get("stage", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var tie: Dictionary = tie_in.duplicate(true)
	var home_xi := cache.xi(home)
	var away_xi := cache.xi(away)
	var seed := LeagueSeasonSim.seed_for(season, fixture_id)
	var fixture_hash := absi(fixture_id.hash())
	var shot := SeasonMidseasonSampler.sample_hash(state, fixture_hash, home, away)
	var rule := LeagueFinalsRules.rule_for(LeagueCup.round_rule(cid, stage), cid, stage)
	var legs := maxi(int(rule.get("legs", 1)), 1)
	var leg := maxi(int(fx.get("leg", 1)), 1)
	var extra_allowed := bool(rule.get("extra_time", true))
	var totals := LeagueTieStore.leg_totals(tie, home, shot.x, shot.y)
	var gh := int(totals[0])
	var ga := int(totals[1])
	var last := leg >= legs
	var extra_time := false
	var pens := Vector2i(-1, -1)
	var winner := ""
	if last:
		if gh == ga and extra_allowed:
			var mods := PoissonModel.with_short_handicap({}, home_xi.size(), away_xi.size())
			var et := PoissonModel.extra_time_goals(seed + 4177, home, away, mods, "clear",
				home_xi, away_xi)
			shot += et
			extra_time = true
			totals = LeagueTieStore.leg_totals(tie, home, shot.x, shot.y)
			gh = int(totals[0])
			ga = int(totals[1])
		var tie_home := str(tie.get("home_club_id", ""))
		var tie_away := str(tie.get("away_club_id", ""))
		if gh == ga:
			pens = LeagueTie.shootout(seed, tie_home, tie_away)
			winner = tie_home if pens.x > pens.y else tie_away
		else:
			winner = tie_home if gh > ga else tie_away
	tie["home_goals"] = gh
	tie["away_goals"] = ga
	tie["winner_club_id"] = winner
	tie["pens_home"] = pens.x
	tie["pens_away"] = pens.y
	tie["extra_time"] = 1 if extra_time else 0
	var tie_index := LeagueTieStore.tie_index_of(fixture_id)
	flush.add_tie(cid, stage, tie_index, gh, ga, winner, pens.x, pens.y, extra_time)
	flush.add_fixture(cid, stage, fixture_id, shot.x, shot.y, pens.x, pens.y, extra_time,
		winner)
	_attribute(state, fx, shot, fixture_hash)
	fixture_prize(state, fx, shot)
	count(state, false)
	return tie


static func _table_points(state: Dictionary, cid: String) -> Vector2i:
	var cache_v: Variant = state.get("table_points")
	if not (cache_v is Dictionary):
		cache_v = {}
		state["table_points"] = cache_v
	var cache: Dictionary = cache_v
	var found: Variant = cache.get(cid)
	if found is Vector2i:
		return found
	var rules: Dictionary = (state["season"] as LeagueSeason).save.rules_for(cid)
	var points := Vector2i(int(rules.get("win_points", 3)), int(rules.get("draw_points", 1)))
	cache[cid] = points
	return points


static func _kind_of(state: Dictionary, cid: String) -> String:
	var kinds: Dictionary = state["kinds"]
	var found: Variant = kinds.get(cid)
	if found != null:
		return str(found)
	var kind := str(CompetitionRules.kind(cid))
	kinds[cid] = kind
	return kind


static func count(state: Dictionary, from_seed: bool) -> void:
	state["settled"] = int(state.get("settled", 0)) + 1
	if from_seed:
		state["real_scores"] = int(state.get("real_scores", 0)) + 1
	else:
		state["fast_sim"] = int(state.get("fast_sim", 0)) + 1


static func uses_table(state: Dictionary, cid: String, stage: String) -> bool:
	var kind := _kind_of(state, cid)
	if kind == "league":
		return stage == ""
	if kind == "continental" and stage == LeagueUefa.LEAGUE_STAGE:
		return LeagueContinental.confederation_of(cid) == LeagueContinental.UEFA
	return false


static func _attribute(state: Dictionary, fx: Dictionary, score: Vector2i,
		fixture_hash: int) -> void:
	var fixture_id := str(fx.get("id", ""))
	_attribute_fields(state, str(fx.get("competition_id", "")), fixture_id,
		str(fx.get("home_club_id", "")), str(fx.get("away_club_id", "")),
		str(fx.get("kickoff", "")), score, fixture_hash)


static func _sparse_buffers(state: Dictionary) -> Array:
	var cached: Variant = state.get("sparse_buffers")
	if cached is Array:
		return cached
	var goals := PackedInt32Array()
	goals.resize(24)
	var assists := PackedInt32Array()
	assists.resize(24)
	var goal_touch: Array = []
	var assist_touch: Array = []
	var buffers: Array = [goals, assists, goal_touch, assist_touch]
	state["sparse_buffers"] = buffers
	state["goal_buf"] = goals
	state["assist_buf"] = assists
	state["goal_touch"] = goal_touch
	state["assist_touch"] = assist_touch
	return buffers


static func _attribute_fields(state: Dictionary, cid: String, fixture_id: String,
		home: String, away: String, kickoff: String, score: Vector2i,
		fixture_hash: int) -> void:
	var base: int = int(state.get("season_seed", 0)) + fixture_hash * 31 + 7919
	var rng: RandomNumberGenerator = state.get("attr_rng")
	if rng == null:
		rng = RandomNumberGenerator.new()
		state["attr_rng"] = rng
	var days_v: Variant = state.get("kickoff_days")
	if not (days_v is Dictionary):
		days_v = {}
		state["kickoff_days"] = days_v
	var days: Dictionary = days_v
	var cached_day: Variant = days.get(kickoff)
	var day: int
	if cached_day == null:
		day = FixtureCalendar.days_from(kickoff)
		days[kickoff] = day
	else:
		day = int(cached_day)
	var buffers := _sparse_buffers(state)
	_attribute_side(state, cid, fixture_id, kickoff, home, score.x, score.y, 0, base, rng,
		day, buffers)
	_attribute_side(state, cid, fixture_id, kickoff, away, score.y, score.x, 1, base, rng,
		day, buffers)


static func _attribute_side(state: Dictionary, cid: String, fixture_id: String,
		kickoff: String, club: String, scored: int, conceded: int, side: int, base: int,
		rng: RandomNumberGenerator, day: int, buffers: Array) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	var data_v: Variant = cache.attrs.get(club)
	if data_v == null:
		data_v = cache.attr(club)
		if not data_v is Array or (data_v as Array).is_empty():
			return
	var data: Array = data_v
	var ids: PackedStringArray = data[0]
	var n: int = data[10]
	if n == 0:
		return
	var goals: PackedInt32Array = buffers[0]
	var assists: PackedInt32Array = buffers[1]
	var goal_touch: Array = buffers[2]
	var assist_touch: Array = buffers[3]
	if scored > 0:
		var gw: PackedFloat64Array = data[1]
		var aw: PackedFloat64Array = data[2]
		var gw_cum: PackedFloat64Array = data[3]
		var aw_cum: PackedFloat64Array = data[4]
		var gw_total: float = data[5]
		var aw_total: float = data[6]
		var outfield: int = data[12]
		rng.seed = base + 17 + side * 7919
		if goals.size() < n:
			goals.resize(maxi(n, 24))
			state["goal_buf"] = goals
			buffers[0] = goals
		if assists.size() < n:
			assists.resize(maxi(n, 24))
			state["assist_buf"] = assists
			buffers[1] = assists
		for _goal in range(scored):
			var scorer := SeasonMidseasonSampler.pick_cum(rng, gw, gw_cum, gw_total, -1)
			if scorer < 0:
				continue
			if goals[scorer] == 0:
				goal_touch.append(scorer)
			goals[scorer] = goals[scorer] + 1
			if outfield >= 2:
				var helper := SeasonMidseasonSampler.pick_cum(rng, aw, aw_cum, aw_total,
					scorer)
				if helper >= 0:
					if assists[helper] == 0:
						assist_touch.append(helper)
					assists[helper] = assists[helper] + 1
	var bonus: float = 0.0
	var result: String = PlayerForm.RESULT_DRAW
	if scored > conceded:
		bonus = PlayerForm.WIN
		result = PlayerForm.RESULT_WIN
	elif scored < conceded:
		bonus = PlayerForm.LOSS
		result = PlayerForm.RESULT_LOSS
	var clean := conceded == 0
	var defs: PackedByteArray = data[7]
	var clean_gk := str(data[15]) if clean and (
		not Friendlies.is_friendly(cid)) else ""
	flush.stat_store.add_side(club, cid, ids, goals, goal_touch, assists, assist_touch,
		clean_gk)
	if flush.form_store != null:
		flush.form_store.add_team(club, ids, defs, fixture_id, kickoff, result, clean,
			goals, goal_touch, assists, assist_touch, day)
	for raw in goal_touch:
		goals[int(raw)] = 0
	goal_touch.clear()
	for raw in assist_touch:
		assists[int(raw)] = 0
	assist_touch.clear()


static func fixture_prize(state: Dictionary, fx: Dictionary, score: Vector2i) -> void:
	var cid := str(fx.get("competition_id", ""))
	var kind := _kind_of(state, cid)
	if kind != "continental":
		return
	var flush: SeasonMidseasonFlush = state["flush"]
	var conf := LeagueContinental.confederation_of(cid)
	var stage := str(fx.get("stage", ""))
	var fixture_id := str(fx.get("id", ""))
	var date := str(fx.get("kickoff", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	if conf == LeagueContinental.UEFA and stage == LeagueUefa.LEAGUE_STAGE:
		if score.x != score.y:
			flush.add_prize(home if score.x > score.y else away, date,
				MarketPrize.uefa_win(cid), MarketPrize.tag(cid, "win:" + fixture_id))
	elif conf == LeagueContinental.CONMEBOL and stage == LeagueConmebol.GROUP_STAGE:
		if score.x != score.y:
			flush.add_prize(home if score.x > score.y else away, date,
				MarketPrize.conmebol_win(cid), MarketPrize.tag(cid, "win:" + fixture_id))
	elif conf == LeagueContinental.AFC:
		if stage == LeagueAfc.PRELIM:
			flush.add_prize(away, date, LeagueAfcPrize.amount(cid, "prelim_travel"),
				MarketPrize.tag(cid, "travel:" + fixture_id))
		elif stage == LeagueAfc.table_stage(cid) and score.x != score.y:
			flush.add_prize(home if score.x > score.y else away, date,
				LeagueAfcPrize.amount(cid, "win_bonus"),
				MarketPrize.tag(cid, "win:" + fixture_id))
