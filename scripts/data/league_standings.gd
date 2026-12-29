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
	var out := LeagueStandingsRank.outcome(goals_for, goals_against)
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
		if CompetitionRules.kind(comp) == "friendly" or LeagueFinalsRules.is_fixture(fx):
			continue
		if CompetitionRules.is_continental(comp) \
				and str(fx.get("stage", "")) != CompetitionRules.LEAGUE_STAGE:
			continue
		var cid_key := str(fx["competition_id"])
		var rules: Dictionary = rules_by.get(cid_key, save.rules)
		LeagueStandingsRank.tally(acc, "%s|%s" % [str(fx["home_club_id"]), cid_key],
			int(fx["home_goals"]), int(fx["away_goals"]), rules, "home")
		LeagueStandingsRank.tally(acc, "%s|%s" % [str(fx["away_club_id"]), cid_key],
			int(fx["away_goals"]), int(fx["home_goals"]), rules, "away")
	LeagueStandingsLocks.apply_points(save, acc)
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
	if LeagueGroups.regional(competition_id) and LeagueGroups.installed(competition_id):
		for group_id in LeagueGroups.groups_of(competition_id):
			for club_id in LeagueGroups.members(competition_id, str(group_id)):
				if not out.has(club_id):
					out.append(club_id)
		out.sort()
		return out
	for row in PLDatabase.rows(
			"SELECT DISTINCT id FROM (SELECT id FROM club WHERE competition_id = ? "
			+ "UNION SELECT member_id AS id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = 'member') ORDER BY id;",
			[competition_id, competition_id]):
		out.append(str(row["id"]))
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
			sql + " ORDER BY t.competition_id, " + LeagueStandingsOrder.sql("") + ";")
		var ordered: Array = []
		var start := 0
		while start < rows.size():
			var cid := str(rows[start].get("competition_id", ""))
			var stop := start + 1
			while stop < rows.size() \
					and str(rows[stop].get("competition_id", "")) == cid:
				stop += 1
			ordered.append_array(_order_slice(cid, rows.slice(start, stop)))
			start = stop
		rows = ordered
	else:
		rows = PLDatabase.rows(
			sql + " WHERE t.competition_id = ? ORDER BY " + LeagueStandingsOrder.sql(competition_id) + ";",
			[competition_id])
		rows = _order_slice(competition_id, rows)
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


func _order_slice(competition_id: String, rows: Array) -> Array:
	if competition_id == "" or _grouped(competition_id):
		return rows
	var lock := LeagueStandingsLocks.lock_of(save, competition_id)
	if not lock.is_empty():
		rows = LeagueStandingsLocks.half_locked(competition_id, rows, lock)
	var rules := save.rules_for(competition_id)
	if LadderTiebreak.applies(rules):
		var seed := int(str(save.meta.get("seed", "0")))
		if not lock.is_empty():
			return LeagueStandingsLocks.ladder_locked(competition_id, rows, lock, rules, seed)
		return LadderTiebreak.sort_table(competition_id, rows, rules, seed)
	if not TffHeadToHead.applies(competition_id, rules):
		return rows
	if lock.is_empty():
		return TffHeadToHead.sort_table(competition_id, rows, rules)
	return TffHeadToHead.sort_locked(competition_id, rows, rules, lock)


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
		group_rows.sort_custom(
			LeagueStandingsRank.rank_order(LeagueStandingsOrder.wins_before_gd(competition_id)))
		for i in range(group_rows.size()):
			(group_rows[i] as Dictionary)["position"] = i + 1
			(group_rows[i] as Dictionary)["group"] = str(group_id)
		out.append_array(group_rows)
	return out


static func tally(acc: Dictionary, club_id: String, goals_for: int, goals_against: int,
		rules: Dictionary, side: String = "") -> void:
	LeagueStandingsRank.tally(acc, club_id, goals_for, goals_against, rules, side)


static func table_from_fixtures(club_ids: Array, fixtures: Array, rules: Dictionary,
		wins_first: bool = false, last: Callable = Callable()) -> Array:
	return LeagueStandingsRank.table_from_fixtures(club_ids, fixtures, rules, wins_first, last)


static func rank_order(wins_first: bool = false, last: Callable = Callable()) -> Callable:
	return LeagueStandingsRank.rank_order(wins_first, last)


static func by_club_id(a: Dictionary, b: Dictionary) -> bool:
	return LeagueStandingsRank.by_club_id(a, b)


static func by_name(a: Dictionary, b: Dictionary) -> bool:
	return LeagueStandingsRank.by_name(a, b)


static func order_sql(competition_id: String = "") -> String:
	return LeagueStandingsOrder.sql(competition_id)


static func wins_before_gd(competition_id: String) -> bool:
	return LeagueStandingsOrder.wins_before_gd(competition_id)
