class_name FriendlyWatchSim
extends RefCounted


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
	var abandoned := LeagueReport.abandoned_kind(
		bool(engine.abandoned), str(engine.abandon_reason))
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if Friendlies.is_knockout_fixture(fx):
		FriendlySim._store_tie(cid, stage, fixture_id, home_goals, away_goals, winner, pens)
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
	if not SeasonAvailability.enabled():
		return
	var date := str(fx.get("kickoff", ""))
	for club in cards:
		var row: Dictionary = cards[club]
		AvailabilityApply._injuries(club, row.get("events", []), date, int(season.rng.seed))
