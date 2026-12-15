class_name FriendlySim
extends RefCounted


static func fixture(season: LeagueSeason, fx: Dictionary) -> Dictionary:
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var sizes := LeagueFloor.sizes(home, away, cid, stage)
	if LeagueFloor.short_of(sizes):
		return LeagueFloor.resolve(season, fx, sizes)
	var seed := LeagueSeasonSim.seed_for(season, fixture_id)
	var hxi := LineupSelection.pick(TeamData.get_team(home), cid, stage)
	var axi := LineupSelection.pick(TeamData.get_team(away), cid, stage)
	var conditions := LeagueCupTie.conditions_for(season, fx)
	var score := PoissonModel.new(seed, home, away, str(conditions["weather"]),
		conditions).sample()
	var events := MatchEvents.with_own_goals(seed, fixture_id, home, away, hxi, axi,
		score.x, score.y)
	score = MatchEvents.reduce_score(score, events, home, away)
	var pens := Vector2i(-1, -1)
	var winner := ""
	var decider := Friendlies.round_decider(cid, stage)
	if decider == "pens":
		if score.x == score.y:
			pens = LeagueTie.shootout(seed, home, away)
			winner = home if pens.x > pens.y else away
		else:
			winner = home if score.x > score.y else away
	if Friendlies.is_knockout_fixture(fx):
		_store_tie(cid, stage, fixture_id, score.x, score.y, winner, pens)
	season.record.report.save_result(fixture_id, score.x, score.y, home, away, null, cid,
		pens.x, pens.y, false, winner)
	season.record.report.add_events(events)
	SeasonCondition.apply_auto(hxi)
	SeasonCondition.apply_auto(axi)
	_apply_event_injuries(season, fx, events, seed)
	LeagueHighlights.store_auto(season.record, int(season.rng.seed), fixture_id, events,
		home, away)
	FriendlyCups.after_played(season, fx)
	PLRepository.shared().invalidate()
	return season.report(fixture_id)


static func record_engine(season: LeagueSeason, fx: Dictionary, engine: MatchEngine,
		events: Array) -> void:
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var home_goals := int(engine.score[0])
	var away_goals := int(engine.score[1])
	var pens := engine.shootout_pens()
	var decider := Friendlies.round_decider(cid, stage)
	var winner := ""
	if decider == "pens":
		if pens.x >= 0:
			winner = home if pens.x > pens.y else away
		elif home_goals != away_goals:
			winner = home if home_goals > away_goals else away
	var abandoned := LeagueReport.abandoned_kind(engine)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if Friendlies.is_knockout_fixture(fx):
		_store_tie(cid, stage, fixture_id, home_goals, away_goals, winner, pens)
	season.record.report.save_result(fixture_id, home_goals, away_goals, home, away, null,
		cid, pens.x, pens.y, false, winner, abandoned)
	season.record.report.add_events(events)
	SeasonCondition.apply_engine(engine)
	_apply_engine_injuries(season, fx, engine)
	LeagueHighlights.store_watch(season.record, int(season.rng.seed), fixture_id,
		season.captured, home, away)
	PLDatabase.transaction("COMMIT;")
	season.captured = []
	FriendlyCups.after_played(season, fx)
	PLRepository.shared().invalidate()


static func _store_tie(cid: String, stage: String, fixture_id: String, home_goals: int,
		away_goals: int, winner: String, pens: Vector2i) -> void:
	var tie_index := LeagueTieStore.tie_index_of(fixture_id)
	var tie := LeagueTieStore.one(cid, stage, tie_index)
	if tie.is_empty():
		return
	LeagueTieStore.store(cid, stage, tie_index, home_goals, away_goals, winner, pens, false)


static func _apply_event_injuries(season: LeagueSeason, fx: Dictionary, events: Array,
		seed: int) -> void:
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var sides: Array = []
	for club in [home, away]:
		sides.append({
			"club_id": club, "rows": [], "events": _events_for(events, club),
		})
	AvailabilityApply.apply_fixture(int(fx.get("matchday", 0)), str(fx.get("kickoff", "")),
		sides, seed, str(fx.get("competition_id", "")), true)


static func _events_for(events: Array, club_id: String) -> Array:
	var out: Array = []
	for raw in events:
		var e: Dictionary = raw
		if str(e.get("club_id", "")) == club_id:
			out.append(e)
	return out


static func _apply_engine_injuries(season: LeagueSeason, fx: Dictionary,
		engine: MatchEngine) -> void:
	var cards := {}
	for p in engine.appeared:
		var club := str(engine.teams[int(p.team)]["id"])
		if not cards.has(club):
			cards[club] = {"club_id": club, "rows": [], "events": []}
		if bool(p.injured):
			var row: Dictionary = cards[club]
			(row["events"] as Array).append({
				"kind": "injury", "player_id": str(p.key), "club_id": club,
			})
	var sides: Array = []
	for club in cards:
		sides.append(cards[club])
	AvailabilityApply.apply_fixture(int(fx.get("matchday", 0)), str(fx.get("kickoff", "")),
		sides, int(season.rng.seed), str(fx.get("competition_id", "")), true)
