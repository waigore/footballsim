class_name JobExitLaw
extends RefCounted


const HONEYMOON_DAYS := 28
const MIN_GAMES := 6
const PRESSURE_FLOOR := 0.30


static func after_fixture(save: LeagueSave, club_id: String, date: String) -> Dictionary:
	if save == null or club_id == "" or not JobSeat.available():
		return {}
	var seat := JobSeat.row(club_id)
	if str(seat.get("state", "")) != JobSeat.SEATED:
		return {}
	var manager_id := str(seat.get("manager_id", ""))
	var manager := JobPeople.manager(manager_id)
	if manager.is_empty() or str(manager.get("status", "")) != "employed":
		return {}
	if honeymoon(seat, date):
		return {}
	var pressure := pressure_of(club_id)
	var patience := JobSeat.board_patience(club_id)
	var chance := clampf((pressure - (patience - 0.40)) * 0.20, 0.0, 0.20)
	var roll := JobIds.unit("jobs|%s|%s|exit" % [date, club_id], 61)
	if chance > 0.0 and roll < chance:
		JobAppoint.sack(save, club_id, date, "performance")
		return {"exit": "sack", "club": club_id, "manager": manager_id}
	if pressure > 0.75 and JobIds.unit("jobs|%s|%s|mutual" % [date, club_id], 63) < 0.05:
		return _leave(save, club_id, manager_id, date, "mutual", JobNews.MUTUAL)
	if pressure <= 0.05 and JobIds.unit("jobs|%s|%s|resign" % [date, club_id], 62) < 0.002:
		return _leave(save, club_id, manager_id, date, "resign", JobNews.RESIGN)
	return {}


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
	var target_ppg := clampf(2.45 - 0.095 * float(target - 1), 0.55, 2.45)
	return maxf(target_ppg - ppg, 0.0) + maxf(float(position - target), 0.0) * 0.06


static func pressures(club_ids: Array) -> Dictionary:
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
			out[id] = 0.0
		return out
	var clubs := {}
	for row in PLDatabase.select_in("SELECT id, competition_id FROM club WHERE", "id", ids):
		clubs[str(row["id"])] = str(row.get("competition_id", ""))
	var comps: Array = []
	for id in ids:
		var comp := str(clubs.get(id, ""))
		if comp != "" and not comps.has(comp):
			comps.append(comp)
	var tables := {}
	if not comps.is_empty():
		for row in PLDatabase.select_in(
				"SELECT club_id, competition_id, played, points, gf, ga FROM league_table WHERE",
				"competition_id", comps):
			var comp := str(row.get("competition_id", ""))
			if not tables.has(comp):
				tables[comp] = []
			(tables[comp] as Array).append(row)
	var signed_in := {}
	var reps_by_comp := {}
	if not comps.is_empty():
		var placeholders := PackedStringArray(_marks(comps.size()))
		var sql := "SELECT c.id, c.competition_id, c.stub, "
		if PLDatabase.table_exists("club_finance"):
			sql += "COALESCE(f.reputation, 0) AS reputation FROM club c "
			sql += "LEFT JOIN club_finance f ON f.club_id = c.id "
		else:
			sql += "0 AS reputation FROM club c "
		sql += "WHERE c.competition_id IN (%s);" % ",".join(placeholders)
		for row in PLDatabase.rows(sql, comps):
			var comp := str(row.get("competition_id", ""))
			if not reps_by_comp.has(comp):
				reps_by_comp[comp] = []
			(reps_by_comp[comp] as Array).append(row)
			signed_in[str(row.get("id", ""))] = int(row.get("reputation", 0))
	for id in ids:
		var comp := str(clubs.get(id, ""))
		out[id] = _pressure_one(id, comp, tables, reps_by_comp, signed_in)
	return out


static func _pressure_one(club: String, comp: String, tables: Dictionary,
		reps_by_comp: Dictionary, signed_in: Dictionary) -> float:
	var table := {}
	for row in tables.get(comp, []):
		if str((row as Dictionary).get("club_id", "")) == club:
			table = row
			break
	if table.is_empty():
		return 0.0
	var played := int(table.get("played", 0))
	if played < MIN_GAMES:
		return 0.0
	var rep := int(signed_in.get(club, 0))
	var target := 1
	for row in reps_by_comp.get(comp, []):
		if int((row as Dictionary).get("stub", 0)) == 0 \
				and int((row as Dictionary).get("reputation", 0)) > rep:
			target += 1
	var points := int(table.get("points", 0))
	var gd := int(table.get("gf", 0)) - int(table.get("ga", 0))
	var place := 1
	for row in tables.get(comp, []):
		if str((row as Dictionary).get("club_id", "")) == club:
			continue
		var rp := int((row as Dictionary).get("points", 0))
		var rgd := int((row as Dictionary).get("gf", 0)) - int((row as Dictionary).get("ga", 0))
		var rgf := int((row as Dictionary).get("gf", 0))
		if rp > points or (rp == points and rgd > gd) \
				or (rp == points and rgd == gd and rgf > int(table.get("gf", 0))):
			place += 1
	var ppg := float(points) / float(maxi(played, 1))
	var target_ppg := clampf(2.45 - 0.095 * float(target - 1), 0.55, 2.45)
	return maxf(target_ppg - ppg, 0.0) + maxf(float(place - target), 0.0) * 0.06


static func _marks(count: int) -> Array:
	var out: Array = []
	for i in range(count):
		out.append("?")
	return out


static func target_position(club_id: String, competition_id: String) -> int:
	var reputation := int(MarketFinance.reputation(club_id))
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


static func _leave(save: LeagueSave, club_id: String, manager_id: String, date: String,
		reason: String, kind: String) -> Dictionary:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	JobAppoint.vacate(save, club_id, date, reason)
	JobNews.write(kind, date, club_id, manager_id, "", reason)
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return {"exit": reason, "club": club_id, "manager": manager_id}
