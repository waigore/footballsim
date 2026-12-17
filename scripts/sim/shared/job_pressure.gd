class_name JobPressure
extends RefCounted


const HONEYMOON_DAYS := 28
const MIN_GAMES := 6
const PRESSURE_OFFSET := 0.40
const PRESSURE_SCALE := 0.20
const PRESSURE_CAP := 0.20
const BRINK_PRESSURE := 0.75
const PRESSURE_TIE_BREAK := 0.06
const TARGET_PPG_MAX := 2.45
const TARGET_PPG_STEP := 0.095
const TARGET_PPG_FLOOR := 0.55
const EPS := 0.000001

const BAND_SECURE := "secure"
const BAND_SCRUTINY := "scrutiny"
const BAND_UNDER_PRESSURE := "under_pressure"
const BAND_BRINK := "on_the_brink"
const SEATED := "seated"


static func chance(pressure: float, board_patience: float) -> float:
	return clampf((pressure - (board_patience - PRESSURE_OFFSET)) * PRESSURE_SCALE,
		0.0, PRESSURE_CAP)


static func band(pressure: float, board_patience: float, played: int,
		honeymoon_active: bool = false) -> String:
	if honeymoon_active or played < MIN_GAMES:
		return BAND_SECURE
	var value := chance(pressure, board_patience)
	if value >= PRESSURE_CAP - EPS or pressure > BRINK_PRESSURE:
		return BAND_BRINK
	if value > 0.10 + EPS:
		return BAND_UNDER_PRESSURE
	if value > EPS:
		return BAND_SCRUTINY
	return BAND_SECURE


static func band_for(seat: Dictionary, pressure: float, played: int,
		date: String) -> String:
	if seat.is_empty() or str(seat.get("state", "")) != SEATED:
		return ""
	return band(pressure, float(seat.get("board_patience", 0.5)), played,
		honeymoon(seat, date))


static func honeymoon(seat: Dictionary, date: String) -> bool:
	var appointed := str(seat.get("appointed_on", ""))
	if appointed == "":
		return false
	return days_between(appointed, date) < HONEYMOON_DAYS


static func days_between(from: String, to: String) -> int:
	if from.length() < 10 or to.length() < 10:
		return 0
	var a := Time.get_unix_time_from_datetime_string(from.substr(0, 10) + "T00:00:00")
	var b := Time.get_unix_time_from_datetime_string(to.substr(0, 10) + "T00:00:00")
	if a <= 0.0 or b <= 0.0:
		return 0
	return absi(int((b - a) / 86400.0))


static func target_ppg(target: int) -> float:
	return clampf(TARGET_PPG_MAX - TARGET_PPG_STEP * float(target - 1),
		TARGET_PPG_FLOOR, TARGET_PPG_MAX)


static func pressure_from(ppg: float, position: int, target: int) -> float:
	return maxf(target_ppg(target) - ppg, 0.0) \
		+ maxf(float(position - target), 0.0) * PRESSURE_TIE_BREAK


static func pressure_of(club_id: String) -> float:
	var club := PLRepository.shared().club(club_id)
	if club.is_empty():
		return 0.0
	var competition_id := str(club.get("competition_id", ""))
	var table := PLDatabase.row(
		"SELECT * FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[club_id, competition_id])
	if table.is_empty():
		return 0.0
	var played := int(table.get("played", 0))
	if played < MIN_GAMES:
		return 0.0
	var target := target_position(club_id, competition_id)
	var position := position_of(table, competition_id)
	var ppg := float(int(table.get("points", 0))) / float(maxi(played, 1))
	return pressure_from(ppg, position, target)


static func batch(club_ids: Array) -> Dictionary:
	var out := {}
	if club_ids.is_empty():
		return out
	var ids: Array = []
	for raw in club_ids:
		var id := str(raw)
		if id != "" and not ids.has(id):
			ids.append(id)
	if ids.is_empty():
		return out
	if not PLDatabase.table_exists("league_table"):
		for id in ids:
			out[id] = _empty_detail()
		return out
	var clubs := {}
	for row in PLDatabase.select_in("SELECT id, competition_id FROM club WHERE",
			"id", ids):
		clubs[str(row["id"])] = str(row.get("competition_id", ""))
	var comps: Array = []
	for id in ids:
		var comp := str(clubs.get(id, ""))
		if comp != "" and not comps.has(comp):
			comps.append(comp)
	var tables := {}
	if not comps.is_empty():
		for row in PLDatabase.select_in(
				"SELECT club_id, competition_id, played, won, drawn, lost, gf, ga, points "
				+ "FROM league_table WHERE", "competition_id", comps):
			var comp := str(row.get("competition_id", ""))
			if not tables.has(comp):
				tables[comp] = []
			(tables[comp] as Array).append(row)
	var signed_in := {}
	var reps_by_comp := {}
	if not comps.is_empty():
		var sql := "SELECT c.id, c.competition_id, COALESCE(f.reputation, 0) AS reputation "
		if PLDatabase.table_exists("club_finance"):
			sql += "FROM club c LEFT JOIN club_finance f ON f.club_id = c.id WHERE"
		else:
			sql = "SELECT c.id, c.competition_id, 0 AS reputation FROM club c WHERE"
		for row in PLDatabase.select_in(sql, "c.competition_id", comps,
				" AND c.stub = 0 ORDER BY c.id;"):
			var comp := str(row.get("competition_id", ""))
			if not reps_by_comp.has(comp):
				reps_by_comp[comp] = []
			(reps_by_comp[comp] as Array).append(row)
			signed_in[str(row.get("id", ""))] = int(row.get("reputation", 0))
	for id in ids:
		var comp := str(clubs.get(id, ""))
		out[id] = _detail_one(id, comp, tables, reps_by_comp, signed_in)
	return out


static func _empty_detail() -> Dictionary:
	return {"pressure": 0.0, "played": 0, "won": 0, "drawn": 0, "lost": 0,
		"gf": 0, "ga": 0, "points": 0, "position": 0, "target": 1}


static func _detail_one(club: String, comp: String, tables: Dictionary,
		reps_by_comp: Dictionary, signed_in: Dictionary) -> Dictionary:
	var table := {}
	for row in tables.get(comp, []):
		if str((row as Dictionary).get("club_id", "")) == club:
			table = row
			break
	var rep := int(signed_in.get(club, 0))
	var target := 1
	for row in reps_by_comp.get(comp, []):
		if int((row as Dictionary).get("reputation", 0)) > rep:
			target += 1
	if table.is_empty():
		return {"pressure": 0.0, "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0, "position": 0, "target": target}
	var played := int(table.get("played", 0))
	var points := int(table.get("points", 0))
	var gd := int(table.get("gf", 0)) - int(table.get("ga", 0))
	var gf := int(table.get("gf", 0))
	var place := 1
	for row in tables.get(comp, []):
		if str((row as Dictionary).get("club_id", "")) == club:
			continue
		var rp := int((row as Dictionary).get("points", 0))
		var rgd := int((row as Dictionary).get("gf", 0)) - int((row as Dictionary).get("ga", 0))
		var rgf := int((row as Dictionary).get("gf", 0))
		if rp > points or (rp == points and rgd > gd) \
				or (rp == points and rgd == gd and rgf > gf):
			place += 1
	var ppg := float(points) / float(maxi(played, 1))
	var pressure := 0.0 if played < MIN_GAMES else pressure_from(ppg, place, target)
	return {"pressure": pressure, "played": played, "won": int(table.get("won", 0)),
		"drawn": int(table.get("drawn", 0)), "lost": int(table.get("lost", 0)),
		"gf": gf, "ga": int(table.get("ga", 0)), "points": points,
		"position": place, "target": target}


static func target_position(club_id: String, competition_id: String) -> int:
	if not PLDatabase.table_exists("club_finance"):
		return 1
	var reputation := int(PLDatabase.row(
		"SELECT reputation FROM club_finance WHERE club_id = ?;",
		[club_id]).get("reputation", 0))
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club_finance f ON f.club_id = c.id "
		+ "WHERE c.competition_id = ? AND c.stub = 0 AND f.reputation > ?;",
		[competition_id, reputation])
	return int(row.get("n", 0)) + 1


static func position_of(table: Dictionary, competition_id: String) -> int:
	var points := int(table.get("points", 0))
	var goal_diff := int(table.get("gf", 0)) - int(table.get("ga", 0))
	var goals := int(table.get("gf", 0))
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = ? AND club_id <> ? "
		+ "AND (points > ? OR (points = ? AND (gf - ga) > ?) "
		+ "OR (points = ? AND (gf - ga) = ? AND gf > ?));",
		[competition_id, str(table.get("club_id", "")), points, points, goal_diff,
		 points, goal_diff, goals])
	return int(row.get("n", 0)) + 1
