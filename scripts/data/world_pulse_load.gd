class_name WorldPulseLoad
extends RefCounted
static func base(save: LeagueSave) -> Dictionary:
	save.ensure_open()
	var comps := _competitions(save)
	var clubs := _clubs(comps)
	var ids: Array = clubs.keys()
	ids.sort()
	var ctx := {
		"save": save, "date": save.current_date(), "season": save.season_index(),
		"competitions": comps, "clubs": clubs, "club_ids": ids,
		"league": JobPressure.batch(ids), "seats": {},
		"played_by": {}, "pending_by": {}, "next_by": {},
		"played": [], "pending": [],
		"max_played_md": {}, "max_md": {}, "season_first": "",
		"rules_md": _rules_matchdays(comps),
	}
	var seats := _seats()
	for club_id in seats:
		if clubs.has(club_id):
			ctx["seats"][club_id] = seats[club_id]
	_fixture_maps(ctx, _fixtures(clubs))
	ctx["season_month"] = str(ctx["season_first"]).substr(0, 7)
	return ctx
static func extend(save: LeagueSave, ctx: Dictionary) -> void:
	var news := _job_news(ctx)
	ctx["job_news"] = news["all"]
	ctx["job_news_by_club"] = news["by_club"]
	ctx["penalties_by_club"] = _penalties(ctx)
	ctx["interests"] = _interests()
	WorldPulsePlayerLoad.load_ctx(ctx)
static func _competitions(save: LeagueSave) -> Array:
	var out: Array = []
	for raw in save.actives:
		var comp := str(raw)
		if comp != "" and not out.has(comp):
			out.append(comp)
	out.sort()
	if not out.is_empty():
		return out
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM club WHERE stub = 0 ORDER BY competition_id;"):
		out.append(str(row.get("competition_id", "")))
	return out
static func _clubs(comps: Array) -> Dictionary:
	var finance := PLDatabase.table_exists("club_finance")
	var sql := "SELECT c.id, c.name, c.abbr, c.competition_id, c.country, "
	if finance:
		sql += ("COALESCE(f.in_arrears, 0) AS in_arrears, "
			+ "COALESCE(f.ffp_state, '') AS ffp_state, "
			+ "COALESCE(f.updated_on, '') AS finance_updated_on, "
			+ "COALESCE(f.season_index, -1) AS finance_season "
			+ "FROM club c LEFT JOIN club_finance f ON f.club_id = c.id WHERE")
	else:
		sql += ("0 AS in_arrears, '' AS ffp_state, '' AS finance_updated_on, "
			+ "-1 AS finance_season FROM club c WHERE")
	var rows := PLDatabase.select_in(sql, "c.competition_id", comps,
		" AND c.stub = 0 ORDER BY c.id;")
	var names := _competition_names(comps)
	var out := {}
	for row in rows:
		var id := str(row.get("id", ""))
		if id == "":
			continue
		var comp := str(row.get("competition_id", ""))
		row["competition_name"] = str(names.get(comp, comp))
		out[id] = row
	return out
static func _competition_names(comps: Array) -> Dictionary:
	var out := {}
	for comp in comps:
		out[str(comp)] = str(comp)
	if comps.is_empty() or not PLDatabase.table_exists("competition"):
		return out
	for row in PLDatabase.select_in("SELECT id, short_name, name FROM competition WHERE",
			"id", comps):
		var id := str(row.get("id", ""))
		var short := str(row.get("short_name", ""))
		if short == "":
			short = str(row.get("name", id))
		out[id] = short
	return out
static func _seats() -> Dictionary:
	if not PLDatabase.table_exists("club_seat"):
		return {}
	var sql := "SELECT s.*, m.name AS manager_name, m.status AS manager_status, "
	if PLDatabase.table_exists("manager"):
		sql += ("cm.name AS caretaker_name FROM club_seat s "
			+ "LEFT JOIN manager m ON m.manager_id = s.manager_id "
			+ "LEFT JOIN manager cm ON cm.manager_id = s.caretaker_id;")
	else:
		sql += "'' AS manager_name, '' AS manager_status, '' AS caretaker_name FROM club_seat s;"
	var out := {}
	for row in PLDatabase.rows(sql):
		var id := str(row.get("club_id", ""))
		if id != "":
			out[id] = row
	return out
static func _fixtures(clubs: Dictionary) -> Dictionary:
	var played := PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.matchday, f.kickoff, f.kickoff_time, "
		+ "f.home_club_id, f.away_club_id, f.home_goals, f.away_goals, f.stage, "
		+ "f.result_kind FROM league_fixture f WHERE f.status = 'played' "
		+ "AND f.result_kind <> 'void' AND f.stage <> ? "
		+ "ORDER BY f.kickoff, f.kickoff_time, f.id;", [CompetitionRules.TIE_STAGE])
	var pending := PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.matchday, f.kickoff, f.kickoff_time, "
		+ "f.home_club_id, f.away_club_id, f.watched, f.status FROM league_fixture f "
		+ "WHERE f.status <> 'played' AND f.stage <> ? "
		+ "ORDER BY f.kickoff, f.kickoff_time, f.id;", [CompetitionRules.TIE_STAGE])
	return {"played": _filter_fixtures(played, clubs),
		"pending": _filter_fixtures(pending, clubs)}
static func _filter_fixtures(rows: Array, clubs: Dictionary) -> Array:
	var out: Array = []
	for raw in rows:
		if _league_fixture(raw as Dictionary, clubs):
			out.append(raw)
	return out
static func _league_fixture(fx: Dictionary, clubs: Dictionary) -> bool:
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	if not clubs.has(home) or not clubs.has(away):
		return false
	var comp := str(fx.get("competition_id", ""))
	return str((clubs[home] as Dictionary).get("competition_id", "")) == comp \
		and str((clubs[away] as Dictionary).get("competition_id", "")) == comp
static func _fixture_maps(ctx: Dictionary, fixtures: Dictionary) -> void:
	var first := ""
	var max_played := {}
	var max_all := {}
	ctx["played"] = fixtures["played"]
	ctx["pending"] = fixtures["pending"]
	for raw in fixtures["played"]:
		var fx: Dictionary = raw
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		_put(ctx["played_by"], home, fx)
		_put(ctx["played_by"], away, fx)
		var comp := str(fx.get("competition_id", ""))
		var md := int(fx.get("matchday", 0))
		max_played[comp] = maxi(int(max_played.get(comp, 0)), md)
		max_all[comp] = maxi(int(max_all.get(comp, 0)), md)
		var kickoff := str(fx.get("kickoff", ""))
		if kickoff != "" and (first == "" or kickoff < first):
			first = kickoff
	for raw in fixtures["pending"]:
		var fx: Dictionary = raw
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		_put(ctx["pending_by"], home, fx)
		_put(ctx["pending_by"], away, fx)
		if not (ctx["next_by"] as Dictionary).has(home):
			ctx["next_by"][home] = fx
		if not (ctx["next_by"] as Dictionary).has(away):
			ctx["next_by"][away] = fx
		var comp := str(fx.get("competition_id", ""))
		max_all[comp] = maxi(int(max_all.get(comp, 0)), int(fx.get("matchday", 0)))
		var kickoff := str(fx.get("kickoff", ""))
		if kickoff != "" and (first == "" or kickoff < first):
			first = kickoff
	ctx["max_played_md"] = max_played
	ctx["max_md"] = max_all
	ctx["season_first"] = first
static func _put(target: Variant, key: String, row: Dictionary) -> void:
	if key == "" or not (target is Dictionary):
		return
	var map: Dictionary = target
	if not map.has(key):
		map[key] = []
	(map[key] as Array).append(row)
static func _rules_matchdays(comps: Array) -> Dictionary:
	var out := {}
	if comps.is_empty() or not PLDatabase.table_exists("league_rules"):
		return out
	for row in PLDatabase.select_in(
			"SELECT competition_id, matchdays FROM league_rules WHERE",
			"competition_id", comps):
		out[str(row.get("competition_id", ""))] = int(row.get("matchdays", 0))
	return out
static func _job_news(ctx: Dictionary) -> Dictionary:
	var out := {"all": [], "by_club": {}}
	if not PLDatabase.table_exists("job_news"):
		return out
	var clubs: Dictionary = ctx["clubs"]
	var sql := ("SELECT n.id, n.season_index, n.date, n.kind, n.club_id, n.manager_id, "
		+ "n.from_club_id, n.detail, "
		+ "COALESCE(m.name, n.manager_id) AS manager_name FROM job_news n "
		+ "LEFT JOIN manager m ON m.manager_id = n.manager_id "
		+ "WHERE n.season_index = ? ORDER BY n.date, n.id;")
	for row in PLDatabase.rows(sql, [int(ctx["season"])]):
		var club_id := str(row.get("club_id", ""))
		if not clubs.has(club_id):
			continue
		(out["all"] as Array).append(row)
		_put(out["by_club"], club_id, row)
	return out
static func _penalties(ctx: Dictionary) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("season_penalty"):
		return out
	var sql := ("SELECT p.club_id, p.competition_id, p.season_index, p.points, p.reason, "
		+ "p.booked_on, p.applied, p.voided, p.voided_on, p.god FROM season_penalty p "
		+ "WHERE p.season_index = ? AND p.voided = 0 AND p.points > 0 "
		+ "ORDER BY p.booked_on, p.club_id, p.competition_id;")
	var clubs: Dictionary = ctx["clubs"]
	for row in PLDatabase.rows(sql, [int(ctx["season"])]):
		var club_id := str(row.get("club_id", ""))
		if clubs.has(club_id):
			_put(out, club_id, row)
	return out
static func _interests() -> Dictionary:
	var ids: Array = []
	if PLDatabase.table_exists("league_interest"):
		for row in PLDatabase.rows("SELECT club_id FROM league_interest;"):
			ids.append(str(row.get("club_id", "")))
	if PLDatabase.table_exists("player_interest"):
		for row in PLDatabase.rows(
				"SELECT p.club_id FROM player_interest pi JOIN player p "
				+ "ON p.id = pi.player_id;"):
			ids.append(str(row.get("club_id", "")))
	var unique: Array = []
	for raw in ids:
		var id := str(raw)
		if id != "" and not unique.has(id):
			unique.append(id)
	unique.sort()
	return {"set": InterestSet.set_of(unique), "clubs": unique}
