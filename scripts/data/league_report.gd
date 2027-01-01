class_name LeagueReport
extends RefCounted


const APPEARANCE := "appearance"


var save: LeagueSave = null

var clips: LeagueClips = null


var memo := {}

func _init(owner: LeagueSave) -> void:
	save = owner
	clips = LeagueClips.new(owner)


func save_result(fixture_id: String, home_goals: int, away_goals: int,
		home_club_id: String = "", away_club_id: String = "",
		standings: LeagueStandings = null, competition_id: String = "",
		pens_home: int = -1, pens_away: int = -1, extra_time: bool = false,
		tie_winner: String = "", result_kind: String = "") -> bool:
	save.ensure_open()
	var home := home_club_id
	var away := away_club_id
	var comp := competition_id
	if home == "" or away == "" or comp == "":
		var row := PLDatabase.row(
			"SELECT home_club_id, away_club_id, competition_id FROM league_fixture WHERE id = ?;",
			[fixture_id])
		if row.is_empty():
			return false
		home = str(row["home_club_id"])
		away = str(row["away_club_id"])
		comp = str(row.get("competition_id", comp))
	if not PLDatabase.execute(
		"UPDATE league_fixture SET home_goals = ?, away_goals = ?, status = 'played', "
		+ "pens_home = ?, pens_away = ?, extra_time = ?, tie_winner = ?, result_kind = ? "
		+ "WHERE id = ?;",
		[home_goals, away_goals, pens_home, pens_away, 1 if extra_time else 0,
		 tie_winner, result_kind, fixture_id],
	):
		return false
	if standings == null or result_kind == MatchFloor.REASON_BOTH:
		return true
	var rules := save.rules_for(comp)
	standings.apply(home, home_goals, away_goals, rules, "home", comp)
	standings.apply(away, away_goals, home_goals, rules, "away", comp)
	return true


static func abandoned_kind(abandoned: bool, reason: String) -> String:
	return reason if abandoned else ""

func add_events(rows: Array) -> void:
	save.ensure_open()
	if rows.is_empty():
		return
	memo.clear()
	var values: Array = []
	var bindings: Array = []
	for e in rows:
		values.append("(?, ?, ?, ?, ?, ?, ?, ?, ?)")
		bindings.append_array([
			str(e.get("fixture_id", "")), int(e.get("minute", 0)), str(e.get("kind", "")),
			str(e.get("player_id", "")), str(e.get("club_id", "")), str(e.get("detail", "")),
			1 if bool(e.get("penalty", false)) else 0,
			1 if bool(e.get("second_yellow", false)) else 0,
			1 if bool(e.get("own_goal", false)) else 0,
		])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail, penalty, "
		+ "second_yellow, own_goal) VALUES " + ", ".join(values) + ";",
		bindings,
	)

func record_appearances(fixture_id: String, club_id: String, player_ids: Array) -> void:
	save.ensure_open()
	if fixture_id == "" or club_id == "" or player_ids.is_empty():
		return
	var values: Array = []
	var bindings: Array = []
	for raw in player_ids:
		var player_id := str(raw)
		if player_id == "":
			continue
		values.append("(?, 0, ?, ?, ?, '')")
		bindings.append_array([fixture_id, APPEARANCE, player_id, club_id])
	if values.is_empty():
		return
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
		+ "VALUES " + ", ".join(values) + ";", bindings)


func events(fixture_id: String) -> Array:
	save.ensure_open()
	if memo.has(fixture_id):
		return memo[fixture_id]
	var rows := PLDatabase.rows(
		"SELECT e.*, p.name AS player_name FROM match_event e "
		+ "LEFT JOIN player p ON p.id = e.player_id WHERE e.fixture_id = ? "
		+ "AND e.kind <> ? ORDER BY e.minute, e.id;",
		[fixture_id, APPEARANCE],
	)

	memo[fixture_id] = rows
	return rows


func add_player_line(player_id: String, club_id: String, line: Dictionary) -> void:
	add_player_lines([{"player_id": player_id, "club_id": club_id, "line": line}])


func add_player_lines(rows: Array) -> void:
	save.ensure_open()
	var values: Array = []
	var bindings: Array = []
	var comp_of := {}
	var season_index := save.season_index()
	for row in rows:
		var player_id := str(row.get("player_id", ""))
		var club_id := str(row.get("club_id", ""))
		if player_id == "" or club_id == "":
			continue
		if not comp_of.has(club_id):
			comp_of[club_id] = PLRepository.competition_of(club_id)
		var line: Dictionary = row.get("line", {})
		var competition_id := str(row.get("competition_id", ""))
		if competition_id == "":
			competition_id = str(comp_of[club_id])
		values.append("(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)")
		bindings.append_array([
			player_id, competition_id, club_id, season_index, int(line.get("apps", 1)),
			int(line.get("goals", 0)), int(line.get("assists", 0)),
			int(line.get("yellow", 0)), int(line.get("red", 0)),
			int(line.get("clean_sheets", 0)),
		])
	if values.is_empty():
		return
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, apps, "
		+ "goals, assists, yellow, red, clean_sheets) VALUES " + ", ".join(values)
		+ " ON CONFLICT(player_id, competition_id, club_id) DO UPDATE SET "
		+ "season_index = excluded.season_index, "
		+ "apps = apps + excluded.apps, goals = goals + excluded.goals, "
		+ "assists = assists + excluded.assists, yellow = yellow + excluded.yellow, "
		+ "red = red + excluded.red, clean_sheets = clean_sheets + excluded.clean_sheets;",
		bindings,
	)

func top_scorers(limit: int = 5, competition_id: String = "") -> Array:
	save.ensure_open()
	var sql := (
		"SELECT SUM(s.goals) AS goals, SUM(s.assists) AS assists, SUM(s.apps) AS apps, "
		+ "p.name, p.id AS player_id, MAX(c.abbr) AS abbr, MAX(c.name) AS club_name "
		+ "FROM league_player_stat s JOIN player p ON p.id = s.player_id "
		+ "JOIN club c ON c.id = s.club_id WHERE s.goals > 0"
	)
	var bindings: Array = []
	if competition_id != "":
		sql += " AND s.competition_id = ?"
		bindings.append(competition_id)
	sql += " GROUP BY p.id ORDER BY goals DESC, assists DESC, p.name LIMIT ?;"
	bindings.append(limit)
	return PLDatabase.rows(sql, bindings)
