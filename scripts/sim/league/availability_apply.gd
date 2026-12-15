class_name AvailabilityApply
extends RefCounted


const BAN_RED := 1
const BAN_SECOND_YELLOW := 1


const YELLOW_STEPS := [[5, 19, 1], [10, 32, 2], [15, 0, 3]]


static func apply_fixture(matchday: int, date: String, sides: Array, seed: int,
		competition_id: String = "", friendly: bool = false) -> void:
	if not SeasonAvailability.enabled():
		return
	for side in sides:
		var club := str(side.get("club_id", ""))
		if club == "":
			continue
		var competition := competition_id if competition_id != "" else SeasonAvailability.league_of(club)
		if not friendly:
			_serve(club, competition)
			_discipline(club, competition, matchday, side.get("rows", []), date)
		_injuries(club, side.get("events", []), date, seed)


static func _serve(club_id: String, competition_id: String) -> void:
	var drops: Array = []
	var updates: Array = []
	for row in PLDatabase.rows(
			"SELECT player_id, matches_left FROM league_absence WHERE club_id = ? AND kind = ? "
			+ "AND competition_id = ?;",
			[club_id, SeasonAvailability.KIND_SUSPENSION, competition_id]):
		var left := int(row["matches_left"]) - 1
		var id := str(row["player_id"])
		if left <= 0:
			drops.append([id, competition_id])
		else:
			updates.append([left, id, competition_id])
	PLDatabase.update_many(
		"DELETE FROM league_absence WHERE player_id = ? AND competition_id = ?;", drops)
	PLDatabase.update_many(
		"UPDATE league_absence SET matches_left = ? WHERE player_id = ? "
		+ "AND competition_id = ?;", updates)


static func discipline_grade(yellow: int, red: int) -> String:
	if red > 0:
		return "second_yellow" if yellow >= 2 else "red"
	if yellow >= 2:
		return "second_yellow"
	return ""


static func _discipline(club_id: String, competition_id: String, matchday: int,
		lines: Array, date: String) -> void:
	for line in lines:
		var id := str(line.get("player_id", ""))
		if id == "":
			continue
		var yellows := int(line.get("yellow", 0))
		var grade := discipline_grade(yellows, int(line.get("red", 0)))
		if grade == "second_yellow":
			SeasonAvailability.suspend(id, club_id, BAN_SECOND_YELLOW, grade, date, competition_id)
			_accumulation(id, club_id, competition_id, matchday, yellows, date)
		elif grade == "red":
			SeasonAvailability.suspend(id, club_id, BAN_RED, grade, date, competition_id)
		else:
			_accumulation(id, club_id, competition_id, matchday, yellows, date)


static func _accumulation(player_id: String, club_id: String, competition_id: String,
		matchday: int, added: int, date: String) -> void:
	if added <= 0:
		return
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, ?, ?, ?, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET club_id = excluded.club_id, "
		+ "yellows = league_discipline.yellows + excluded.yellows;",
		[player_id, competition_id, club_id, added])
	if LeagueCup.is_cup(competition_id) or LeagueUefa.is_continental(competition_id):
		return
	var row := PLDatabase.row(
		"SELECT yellows, yellow_mark FROM league_discipline "
		+ "WHERE player_id = ? AND competition_id = ?;", [player_id, competition_id])
	var total := int(row.get("yellows", 0))
	var mark := int(row.get("yellow_mark", 0))
	var last := last_matchday(competition_id)
	for step in YELLOW_STEPS:
		var cards := int(step[0])
		var by := cutoff(int(step[1]), last)
		if total < cards or mark >= cards:
			continue
		if matchday > by:
			_set_mark(player_id, club_id, competition_id, cards)
			continue
		SeasonAvailability.suspend(player_id, club_id, int(step[2]), "yellow", date, competition_id)
		_set_mark(player_id, club_id, competition_id, cards)


static func cutoff(step_matchday: int, last_matchday_of_league: int) -> int:
	if step_matchday <= 0:
		return last_matchday_of_league
	if last_matchday_of_league <= 0:
		return step_matchday
	return mini(step_matchday, last_matchday_of_league)


static func last_matchday(competition_id: String) -> int:
	if competition_id == "" or not SeasonAvailability.enabled():
		return 0
	var rules := PLDatabase.row(
		"SELECT matchdays FROM league_rules WHERE competition_id = ?;", [competition_id])
	var declared := int(rules.get("matchdays", 0))
	if declared > 0:
		return declared
	var row := PLDatabase.row(
		"SELECT MAX(matchday) AS n FROM league_fixture WHERE competition_id = ?;",
		[competition_id])
	var highest: Variant = row.get("n", 0)
	return maxi(int(highest) if highest != null else 0, 0)


static func yellow_cutoffs(competition_id: String) -> Array:
	var last := last_matchday(competition_id)
	var out: Array = []
	for step in YELLOW_STEPS:
		out.append({
			"cards": int(step[0]),
			"stated": int(step[1]),
			"by": cutoff(int(step[1]), last),
			"ban": int(step[2]),
			"last": last,
		})
	return out


static func _set_mark(player_id: String, club_id: String, competition_id: String,
		mark: int) -> void:
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, yellow_mark) "
		+ "VALUES (?, ?, ?, 0, ?) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET club_id = excluded.club_id, yellow_mark = excluded.yellow_mark;",
		[player_id, competition_id, club_id, mark])


static func _injuries(club_id: String, events: Array, date: String, seed: int) -> void:
	var ids := _injury_ids(events)
	if ids.is_empty():
		return
	var held := _injury_rows(ids)
	for id in ids:
		var rows_before := int(held.get(id, 0))
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed(seed, id)
		var again := RandomNumberGenerator.new()
		again.seed = _seed(seed, id)
		var drawn := SeasonAvailability.roll(rng)
		var check := SeasonAvailability.roll(again)
		var deterministic: bool = str(drawn["grade"]) == str(check["grade"]) \
			and int(drawn["days"]) == int(check["days"]) \
			and absf(float(drawn["rate"]) - float(check["rate"])) < 0.0001
		SeasonAvailability.injure(id, club_id, date, str(drawn["grade"]), int(drawn["days"]),
			float(drawn["rate"]))
		var span: Array = SeasonAvailability.GRADE_DAYS.get(str(drawn["grade"]),
			SeasonAvailability.GRADE_DAYS["knock"])
		AvailabilityConstraints.audit_injury_row({
			"player_id": id, "club_id": club_id, "grade": str(drawn["grade"]),
			"days": int(drawn["days"]), "span_low": int(span[0]),
			"span_high": int(span[1]), "rate": float(drawn["rate"]),
			"rows_before": rows_before, "rows_after": maxi(rows_before, 1),
			"duplicate": false, "deterministic": deterministic,
		})


static func _injury_ids(events: Array) -> Array:
	var seen := {}
	var out: Array = []
	for e in events:
		if str(e.get("kind", "")) != SeasonAvailability.KIND_INJURY:
			continue
		var id := str(e.get("player_id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		out.append(id)
	return out


static func _injury_rows(player_ids: Array) -> Dictionary:
	var marks := ConstraintCommon.marks(player_ids.size())
	var binds: Array = [SeasonAvailability.KIND_INJURY]
	binds.append_array(player_ids)
	var out := {}
	for row in PLDatabase.rows(
			"SELECT player_id, COUNT(*) AS n FROM league_absence WHERE kind = ? "
			+ "AND player_id IN (" + marks + ") GROUP BY player_id;", binds):
		out[str(row.get("player_id", ""))] = int(row.get("n", 0))
	return out



static func _seed(seed: int, player_id: String) -> int:
	var h := seed
	for i in range(player_id.length()):
		h = int((h * 31 + player_id.unicode_at(i)) % 2147483647)
	return h
