class_name LeagueStandings
extends RefCounted


const TABLE_FIELDS := [
	"played", "won", "drawn", "lost", "gf", "ga", "points",
	"home_played", "home_won", "home_drawn", "home_lost", "home_gf", "home_ga",
	"away_played", "away_won", "away_drawn", "away_lost", "away_gf", "away_ga",
]

var save: LeagueSave = null

func _init(owner: LeagueSave) -> void:
	save = owner


func apply(club_id: String, goals_for: int, goals_against: int, rules: Dictionary,
		side: String, competition_id: String = "") -> void:
	save.ensure_open()
	var comp := competition_id
	if comp == "":
		comp = str(rules.get("competition_id", _default_competition()))
	var won := 0
	var drawn := 0
	var lost := 0
	if goals_for > goals_against:
		won = 1
	elif goals_for == goals_against:
		drawn = 1
	else:
		lost = 1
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


static func blank(club_id: String) -> Dictionary:
	return {"club_id": club_id, "played": 0, "won": 0, "drawn": 0, "lost": 0,
		"gf": 0, "ga": 0, "points": 0}


static func tally(acc: Dictionary, club_id: String, goals_for: int, goals_against: int,
		rules: Dictionary, side: String = "") -> void:
	if not acc.has(club_id):
		return
	var s: Dictionary = acc[club_id]
	var prefix := side + "_" if side != "" else ""
	s["played"] = int(s.get("played", 0)) + 1
	s["gf"] = int(s.get("gf", 0)) + goals_for
	s["ga"] = int(s.get("ga", 0)) + goals_against
	s["points"] = int(s.get("points", 0)) \
		+ LeagueRules.points(goals_for, goals_against, rules)
	if prefix != "":
		s[prefix + "played"] = int(s.get(prefix + "played", 0)) + 1
		s[prefix + "gf"] = int(s.get(prefix + "gf", 0)) + goals_for
		s[prefix + "ga"] = int(s.get(prefix + "ga", 0)) + goals_against
	if goals_for > goals_against:
		s["won"] = int(s.get("won", 0)) + 1
		if prefix != "":
			s[prefix + "won"] = int(s.get(prefix + "won", 0)) + 1
	elif goals_for == goals_against:
		s["drawn"] = int(s.get("drawn", 0)) + 1
		if prefix != "":
			s[prefix + "drawn"] = int(s.get(prefix + "drawn", 0)) + 1
	else:
		s["lost"] = int(s.get("lost", 0)) + 1
		if prefix != "":
			s[prefix + "lost"] = int(s.get(prefix + "lost", 0)) + 1


static func order(a: Dictionary, b: Dictionary, extra: Callable = Callable()) -> bool:
	var points_a := int(a.get("points", 0))
	var points_b := int(b.get("points", 0))
	if points_a != points_b:
		return points_a > points_b
	var gd_a := int(a.get("gf", 0)) - int(a.get("ga", 0))
	var gd_b := int(b.get("gf", 0)) - int(b.get("ga", 0))
	if gd_a != gd_b:
		return gd_a > gd_b
	var gf_a := int(a.get("gf", 0))
	var gf_b := int(b.get("gf", 0))
	if gf_a != gf_b:
		return gf_a > gf_b
	if extra.is_valid():
		var ahead: Variant = extra.call(a, b)
		if ahead is bool:
			if bool(ahead):
				return true
			var behind: Variant = extra.call(b, a)
			if behind is bool and bool(behind):
				return false
	return str(a.get("club_id", "")) < str(b.get("club_id", ""))


static func place(rows: Array, extra: Callable = Callable()) -> Array:
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return order(a, b, extra))
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


func recompute() -> void:
	save.ensure_open()
	var rules_by := save.rules_by
	if rules_by.is_empty():
		rules_by = {str(save.actives[0]) if not save.actives.is_empty() else "PL": save.rules}
	var acc := {}
	var comps: Array = []
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM league_fixture;"):
		comps.append(str(row["competition_id"]))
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
		[TieReports.STAGE],
	):
		var comp := str(fx.get("competition_id", ""))
		if LeagueUefa.is_continental(comp) and str(fx.get("stage", "")) != LeagueUefa.LEAGUE_STAGE:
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
	for cid in comps:
		for club_id in _table_clubs(str(cid)):
			PLDatabase.execute(
				"INSERT INTO league_table (club_id, competition_id, season_index) "
				+ "VALUES (?, ?, ?);",
				[str(club_id), str(cid), season_index])
	var sets: Array = []
	for key in TABLE_FIELDS:
		sets.append(key + " = ?")
	var sql := ("UPDATE league_table SET " + ", ".join(sets)
		+ " WHERE club_id = ? AND competition_id = ?;")
	for key in acc.keys():
		var parts := str(key).split("|", true, 1)
		var s: Dictionary = acc[key]
		var bindings: Array = []
		for field in TABLE_FIELDS:
			bindings.append(int(s[field]))
		bindings.append(str(parts[0]))
		bindings.append(str(parts[1]) if parts.size() > 1 else "")
		PLDatabase.execute(sql, bindings)
	PLDatabase.transaction("COMMIT;")
	_apply_penalties(season_index)


func _apply_penalties(season_index: int) -> void:
	if not PLDatabase.table_exists("season_penalty"):
		return
	for penalty in PLDatabase.rows(
			"SELECT SUM(points) AS points, club_id, competition_id FROM season_penalty "
			+ "WHERE season_index = ? AND applied = 1 GROUP BY club_id, competition_id;",
			[season_index]):
		PLDatabase.execute(
			"UPDATE league_table SET points = points - ? WHERE club_id = ? AND competition_id = ?;",
			[int(penalty.get("points", 0)), str(penalty["club_id"]),
			 str(penalty["competition_id"])])


func _table_clubs(competition_id: String) -> Array:
	var out: Array = []
	if LeagueUefa.is_continental(competition_id):
		for row in PLDatabase.rows(
				"SELECT DISTINCT home_club_id AS id FROM league_fixture "
				+ "WHERE competition_id = ? AND stage = ? "
				+ "UNION SELECT DISTINCT away_club_id AS id FROM league_fixture "
				+ "WHERE competition_id = ? AND stage = ? ORDER BY id;",
				[competition_id, LeagueUefa.LEAGUE_STAGE,
				 competition_id, LeagueUefa.LEAGUE_STAGE]):
			out.append(str(row["id"]))
		return out
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out

func _placeholders(count: int) -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(count):
		out.append("?")
	return out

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
		group_rows.sort_custom(_place_order(competition_id))
		for i in range(group_rows.size()):
			(group_rows[i] as Dictionary)["position"] = i + 1
			(group_rows[i] as Dictionary)["group"] = str(group_id)
		out.append_array(group_rows)
	return out


static func _place_order(competition_id: String) -> Callable:
	var wins := wins_before_gd(competition_id)
	return func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		if wins and int(a["won"]) != int(b["won"]):
			return int(a["won"]) > int(b["won"])
		var gd_a := int(a["gf"]) - int(a["ga"])
		var gd_b := int(b["gf"]) - int(b["ga"])
		if gd_a != gd_b:
			return gd_a > gd_b
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		return str(a.get("club_name", "")) < str(b.get("club_name", ""))


static func _order(competition_id: String) -> String:
	if competition_id != "" and wins_before_gd(competition_id):
		return "t.points DESC, t.won DESC, (t.gf - t.ga) DESC, t.gf DESC, c.name ASC"
	return "t.points DESC, (t.gf - t.ga) DESC, t.gf DESC, c.name ASC"


static func wins_before_gd(competition_id: String) -> bool:
	var save := LeagueSave.current
	if save != null:
		return bool(save.rules_for(competition_id).get("wins_before_gd", false))
	return bool(LeagueRules.template(competition_id).get("wins_before_gd", false))
