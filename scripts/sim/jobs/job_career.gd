class_name JobCareer
extends RefCounted


const TIE_STAGE := "TIE"
const SWISS_LEAGUE := "SSL"
const CROSS_ASSOCIATION := "LIE"


static func stamp(fixture_id: String, home: String, away: String) -> void:
	if fixture_id == "" or not JobPeople.available():
		return
	var fx := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
	if fx.is_empty() or str(fx.get("stage", "")) == TIE_STAGE:
		return
	var home_manager := str(fx.get("home_manager_id", ""))
	var away_manager := str(fx.get("away_manager_id", ""))
	if home_manager == "":
		home_manager = JobSeat.current_id(home)
	if away_manager == "":
		away_manager = JobSeat.current_id(away)
	PLDatabase.execute(
		"UPDATE league_fixture SET home_manager_id = ?, away_manager_id = ? WHERE id = ?;",
		[home_manager, away_manager, fixture_id])


static func accrue(fixture_id: String, home: String, away: String, home_goals: int,
		away_goals: int, result_kind: String = "") -> void:
	if not JobPeople.available() or fixture_id == "":
		return
	if result_kind == MatchFloor.REASON_BOTH:
		return
	stamp(fixture_id, home, away)
	var fx := PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])
	if fx.is_empty():
		return
	if int(fx.get("job_accrued", 0)) != 0:
		return
	PLDatabase.execute("UPDATE league_fixture SET job_accrued = 1 WHERE id = ?;", [fixture_id])
	var season := int(fx.get("season_index", 0))
	var date := str(fx.get("kickoff", ""))
	var home_manager := str(fx.get("home_manager_id", ""))
	var away_manager := str(fx.get("away_manager_id", ""))
	_write(fixture_id, home, home_manager, home_goals, away_goals, season, date)
	_write(fixture_id, away, away_manager, away_goals, home_goals, season, date)


static func award_trophies(save: LeagueSave, played_index: int, date: String) -> int:
	if save == null or not JobPeople.available():
		return 0
	var awarded := 0
	var champions := {}
	for row in PLDatabase.rows(
			"SELECT a.club_id, a.competition_id, a.position, c.country FROM season_archive a "
			+ "JOIN club c ON c.id = a.club_id "
			+ "WHERE a.season_index = ? ORDER BY a.competition_id, a.position;",
			[played_index]):
		var key := str(row.get("competition_id", ""))
		if champions.has(key):
			continue
		var club_id := str(row.get("club_id", ""))
		if key == SWISS_LEAGUE:
			if str(row.get("country", "")) == CROSS_ASSOCIATION:
				continue
			champions[key] = club_id
			continue
		if int(row.get("position", 0)) == 1:
			champions[key] = club_id
	for competition_id in save.full_actives():
		var cid := str(competition_id)
		var club_id := str(champions.get(cid, ""))
		if club_id != "":
			awarded += _award(club_id, cid, played_index, date)
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var cid := str(row.get("competition_id", ""))
		var winner := cup_winner(cid)
		if winner != "":
			awarded += _award(winner, cid, played_index, date)
	return awarded


static func cup_winner(competition_id: String) -> String:
	var last := PLDatabase.row(
		"SELECT round_id FROM cup_round WHERE competition_id = ? "
		+ "ORDER BY position DESC LIMIT 1;", [competition_id])
	if last.is_empty():
		return ""
	var tie := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '' ORDER BY tie_index DESC LIMIT 1;",
		[competition_id, str(last.get("round_id", ""))])
	return str(tie.get("winner_club_id", ""))


static func _award(club_id: String, competition_id: String, season_index: int,
		date: String) -> int:
	if club_id == "" or competition_id == "":
		return 0
	var manager_id := JobSeat.current_id(club_id)
	if manager_id == "":
		return 0
	var seen := not PLDatabase.row(
		"SELECT id FROM job_trophy WHERE manager_id = ? AND competition_id = ? "
		+ "AND season_index = ?;", [manager_id, competition_id, season_index]).is_empty()
	if seen:
		return 0
	JobPeople.ensure_career(manager_id, date)
	PLDatabase.execute(
		"INSERT INTO job_trophy (manager_id, club_id, competition_id, season_index, date) "
		+ "VALUES (?, ?, ?, ?, ?);",
		[manager_id, club_id, competition_id, season_index, date])
	PLDatabase.execute(
		"UPDATE manager_spell SET trophies = trophies + 1 "
		+ "WHERE manager_id = ? AND club_id = ? AND ended_on = '';", [manager_id, club_id])
	_update_career_trophy(manager_id, competition_id, date)
	JobNews.write(JobNews.TROPHY, date, club_id, manager_id, "",
		competition_name(competition_id))
	return 1


static func _update_career_trophy(manager_id: String, competition_id: String,
		date: String) -> void:
	var career := JobPeople.career(manager_id)
	var parsed: Variant = JSON.parse_string(str(career.get("trophy_json", "{}")))
	var marks: Dictionary = parsed if parsed is Dictionary else {}
	marks[competition_id] = int(marks.get(competition_id, 0)) + 1
	PLDatabase.execute(
		"UPDATE manager_career SET trophies = trophies + 1, trophy_json = ?, updated_on = ? "
		+ "WHERE manager_id = ?;", [JSON.stringify(marks), date, manager_id])


static func _write(fixture_id: String, club_id: String, manager_id: String,
		goals_for: int, goals_against: int, season_index: int, date: String) -> void:
	if manager_id == "" or club_id == "":
		return
	if not PLDatabase.row(
			"SELECT fixture_id FROM job_fixture_stat WHERE fixture_id = ? AND club_id = ? "
			+ "AND season_index = ?;", [fixture_id, club_id, season_index]).is_empty():
		return
	var result := "W" if goals_for > goals_against else ("D" if goals_for == goals_against else "L")
	var points := 3 if result == "W" else (1 if result == "D" else 0)
	var first := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM job_fixture_stat WHERE manager_id = ? AND season_index = ?;",
		[manager_id, season_index])
	PLDatabase.execute(
		"INSERT OR IGNORE INTO job_fixture_stat (fixture_id, club_id, manager_id, season_index, "
		+ "date, result, gf, ga, points) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[fixture_id, club_id, manager_id, season_index, date, result, goals_for, goals_against,
			points])
	JobPeople.bump_spell(manager_id, club_id, result, goals_for, goals_against, points)
	JobPeople.bump_career(manager_id, result, goals_for, goals_against, points,
		int(first.get("n", 0)) == 0, date)


static func competition_name(competition_id: String) -> String:
	return str(PLRepository.shared().competition(competition_id).get(
		"short_name", competition_id))
