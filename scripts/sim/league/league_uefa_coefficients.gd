class_name LeagueUefaCoefficients
extends RefCounted


const QUALIFY_WIN := 1.0
const QUALIFY_DRAW := 0.5
const MAIN_WIN := 2.0
const MAIN_DRAW := 1.0
const LP_FINISH_BASE := {"UCL": 6.0, "UEL": 4.0, "UECL": 3.0}
const LP_FINISH_TOP := {"UCL": 12.0, "UEL": 6.0, "UECL": 4.0}
const KO_BONUS := {"UCL": 1.5, "UEL": 1.0, "UECL": 0.5}
const KO_BONUS_ROUNDS := ["R16", "QF", "SF", "F"]
const LP_MINIMUM := {"UEL": 3.0, "UECL": 2.5}
const QUALIFY_FLOOR := 1.0
const ASSOCIATION_FLOOR := 0.20
const WINDOW := LeagueUefaTable.WINDOW


static func settle(save: LeagueSave, competition_id: String, season_index: int) -> Dictionary:
	var out := {"competition": competition_id, "season": season_index, "clubs": 0, "written": 0}
	if save == null or not save.ensure_open():
		return out
	if not LeagueUefa.is_continental(competition_id):
		return out
	var rows := _clubs(competition_id)
	if rows.is_empty():
		return out
	_points(competition_id, rows)
	_finish_bonus(competition_id, rows)
	_knockout_bonus(competition_id, rows)
	_minimum(competition_id, rows)
	var binds: Array = []
	for club_id in rows.keys():
		var row: Dictionary = rows[club_id]
		binds.append([season_index, str(club_id), str(row["association"]),
			snappedf(float(row["match_points"]), 0.001), snappedf(float(row["bonus"]), 0.001),
			snappedf(float(row["minimum"]), 0.001), snappedf(float(row["total"]), 0.001)])
	if PLDatabase.update_many(
			"INSERT OR REPLACE INTO uefa_club_coefficient (season_index, club_id, association, "
			+ "match_points, bonus, minimum, total) VALUES (?, ?, ?, ?, ?, ?, ?);", binds):
		out["written"] = binds.size()
	out["clubs"] = rows.size()
	_write_association(season_index)
	return out


static func settle_all(save: LeagueSave, played_season: int) -> Dictionary:
	var out := {"ok": false, "season": played_season, "competitions": {}, "honours": {},
		"access": {}}
	if save == null or not save.ensure_open():
		return out
	if str(save.meta.get("uefa", "off")) != "on":
		return out
	LeagueUefaAccess.bootstrap(save, played_season + 1)
	for cid in LeagueUefa.IDS:
		out["competitions"][str(cid)] = settle(save, str(cid), played_season)
	out["honours"] = LeagueUefaAccess.capture_honours(save, played_season)
	out["access"] = LeagueUefaAccess.rebuild(save, played_season)
	out["ok"] = true
	return out


static func _clubs(competition_id: String) -> Dictionary:
	var seen := {}
	for row in PLDatabase.rows(
			"SELECT home_club_id AS h, away_club_id AS a FROM league_fixture "
			+ "WHERE competition_id = ?;", [competition_id]):
		seen[str(row["h"])] = true
		seen[str(row["a"])] = true
	for row in PLDatabase.rows(
			"SELECT home_club_id AS h, away_club_id AS a FROM cup_tie "
			+ "WHERE competition_id = ?;", [competition_id]):
		seen[str(row["h"])] = true
		seen[str(row["a"])] = true
	var rows: Dictionary = {}
	for club_id in seen:
		var iso := LeagueUefa.association_of(str(club_id))
		if iso == "":
			continue
		rows[str(club_id)] = {"association": iso, "match_points": 0.0, "bonus": 0.0,
			"minimum": 0.0, "total": 0.0}
	return rows


static func _add(rows: Dictionary, club_id: String, points: float, bonus: float = 0.0) -> void:
	if not rows.has(club_id) or points == 0.0 and bonus == 0.0:
		return
	var row: Dictionary = rows[club_id]
	row["match_points"] = float(row["match_points"]) + points
	row["bonus"] = float(row["bonus"]) + bonus
	row["total"] = float(row["total"]) + points + bonus


static func _points(competition_id: String, rows: Dictionary) -> void:
	for fx in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals, stage FROM league_fixture "
			+ "WHERE competition_id = ? AND status = 'played';", [competition_id]):
		var main := str(fx["stage"]) == LeagueUefa.LEAGUE_STAGE
		var win := MAIN_WIN if main else QUALIFY_WIN
		var draw := MAIN_DRAW if main else QUALIFY_DRAW
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var hg := int(fx["home_goals"])
		var ag := int(fx["away_goals"])
		if hg > ag:
			_add(rows, home, win)
		elif ag > hg:
			_add(rows, away, win)
		else:
			_add(rows, home, draw)
			_add(rows, away, draw)
	for tie in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, pens_home, pens_away FROM cup_tie "
			+ "WHERE competition_id = ? AND winner_club_id <> '';", [competition_id]):
		if int(tie["pens_home"]) < 0 and int(tie["pens_away"]) < 0:
			continue
		_add(rows, str(tie["home_club_id"]), QUALIFY_DRAW)
		_add(rows, str(tie["away_club_id"]), QUALIFY_DRAW)


static func _finish_bonus(competition_id: String, rows: Dictionary) -> void:
	var table := LeagueUefaLeaguePhase.table(competition_id)
	if table.is_empty():
		return
	var base := float(LP_FINISH_BASE.get(competition_id, 3.0))
	var top := float(LP_FINISH_TOP.get(competition_id, 4.0))
	for index in range(table.size()):
		var place := index + 1
		if place > 24:
			continue
		var club_id := str((table[index] as Dictionary).get("club_id", ""))
		_add(rows, club_id, 0.0, base + (top - base) * float(24 - place) / 23.0)


static func _knockout_bonus(competition_id: String, rows: Dictionary) -> void:
	var bonus := float(KO_BONUS.get(competition_id, 0.5))
	for round_id in KO_BONUS_ROUNDS:
		for club_id in LeagueTieStore.winners(competition_id, str(round_id)):
			_add(rows, str(club_id), 0.0, bonus)


static func _minimum(competition_id: String, rows: Dictionary) -> void:
	var floor_value := float(LP_MINIMUM.get(competition_id, 0.0))
	var reached_league_phase := not LeagueUefaLeaguePhase.table(competition_id).is_empty()
	for club_id in rows.keys():
		var row: Dictionary = rows[club_id]
		var target := floor_value if reached_league_phase else QUALIFY_FLOOR
		if float(row["total"]) < target:
			row["minimum"] = target - float(row["total"])
			row["total"] = target


static func _write_association(season_index: int) -> void:
	var acc: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT association, club_id, total FROM uefa_club_coefficient "
			+ "WHERE season_index = ? AND association <> '';", [season_index]):
		var iso := str(row["association"])
		var entry: Dictionary = acc.get(iso, {"points": 0.0, "clubs": {}})
		entry["points"] = float(entry["points"]) + float(row["total"])
		(entry["clubs"] as Dictionary)[str(row["club_id"])] = true
		acc[iso] = entry
	var binds: Array = []
	for iso in acc.keys():
		var entry: Dictionary = acc[iso]
		var count := maxi((entry["clubs"] as Dictionary).size(), 1)
		var coefficient := snappedf(float(entry["points"]) / float(count), 0.001)
		binds.append([season_index, str(iso), snappedf(float(entry["points"]), 0.001), count,
			coefficient])
	PLDatabase.update_many(
		"INSERT OR REPLACE INTO uefa_association_coefficient (season_index, association, "
		+ "club_points, clubs_entered, coefficient) VALUES (?, ?, ?, ?, ?);", binds)


static var _quiet_five: Dictionary = {}


static func five_year(save: LeagueSave, season_index: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	if LeagueTieQuietCache.enabled:
		var key := "assoc_five|%d|%d|%d" % [season_index, PLDatabase.db_epoch,
			PLDatabase.write_stamp]
		if _quiet_five.has(key):
			return (_quiet_five[key] as Dictionary).duplicate()
		var cached := _five_year_raw(season_index)
		_quiet_five[key] = cached
		return cached.duplicate()
	return _five_year_raw(season_index)


static func _five_year_raw(season_index: int) -> Dictionary:
	var span := LeagueUefaTable.window_span(season_index)
	var start := int(span[0])
	var end := int(span[1])
	var out: Dictionary = {}
	var by_season := _association_window(start, end)
	for offset in range(WINDOW + 1):
		for row in (by_season.get(end - offset, []) as Array):
			var iso := str(row["association"])
			out[iso] = snappedf(float(out.get(iso, 0.0)) + float(row["coefficient"]), 0.001)
	for row in PLDatabase.rows(
			"SELECT association, coefficient FROM uefa_association_prior "
			+ "WHERE season_index BETWEEN ? AND ?;",
			[start, mini(end, -1)]):
		var iso := str(row["association"])
		out[iso] = snappedf(float(out.get(iso, 0.0)) + float(row["coefficient"]), 0.001)
	return out


static func _association_window(start: int, end: int) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT season_index, association, coefficient FROM uefa_association_coefficient "
			+ "WHERE season_index BETWEEN ? AND ?;", [start, end]):
		var at := int(row["season_index"])
		var bucket: Array = out.get(at, [])
		bucket.append(row)
		out[at] = bucket
	return out


static var _quiet_club_five: Dictionary = {}


static func club_five_year(save: LeagueSave, season_index: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	if LeagueTieQuietCache.enabled:
		var key := "club_five|%d|%d|%d" % [season_index, PLDatabase.db_epoch,
			PLDatabase.write_stamp]
		if _quiet_club_five.has(key):
			return (_quiet_club_five[key] as Dictionary).duplicate()
		var cached := LeagueUefaTable.club_five_year(save, season_index)
		_quiet_club_five[key] = cached
		return cached.duplicate()
	return LeagueUefaTable.club_five_year(save, season_index)


static func seeding_value(club_five: float, association_five: float) -> float:
	return maxf(club_five, ASSOCIATION_FLOOR * association_five)


static func seeding_for(club_id: String, club_five: Dictionary,
		assoc_five: Dictionary) -> float:
	var iso := LeagueUefa.association_of(club_id)
	return seeding_value(float(club_five.get(club_id, 0.0)),
		float(assoc_five.get(iso, 0.0)))


static func seeding_values(save: LeagueSave, season_index: int, clubs: Array = []) -> Dictionary:
	var club_five := club_five_year(save, season_index)
	var assoc_five := five_year(save, season_index)
	var out: Dictionary = {}
	for raw in clubs:
		var club_id := str(raw)
		out[club_id] = seeding_for(club_id, club_five, assoc_five)
	for club_id in club_five.keys():
		if not out.has(club_id):
			out[club_id] = seeding_for(str(club_id), club_five, assoc_five)
	return out


static func rank(save: LeagueSave, season_index: int) -> Array:
	var assoc_five := five_year(save, season_index)
	var order: Array = []
	for iso in assoc_five.keys():
		order.append(str(iso))
	order.sort_custom(func(a: String, b: String) -> bool:
		var left := float(assoc_five[a])
		var right := float(assoc_five[b])
		if left != right:
			return left > right
		return a < b
	)
	var out: Array = []
	for index in range(order.size()):
		out.append({"association": str(order[index]), "rank": index + 1,
			"five_year": float(assoc_five[order[index]])})
	return out


static func single_season(save: LeagueSave, season_index: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT association, coefficient FROM uefa_association_coefficient "
			+ "WHERE season_index = ?;", [season_index]):
		out[str(row["association"])] = float(row["coefficient"])
	return out
