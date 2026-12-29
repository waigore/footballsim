class_name SeasonMidseasonPlay
extends RefCounted




static func simulate_plain(state: Dictionary, fx: Dictionary) -> void:
	var season: LeagueSeason = state["season"]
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
	var seed_key := "%s|%s|%s|%s" % [cid, home, away, str(fx.get("kickoff", ""))]
	var score := Vector2i.ZERO
	var from_seed := false
	if (state["seed_scores"] as Dictionary).has(seed_key):
		var pair: Variant = (state["seed_scores"] as Dictionary)[seed_key]
		if pair is Array and (pair as Array).size() >= 2:
			score = Vector2i(int(pair[0]), int(pair[1]))
			from_seed = true
	if not from_seed:
		score = SeasonMidseasonSampler.sample(state, fixture_id, home, away)
	var stage := str(fx.get("stage", ""))
	flush.add_fixture(cid, stage, fixture_id, score.x, score.y)
	_attribute(state, fx, score)
	var kind := str((state["kinds"] as Dictionary).get(cid, CompetitionRules.kind(cid)))
	if kind == "continental":
		fixture_prize(state, fx, score)
	var table := false
	if kind == "league":
		table = stage == ""
	elif kind == "continental" and stage == LeagueUefa.LEAGUE_STAGE:
		table = LeagueContinental.confederation_of(cid) == LeagueContinental.UEFA
	if table:
		var rules: Dictionary = season.save.rules_for(cid)
		flush.add_table_match(home, away, cid, score.x, score.y, rules)
	count(state, from_seed)


static func simulate_league(state: Dictionary, cid: String, fixture_id: String,
		home: String, away: String, kickoff: String) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	if not cache.attrs.has(home):
		cache.xi(home)
	if not cache.attrs.has(away):
		cache.xi(away)
	var seed_key := "%s|%s|%s|%s" % [cid, home, away, kickoff]
	var score := Vector2i.ZERO
	var from_seed := false
	if (state["seed_scores"] as Dictionary).has(seed_key):
		var pair: Variant = (state["seed_scores"] as Dictionary)[seed_key]
		if pair is Array and (pair as Array).size() >= 2:
			score = Vector2i(int(pair[0]), int(pair[1]))
			from_seed = true
	if not from_seed:
		score = SeasonMidseasonSampler.sample(state, fixture_id, home, away)
	flush.add_fixture(cid, "", fixture_id, score.x, score.y)
	_attribute_fields(state, cid, fixture_id, home, away, kickoff, score, true)
	var rules: Dictionary = (state["season"] as LeagueSeason).save.rules_for(cid)
	flush.add_table_match(home, away, cid, score.x, score.y, rules)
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
	var shot := SeasonMidseasonSampler.sample(state, fixture_id, home, away)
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
	_attribute(state, fx, shot)
	fixture_prize(state, fx, shot)
	count(state, false)
	return tie


static func count(state: Dictionary, from_seed: bool) -> void:
	state["settled"] = int(state.get("settled", 0)) + 1
	if from_seed:
		state["real_scores"] = int(state.get("real_scores", 0)) + 1
	else:
		state["fast_sim"] = int(state.get("fast_sim", 0)) + 1


static func uses_table(state: Dictionary, cid: String, stage: String) -> bool:
	var kind := str((state["kinds"] as Dictionary).get(cid, CompetitionRules.kind(cid)))
	if kind == "league":
		return stage == ""
	if kind == "continental" and stage == LeagueUefa.LEAGUE_STAGE:
		return LeagueContinental.confederation_of(cid) == LeagueContinental.UEFA
	return false


static func _attribute(state: Dictionary, fx: Dictionary, score: Vector2i) -> void:
	_attribute_fields(state, str(fx.get("competition_id", "")), str(fx.get("id", "")),
		str(fx.get("home_club_id", "")), str(fx.get("away_club_id", "")),
		str(fx.get("kickoff", "")), score)


static func _side_buffers(state: Dictionary, n: int) -> Array:
	for key in ["goal_buf", "assist_buf", "rating_buf"]:
		var buf: Variant = state.get(key)
		if not buf is Array or (buf as Array).size() < n:
			buf = []
			(buf as Array).resize(maxi(n, 24))
			state[key] = buf
	var goals: Array = state["goal_buf"]
	var assists: Array = state["assist_buf"]
	for i in range(n):
		goals[i] = 0
		assists[i] = 0
	return [goals, assists, state["rating_buf"]]


static func _attribute_fields(state: Dictionary, cid: String, fixture_id: String,
		home: String, away: String, kickoff: String, score: Vector2i,
		chrono_form: bool = false) -> void:
	var base: int = int(state.get("season_seed", 0)) + absi(fixture_id.hash()) * 31 + 7919
	var rng: RandomNumberGenerator = state.get("attr_rng")
	if rng == null:
		rng = RandomNumberGenerator.new()
		state["attr_rng"] = rng
	_attribute_side(state, cid, fixture_id, kickoff, home, score.x, score.y, 0, base, rng,
		chrono_form)
	_attribute_side(state, cid, fixture_id, kickoff, away, score.y, score.x, 1, base, rng,
		chrono_form)


static func _attribute_side(state: Dictionary, cid: String, fixture_id: String,
		kickoff: String, club: String, scored: int, conceded: int, side: int, base: int,
		rng: RandomNumberGenerator, chrono_form: bool = false) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	var data_v: Variant = cache.attrs.get(club)
	if not data_v is Array or (data_v as Array).is_empty():
		data_v = cache.attr(club)
		if not data_v is Array or (data_v as Array).is_empty():
			return
	var data: Array = data_v
	var ids: PackedStringArray = data[0]
	var n := int(data[10])
	if n == 0:
		return
	var outfield := int(data[12])
	var gw: PackedFloat64Array = data[1]
	var aw: PackedFloat64Array = data[2]
	var gw_cum: PackedFloat64Array = data[3]
	var aw_cum: PackedFloat64Array = data[4]
	var gw_total := float(data[5])
	var aw_total := float(data[6])
	rng.seed = base + 17 + side * 7919
	var buffers := _side_buffers(state, n)
	var goals: Array = buffers[0]
	var assists: Array = buffers[1]
	for _goal in range(maxi(scored, 0)):
		var scorer := SeasonMidseasonSampler.pick_cum(rng, gw, gw_cum, gw_total, -1)
		if scorer < 0:
			continue
		goals[scorer] = int(goals[scorer]) + 1
		if outfield >= 2:
			var helper := SeasonMidseasonSampler.pick_cum(rng, aw, aw_cum, aw_total, scorer)
			if helper >= 0:
				assists[helper] = int(assists[helper]) + 1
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
	var line: Array = flush.stat_store.begin(club, cid, ids)
	var st_apps: PackedInt32Array = line[3]
	var st_goals: PackedInt32Array = line[4]
	var st_assists: PackedInt32Array = line[5]
	var rating_arr: Array = buffers[2]
	var form_base := PlayerForm.BASE
	var per_goal := PlayerForm.GOAL
	var per_assist := PlayerForm.ASSIST
	var clean_bonus: float = PlayerForm.CLEAN_SHEET if clean else 0.0
	var floor_rating := PlayerForm.FLOOR
	var ceiling_rating := PlayerForm.CEILING
	for i in range(n):
		var g := int(goals[i])
		var a := int(assists[i])
		st_apps[i] = st_apps[i] + 1
		st_goals[i] = st_goals[i] + g
		st_assists[i] = st_assists[i] + a
		var rating: float = form_base + per_goal * g + per_assist * a + bonus
		if clean_bonus > 0.0 and defs[i] == 1:
			rating += clean_bonus
		rating_arr[i] = clampf(rating, floor_rating, ceiling_rating)
	if flush.form_store != null:
		flush.form_store.add_side(club, ids, fixture_id, kickoff, rating_arr, goals, assists,
			result, chrono_form)


static func fixture_prize(state: Dictionary, fx: Dictionary, score: Vector2i) -> void:
	var cid := str(fx.get("competition_id", ""))
	var kind := str((state["kinds"] as Dictionary).get(cid, CompetitionRules.kind(cid)))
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
