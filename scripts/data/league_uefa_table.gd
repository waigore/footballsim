class_name LeagueUefaTable
extends RefCounted


const WINDOW := 4

static var _settled_cache: Dictionary = {}
static var _settled_epoch := -1
static var _settled_stamp := -1
static var _quiet := false
static var _quiet_cache: Dictionary = {}


static func quiet_begin() -> void:
	_quiet = true
	_quiet_cache = {}


static func quiet_end() -> void:
	_quiet = false
	_quiet_cache = {}


static func quiet_clear() -> void:
	_quiet_cache = {}


static func order(rows: Array, competition_id: String, season_index: int) -> Array:
	if rows.is_empty():
		return []
	if _quiet:
		var key := "order|%s|%d" % [competition_id, season_index]
		var cached: Variant = _quiet_cache.get(key, null)
		if cached is Array:
			return (cached as Array).duplicate(true)
		var built := _order_now(rows, competition_id, season_index)
		_quiet_cache[key] = built.duplicate(true)
		return built
	return _order_now(rows, competition_id, season_index)


static func _order_now(rows: Array, competition_id: String, season_index: int) -> Array:
	var opponents := _opponents(competition_id, rows)
	var discipline := _discipline(competition_id, season_index)
	var values := club_five_year(LeagueSave.current, season_index)
	var out: Array = rows.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := str(a.get("club_id", ""))
		var right := str(b.get("club_id", ""))
		var chain_a := _chain(a, left, opponents, discipline, values)
		var chain_b := _chain(b, right, opponents, discipline, values)
		for index in range(chain_a.size()):
			if chain_a[index] != chain_b[index]:
				return chain_a[index] > chain_b[index]
		return str(a.get("club_name", left)) < str(b.get("club_name", right))
	)
	for index in range(out.size()):
		out[index]["position"] = index + 1
	return out


static func _chain(row: Dictionary, club_id: String, opponents: Dictionary,
		discipline: Dictionary, values: Dictionary) -> Array:
	var agg: Dictionary = opponents.get(club_id, {"points": 0, "gd": 0, "gf": 0})
	return [
		int(row.get("points", 0)),
		int(row.get("gf", 0)) - int(row.get("ga", 0)),
		int(row.get("gf", 0)),
		int(row.get("away_gf", 0)),
		int(row.get("won", 0)),
		int(row.get("away_won", 0)),
		int(agg["points"]),
		int(agg["gd"]),
		int(agg["gf"]),
		int(discipline.get(club_id, 0)),
		float(values.get(club_id, 0.0)),
	]


static func _opponents(competition_id: String, rows: Array) -> Dictionary:
	var aggs: Dictionary = {}
	for row in rows:
		aggs[str(row.get("club_id", ""))] = {"points": 0, "gd": 0, "gf": 0}
	for fx in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
			+ "WHERE competition_id = ? AND stage = ? AND status = 'played';",
			[competition_id, CompetitionRules.LEAGUE_STAGE]):
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		_tally(aggs, home, int(fx["home_goals"]), int(fx["away_goals"]))
		_tally(aggs, away, int(fx["away_goals"]), int(fx["home_goals"]))
	return aggs


static func _tally(aggs: Dictionary, club_id: String, gf: int, ga: int) -> void:
	if not aggs.has(club_id):
		return
	var row: Dictionary = aggs[club_id]
	row["gf"] = int(row["gf"]) + gf
	row["gd"] = int(row["gd"]) + gf - ga
	if gf > ga:
		row["points"] = int(row["points"]) + 3
	elif gf == ga:
		row["points"] = int(row["points"]) + 1


static func _discipline(competition_id: String, season_index: int) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT club_id, SUM(yellow) AS yellow, SUM(red) AS red FROM league_player_stat "
			+ "WHERE competition_id = ? AND season_index = ? GROUP BY club_id;",
			[competition_id, season_index]):
		out[str(row["club_id"])] = int(row.get("yellow", 0)) + 3 * int(row.get("red", 0))
	return out


static func window_end(season_index: int) -> int:
	if season_index < 0:
		return season_index
	return season_index if season_settled(season_index) else season_index - 1


static func season_settled(season_index: int) -> bool:
	if season_index < 0:
		return true
	if _quiet:
		var key := "settled|%d" % season_index
		var cached: Variant = _quiet_cache.get(key, null)
		if cached != null:
			return bool(cached)
		var settled_quiet := _season_settled_read(season_index)
		_quiet_cache[key] = settled_quiet
		return settled_quiet
	return _season_settled_read(season_index)


static func _season_settled_read(season_index: int) -> bool:
	if _settled_epoch != PLDatabase.db_epoch or _settled_stamp != PLDatabase.write_stamp:
		_settled_cache.clear()
		_settled_epoch = PLDatabase.db_epoch
		_settled_stamp = PLDatabase.write_stamp
	if _settled_cache.has(season_index):
		return bool(_settled_cache[season_index])
	var found := PLDatabase.row(
		"SELECT (EXISTS(SELECT 1 FROM uefa_association_coefficient WHERE season_index = ?) "
		+ "OR EXISTS(SELECT 1 FROM uefa_club_coefficient WHERE season_index = ?)) AS settled;",
		[season_index, season_index])
	var settled := int(found.get("settled", 0)) != 0
	_settled_cache[season_index] = settled
	return settled


static func window_span(season_index: int) -> Array:
	var end := window_end(season_index)
	return [end - WINDOW, end]


static func club_five_year(save: LeagueSave, season_index: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	var span := window_span(season_index)
	var start := int(span[0])
	var end := int(span[1])
	var out: Dictionary = {}
	var by_season := _club_window(start, end)
	for offset in range(WINDOW + 1):
		for row in (by_season.get(end - offset, []) as Array):
			var club_id := str(row["club_id"])
			out[club_id] = snappedf(float(out.get(club_id, 0.0)) + float(row["total"]), 0.001)
	for row in PLDatabase.rows(
			"SELECT club_id, coefficient FROM uefa_club_prior "
			+ "WHERE season_index BETWEEN ? AND ?;",
			[start, mini(end, -1)]):
		var club_id := str(row["club_id"])
		out[club_id] = snappedf(float(out.get(club_id, 0.0)) + float(row["coefficient"]), 0.001)
	return out


static func _club_window(start: int, end: int) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT season_index, club_id, total FROM uefa_club_coefficient "
			+ "WHERE season_index BETWEEN ? AND ?;", [start, end]):
		var at := int(row["season_index"])
		var bucket: Array = out.get(at, [])
		bucket.append(row)
		out[at] = bucket
	return out
