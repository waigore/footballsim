class_name LeagueFloor
extends RefCounted


static func sizes(home: String, away: String, competition_id: String, stage: String) -> Array:
	return [
		LineupSelection.pick(TeamData.get_team(home), competition_id, stage).size(),
		LineupSelection.pick(TeamData.get_team(away), competition_id, stage).size(),
	]


static func short_of(sizes: Array) -> bool:
	return MatchFloor.any_short(int(sizes[0]), int(sizes[1]))


static func _pending_bans(club_id: String, competition_id: String) -> Array:
	if competition_id == "" or club_id == "":
		return [0, 0]
	var total := 0
	var rows := 0
	for row in PLDatabase.rows(
			"SELECT matches_left FROM league_absence WHERE club_id = ? AND kind = ? "
			+ "AND competition_id = ?;",
			[club_id, SeasonAvailability.KIND_SUSPENSION, competition_id]):
		total += maxi(int(row.get("matches_left", 0)), 0)
		rows += 1
	return [total, rows]


static func _tie_void_winner(season: LeagueSeason, fx: Dictionary) -> String:
	var tie_index := LeagueTieStore.tie_index_of(str(fx.get("id", "")))
	var tie := LeagueTieStore.one(str(fx.get("competition_id", "")), str(fx.get("stage", "")),
		tie_index)
	if tie.is_empty():
		return ""
	var seed := LeagueSeasonSim.seed_for(season, str(fx.get("id", "")))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var pens := LeagueTie.shootout(seed, tie_home, tie_away)
	return tie_home if pens.x > pens.y else tie_away


static func _table_for(season: LeagueSeason, fx: Dictionary) -> LeagueStandings:
	var competition_id := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	if LeagueCup.is_cup(competition_id) or Friendlies.is_friendly(competition_id):
		return null
	if LeagueUefa.is_continental(competition_id) and stage != LeagueUefa.LEAGUE_STAGE:
		return null
	return season.record.standings


static func _write_tie(season: LeagueSeason, fx: Dictionary, home_goals: int,
		away_goals: int, winner: String) -> void:
	var competition_id := str(fx.get("competition_id", ""))
	var round_id := str(fx.get("stage", ""))
	var tie_index := LeagueTieStore.tie_index_of(str(fx.get("id", "")))
	var tie := LeagueTieStore.one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return
	var goals := LeagueTieStore.leg_totals(tie, str(fx.get("home_club_id", "")), home_goals,
		away_goals)
	LeagueTieStore.store(competition_id, round_id, tie_index, int(goals[0]), int(goals[1]), winner,
		Vector2i(-1, -1), false)


static func resolve(season: LeagueSeason, fx: Dictionary, sizes: Array) -> Dictionary:
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var competition_id := str(fx.get("competition_id", ""))
	var reason_kind := MatchFloor.reason(sizes)
	var offender := MatchFloor.offender(sizes)
	var score: Array = MatchFloor.void_score()
	if reason_kind == MatchFloor.REASON_SIDE:
		score = MatchFloor.award([0, 0], offender)
	var knockout := LeagueCup.is_cup(competition_id) \
		or Friendlies.is_knockout_fixture(fx) \
		or (LeagueUefa.is_continental(competition_id) and str(fx.get("stage", ""))
			!= LeagueUefa.LEAGUE_STAGE)
	var winner := ""
	if knockout:
		if reason_kind == MatchFloor.REASON_SIDE:
			winner = home if int(score[0]) > int(score[1]) else away
		else:
			winner = _tie_void_winner(season, fx)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var friendly := Friendlies.is_friendly(competition_id)
	var before_home := _pending_bans(home, competition_id)
	var before_away := _pending_bans(away, competition_id)
	if SeasonAvailability.enabled() and not friendly:
		AvailabilityApply._serve(home, competition_id)
		AvailabilityApply._serve(away, competition_id)
	var after_home := _pending_bans(home, competition_id)
	var after_away := _pending_bans(away, competition_id)
	season.record.report.save_result(fixture_id, int(score[0]), int(score[1]), home, away,
		_table_for(season, fx), competition_id, -1, -1, false, winner, reason_kind)
	if knockout:
		_write_tie(season, fx, int(score[0]), int(score[1]), winner)
	JobTick.after_fixture(season.save, fixture_id, home, away, int(score[0]), int(score[1]),
		reason_kind, str(fx["kickoff"]))
	PLDatabase.transaction("COMMIT;")
	AvailabilityConstraints.audit_forfeit({
		"friendly": friendly,
		"enabled": SeasonAvailability.enabled(),
		"home_before": int(before_home[0]), "home_rows": int(before_home[1]),
		"home_after": int(after_home[0]),
		"away_before": int(before_away[0]), "away_rows": int(before_away[1]),
		"away_after": int(after_away[0]),
	})
	if Friendlies.is_friendly(competition_id):
		FriendlyCups.after_played(season, fx)
	if LeagueCup.is_cup_fixture(fx):
		LeagueCupState.after_played(season, fx)
	elif LeagueUefa.is_continental(competition_id):
		LeagueUefaState.after_played(season, fx)
	PLRepository.shared().invalidate()
	return season.report(fixture_id)
