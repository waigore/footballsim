class_name FastMarketTransfers
extends RefCounted


const META_KEY := FastMarketWrite.META_KEY
const LIVE_DEAL := "('proposed', 'negotiating', 'agreed', 'clearance_pending')"


static func run_day(save: LeagueSave, day: String) -> Dictionary:
	var out := {"ok": true, "moved": 0, "checkpoints": []}
	if save == null or day == "" or not save.ensure_open():
		out["ok"] = false
		return out
	var fast_comps := _fast_leagues(save)
	if fast_comps.is_empty():
		return out
	var label := MarketWindows.season_label(day)
	var assoc_keys := {}
	for raw_comps in fast_comps:
		var country := FastMarketWindows.shipped_country(str(raw_comps))
		if country == "":
			continue
		var assoc_code := FastMarketWindows.assoc_code(country)
		if assoc_code == "":
			assoc_code = country.to_upper()
		assoc_keys[assoc_code] = true
	var closes_today := false
	for raw_assoc in assoc_keys.keys():
		var assoc := str(raw_assoc)
		for raw_window in FastMarketWindows.windows(label, assoc):
			if str((raw_window as Dictionary).get("close", "")) == day:
				closes_today = true
				break
		if closes_today:
			break
	if not closes_today:
		return out
	var clubs := _clubs_of(fast_comps)
	if clubs.is_empty():
		return out
	var assocs := FastMarketWindows.associations(fast_comps, clubs)
	var markers := _markers(save)
	var seed := int(str(save.meta.get("seed", "0")))
	for raw_assoc in assocs.keys():
		var assoc := str(raw_assoc)
		var group: Dictionary = assocs[assoc]
		for raw_window in FastMarketWindows.windows(label, assoc):
			var window: Dictionary = raw_window
			if str(window.get("close", "")) != day:
				continue
			var window_id := str(window.get("window_id", ""))
			var mark_key := "%s|%s" % [assoc, window_id]
			if markers.has(mark_key):
				continue
			var count := _checkpoint(save, assoc, window, group, clubs, seed, day, markers)
			if count < 0:
				out["ok"] = false
				continue
			markers[mark_key] = count
			out["moved"] = int(out["moved"]) + count
			if count > 0:
				out["checkpoints"].append({"assoc": assoc, "window_id": window_id,
					"moved": count})
	return out


static func _fast_leagues(save: LeagueSave) -> Array:
	var out: Array = []
	for raw in save.fast_competition_ids():
		var cid := str(raw)
		if FastMarketWindows.shipped_country(cid) == "":
			continue
		out.append(cid)
	out.sort()
	return out


static func _clubs_of(fast_comps: Array) -> Dictionary:
	var marks := ConstraintCommon.marks(fast_comps.size())
	var binds: Array = []
	for raw in fast_comps:
		binds.append(str(raw))
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, competition_id, country, capacity FROM club WHERE stub = 0 "
			+ "AND competition_id IN (" + marks + ") ORDER BY id;", binds):
		var club_id := str(row.get("id", ""))
		if club_id != "":
			out[club_id] = row
	return out


static func _markers(save: LeagueSave) -> Dictionary:
	var raw := str(save.meta.get(META_KEY, ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func _checkpoint(save: LeagueSave, assoc: String, window: Dictionary,
		group: Dictionary, clubs: Dictionary, seed: int, day: String,
		markers: Dictionary) -> int:
	var players := _load_players(group["clubs"] as Array)
	var state := FastMarketPlan.state(group, clubs, players)
	state["player_facts"] = _facts(players)
	var moves := FastMarketPlan.plan(state, clubs, group, assoc, window, seed)
	var ok := FastMarketWrite.commit(save, state, moves, clubs, assoc, window, seed, day,
		markers)
	if not ok:
		return -1
	return moves.size()


static func _load_players(club_ids: Array) -> Array:
	var marks := ConstraintCommon.marks(club_ids.size())
	var binds: Array = club_ids.duplicate()
	var sql := ("SELECT p.id, p.club_id, p.role, p.ovr, p.number, p.ord, "
		+ "p.roster AS roster, p.pos, p.age, p.extras, "
		+ "COALESCE(d.potential, 0) AS dev_potential, "
		+ "COALESCE((SELECT pc.start_date FROM player_contract pc "
		+ "WHERE pc.player_id = p.id AND pc.status = 'active' ORDER BY pc.start_date DESC "
		+ "LIMIT 1), '') AS start_date, EXISTS(SELECT 1 FROM league_absence la "
		+ "WHERE la.player_id = p.id) AS has_abs, EXISTS(SELECT 1 FROM league_discipline ld "
		+ "WHERE ld.player_id = p.id) AS has_disc "
		+ "FROM player p LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE (p.club_id IN (" + marks + ") "
		+ "OR (p.club_id = '' AND p.roster = 'senior' AND NOT EXISTS (SELECT 1 "
		+ "FROM player_contract pc3 WHERE pc3.player_id = p.id AND pc3.status = 'active'))) "
		+ "AND NOT EXISTS (SELECT 1 FROM deal d WHERE d.player_id = p.id AND d.state IN "
		+ LIVE_DEAL + ") AND NOT EXISTS (SELECT 1 FROM market_war w WHERE w.player_id = p.id "
		+ "AND w.state = 'open') AND NOT EXISTS (SELECT 1 FROM player_loan l "
		+ "WHERE l.player_id = p.id AND l.status = 'active') "
		+ "ORDER BY p.club_id, p.id;")
	return PLDatabase.rows(sql, binds)


static func _facts(players: Array) -> Dictionary:
	var out := {}
	for raw in players:
		var row: Dictionary = raw
		out[str(row.get("id", ""))] = row
	return out
