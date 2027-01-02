class_name LeagueTieStore
extends RefCounted


const TIE_COLUMNS := ["competition_id", "round_id", "tie_index", "home_club_id",
	"away_club_id", "winner_club_id", "home_goals", "away_goals", "pens_home",
	"pens_away", "extra_time", "season_index"]
const FIXTURE_COLUMNS := ["id", "competition_id", "matchday", "kickoff", "kickoff_time",
	"home_club_id", "away_club_id", "status", "watched", "suggested", "stage", "leg",
	"season_index"]


static func one(competition_id: String, round_id: String, tie_index: int) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
		[competition_id, round_id, tie_index])


static func winner_of(competition_id: String, round_id: String) -> String:
	var cached: Variant = LeagueTieQuietCache.winners_for(competition_id, round_id)
	if cached != null:
		var list: Array = cached
		return "" if list.is_empty() else str(list[list.size() - 1])
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '' ORDER BY tie_index DESC LIMIT 1;",
		[competition_id, round_id])
	return str(row.get("winner_club_id", ""))


static func runner_up_of(competition_id: String, round_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT home_club_id, away_club_id, winner_club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ? LIMIT 1;",
		[competition_id, round_id])
	if row.is_empty():
		return ""
	var winner := str(row.get("winner_club_id", ""))
	if winner == "" or winner == str(row.get("home_club_id", "")):
		return str(row.get("away_club_id", ""))
	return str(row.get("home_club_id", ""))


static func winners(competition_id: String, round_id: String) -> Array:
	var cached: Variant = LeagueTieQuietCache.winners_for(competition_id, round_id)
	if cached != null:
		return (cached as Array).duplicate()
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
			+ "AND winner_club_id <> '' ORDER BY tie_index;", [competition_id, round_id]):
		out.append(str(row["winner_club_id"]))
	return out


static func tie_index_of(fixture_id: String) -> int:
	var parts := fixture_id.split("-")
	if parts.size() < 2:
		return -1
	return int(parts[parts.size() - 2])


static func aggregate_level(competition_id: String, round_id: String, tie_index: int) -> bool:
	if competition_id == "" or round_id == "" or tie_index < 0:
		return true
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return true
	return int(tie.get("home_goals", 0)) == int(tie.get("away_goals", 0))


static func leg_totals(tie: Dictionary, home: String, home_goals: int,
		away_goals: int) -> Array:
	var goals := [int(tie.get("home_goals", 0)), int(tie.get("away_goals", 0))]
	if home == str(tie.get("home_club_id", "")):
		goals[0] = int(goals[0]) + home_goals
		goals[1] = int(goals[1]) + away_goals
	else:
		goals[0] = int(goals[0]) + away_goals
		goals[1] = int(goals[1]) + home_goals
	return goals


static func store(competition_id: String, round_id: String, tie_index: int,
		goals_home: int, goals_away: int, winner: String, pens: Vector2i,
		extra_time: bool) -> void:
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, pens.x, pens.y, 1 if extra_time else 0,
		 competition_id, round_id, tie_index])


static func install_round(competition_id: String, round_id: String, position: int,
		pairs: Array, rule: Dictionary, id_prefix: String, season_index: int = 0,
		defer_store: bool = false) -> void:
	var quiet := LeagueTieQuietCache.enabled
	if not quiet:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, status, "
			+ "season_index) VALUES (?, ?, ?, 'open', ?);",
			[competition_id, round_id, position, season_index])
	var first_date := str(rule.get("date", ""))
	var second_date := str(rule.get("second_leg", ""))
	var legs := int(rule.get("legs", 1))
	var rows: Array = []
	var fixture_rows: Array = []
	var tie_dicts: Array = []
	var fixture_dicts: Array = []
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		rows.append([competition_id, round_id, i, home, away, "", 0, 0, -1, -1, 0,
			season_index])
		tie_dicts.append({"competition_id": competition_id, "round_id": round_id,
			"tie_index": i, "home_club_id": home, "away_club_id": away,
			"winner_club_id": "", "home_goals": 0, "away_goals": 0, "pens_home": -1,
			"pens_away": -1, "extra_time": 0, "season_index": season_index})
		for leg in range(1, legs + 1):
			var fixture_home := home if leg == 1 else away
			var fixture_away := away if leg == 1 else home
			var date := _leg_date(first_date, second_date, leg)
			var fixture_id := "%s-%s-%s-%02d-%d" % [id_prefix, competition_id, round_id,
				i, leg]
			var kickoff_time: String = FixtureCalendar.KICKOFF_TIMES[
				(i + leg) % FixtureCalendar.KICKOFF_TIMES.size()]
			fixture_rows.append([fixture_id, competition_id, position, date, kickoff_time,
				fixture_home, fixture_away, "pending", 0, 0, round_id, leg, season_index])
			fixture_dicts.append({"id": fixture_id, "competition_id": competition_id,
				"matchday": position, "kickoff": date, "kickoff_time": kickoff_time,
				"home_club_id": fixture_home, "away_club_id": fixture_away,
				"status": "pending", "watched": 0, "suggested": 0, "stage": round_id,
				"leg": leg, "season_index": season_index})
	if quiet:
		LeagueTieQuietCache.note_install(competition_id, round_id, position, season_index,
			tie_dicts, fixture_dicts, defer_store)
	if not quiet or not defer_store:
		if not rows.is_empty():
			PLDatabase.insert_many("cup_tie", TIE_COLUMNS, rows, "REPLACE")
		if not fixture_rows.is_empty():
			PLDatabase.insert_many("league_fixture", FIXTURE_COLUMNS, fixture_rows, "REPLACE")
	if quiet:
		LeagueTieQuietCache.note_round(competition_id, round_id)
	LeagueInterest.note_install()
	FixtureScheduler.reconcile_installed(LeagueSave.current, fixture_dicts)
	FixtureScheduler.reconcile_after_install(LeagueSave.current, fixture_dicts)


static func _leg_date(first_date: String, second_date: String, leg: int) -> String:
	if leg <= 1:
		return first_date
	if second_date != "":
		return second_date
	return FixtureCalendar.add_days(first_date, 7 * (leg - 1))
