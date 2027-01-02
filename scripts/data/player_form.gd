class_name PlayerForm
extends RefCounted


const LIMIT := 5
const FLOOR := 4.0
const CEILING := 10.0
const BASE := 6.0
const GOAL := 1.2
const ASSIST := 0.7
const WIN := 0.3
const DRAW := 0.0
const LOSS := -0.3
const CLEAN_SHEET := 0.2
const YELLOW := -0.3
const RED := -1.0
const OWN_GOAL := -0.6

const RESULT_WIN := "W"
const RESULT_DRAW := "D"
const RESULT_LOSS := "L"


static func record_watch(fixture_id: String, kickoff: String, season_index: int,
		_competition_id: String, goals: Array, players: Array) -> int:
	if fixture_id == "":
		return 0
	var rows: Array = []
	for raw in players:
		var p: Dictionary = raw
		var player_id := str(p.get("player_id", ""))
		if player_id == "":
			continue
		var side := int(p.get("team", 0))
		var stats: Dictionary = p.get("stats", {})
		var rating := clampf(PLSimStats.rating(stats), FLOOR, CEILING)
		rows.append({"player_id": player_id, "fixture_id": fixture_id, "kickoff": kickoff,
			"season_index": season_index, "rating": rating,
			"goals": int(stats.get("goals", 0)),
			"assists": int(stats.get("assists", 0)),
			"yellow": int(p.get("yellow", 0)),
			"red": int(p.get("red", 0)),
			"own_goal": 0,
			"result": result_of(goals, side)})
	return _write_rows(rows)


static func record_auto(fixture_id: String, kickoff: String, season_index: int,
		_competition_id: String, _home: String, _away: String, home_xi: Array,
		away_xi: Array, events: Array, home_goals: int, away_goals: int) -> int:
	if fixture_id == "":
		return 0
	var goals := [home_goals, away_goals]
	var tally := tally_events(events)
	var rows: Array = []
	for side in [[home_xi, 0], [away_xi, 1]]:
		var xi: Array = side[0]
		var index := int(side[1])
		var conceded := int(goals[1 - index])
		var scored := int(goals[index])
		for raw in xi:
			var p: Dictionary = raw
			var player_id := str(p.get("id", ""))
			if player_id == "":
				continue
			var line: Dictionary = tally.get(player_id, {})
			var pos := str(p.get("pos", p.get("role", "")))
			rows.append({
				"player_id": player_id, "fixture_id": fixture_id, "kickoff": kickoff,
				"season_index": season_index,
				"rating": auto_rating(line, scored, conceded, pos),
				"goals": int(line.get("goals", 0)),
				"assists": int(line.get("assists", 0)),
				"yellow": int(line.get("yellow", 0)),
				"red": int(line.get("red", 0)),
				"own_goal": int(line.get("own_goal", 0)),
				"result": result_of(goals, index),
			})
	return _write_rows(rows)


static func _write_rows(rows: Array) -> int:
	var values: PackedStringArray = PackedStringArray()
	var bindings: Array = []
	var players := {}
	for raw in rows:
		var row: Dictionary = raw
		var player_id := str(row.get("player_id", ""))
		var fixture_id := str(row.get("fixture_id", ""))
		if player_id == "" or fixture_id == "":
			continue
		players[player_id] = true
		values.append("(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)")
		bindings.append_array([player_id, fixture_id, str(row.get("kickoff", "")),
			int(row.get("season_index", 0)), float(row.get("rating", BASE)),
			int(row.get("goals", 0)), int(row.get("assists", 0)),
			int(row.get("yellow", 0)), int(row.get("red", 0)),
			int(row.get("own_goal", 0)), str(row.get("result", ""))])
	if values.is_empty():
		return 0
	if not PLDatabase.execute(
		"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
		+ "goals, assists, yellow, red, own_goal, result) VALUES "
		+ ", ".join(values)
		+ " ON CONFLICT(player_id, fixture_id) DO UPDATE SET "
		+ "kickoff = excluded.kickoff, season_index = excluded.season_index, "
		+ "rating = excluded.rating, goals = excluded.goals, assists = excluded.assists, "
		+ "yellow = excluded.yellow, red = excluded.red, own_goal = excluded.own_goal, "
		+ "result = excluded.result;", bindings):
		return 0
	var ids: Array = players.keys()
	var placeholders: PackedStringArray = PackedStringArray()
	for _i in range(ids.size()):
		placeholders.append("?")
	PLDatabase.execute(
		"DELETE FROM player_form WHERE player_id IN ("
		+ ", ".join(placeholders) + ") AND fixture_id NOT IN "
		+ "(SELECT f.fixture_id FROM player_form f WHERE f.player_id = player_form.player_id "
		+ "ORDER BY f.kickoff DESC, f.fixture_id DESC LIMIT ?);", ids + [LIMIT])
	return bindings.size() / 11


static func tally_events(events: Array) -> Dictionary:
	var out := {}
	for raw in events:
		var e: Dictionary = raw
		var player_id := str(e.get("player_id", ""))
		if player_id == "":
			continue
		if not out.has(player_id):
			out[player_id] = {"goals": 0, "assists": 0, "yellow": 0, "red": 0, "own_goal": 0}
		var line: Dictionary = out[player_id]
		var kind := str(e.get("kind", ""))
		if kind == "goal":
			if bool(e.get("own_goal", false)):
				line["own_goal"] += 1
			else:
				line["goals"] += 1
		elif kind == "assist":
			line["assists"] += 1
		elif kind == "yellow":
			line["yellow"] += 1
		elif kind == "red":
			line["red"] += 1
			if bool(e.get("second_yellow", false)):
				line["yellow"] += 1
	return out


static func auto_rating(line: Dictionary, scored: int, conceded: int, pos: String) -> float:
	var r := BASE
	r += GOAL * float(line.get("goals", 0))
	r += ASSIST * float(line.get("assists", 0))
	if scored > conceded:
		r += WIN
	elif scored == conceded:
		r += DRAW
	else:
		r += LOSS
	if conceded == 0 and is_defender(pos):
		r += CLEAN_SHEET
	r += YELLOW * float(line.get("yellow", 0))
	r += RED * float(line.get("red", 0))
	r += OWN_GOAL * float(line.get("own_goal", 0))
	return clampf(r, FLOOR, CEILING)


static func is_defender(pos: String) -> bool:
	return pos == "GK" or TeamData.DEFENDER_JOBS.has(pos)


static func result_of(goals: Array, side: int) -> String:
	var mine := int(goals[side])
	var theirs := int(goals[1 - side])
	if mine > theirs:
		return RESULT_WIN
	if mine == theirs:
		return RESULT_DRAW
	return RESULT_LOSS


static func upsert(row: Dictionary) -> bool:
	var player_id := str(row.get("player_id", ""))
	var fixture_id := str(row.get("fixture_id", ""))
	if player_id == "" or fixture_id == "":
		return false
	return PLDatabase.execute(
		"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
		+ "goals, assists, yellow, red, own_goal, result) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(player_id, fixture_id) DO UPDATE SET "
		+ "kickoff = excluded.kickoff, season_index = excluded.season_index, "
		+ "rating = excluded.rating, goals = excluded.goals, assists = excluded.assists, "
		+ "yellow = excluded.yellow, red = excluded.red, own_goal = excluded.own_goal, "
		+ "result = excluded.result;",
		[player_id, fixture_id, str(row.get("kickoff", "")),
		 int(row.get("season_index", 0)), float(row.get("rating", BASE)),
		 int(row.get("goals", 0)), int(row.get("assists", 0)),
		 int(row.get("yellow", 0)), int(row.get("red", 0)),
		 int(row.get("own_goal", 0)), str(row.get("result", ""))])


static func prune(player_id: String) -> void:
	if player_id == "":
		return
	PLDatabase.execute(
		"DELETE FROM player_form WHERE player_id = ? AND fixture_id NOT IN "
		+ "(SELECT fixture_id FROM player_form WHERE player_id = ? "
		+ "ORDER BY kickoff DESC, fixture_id DESC LIMIT ?);",
		[player_id, player_id, LIMIT])


static func recent(player_id: String, limit: int = LIMIT) -> Array:
	if player_id == "":
		return []
	var rows := PLDatabase.rows(
		"SELECT player_id, fixture_id, kickoff, season_index, rating, goals, assists, "
		+ "yellow, red, own_goal, result FROM player_form WHERE player_id = ? "
		+ "ORDER BY kickoff DESC, fixture_id DESC LIMIT ?;",
		[player_id, maxi(limit, 1)])
	rows.reverse()
	return rows


static func average(player_id: String) -> float:
	if player_id == "":
		return -1.0
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n, AVG(rating) AS avg FROM player_form WHERE player_id = ?;",
		[player_id])
	if int(row.get("n", 0)) <= 0 or row.get("avg", null) == null:
		return -1.0
	return clampf(float(row["avg"]), FLOOR, CEILING)


static func club_averages(club_id: String, limit: int = LIMIT) -> Dictionary:
	if club_id == "" or not PLDatabase.table_exists("player_form"):
		return {}
	var sums := {}
	for raw in PLDatabase.rows(
			"SELECT f.player_id AS player_id, f.rating AS rating FROM player_form f "
			+ "JOIN player p ON p.id = f.player_id WHERE p.club_id = ? "
			+ "ORDER BY f.player_id, f.kickoff DESC, f.fixture_id DESC;", [club_id]):
		var row: Dictionary = raw
		var player_id := str(row.get("player_id", ""))
		if not sums.has(player_id):
			sums[player_id] = [0.0, 0]
		var pair: Array = sums[player_id]
		if int(pair[1]) < maxi(limit, 1):
			pair[0] = float(pair[0]) + float(row.get("rating", 0.0))
			pair[1] = int(pair[1]) + 1
	var out := {}
	for player_id in sums:
		var pair: Array = sums[player_id]
		if int(pair[1]) > 0:
			out[str(player_id)] = clampf(float(pair[0]) / float(pair[1]), FLOOR, CEILING)
	return out


static func delete_player(player_id: String) -> void:
	if player_id == "":
		return
	PLDatabase.execute("DELETE FROM player_form WHERE player_id = ?;", [player_id])


static func clear_all() -> void:
	PLDatabase.execute("DELETE FROM player_form;")


static func clear_for(comps: Array) -> void:
	if comps.is_empty():
		return
	var marks := PackedStringArray()
	for cid in comps:
		marks.append("'%s'" % str(cid).replace("'", "''"))
	PLDatabase.execute(
		"DELETE FROM player_form WHERE player_id IN "
		+ "(SELECT p.id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN (" + ",".join(marks) + "));")


static func scrub_retired() -> void:
	PLDatabase.execute(
		"DELETE FROM player_form WHERE player_id NOT IN (SELECT id FROM player);")
