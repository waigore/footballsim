class_name LeagueStandings
extends RefCounted


const TABLE_FIELDS := [
	"played", "won", "drawn", "lost", "gf", "ga", "points",
	"home_played", "home_won", "home_drawn", "home_lost", "home_gf", "home_ga",
	"away_played", "away_won", "away_drawn", "away_lost", "away_gf", "away_ga",
]

const RANK_KEYS := ["points", "won", "goal_difference", "goals_for", "club_name"]
const ROW_FIELDS := ["played", "won", "drawn", "lost", "gf", "ga", "points"]

var save: LeagueSave = null

func _init(owner: LeagueSave) -> void:
	save = owner


func apply(club_id: String, goals_for: int, goals_against: int, rules: Dictionary,
		side: String, competition_id: String = "") -> void:
	save.ensure_open()
	var comp := competition_id
	if comp == "":
		comp = str(rules.get("competition_id", _default_competition()))
	var out := outcome(goals_for, goals_against)
	var won := int(out["won"])
	var drawn := int(out["drawn"])
	var lost := int(out["lost"])
	var p := side + "_"
	PLDatabase.execute(
		"UPDATE league_table SET played = played + 1, won = won + ?, drawn = drawn + ?, "
		+ "lost = lost + ?, gf = gf + ?, ga = ga + ?, points = points + ?, "
		+ p + "played = " + p + "played + 1, " + p + "won = " + p + "won + ?, "
		+ p + "drawn = " + p + "drawn + ?, " + p + "lost = " + p + "lost + ?, "
		+ p + "gf = " + p + "gf + ?, " + p + "ga = " + p + "ga + ? "
		+ "WHERE club_id = ? AND competition_id = ?;",
		[
			won, drawn, lost, goals_for, goals_against,
			LeagueRules.points(goals_for, goals_against, rules),
			won, drawn, lost, goals_for, goals_against, club_id, comp,
		],
	)


static func _default_competition() -> String:
	return "PL"


func recompute() -> void:
	save.ensure_open()
	var rules_by := save.rules_by
	if rules_by.is_empty():
		rules_by = {str(save.actives[0]) if not save.actives.is_empty() else "PL": save.rules}
	var acc := {}
	var comps: Array = []
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM league_fixture;"):
		var cid := str(row["competition_id"])
		if PLRepository.shared().competition_kind(cid) == "friendly":
			continue
		comps.append(cid)
	if comps.is_empty():
		return
	for cid in comps:
		for club_id in _table_clubs(str(cid)):
			var key := "%s|%s" % [str(club_id), str(cid)]
			var zero := {}
			for field in TABLE_FIELDS:
				zero[field] = 0
			acc[key] = zero
	for fx in PLDatabase.rows(
		"SELECT home_club_id, away_club_id, home_goals, away_goals, competition_id, stage "
		+ "FROM league_fixture WHERE status = 'played' AND stage <> ?;",
		[CompetitionRules.TIE_STAGE],
	):
		var comp := str(fx.get("competition_id", ""))
		if CompetitionRules.kind(comp) == "friendly":
			continue
		if CompetitionRules.is_continental(comp) and str(fx.get("stage", "")) != CompetitionRules.LEAGUE_STAGE:
			continue
		var cid_key := str(fx["competition_id"])
		var rules: Dictionary = rules_by.get(cid_key, save.rules)
		tally(acc, "%s|%s" % [str(fx["home_club_id"]), cid_key],
			int(fx["home_goals"]), int(fx["away_goals"]), rules, "home")
		tally(acc, "%s|%s" % [str(fx["away_club_id"]), cid_key],
			int(fx["away_goals"]), int(fx["home_goals"]), rules, "away")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("DELETE FROM league_table;")
	var season_index := save.season_index()
	var insert_rows: Array = []
	for cid in comps:
		for club_id in _table_clubs(str(cid)):
			insert_rows.append([str(club_id), str(cid), season_index])
	PLDatabase.insert_many("league_table", ["club_id", "competition_id", "season_index"],
		insert_rows)
	var sets: Array = []
	for key in TABLE_FIELDS:
		sets.append(key + " = ?")
	var sql := ("UPDATE league_table SET " + ", ".join(sets)
		+ " WHERE club_id = ? AND competition_id = ?;")
	var update_binds: Array = []
	for key in acc.keys():
		var parts := str(key).split("|", true, 1)
		var s: Dictionary = acc[key]
		var bindings: Array = []
		for field in TABLE_FIELDS:
			bindings.append(int(s[field]))
		bindings.append(str(parts[0]))
		bindings.append(str(parts[1]) if parts.size() > 1 else "")
		update_binds.append(bindings)
	PLDatabase.update_many(sql, update_binds)
	PLDatabase.transaction("COMMIT;")
	_apply_penalties(season_index)


func _apply_penalties(season_index: int) -> void:
	if not PLDatabase.table_exists("season_penalty"):
		return
	var binds: Array = []
	for penalty in PLDatabase.rows(
			"SELECT SUM(points) AS points, club_id, competition_id FROM season_penalty "
			+ "WHERE season_index = ? AND applied = 1 GROUP BY club_id, competition_id;",
			[season_index]):
		binds.append([
			int(penalty.get("points", 0)), str(penalty["club_id"]),
			str(penalty["competition_id"]),
		])
	PLDatabase.update_many(
		"UPDATE league_table SET points = points - ? WHERE club_id = ? AND competition_id = ?;",
		binds)


func _table_clubs(competition_id: String) -> Array:
	var out: Array = []
	if CompetitionRules.is_continental(competition_id):
		for row in PLDatabase.rows(
				"SELECT DISTINCT home_club_id AS id FROM league_fixture "
				+ "WHERE competition_id = ? AND stage = ? "
				+ "UNION SELECT DISTINCT away_club_id AS id FROM league_fixture "
				+ "WHERE competition_id = ? AND stage = ? ORDER BY id;",
				[competition_id, CompetitionRules.LEAGUE_STAGE,
				 competition_id, CompetitionRules.LEAGUE_STAGE]):
			out.append(str(row["id"]))
		return out
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out

static func outcome(goals_for: int, goals_against: int) -> Dictionary:
	var out := {"won": 0, "drawn": 0, "lost": 0}
	if goals_for > goals_against:
		out["won"] = 1
	elif goals_for == goals_against:
		out["drawn"] = 1
	else:
		out["lost"] = 1
	return out


static func tally(acc: Dictionary, club_id: String, goals_for: int, goals_against: int,
		rules: Dictionary, side: String = "") -> void:
	if not acc.has(club_id):
		return
	var s: Dictionary = acc[club_id]
	var p := side + "_" if side != "" else ""
	s["played"] = int(s.get("played", 0)) + 1
	s["gf"] = int(s.get("gf", 0)) + goals_for
	s["ga"] = int(s.get("ga", 0)) + goals_against
	s["points"] = int(s.get("points", 0)) + LeagueRules.points(goals_for, goals_against, rules)
	if p != "":
		s[p + "played"] = int(s.get(p + "played", 0)) + 1
		s[p + "gf"] = int(s.get(p + "gf", 0)) + goals_for
		s[p + "ga"] = int(s.get(p + "ga", 0)) + goals_against
	var out := outcome(goals_for, goals_against)
	for key in out:
		if int(out[key]) == 0:
			continue
		s[key] = int(s.get(key, 0)) + 1
		if p != "":
			s[p + key] = int(s.get(p + key, 0)) + 1


static func table_from_fixtures(club_ids: Array, fixtures: Array, rules: Dictionary,
		wins_first: bool = false, last: Callable = Callable()) -> Array:
	var acc := {}
	for club_id in club_ids:
		var row := {"club_id": str(club_id)}
		for field in ROW_FIELDS:
			row[field] = 0
		acc[str(club_id)] = row
	for fx in fixtures:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if not acc.has(home) or not acc.has(away):
			continue
		tally(acc, home, int(fx["home_goals"]), int(fx["away_goals"]), rules)
		tally(acc, away, int(fx["away_goals"]), int(fx["home_goals"]), rules)
	var rows: Array = acc.values()
	rows.sort_custom(rank_order(wins_first, last))
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


static func rank_order(wins_first: bool = false, last: Callable = Callable()) -> Callable:
	return func(a: Dictionary, b: Dictionary) -> bool:
		for key in RANK_KEYS:
			if key == "won" and not wins_first:
				continue
			if key == "club_name":
				break
			var diff := _compare_key(key, a, b)
			if diff != 0:
				return diff > 0
		if last.is_valid():
			return bool(last.call(a, b))
		return str(a.get("club_name", "")) < str(b.get("club_name", ""))


static func _compare_key(key: String, a: Dictionary, b: Dictionary) -> int:
	match key:
		"points":
			return int(a.get("points", 0)) - int(b.get("points", 0))
		"won":
			return int(a.get("won", 0)) - int(b.get("won", 0))
		"goal_difference":
			return goal_difference(a) - goal_difference(b)
		"goals_for":
			return int(a.get("gf", 0)) - int(b.get("gf", 0))
	return 0


static func by_club_id(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("club_id", "")) < str(b.get("club_id", ""))


static func by_name(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("name", a.get("club_name", ""))) < str(b.get("name", b.get("club_name", "")))


static func goal_difference(row: Dictionary) -> int:
	if row.has("gd"):
		return int(row["gd"])
	return int(row.get("gf", 0)) - int(row.get("ga", 0))


func table(competition_id: String = "") -> Array:
	save.ensure_open()
	var sql := (
		"SELECT t.*, c.name AS club_name, c.abbr AS club_abbr, c.color AS club_color, "
		+ "c.reserve_of AS club_reserve_of "
		+ "FROM league_table t JOIN club c ON c.id = t.club_id"
	)
	var rows: Array = []
	if competition_id == "":
		rows = PLDatabase.rows(
			sql + " ORDER BY t.competition_id, " + _order("") + ";")
	else:
		rows = PLDatabase.rows(
			sql + " WHERE t.competition_id = ? ORDER BY " + _order(competition_id) + ";",
			[competition_id])
	var grouped := competition_id != "" and _grouped(competition_id)
	var locked := false
	if not grouped and competition_id != "":
		var lock := _split_lock(competition_id)
		if not lock.is_empty():
			rows = _half_locked(competition_id, rows, lock)
			locked = true
	if competition_id == "":
		rows = _tff_all(rows)
	elif not grouped and not locked:
		var rules := save.rules_for(competition_id)
		if TffHeadToHead.applies(competition_id, rules):
			rows = TffHeadToHead.sort_table(competition_id, rows, rules)
	var place := 0
	var last := ""
	for i in range(rows.size()):
		var comp := str(rows[i].get("competition_id", ""))
		place = 1 if comp != last else place + 1
		last = comp
		rows[i]["position"] = place
		rows[i]["filial"] = str(rows[i].get("club_reserve_of", "")) != ""
	if grouped:
		rows = _regroup(competition_id, rows)
	return rows


func _grouped(competition_id: String) -> bool:
	return bool(save.rules_for(competition_id).get("groups", 1) > 1)


func _tff_all(rows: Array) -> Array:
	var out: Array = []
	var start := 0
	while start < rows.size():
		var cid := str((rows[start] as Dictionary).get("competition_id", ""))
		var stop := start + 1
		while stop < rows.size() \
				and str((rows[stop] as Dictionary).get("competition_id", "")) == cid:
			stop += 1
		var slice: Array = rows.slice(start, stop)
		var rules := save.rules_for(cid)
		if not _grouped(cid) and TffHeadToHead.applies(cid, rules):
			slice = TffHeadToHead.sort_table(cid, slice, rules)
		out.append_array(slice)
		start = stop
	return out


func _split_lock(competition_id: String) -> Dictionary:
	if save == null:
		return {}
	var meta_key := ""
	if competition_id == "SPL":
		meta_key = "spl_split_lock"
	elif competition_id == "CZ1":
		meta_key = "cz1_split_lock"
	else:
		return {}
	var parsed: Variant = JSON.parse_string(str(save.meta.get(meta_key, "{}")))
	return parsed if parsed is Dictionary else {}


func _half_locked(competition_id: String, rows: Array, lock: Dictionary) -> Array:
	var half := {}
	if lock.has("championship") or lock.has("locked") or lock.has("relegation"):
		for club_id in (lock.get("championship", []) as Array):
			half[str(club_id)] = 0
		for club_id in (lock.get("locked", []) as Array):
			half[str(club_id)] = 1
		for club_id in (lock.get("relegation", []) as Array):
			half[str(club_id)] = 2
	else:
		for club_id in (lock.get("top", []) as Array):
			half[str(club_id)] = 0
		for club_id in (lock.get("bottom", []) as Array):
			half[str(club_id)] = 1
	var cmp := rank_order(wins_before_gd(competition_id))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ha := int(half.get(str(a.get("club_id", "")), 99))
		var hb := int(half.get(str(b.get("club_id", "")), 99))
		if ha != hb:
			return ha < hb
		return bool(cmp.call(a, b))
	)
	var rules := save.rules_for(competition_id)
	if TffHeadToHead.applies(competition_id, rules):
		rows = _tff_bands(competition_id, rows, half, rules)
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


func _tff_bands(competition_id: String, rows: Array, half: Dictionary,
		rules: Dictionary) -> Array:
	var out: Array = []
	var start := 0
	while start < rows.size():
		var band := int(half.get(str((rows[start] as Dictionary).get("club_id", "")), 99))
		var stop := start + 1
		while stop < rows.size() and int(half.get(
				str((rows[stop] as Dictionary).get("club_id", "")), 99)) == band:
			stop += 1
		var slice: Array = rows.slice(start, stop)
		out.append_array(TffHeadToHead.sort_table(competition_id, slice, rules))
		start = stop
	return out


func _regroup(competition_id: String, rows: Array) -> Array:
	var by_club := {}
	for row in rows:
		by_club[str((row as Dictionary)["club_id"])] = row
	var out: Array = []
	var groups := LeagueGroups.groups_of(competition_id)
	for group_id in groups:
		var group_rows: Array = []
		for club_id in LeagueGroups.members(competition_id, str(group_id)):
			if by_club.has(club_id):
				group_rows.append(by_club[club_id])
		group_rows.sort_custom(rank_order(wins_before_gd(competition_id)))
		for i in range(group_rows.size()):
			(group_rows[i] as Dictionary)["position"] = i + 1
			(group_rows[i] as Dictionary)["group"] = str(group_id)
		out.append_array(group_rows)
	return out


static func order_sql(competition_id: String = "") -> String:
	return _order(competition_id)


static func _order(competition_id: String) -> String:
	var wins_first := competition_id != "" and wins_before_gd(competition_id)
	var parts := PackedStringArray()
	for key in RANK_KEYS:
		if key == "won" and not wins_first:
			continue
		parts.append(_order_clause(key))
	return ", ".join(parts)


static func _order_clause(key: String) -> String:
	match key:
		"points":
			return "t.points DESC"
		"won":
			return "t.won DESC"
		"goal_difference":
			return "(t.gf - t.ga) DESC"
		"goals_for":
			return "t.gf DESC"
	return "c.name ASC"


static func wins_before_gd(competition_id: String) -> bool:
	var save := LeagueSave.current
	if save != null:
		return bool(save.rules_for(competition_id).get("wins_before_gd", false))
	return bool(LeagueRules.template(competition_id).get("wins_before_gd", false))
