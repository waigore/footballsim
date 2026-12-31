class_name SimulationDetailRollover
extends RefCounted


const CONTINENTAL_FLAG := {"europe": "uefa", "south_america": "conmebol",
	"asia_oceania": "afc"}
const FULL := "full"
const FAST := "fast"


static func apply_transitions(season: LeagueSeason, hemisphere: String, competitions: Array,
		next_index: int, start_date: String) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return _error("no_season", "No season is open.")
	var save := season.save
	if not save.ensure_open():
		return _error("no_save", "The save could not be opened.")
	var active: Array = save.actives.duplicate()
	if active.is_empty():
		return _result([], [], [], 0, 0, true, [], {})
	var scope := _scope_ids(active, season, hemisphere, competitions)
	if scope.is_empty():
		return _result([], [], [], 0, _full_count(active, save, {}), _full_first(save), [], {})
	var current := {}
	var pending := {}
	for raw in active:
		var cid := str(raw)
		current[cid] = save.detail_of(cid)
		pending[cid] = save.pending_detail_of(cid)
	var desired: Dictionary = current.duplicate()
	for raw in scope:
		var cid := str(raw)
		var target: String = str(pending.get(cid, ""))
		if target != "" and target != str(current[cid]):
			desired[cid] = target
	var custom_promoted: Array = _promote_custom_hosts(save, active, scope, desired, current)
	var full_count := _full_count(active, save, desired)
	if full_count == 0:
		return {"ok": false, "code": SimulationDetail.CODE_LAST_FULL,
			"reason": SimulationDetail.LAST_FULL_REASON, "upgraded": [], "downgraded": [],
			"changed": 0, "full_count": 0, "full_first": false, "pending_left": 0,
			"missing_bootstrap": [], "custom_promoted": [], "bootstrap": {}}
	var upgraded: Array = []
	var downgraded: Array = []
	var changed_ids: Array = []
	var clear_ids: Array = []
	for raw in active:
		var cid := str(raw)
		var before := str(current[cid])
		var after := str(desired.get(cid, before))
		if after == before:
			if str(pending.get(cid, "")) != "" and scope.has(cid):
				clear_ids.append(cid)
			continue
		changed_ids.append(cid)
		if before == FAST and after == FULL:
			upgraded.append(cid)
		elif before == FULL and after == FAST:
			downgraded.append(cid)
	var wrote := _write(active, desired, current, changed_ids, clear_ids)
	if not bool(wrote.get("ok", false)):
		return wrote
	_sync_meta(save, active, current, desired)
	save.reload()
	season.rules_by = save.rules_by
	season.rules = save.rules
	_invalidate(save)
	var bootstrap: Dictionary = {}
	if not upgraded.is_empty():
		bootstrap = SimulationDetailClubBootstrap.bootstrap_leagues(save, upgraded, start_date,
			next_index)
		save.reload()
		season.rules_by = save.rules_by
		season.rules = save.rules
	var missing: Array = _missing_bootstrap(upgraded)
	return _result(upgraded, downgraded, custom_promoted, int(wrote.get("changed", 0)),
		_full_count(active, save, {}), _full_first(save), missing, bootstrap,
		_pending_left(save, scope))


static func _scope_ids(active: Array, season: LeagueSeason, hemisphere: String,
		competitions: Array) -> Array:
	var source: Array = competitions
	if source.is_empty() and hemisphere != "":
		source = SeasonCycleState.competitions(season, hemisphere)
	elif source.is_empty():
		source = active
	var out: Array = []
	for raw in source:
		var cid := str(raw)
		if active.has(cid) and not out.has(cid):
			out.append(cid)
	return out


static func _placed_customs(save: LeagueSave) -> Array:
	var out: Array = []
	var parsed: Variant = JSON.parse_string(
		str(save.meta.get(CustomClubLoadCheck.META_KEY, "[]")))
	if not parsed is Array:
		return out
	var names := {}
	for raw in (parsed as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var slot := str(entry.get("slot_id", ""))
		if slot != "":
			names[slot] = str(entry.get("club_name", ""))
	if names.is_empty():
		return out
	for raw in PLDatabase.select_in(
			"SELECT id, competition_id, name FROM club WHERE", "id", names.keys()):
		var row: Dictionary = raw
		var club_id := str(row.get("id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if competition_id == "":
			continue
		var label := str(names.get(club_id, ""))
		if label == "":
			label = str(row.get("name", club_id))
		out.append({"club_id": club_id, "name": label,
			"competition_id": competition_id})
	return out


static func _promote_custom_hosts(save: LeagueSave, active: Array, scope: Array,
		desired: Dictionary, current: Dictionary) -> Array:
	var promoted: Array = []
	for raw in _placed_customs(save):
		var item: Dictionary = raw
		var host := str(item.get("competition_id", ""))
		if host == "" or not active.has(host) or not scope.has(host):
			continue
		if str(desired.get(host, current.get(host, FULL))) != FAST:
			continue
		for tier_raw in LeagueTiers.close_up([host]):
			var cid := str(tier_raw)
			if not active.has(cid):
				continue
			if str(desired.get(cid, current.get(cid, FULL))) == FULL:
				if str(current.get(cid, FULL)) == FAST and not promoted.has(cid):
					promoted.append(cid)
				continue
			desired[cid] = FULL
			if str(current.get(cid, FULL)) == FAST and not promoted.has(cid):
				promoted.append(cid)
	return promoted


static func _full_count(active: Array, save: LeagueSave, desired: Dictionary) -> int:
	var count := 0
	for raw in active:
		var cid := str(raw)
		var detail := str(desired.get(cid, save.detail_of(cid)))
		if detail == FULL:
			count += 1
	return count


static func _write(active: Array, desired: Dictionary, current: Dictionary,
		changed_ids: Array, clear_ids: Array) -> Dictionary:
	var changed_binds: Array = []
	for raw in changed_ids:
		var cid := str(raw)
		changed_binds.append([str(desired.get(cid, current.get(cid, FULL))), cid])
	var clear_binds: Array = []
	for raw in clear_ids:
		clear_binds.append([str(raw)])
	var ordered: Array = []
	for raw in active:
		var cid := str(raw)
		if str(desired.get(cid, current.get(cid, FULL))) == FULL:
			ordered.append(cid)
	for raw in active:
		var cid := str(raw)
		if str(desired.get(cid, current.get(cid, FULL))) != FULL:
			ordered.append(cid)
	var pos_binds: Array = []
	if ordered != active:
		for i in range(ordered.size()):
			pos_binds.append([i, str(ordered[i])])
	if changed_binds.is_empty() and clear_binds.is_empty() and pos_binds.is_empty():
		return {"ok": true, "changed": 0}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var ok := true
	if not changed_binds.is_empty():
		ok = PLDatabase.update_many(
			"UPDATE save_competition SET detail = ?, pending_detail = '' "
			+ "WHERE competition_id = ?;", changed_binds)
	if ok and not clear_binds.is_empty():
		ok = PLDatabase.update_many(
			"UPDATE save_competition SET pending_detail = '' WHERE competition_id = ?;",
			clear_binds)
	if ok and not pos_binds.is_empty():
		ok = PLDatabase.update_many(
			"UPDATE save_competition SET position = ? WHERE competition_id = ?;", pos_binds)
	if not ok:
		PLDatabase.transaction("ROLLBACK;")
		return _error("write_failed", "The simulation detail could not be saved.")
	PLDatabase.transaction("COMMIT;")
	return {"ok": true, "changed": changed_binds.size() + clear_binds.size()}


static func _sync_meta(save: LeagueSave, active: Array, current: Dictionary,
		desired: Dictionary) -> void:
	var before := {}
	var after := {}
	for raw in active:
		var cid := str(raw)
		var country := _nation_of(cid)
		if country == "":
			continue
		if str(current.get(cid, save.detail_of(cid))) == FULL:
			before[country] = true
		if str(desired.get(cid, current.get(cid, save.detail_of(cid)))) == FULL:
			after[country] = true
	for region in CONTINENTAL_FLAG.keys():
		var had := _region_full(region, before)
		var has := _region_full(region, after)
		if has and not had:
			save.put_meta(str(CONTINENTAL_FLAG[region]), "on")
	var raw_off := str(save.meta.get("cups_off", ""))
	var parts: Array = []
	for raw in raw_off.split(",", false):
		parts.append(str(raw))
	var dropped := false
	for country in after.keys():
		if before.has(country):
			continue
		if parts.has(str(country)):
			parts.erase(str(country))
			dropped = true
	if dropped:
		save.put_meta("cups_off", ",".join(PackedStringArray(parts)))


static func _region_full(region: String, countries: Dictionary) -> bool:
	for country in countries.keys():
		if LeagueRegions.region_id(str(country)) == region:
			return true
	return false


static func _nation_of(competition_id: String) -> String:
	var country: String = LeagueTiers.country_of(competition_id)
	if country != "":
		return country
	var row := PLRepository.shared().competition(competition_id)
	return str(row.get("country", ""))


static func _full_first(save: LeagueSave) -> bool:
	var seen_fast := false
	for raw in save.actives:
		var cid := str(raw)
		if save.detail_of(cid) == FAST:
			seen_fast = true
		elif seen_fast:
			return false
	return true


static func _pending_left(save: LeagueSave, scope: Array) -> int:
	var count := 0
	for raw in scope:
		if save.pending_detail_of(str(raw)) != "":
			count += 1
	return count


static func _missing_bootstrap(upgraded: Array) -> Array:
	var missing: Array = []
	if upgraded.is_empty():
		return missing
	var marks := ConstraintCommon.marks(upgraded.size())
	var binds: Array = []
	for raw in upgraded:
		binds.append(str(raw))
	for raw in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id IN ("
			+ marks + ") ORDER BY id;", binds):
		var row: Dictionary = raw
		var club_id := str(row.get("id", ""))
		var competition_id := str(row.get("competition_id", ""))
		var finance := not PLDatabase.row(
			"SELECT 1 AS n FROM club_finance WHERE club_id = ?;", [club_id]).is_empty()
		var academy := not PLDatabase.row(
			"SELECT 1 AS n FROM club_academy WHERE club_id = ?;", [club_id]).is_empty()
		var seat := not PLDatabase.row(
			"SELECT 1 AS n FROM club_seat WHERE club_id = ?;", [club_id]).is_empty()
		var unregistered := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration WHERE club_id = ? "
			+ "AND competition_id = ?;", [club_id, competition_id]).get("n", "0")
		var undeveloped := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player p LEFT JOIN player_development d "
			+ "ON d.player_id = p.id "
			+ "WHERE p.club_id = ? AND d.player_id IS NULL"
			+ PlayerRoster.senior() + ";", [club_id]).get("n", "0")
		var formation := str(PLDatabase.row(
			"SELECT formation FROM club WHERE id = ?;", [club_id]).get("formation", ""))
		if not finance or not academy or not seat or int(unregistered) == 0 \
				or int(undeveloped) > 0 or formation == "":
			missing.append(club_id)
	return missing


static func _invalidate(save: LeagueSave) -> void:
	LeagueSeasonSim.fast_cache_invalidate(save.path)
	MarketTick.invalidate()
	MarketShortlist.reset()
	PLRepository.shared().invalidate()


static func _result(upgraded: Array, downgraded: Array, custom_promoted: Array,
		changed: int, full_count: int, full_first: bool, missing_bootstrap: Array,
		bootstrap: Dictionary, pending_left: int = 0) -> Dictionary:
	return {"ok": true, "code": "", "reason": "", "upgraded": upgraded,
		"downgraded": downgraded, "custom_promoted": custom_promoted, "changed": changed,
		"full_count": full_count, "full_first": full_first,
		"pending_left": pending_left, "missing_bootstrap": missing_bootstrap,
		"bootstrap": bootstrap}


static func _error(code: String, reason: String) -> Dictionary:
	return {"ok": false, "code": code, "reason": reason, "upgraded": [], "downgraded": [],
		"custom_promoted": [], "changed": 0, "full_count": 0, "full_first": false,
		"pending_left": 0, "missing_bootstrap": [], "bootstrap": {}}
