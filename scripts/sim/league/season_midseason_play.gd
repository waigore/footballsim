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
	var home_xi := cache.xi(home)
	var away_xi := cache.xi(away)
	var seed_key := "%s|%s|%s|%s" % [cid, home, away, str(fx.get("kickoff", ""))]
	var score := Vector2i.ZERO
	var from_seed := false
	if (state["seed_scores"] as Dictionary).has(seed_key):
		var pair: Variant = (state["seed_scores"] as Dictionary)[seed_key]
		if pair is Array and (pair as Array).size() >= 2:
			score = Vector2i(int(pair[0]), int(pair[1]))
			from_seed = true
	if not from_seed:
		var seed := LeagueSeasonSim.seed_for(season, fixture_id)
		var mods := PoissonModel.with_short_handicap({}, home_xi.size(), away_xi.size())
		score = PoissonModel.new(seed, home, away, "clear", mods, {}, home_xi,
			away_xi).sample()
	var stage := str(fx.get("stage", ""))
	flush.add_fixture(cid, stage, fixture_id, score.x, score.y)
	_attribute(state, fx, score)
	fixture_prize(state, fx, score)
	if uses_table(state, cid, stage):
		var rules: Dictionary = season.save.rules_for(cid)
		flush.add_table_result(home, cid, score.x, score.y, rules, "home")
		flush.add_table_result(away, cid, score.y, score.x, rules, "away")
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
	var mods := PoissonModel.with_short_handicap({}, home_xi.size(), away_xi.size())
	var shot := PoissonModel.new(seed, home, away, "clear", mods, {}, home_xi,
		away_xi).sample()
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
	var season: LeagueSeason = state["season"]
	var fixture_id := str(fx.get("id", ""))
	var base := LeagueSeasonSim.seed_for(season, "midseason|" + fixture_id)
	var rng := RandomNumberGenerator.new()
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	_attribute_side(state, fx, home, score.x, score.y, 0, base, rng)
	_attribute_side(state, fx, away, score.y, score.x, 1, base, rng)


static func _attribute_side(state: Dictionary, fx: Dictionary, club: String, scored: int,
		conceded: int, side: int, base: int, rng: RandomNumberGenerator) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	var cid := str(fx.get("competition_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var kickoff := str(fx.get("kickoff", ""))
	var data: Dictionary = cache.attr(club)
	if data.is_empty():
		return
	var ids: PackedStringArray = data["ids"]
	var n := ids.size()
	if n == 0:
		return
	var outfield := int(data["outfield"])
	var gw: PackedFloat64Array = data["gw"]
	var aw: PackedFloat64Array = data["aw"]
	rng.seed = base + 17 + side * 7919
	var goals := PackedInt32Array()
	goals.resize(n)
	var assists := PackedInt32Array()
	assists.resize(n)
	for _goal in range(maxi(scored, 0)):
		var scorer := _pick_index(rng, gw, -1)
		if scorer < 0:
			continue
		goals[scorer] = goals[scorer] + 1
		if outfield >= 2:
			var helper := _pick_index(rng, aw, scorer)
			if helper >= 0:
				assists[helper] = assists[helper] + 1
	var bonus := 0.0
	var result := PlayerForm.RESULT_DRAW
	if scored > conceded:
		bonus = PlayerForm.WIN
		result = PlayerForm.RESULT_WIN
	elif scored < conceded:
		bonus = PlayerForm.LOSS
		result = PlayerForm.RESULT_LOSS
	var clean := conceded == 0
	var poses: PackedStringArray = data["pos"]
	var stat_rows: Array = flush.line_rows(club, cid, ids)
	for i in range(n):
		var pid := ids[i]
		if pid == "":
			continue
		var g := goals[i]
		var a := assists[i]
		var stat: Dictionary = stat_rows[i]
		stat["apps"] = int(stat["apps"]) + 1
		stat["goals"] = int(stat["goals"]) + g
		stat["assists"] = int(stat["assists"]) + a
		stat["summary_goals"] = int(stat["summary_goals"]) + g
		var rating := PlayerForm.BASE + PlayerForm.GOAL * float(g) \
			+ PlayerForm.ASSIST * float(a) + bonus
		if clean and PlayerForm.is_defender(poses[i]):
			rating += PlayerForm.CLEAN_SHEET
		rating = clampf(rating, PlayerForm.FLOOR, PlayerForm.CEILING)
		flush.add_form_line(pid, fixture_id, kickoff, rating, g, a, result)


static func _pick_index(rng: RandomNumberGenerator, weights: PackedFloat64Array,
		exclude: int) -> int:
	var total := 0.0
	var first := -1
	var n := weights.size()
	for i in range(n):
		if i == exclude:
			continue
		if first < 0:
			first = i
		var w := weights[i]
		if w > 0.0:
			total += w
	if total <= 0.0:
		return first
	var roll := rng.randf() * total
	var acc := 0.0
	var last := -1
	for i in range(n):
		if i == exclude:
			continue
		var w := weights[i]
		if w <= 0.0:
			continue
		last = i
		acc += w
		if roll <= acc:
			return i
	return last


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
