class_name StatHubClubs
extends RefCounted


const ATTACK_KINDS := {
	"goals_for": {"field": "gf", "asc": false, "exclude_zero": false},
	"goals_against": {"field": "ga", "asc": true, "exclude_zero": true},
	"goal_difference": {"field": "gd", "asc": false, "exclude_zero": false},
	"goals_for_per_match": {"field": "gf_per_match", "asc": false, "exclude_zero": true},
	"goals_against_per_match": {"field": "ga_per_match", "asc": true, "exclude_zero": true},
	"clean_sheets": {"field": "clean_sheets", "asc": false, "exclude_zero": true},
}
const STREAK_FIELDS := {
	"current_win": "win_streak", "current_unbeaten": "unbeaten_streak",
	"current_clean_sheet": "clean_sheet_streak",
	"longest_win": "longest_win", "longest_unbeaten": "longest_unbeaten",
	"longest_clean_sheet": "longest_clean_sheet",
}
const FINANCE_SORTS := ["cash", "wage_bill", "wage_budget", "ffp_headroom",
	"transfer_spend", "transfer_income", "net_spend", "reputation"]
const RANKING_METRICS := {
	"uefa_five_year": "club.uefa_five_year", "uefa_seeding": "club.uefa_seeding",
	"uefa_association": "club.uefa_association", "conmebol_rank": "club.conmebol_rank",
	"afc_rank": "club.afc_rank",
}


static func table(scope: String, scope_id: String, page: int = 1,
		mode: String = "table") -> Dictionary:
	var mode_eff := "form" if mode == "form" else "table"
	return StatHubReads.cached_slice("clubs_table", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return _table_rows(store, eff, sid, mode_eff),
		mode_eff, {"mode": mode_eff})


static func attack_defense(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not ATTACK_KINDS.has(kind):
		return StatHubReads.empty_slice()
	return StatHubReads.cached_slice("clubs_attack", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return _attack_rows(store, eff, sid, kind),
		kind, {"kind": kind})


static func splits(scope: String, scope_id: String, side: String = "home",
		page: int = 1) -> Dictionary:
	var chosen := "away" if side == "away" else "home"
	return StatHubReads.cached_slice("clubs_splits", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return _split_rows(store, eff, sid, chosen),
		chosen, {"side": chosen})


static func streaks(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not STREAK_FIELDS.has(kind) \
			or not PLDatabase.table_exists("league_fixture"):
		return StatHubReads.empty_slice()
	return StatHubReads.cached_slice("clubs_streaks", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return _streak_rows(store, eff, sid, kind),
		kind, {"kind": kind})


static func finances(scope: String, scope_id: String, sort_key: String = "cash",
		page: int = 1) -> Dictionary:
	var chosen := sort_key if FINANCE_SORTS.has(sort_key) else "cash"
	if not PLDatabase.table_exists("club_finance"):
		return StatHubReads.empty_slice()
	return StatHubReads.cached_slice("clubs_finances", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return _finance_rows(store, eff, sid, chosen),
		chosen, {"sort": chosen})


static func wage_vs_position(scope: String, scope_id: String,
		page: int = 1) -> Dictionary:
	if not PLDatabase.table_exists("player_contract"):
		return StatHubReads.empty_slice()
	return StatHubReads.cached_slice("clubs_wage_position", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return _wage_position_rows(store, eff, sid))


static func rankings(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not RANKING_METRICS.has(kind):
		return StatHubReads.empty_slice()
	return StatHubReads.cached_slice("clubs_rankings", scope, scope_id, page,
		func(store: StatHubStore, eff: String, sid: String) -> Array:
			return StatCohortIndex.shared().leaderboard(RANKING_METRICS[kind], eff,
				sid, "", "", true),
		kind, {"kind": kind})


static func _table_rows(store: StatHubStore, eff: String, scope_id: String,
		mode: String) -> Array:
	var clubs := store._clubs()
	var tables := store._table_rows()
	var scans := store._streaks(eff, scope_id)
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		var club: Dictionary = clubs.get(cid, {})
		var row: Dictionary = StatHubReads.table_row(club, tables.get(cid, {}))
		var entry: Dictionary = scans.get(cid, {})
		var played := int(row["played"])
		row["gd"] = int(row["gf"]) - int(row["ga"])
		row["ppg"] = float(row["points"]) / float(played) if played > 0 else 0.0
		row["clean_sheets"] = int(entry.get("clean_sheets", 0))
		row["form"] = StatClubFixtures.form_letters(entry)
		row["form_points"] = int(entry.get("form_points", 0))
		if mode == "form":
			row["value"] = float(row["form_points"])
		elif eff == StatMetrics.LEAGUE:
			row["value"] = float(row["position"])
		else:
			row["value"] = float(row["ppg"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if mode == "form":
			if int(a["form_points"]) != int(b["form_points"]):
				return int(a["form_points"]) > int(b["form_points"])
			return _wider_tie(a, b)
		if eff == StatMetrics.LEAGUE:
			var ap := int(a["position"])
			var bp := int(b["position"])
			if ap <= 0 and bp > 0:
				return false
			if bp <= 0 and ap > 0:
				return true
			if ap != bp:
				return ap < bp
			return StatHubReads.compare_name(a, b) < 0
		return _wider_tie(a, b)
	)
	return StatHubReads.assign_ranks(rows)


static func _wider_tie(a: Dictionary, b: Dictionary) -> bool:
	if float(a["ppg"]) != float(b["ppg"]):
		return float(a["ppg"]) > float(b["ppg"])
	if int(a["points"]) != int(b["points"]):
		return int(a["points"]) > int(b["points"])
	if int(a["gd"]) != int(b["gd"]):
		return int(a["gd"]) > int(b["gd"])
	return StatHubReads.compare_name(a, b) < 0


static func _attack_rows(store: StatHubStore, eff: String, scope_id: String,
		kind: String) -> Array:
	var plan: Dictionary = ATTACK_KINDS[kind]
	var clubs := store._clubs()
	var tables := store._table_rows()
	var scans := store._streaks(eff, scope_id)
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		var club: Dictionary = clubs.get(cid, {})
		var source: Dictionary = tables.get(cid, {})
		var entry: Dictionary = scans.get(cid, {})
		var row := StatHubReads.table_row(club, source)
		var played := int(row["played"])
		if bool(plan["exclude_zero"]) and played <= 0:
			continue
		row["gd"] = int(row["gf"]) - int(row["ga"])
		var per := float(played) if played > 0 else 1.0
		row["gf_per_match"] = float(row["gf"]) / per if played > 0 else 0.0
		row["ga_per_match"] = float(row["ga"]) / per if played > 0 else 0.0
		row["clean_sheets"] = int(entry.get("clean_sheets", 0))
		row["value"] = float(row[str(plan["field"])])
		rows.append(row)
	var ascending := bool(plan["asc"])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := float(a["value"])
		var bv := float(b["value"])
		if av != bv:
			return av < bv if ascending else av > bv
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _split_rows(store: StatHubStore, eff: String, scope_id: String,
		side: String) -> Array:
	var clubs := store._clubs()
	var tables := store._table_rows()
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		var club: Dictionary = clubs.get(cid, {})
		var row := StatHubReads.table_row(club, tables.get(cid, {}))
		var home := StatHubReads.side_block(row, "home")
		var away := StatHubReads.side_block(row, "away")
		row["home"] = home
		row["away"] = away
		var block: Dictionary = home if side == "home" else away
		row["value"] = float(block["points"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["value"]) != float(b["value"]):
			return float(a["value"]) > float(b["value"])
		var agd := int((a[side] as Dictionary)["gd"])
		var bgd := int((b[side] as Dictionary)["gd"])
		if agd != bgd:
			return agd > bgd
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _streak_rows(store: StatHubStore, eff: String, scope_id: String,
		kind: String) -> Array:
	var field := str(STREAK_FIELDS[kind])
	var clubs := store._clubs()
	var scans := store._streaks(eff, scope_id)
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		var row := StatHubReads.club_identity(cid, clubs)
		var entry: Dictionary = scans.get(cid, {})
		row["value"] = float(entry.get(field, 0))
		row["win_streak"] = int(entry.get("win_streak", 0))
		row["unbeaten_streak"] = int(entry.get("unbeaten_streak", 0))
		row["clean_sheet_streak"] = int(entry.get("clean_sheet_streak", 0))
		row["longest_win"] = int(entry.get("longest_win", 0))
		row["longest_unbeaten"] = int(entry.get("longest_unbeaten", 0))
		row["longest_clean_sheet"] = int(entry.get("longest_clean_sheet", 0))
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["value"]) != float(b["value"]):
			return float(a["value"]) > float(b["value"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _finance_rows(store: StatHubStore, eff: String, scope_id: String,
		sort_key: String) -> Array:
	var clubs := store._clubs()
	var finance := store._finance()
	var bills := store._wage_bill()
	var ffp := store._ffp_headroom()
	var flows := store._flows()
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		if not finance.has(cid):
			continue
		var fin: Dictionary = finance[cid]
		var flow: Dictionary = flows.get(cid, {})
		var spend := float(flow.get("spend", 0.0))
		var income := float(flow.get("income", 0.0))
		var row := StatHubReads.club_identity(cid, clubs)
		row["cash"] = float(fin.get("cash", 0.0))
		row["reputation"] = float(fin.get("reputation", 0.0))
		row["wage_budget"] = float(fin.get("wage_budget", 0.0))
		row["wage_bill"] = float(bills.get(cid, 0.0))
		row["ffp_headroom"] = float(ffp.get(cid, 0.0))
		row["transfer_spend"] = spend
		row["transfer_income"] = income
		row["net_spend"] = spend - income
		row["value"] = float(row[sort_key])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["value"]) != float(b["value"]):
			return float(a["value"]) > float(b["value"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _wage_position_rows(store: StatHubStore, eff: String, scope_id: String) -> Array:
	var clubs := store._clubs()
	var tables := store._table_rows()
	var bills := store._wage_bill()
	var ranks := _wage_ranks(clubs, bills)
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		var source: Dictionary = tables.get(cid, {})
		var played := int(source.get("played", 0))
		if played <= 0:
			continue
		var position := int(source.get("position", 0))
		if position <= 0 or not ranks.has(cid):
			continue
		var rank := int(ranks[cid])
		var row := StatHubReads.club_identity(cid, clubs)
		row["played"] = played
		row["position"] = position
		row["table_position"] = position
		row["wage_rank"] = rank
		row["wage_bill"] = float(bills.get(cid, 0.0))
		row["delta"] = float(rank - position)
		row["value"] = float(rank - position)
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["delta"]) != float(b["delta"]):
			return float(a["delta"]) > float(b["delta"])
		if float(a["wage_bill"]) != float(b["wage_bill"]):
			return float(a["wage_bill"]) > float(b["wage_bill"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _wage_ranks(clubs: Dictionary, bills: Dictionary) -> Dictionary:
	var by_comp := {}
	for raw in clubs.keys():
		var cid := str(raw)
		var comp := str((clubs[raw] as Dictionary).get("competition_id", ""))
		if not by_comp.has(comp):
			by_comp[comp] = []
		(by_comp[comp] as Array).append([cid, float(bills.get(cid, 0.0))])
	var out := {}
	for comp in by_comp.keys():
		var list: Array = by_comp[comp]
		for entry in list:
			var club_id := str(entry[0])
			var bill := float(entry[1])
			var better := 0
			for other in list:
				if float(other[1]) > bill:
					better += 1
			out[club_id] = better + 1
	return out
