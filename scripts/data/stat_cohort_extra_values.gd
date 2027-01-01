class_name StatCohortExtraValues
extends RefCounted


const TRANSFER_METRICS := ["club.transfer_spend", "club.transfer_income", "club.net_spend"]
const FIXTURE_METRICS := ["club.clean_sheets", "club.win_streak", "club.unbeaten_streak"]


static func handles_club(metric_id: String) -> bool:
	return TRANSFER_METRICS.has(metric_id) or metric_id == "club.wage_vs_position" \
		or FIXTURE_METRICS.has(metric_id)


static func handles_player(metric_id: String) -> bool:
	return metric_id == "player.ovr_change"


static func club_values(owner: StatCohortValues, metric_id: String, eff: String,
		scope_id: String, allowed: Dictionary) -> Dictionary:
	if TRANSFER_METRICS.has(metric_id):
		return _transfer_values(owner, metric_id, allowed)
	if metric_id == "club.wage_vs_position":
		return _wage_position_values(owner, allowed)
	return _fixture_values(owner, metric_id, allowed)


static func player_values(owner: StatCohortValues, metric_id: String, eff: String,
		scope_id: String, players: Dictionary) -> Dictionary:
	if metric_id == "player.ovr_change":
		return _ovr_change(owner, eff, scope_id, players)
	return {}


static func fee_flows(season_index: int) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_ledger"):
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, "
			+ "COALESCE(SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END), 0) AS spend, "
			+ "COALESCE(SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END), 0) AS income "
			+ "FROM club_ledger WHERE kind = 'fee' AND season_index = ? GROUP BY club_id;",
			[season_index]):
		out[str(row.get("club_id", ""))] = {"spend": float(row.get("spend", 0)),
			"income": float(row.get("income", 0))}
	return out


static func _transfer_values(owner: StatCohortValues, metric_id: String,
		allowed: Dictionary) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_finance") \
			or not PLDatabase.table_exists("club_ledger"):
		return out
	var finance: Dictionary = owner._base_dict("finance", func() -> Dictionary:
		return StatCohortReads.club_finance())
	var save := LeagueSave.current
	var season := save.season_index() if save != null else 0
	var flows: Dictionary = owner._base_dict("fee_flows", func() -> Dictionary:
		return fee_flows(season))
	for cid in allowed.keys():
		if not finance.has(cid):
			continue
		var row: Dictionary = flows.get(cid, {})
		var spend := float(row.get("spend", 0.0))
		var income := float(row.get("income", 0.0))
		if metric_id == "club.transfer_spend":
			out[cid] = spend
		elif metric_id == "club.transfer_income":
			out[cid] = income
		else:
			out[cid] = spend - income
	return out


static func _wage_position_values(owner: StatCohortValues, allowed: Dictionary) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_contract"):
		return out
	var table := owner._base_dict("season_table", func() -> Dictionary:
		return StatCohortReads.season_table())
	if table.is_empty():
		return out
	var clubs := owner._clubs()
	var bills := owner._base_dict("wage_bill", func() -> Dictionary:
		return StatCohortReads.club_wage_bill())
	var by_comp := {}
	for raw_id in clubs.keys():
		var cid := str(raw_id)
		var comp := str((clubs[raw_id] as Dictionary).get("competition_id", ""))
		if not by_comp.has(comp):
			by_comp[comp] = []
		(by_comp[comp] as Array).append([cid, float(bills.get(cid, 0.0))])
	var ranks := {}
	for comp in by_comp.keys():
		var list: Array = by_comp[comp]
		for entry in list:
			var club_id := str(entry[0])
			var bill := float(entry[1])
			var better := 0
			for other in list:
				if float(other[1]) > bill:
					better += 1
			ranks[club_id] = better + 1
	for cid in allowed.keys():
		if not table.has(cid) or not ranks.has(cid):
			continue
		var row: Dictionary = table[cid]
		if float(row.get("played", 0.0)) <= 0.0:
			continue
		var position := float(row.get("position", 0.0))
		if position <= 0.0:
			continue
		out[cid] = float(ranks[cid]) - position
	return out


static func _fixture_values(owner: StatCohortValues, metric_id: String,
		allowed: Dictionary) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("league_fixture"):
		return out
	var clubs := owner._clubs()
	var comps := StatClubFixtures.league_competitions(clubs)
	var key := "fixtures|%s" % "|".join(PackedStringArray(comps))
	var scan: Dictionary = owner._base_dict(key, func() -> Dictionary:
		return StatClubFixtures.scan(comps))
	for cid in allowed.keys():
		var row: Dictionary = scan.get(cid, {})
		if metric_id == "club.clean_sheets":
			out[cid] = float(row.get("clean_sheets", 0))
		elif metric_id == "club.win_streak":
			out[cid] = float(row.get("win_streak", 0))
		else:
			out[cid] = float(row.get("unbeaten_streak", 0))
	return out


static func _ovr_change(owner: StatCohortValues, eff: String, scope_id: String,
		players: Dictionary) -> Dictionary:
	var out := {}
	if players.is_empty() or not PLDatabase.table_exists("player_development"):
		return out
	var club_ids := owner._cohort_club_ids(eff, scope_id)
	var month := _season_start_month()
	var key := "ovr_baseline|%s|%s|%s" % [eff, scope_id, month]
	var baseline: Dictionary = owner._base_dict(key, func() -> Dictionary:
		return _ovr_baselines(club_ids, eff == StatMetrics.WORLD, month))
	for raw_id in players.keys():
		var pid := str(raw_id)
		if not baseline.has(pid):
			continue
		var current := float((players[raw_id] as Dictionary).get("ovr", 0))
		out[pid] = current - float(baseline[pid])
	return out


static func _season_start_month() -> String:
	var save := LeagueSave.current
	if save != null and PLDatabase.table_exists("league_fixture"):
		var row := PLDatabase.row("SELECT MIN(kickoff) AS first FROM league_fixture;")
		var first: Variant = row.get("first", null)
		if first != null and str(first).length() >= 7:
			return str(first).substr(0, 7)
	if save != null:
		var opened := str(save.meta.get("opening_date", ""))
		if opened.length() >= 7:
			return opened.substr(0, 7)
		var today := save.current_date()
		if today.length() >= 7:
			return today.substr(0, 7)
	return ""


static func _ovr_baselines(club_ids: Array, include_free: bool, month: String) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_development"):
		return out
	var has_history := PLDatabase.table_exists("player_development_history")
	var sql := "SELECT p.id AS player_id, "
	if has_history:
		sql += "COALESCE(h.ovr, d.base_ovr) AS baseline_ovr "
	else:
		sql += "d.base_ovr AS baseline_ovr "
	sql += "FROM player p JOIN player_development d ON d.player_id = p.id "
	if has_history:
		var month_expr := "''"
		if month.length() == 7 and month[4] == "-" \
				and month.substr(0, 4).is_valid_int() and month.substr(5, 2).is_valid_int():
			month_expr = "'%s'" % month
		sql += "LEFT JOIN (SELECT player_id, ovr FROM (SELECT player_id, ovr, "
		sql += "ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY "
		sql += "CASE WHEN month_key <= %s THEN 0 ELSE 1 END, " % month_expr
		sql += "CASE WHEN month_key <= %s THEN month_key END DESC, " % month_expr
		sql += "month_key ASC) AS rn FROM player_development_history) WHERE rn = 1) h "
		sql += "ON h.player_id = p.id "
	sql += "WHERE "
	var rows := PLDatabase.select_in(sql, "p.club_id", club_ids, ";")
	if include_free:
		rows.append_array(PLDatabase.rows(sql + "p.club_id = '';"))
	for raw in rows:
		var row: Dictionary = raw
		out[str(row.get("player_id", ""))] = float(row.get("baseline_ovr", 0))
	return out
