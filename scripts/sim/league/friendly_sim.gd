class_name FriendlySim
extends RefCounted


static func fixture(season: LeagueSeason, fx: Dictionary) -> Dictionary:
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var home_team := TeamData.get_team(home)
	var away_team := TeamData.get_team(away)
	var hxi := FriendlyLineup.pick(home_team, cid, stage)
	var axi := FriendlyLineup.pick(away_team, cid, stage)
	var sizes := [hxi.size(), axi.size()]
	if LeagueFloor.short_of(sizes):
		return LeagueFloor.resolve(season, fx, sizes)
	var seed := LeagueSeasonSim.seed_for(season, fixture_id)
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
	SeasonCondition.apply_auto_many([hxi, axi])
	_apply_event_injuries(season, fx, events, seed)
	LeagueHighlights.store_auto(season.record, int(season.rng.seed), fixture_id, events,
		home, away)
	FriendlyCups.after_played(season, fx)
	return season.report(fixture_id)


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
