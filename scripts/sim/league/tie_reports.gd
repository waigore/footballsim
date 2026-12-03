class_name TieReports
extends RefCounted


const STAGE := "TIE"
const MATCHDAY_BASE := 1000
const DAY_GAP := 4


static func write(season: LeagueSeason, payload: Dictionary) -> void:
	if season == null or season.save == null or season.record == null or payload.is_empty():
		return
	var day := _base_date()
	var counter := [0]
	var brackets: Variant = payload.get("playoffs", {})
	if brackets is Dictionary:
		for cid in (brackets as Dictionary).keys():
			var bracket: Dictionary = (brackets as Dictionary)[cid]
			for round in bracket.get("rounds", []):
				for tie in (round as Dictionary).get("ties", []):
					_write_tie(season, str(cid), tie, day, counter)
	var playout: Variant = payload.get("playout", {})
	if playout is Dictionary:
		for cid in (playout as Dictionary).keys():
			_write_tie(season, str(cid), (playout as Dictionary)[cid], day, counter)
	var relegation: Variant = payload.get("relegation", {})
	if relegation is Dictionary and not (relegation as Dictionary).is_empty():
		_write_tie(season, str((relegation as Dictionary).get("competition", "BL")),
			relegation, day, counter)


static func fixture_id(competition_id: String, label: String, leg: int) -> String:
	return "%s-tie-%s-%d" % [competition_id.to_lower(), _key(label), leg]


static func _write_tie(season: LeagueSeason, competition_id: String, tie: Dictionary,
		day: String, counter: Array) -> void:
	if tie.is_empty():
		return
	var label := str(tie.get("label", "TIE"))
	var winner := str(tie.get("winner_club_id", ""))
	var legs: Array = tie.get("legs", [])
	for i in range(legs.size()):
		var leg: Dictionary = legs[i]
		var home := str(leg.get("home", ""))
		var away := str(leg.get("away", ""))
		if home == "" or away == "":
			continue
		var fixture_id := fixture_id(competition_id, label, i + 1)
		if _installed(fixture_id):
			continue
		var home_goals := int(leg.get("home_goals", 0))
		var away_goals := int(leg.get("away_goals", 0))
		var extra_home := int(leg.get("home_extra", 0))
		var extra_away := int(leg.get("away_extra", 0))
		var extra := extra_home > 0 or extra_away > 0 or bool(leg.get("extra_time", false))
		var date := FixtureCalendar.add_days(day, int(counter[0]) * DAY_GAP)
		var matchday := MATCHDAY_BASE + int(counter[0])
		counter[0] = int(counter[0]) + 1
		var hxi := StrongestXI.pick(TeamData.get_team(home), competition_id)
		var axi := StrongestXI.pick(TeamData.get_team(away), competition_id)
		_install_fixture(fixture_id, competition_id, home, away, home_goals, away_goals,
			extra, date, matchday, winner)
		var seed := LeagueSeasonSim.seed_for(season, fixture_id)
		var events: Array = []
		events.append_array(MatchEvents.side(seed + 11, fixture_id, home, hxi, home_goals,
			extra_home))
		events.append_array(MatchEvents.side(seed + 23, fixture_id, away, axi, away_goals,
			extra_away))
		events = MatchEvents.promote_own_goals(events, seed, fixture_id, home, away, hxi, axi)
		season.record.report.add_events(events)
		LeagueSettle.auto(season.record, fixture_id, home, away, hxi, axi, events, seed,
			date, season.save.matchday(), competition_id)
		LeagueHighlights.store_auto(season.record, int(season.rng.seed), fixture_id, events,
			home, away)


static func _installed(fixture_id: String) -> bool:
	var row := PLDatabase.row("SELECT 1 AS n FROM league_fixture WHERE id = ?;", [fixture_id])
	return not row.is_empty()


static func _install_fixture(fixture_id: String, competition_id: String, home: String,
		away: String, home_goals: int, away_goals: int, extra_time: bool, date: String,
		matchday: int, winner: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, home_goals, away_goals, status, "
		+ "watched, suggested, stage, leg, extra_time, tie_winner) "
		+ "VALUES (?, ?, ?, ?, '', ?, ?, ?, ?, 'played', 0, 0, ?, 1, ?, ?);",
		[fixture_id, competition_id, matchday, date, home, away, home_goals, away_goals,
		STAGE, 1 if extra_time else 0, winner])


static func _base_date() -> String:
	var row := PLDatabase.row("SELECT MAX(kickoff) AS d FROM league_fixture;")
	if row.get("d", null) == null:
		return ""
	return FixtureCalendar.add_days(str(row["d"]), DAY_GAP)


static func _key(label: String) -> String:
	var out := ""
	for i in range(label.length()):
		var ch := label[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch >= "A" and ch <= "Z":
			out += ch.to_lower()
	return out if out != "" else "tie"
