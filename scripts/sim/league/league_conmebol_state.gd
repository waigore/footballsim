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
	var rule := LeagueConmebol.round_rule(competition_id, round_id)
	var pool: Array = []
	for feeder in (rule.get("feeds", []) as Array):
		pool.append_array(LeagueTieStore.winners(competition_id, str(feeder)))
	pool.append_array(LeagueConmebol.entrants(competition_id, round_id))
	pool.append_array(_dropped_into(competition_id, round_id))
	return pool


static func _dropped_into(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, "drop:" + round_id]):
		out.append(str(row["member_id"]))
	return out


static func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
		pool: Array) -> bool:
	if season == null or season.save == null:
		return false
	if round_id == LeagueConmebol.GROUP_STAGE:
		var binds: Array = []
		for club in pool:
			binds.append([competition_id, str(club), LeagueConmebol.GROUP_STAGE])
		PLDatabase.update_many(
			"INSERT INTO competition_member (competition_id, member_kind, member_id, role) "
			+ "VALUES (?, 'club', ?, ?) ON CONFLICT(competition_id, member_kind, member_id) "
			+ "DO UPDATE SET role = excluded.role;", binds)
		return LeagueGroupStage.draw(season, competition_id)
	return LeagueEuropeDraws.draw_stage(season, competition_id, round_id, pool)


static func advance(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	_route_drops(competition_id, round_id)
	pump(season)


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


static func _route_drops(competition_id: String, round_id: String) -> void:
	var rules := LeagueCup.rules(competition_id).get("drops", {})
	if not (rules is Dictionary) or not (rules as Dictionary).has(round_id):
		return
	var losers := _losers(competition_id, round_id)
	var at := 0
	for row in ((rules as Dictionary)[round_id] as Array):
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


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueContinental.confederation_of(competition_id) != LeagueContinental.CONMEBOL:
		return
	var round_id := str(fixture.get("stage", ""))
	if round_id == "":
		return
	var date := season.save.current_date()
	if round_id == LeagueConmebol.GROUP_STAGE:
		LeaguePrizeSettle.conmebol_win(competition_id, str(fixture.get("id", "")),
			str(fixture.get("home_club_id", "")), str(fixture.get("away_club_id", "")),
			int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0)), date)
	if not LeagueConmebol.stage_complete(competition_id, round_id):
		return
	LeaguePrizeSettle.conmebol_round(competition_id, round_id, date)
	advance(season, competition_id, round_id)


static func record_auto(season: LeagueSeason, fixture: Dictionary,
		home_goals: int, away_goals: int) -> Dictionary:
	if LeagueContinental.confederation_of(str(fixture.get("competition_id", ""))) \
			!= LeagueContinental.CONMEBOL:
		return {}
	return LeagueCupTie.record_auto(season, fixture, home_goals, away_goals)


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		engine: MatchEngine) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var competition_id := str(fixture.get("competition_id", ""))
	if LeagueContinental.confederation_of(competition_id) != LeagueContinental.CONMEBOL:
		return {}
	return LeagueCupTie.record_engine(season, fixture, engine)
