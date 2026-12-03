class_name LeagueUefaState
extends RefCounted


static func start(season: LeagueSeason) -> void:
	if season == null or season.save == null:
		return
	for competition_id in LeagueUefa.active_ids(season.save):
		resume(season, str(competition_id))


static func resume(season: LeagueSeason, competition_id: String) -> void:
	_open_first_round(season, competition_id)
	pump(season)


static func _open_first_round(season: LeagueSeason, competition_id: String) -> void:
	if LeagueUefa.has_stage(competition_id, LeagueUefa.first_round(competition_id)):
		return
	var first := LeagueUefa.first_round(competition_id)
	draw_stage(season, competition_id, first,
		LeagueUefa.entrants(competition_id, first))


static func pump(season: LeagueSeason) -> int:
	"""Draw every round whose feeders and drop sources are complete.

	A qualifying round can depend on two things at once: the feeder rounds inside
	its own competition, and the rounds in other competitions whose losers drop
	into it. A competition advanced one round at a time cannot satisfy that, so
	the pump re-checks every undrawn round until nothing more can open.
	"""
	if season == null or season.save == null:
		return 0
	var drawn := 0
	var moved := true
	while moved:
		moved = false
		for cid in LeagueUefa.IDS:
			var competition_id := str(cid)
			for round_id in LeagueUefa.round_ids(competition_id):
				var rid := str(round_id)
				if rid == LeagueUefa.LEAGUE_STAGE:
					if LeagueUefa.has_stage(competition_id, rid):
						continue
					if not ready_for_league_phase(competition_id):
						continue
					if draw_league_phase(season, competition_id):
						drawn += 1
						moved = true
					continue
				if LeagueUefa.has_stage(competition_id, rid):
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
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	var ids := LeagueUefa.round_ids(competition_id)
	var at := ids.find(round_id)
	if at > 0:
		var previous := str(ids[at - 1])
		if LeagueUefa.has_stage(competition_id, previous) \
				and not LeagueUefa.stage_complete(competition_id, previous):
			return false
	for feeder in (rule.get("feeds", []) as Array):
		var feeder_id := str(feeder)
		if not LeagueUefa.has_stage(competition_id, feeder_id):
			return false
		if not LeagueUefa.stage_complete(competition_id, feeder_id):
			return false
	for source in _drop_sources(competition_id, round_id):
		if not LeagueUefa.stage_complete(str(source["competition"]), str(source["round"])):
			return false
	return true


static func _drop_sources(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for source_cid in LeagueUefa.IDS:
		var source_id := str(source_cid)
		for source_round in LeagueUefa.round_ids(source_id):
			var rid := str(source_round)
			for drop in LeagueUefa.drops(source_id, rid):
				var row: Dictionary = drop
				if str(row.get("to", "")) != competition_id:
					continue
				if str(row.get("round", "")) != round_id:
					continue
				if not out.has({"competition": source_id, "round": rid}):
					out.append({"competition": source_id, "round": rid})
	return out


static func advance(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		_seed_knockout(season, competition_id)
		return
	_route_drops(season, competition_id, round_id)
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
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	var pool: Array = []
	for feeder in (rule.get("feeds", []) as Array):
		pool.append_array(LeagueCupTie.winners(competition_id, str(feeder)))
	pool.append_array(LeagueUefa.entrants(competition_id, round_id))
	pool.append_array(_dropped_into(competition_id, round_id))
	return pool


static func _losers(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, winner_club_id FROM cup_tie "
			+ "WHERE competition_id = ? AND round_id = ? AND winner_club_id <> '' "
			+ "ORDER BY tie_index;", [competition_id, round_id]):
		var winner := str(row["winner_club_id"])
		out.append(str(row["away_club_id"]) if winner == str(row["home_club_id"])
			else str(row["home_club_id"]))
	return out


static func _dropped_into(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, "drop:" + round_id]):
		out.append(str(row["member_id"]))
	return out


static func _route_drops(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	var rules := LeagueUefa.drops(competition_id, round_id)
	if rules.is_empty():
		return
	var losers := _losers(competition_id, round_id)
	var at := 0
	for row in rules:
		var target := str((row as Dictionary).get("to", ""))
		var target_round := str((row as Dictionary).get("round", ""))
		var count := int((row as Dictionary).get("count", 0))
		for i in range(count):
			if at >= losers.size():
				break
			add_drop(target, target_round, str(losers[at]))
			at += 1


static func add_drop(competition_id: String, round_id: String, club_id: String) -> void:
	PLDatabase.execute(
		"INSERT OR IGNORE INTO competition_member (competition_id, member_kind, member_id, role) "
		+ "VALUES (?, 'club', ?, ?);", [competition_id, club_id, "drop:" + round_id])


static func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
		pool: Array) -> bool:
	if season == null or season.save == null:
		return false
	var ids := LeagueCupDraw.unique(pool)
	if ids.size() < 2:
		return false
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	if round_id != LeagueUefa.LEAGUE_STAGE and not LeagueEurope.KO_ROUNDS.has(round_id):
		return _draw_seeded(season, competition_id, round_id, ids, rule)
	var pairs := LeagueCupDraw.settle(season, competition_id, round_id, ids)
	if pairs.is_empty():
		return false
	return _install(season, competition_id, round_id, pairs, rule)


static func _draw_seeded(season: LeagueSeason, competition_id: String, round_id: String,
		ids: Array, rule: Dictionary) -> bool:
	var season_index := season.save.season_index()
	var values := LeagueUefaCoefficients.seeding_values(season.save, season_index)
	var ranked := ids.duplicate()
	ranked.sort_custom(func(a: String, b: String) -> bool:
		var left := float(values.get(a, 0.0))
		var right := float(values.get(b, 0.0))
		if left != right:
			return left > right
		return LeagueUefa.club_name(a) < LeagueUefa.club_name(b)
	)
	var half := ranked.size() / 2
	var seeded := ranked.slice(0, half)
	var unseeded := ranked.slice(half)
	var pairs: Array = []
	for i in range(seeded.size()):
		var high := str(seeded[i])
		var low := str(unseeded[i])
		pairs.append({"home": low, "away": high})
	return _install(season, competition_id, round_id, pairs, rule)


static func _install(season: LeagueSeason, competition_id: String, round_id: String,
		pairs: Array, rule: Dictionary) -> bool:
	var position := LeagueUefa.round_ids(competition_id).find(round_id) + 1
	LeagueCupTie.install_round(competition_id, round_id, position, pairs, rule, "uefa",
		season.save.season_index())
	season.save.set_status("in_progress")
	return true


static func draw_league_phase(season: LeagueSeason, competition_id: String) -> bool:
	return LeagueUefaLeaguePhase.draw(season, competition_id)


static func _seed_knockout(season: LeagueSeason, competition_id: String) -> void:
	LeagueUefaKnockout.seed(season, competition_id)


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	var competition_id := str(fixture.get("competition_id", ""))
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
	if not LeagueUefa.is_continental(str(fixture.get("competition_id", ""))):
		return {}
	return LeagueCupTie.record_auto(season, fixture, home_goals, away_goals)


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		engine: MatchEngine) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	if not LeagueUefa.is_continental(competition_id) or round_id == LeagueUefa.LEAGUE_STAGE:
		return {}
	var tie_index := LeagueCupTie.tie_index_of(str(fixture.get("id", "")))
	var tie := LeagueCupTie.one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	var home := str(fixture.get("home_club_id", ""))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var goals_home := int(tie.get("home_goals", 0))
	var goals_away := int(tie.get("away_goals", 0))
	var leg_home := int(engine.score[0])
	var leg_away := int(engine.score[1])
	if home == tie_home:
		goals_home += leg_home
		goals_away += leg_away
	else:
		goals_home += leg_away
		goals_away += leg_home
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := engine.extra_time_played()
	var pens := engine.shootout_pens()
	if pens.x >= 0 and home != tie_home:
		pens = Vector2i(pens.y, pens.x)
	var winner := ""
	if last:
		if goals_home == goals_away:
			winner = engine.winner_club()
			if winner != tie_home and winner != tie_away:
				winner = ""
			if winner == "" and pens.x >= 0:
				winner = LeagueShootout.winner_of(pens, tie_home, tie_away)
		else:
			winner = tie_home if goals_home > goals_away else tie_away
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, pens.x, pens.y, 1 if extra_time else 0,
		 competition_id, round_id, tie_index])
	return {
		"pens": pens, "extra_time": extra_time, "winner": winner,
		"extra": engine.extra_time_goals(),
	}
