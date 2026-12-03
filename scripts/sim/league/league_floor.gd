class_name LeagueFloor
extends RefCounted


static func sizes(home: String, away: String, competition_id: String, stage: String) -> Array:
	return [
		StrongestXI.pick(TeamData.get_team(home), competition_id, stage).size(),
		StrongestXI.pick(TeamData.get_team(away), competition_id, stage).size(),
	]


static func short_of(sizes: Array) -> bool:
	return MatchFloor.any_short(int(sizes[0]), int(sizes[1]))


static func _tie_void_winner(season: LeagueSeason, fx: Dictionary) -> String:
	var tie_index := LeagueCupTie.tie_index_of(str(fx.get("id", "")))
	var tie := LeagueCupTie.one(str(fx.get("competition_id", "")), str(fx.get("stage", "")),
		tie_index)
	if tie.is_empty():
		return ""
	var seed := LeagueSeasonSim.seed_for(season, str(fx.get("id", "")))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var pens := LeagueShootout.settle(seed + 7717, tie_home, tie_away)
	return tie_home if pens.x > pens.y else tie_away


static func _table_for(season: LeagueSeason, fx: Dictionary) -> LeagueStandings:
	var competition_id := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	if LeagueCup.is_cup(competition_id):
		return null
	if LeagueUefa.is_continental(competition_id) and stage != LeagueUefa.LEAGUE_STAGE:
		return null
	return season.record.standings


static func _write_tie(season: LeagueSeason, fx: Dictionary, home_goals: int,
		away_goals: int, winner: String) -> void:
	var competition_id := str(fx.get("competition_id", ""))
	var round_id := str(fx.get("stage", ""))
	var tie_index := LeagueCupTie.tie_index_of(str(fx.get("id", "")))
	var tie := LeagueCupTie.one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return
	var goals_home := int(tie.get("home_goals", 0))
	var goals_away := int(tie.get("away_goals", 0))
	if str(fx.get("home_club_id", "")) == str(tie.get("home_club_id", "")):
		goals_home += home_goals
		goals_away += away_goals
	else:
		goals_home += away_goals
		goals_away += home_goals
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = -1, pens_away = -1, extra_time = 0 WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, competition_id, round_id, tie_index])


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
		or (LeagueUefa.is_continental(competition_id) and str(fx.get("stage", ""))
			!= LeagueUefa.LEAGUE_STAGE)
	var winner := ""
	if knockout:
		if reason_kind == MatchFloor.REASON_SIDE:
			winner = home if int(score[0]) > int(score[1]) else away
		else:
			winner = _tie_void_winner(season, fx)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	season.record.report.save_result(fixture_id, int(score[0]), int(score[1]), home, away,
		_table_for(season, fx), competition_id, -1, -1, false, winner, reason_kind)
	if knockout:
		_write_tie(season, fx, int(score[0]), int(score[1]), winner)
	JobTick.after_fixture(season.save, fixture_id, home, away, int(score[0]), int(score[1]),
		reason_kind, str(fx["kickoff"]))
	PLDatabase.transaction("COMMIT;")
	if LeagueCup.is_cup_fixture(fx):
		LeagueCupState.after_played(season, fx)
	elif LeagueUefa.is_continental(competition_id):
		LeagueUefaState.after_played(season, fx)
	PLRepository.shared().invalidate()
	return season.report(fixture_id)
