class_name FastMarketTransfers
extends RefCounted


const META_KEY := "fast_market_done"
const MIN_SENIOR := 18
const MIN_GK := 2
const SUMMER_MAX := 3
const WINTER_MAX := 1
const POOL_SHARE := 0.2
const WINTER_RATE := 0.45
const LIVE_DEAL := "('proposed', 'negotiating', 'agreed', 'clearance_pending')"
const TARGETS := {"GK": 2, "DEF": 8, "MID": 8, "FWD": 5}
const BUCKETS := ["GK", "DEF", "MID", "FWD"]
const DEF_ROLES := ["RB", "RCB", "LCB", "LB", "CB"]
const MID_ROLES := ["RDM", "LDM", "CAM", "CM", "CDM"]
const FWD_ROLES := ["RW", "LW", "ST"]


static func run_day(save: LeagueSave, day: String) -> Dictionary:
	var out := {"ok": true, "moved": 0, "checkpoints": []}
	if save == null or day == "" or not save.ensure_open():
		out["ok"] = false
		return out
	var fast_comps := _fast_leagues(save)
	if fast_comps.is_empty():
		return out
	var clubs := _clubs_of(fast_comps)
	if clubs.is_empty():
		return out
	var assocs := FastMarketWindows.associations(fast_comps, clubs)
	var label := MarketWindows.season_label(day)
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
		if _shipped_country(cid) == "":
			continue
		out.append(cid)
	out.sort()
	return out


static func _shipped_country(competition_id: String) -> String:
	for country in LeaguePyramidLinks.BUILT_IN.keys():
		if (LeaguePyramidLinks.BUILT_IN[country] as Array).has(competition_id):
			return str(country)
	return ""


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
	var state := _state(group, clubs, players)
	var moves := _plan(state, clubs, group, assoc, window, seed)
	var ok := FastMarketWrite.commit(save, state, moves, clubs, assoc, window, seed, day,
		markers)
	if not ok:
		return -1
	return moves.size()


static func _load_players(club_ids: Array) -> Array:
	var marks := ConstraintCommon.marks(club_ids.size())
	var binds: Array = club_ids.duplicate()
	var sql := ("SELECT p.id, p.club_id, p.role, p.ovr, p.number, p.ord, "
		+ "p.roster AS roster, COALESCE((SELECT pc.start_date FROM player_contract pc "
		+ "WHERE pc.player_id = p.id AND pc.status = 'active' ORDER BY pc.start_date DESC "
		+ "LIMIT 1), '') AS start_date, EXISTS(SELECT 1 FROM league_absence la "
		+ "WHERE la.player_id = p.id) AS has_abs, EXISTS(SELECT 1 FROM league_discipline ld "
		+ "WHERE ld.player_id = p.id) AS has_disc "
		+ "FROM player p WHERE (p.club_id IN (" + marks + ") "
		+ "OR (p.club_id = '' AND p.roster = 'senior' AND NOT EXISTS (SELECT 1 "
		+ "FROM player_contract pc3 WHERE pc3.player_id = p.id AND pc3.status = 'active'))) "
		+ "AND NOT EXISTS (SELECT 1 FROM deal d WHERE d.player_id = p.id AND d.state IN "
		+ LIVE_DEAL + ") AND NOT EXISTS (SELECT 1 FROM market_war w WHERE w.player_id = p.id "
		+ "AND w.state = 'open') AND NOT EXISTS (SELECT 1 FROM player_loan l "
		+ "WHERE l.player_id = p.id AND l.status = 'active') "
		+ "ORDER BY p.club_id, p.id;")
	return PLDatabase.rows(sql, binds)


static func _state(group: Dictionary, clubs: Dictionary, players: Array) -> Dictionary:
	var comps: Array = group["competitions"]
	var club_ids: Array = group["clubs"]
	var state := {
		"senior": {}, "gk": {}, "buckets": {}, "numbers": {}, "max_ord": {}, "ovr_sum": {},
		"club_squad": {}, "pool": {}, "taken": {}, "cand_ids": [], "comp_ovrs": {},
		"comp_senior": {}, "comp_medians": {}, "moved_by_comp": {},
	}
	var senior: Dictionary = state["senior"]
	var gk: Dictionary = state["gk"]
	var buckets: Dictionary = state["buckets"]
	var numbers: Dictionary = state["numbers"]
	var max_ord: Dictionary = state["max_ord"]
	var ovr_sum: Dictionary = state["ovr_sum"]
	var club_squad: Dictionary = state["club_squad"]
	var pool: Dictionary = state["pool"]
	var cand_ids: Array = state["cand_ids"]
	var comp_ovrs: Dictionary = state["comp_ovrs"]
	var comp_senior: Dictionary = state["comp_senior"]
	var moved_by_comp: Dictionary = state["moved_by_comp"]
	for raw in club_ids:
		var club_id := str(raw)
		senior[club_id] = 0
		gk[club_id] = 0
		buckets[club_id] = {"GK": 0, "DEF": 0, "MID": 0, "FWD": 0}
		numbers[club_id] = {}
		max_ord[club_id] = -1
		ovr_sum[club_id] = 0
		club_squad[club_id] = {}
		moved_by_comp[str((clubs[club_id] as Dictionary).get("competition_id", ""))] = 0
	for raw in comps:
		comp_ovrs[str(raw)] = []
		comp_senior[str(raw)] = 0
	for raw in players:
		var row: Dictionary = raw
		var pid := str(row.get("id", ""))
		var club_id := str(row.get("club_id", ""))
		var role := str(row.get("role", ""))
		var bucket := _bucket(role)
		var ovr := int(row.get("ovr", 0))
		var number := int(row.get("number", 0))
		if club_id == "":
			pool[pid] = {"id": pid, "club_id": "", "role": role, "bucket": bucket,
				"ovr": ovr, "number": 0, "ord": 0, "start": "",
				"abs": int(row.get("has_abs", 0)) == 1,
				"disc": int(row.get("has_disc", 0)) == 1}
			cand_ids.append(pid)
			continue
		if not numbers.has(club_id):
			continue
		if number > 0:
			(numbers[club_id] as Dictionary)[number] = true
		max_ord[club_id] = maxi(int(max_ord[club_id]), int(row.get("ord", -1)))
		if str(row.get("roster", "senior")) != "senior":
			continue
		senior[club_id] = int(senior[club_id]) + 1
		if bucket == "GK":
			gk[club_id] = int(gk[club_id]) + 1
		var counts: Dictionary = buckets[club_id]
		counts[bucket] = int(counts.get(bucket, 0)) + 1
		ovr_sum[club_id] = int(ovr_sum[club_id]) + ovr
		(club_squad[club_id] as Dictionary)[pid] = ovr
		pool[pid] = {"id": pid, "club_id": club_id, "role": role, "bucket": bucket,
			"ovr": ovr, "number": number, "ord": int(row.get("ord", 0)),
			"start": str(row.get("start_date", "")),
			"abs": int(row.get("has_abs", 0)) == 1, "disc": int(row.get("has_disc", 0)) == 1}
		cand_ids.append(pid)
		var cid := str((clubs[club_id] as Dictionary).get("competition_id", ""))
		if comp_ovrs.has(cid):
			(comp_ovrs[cid] as Array).append(ovr)
			comp_senior[cid] = int(comp_senior[cid]) + 1
	cand_ids.sort()
	for cid in comp_ovrs.keys():
		(state["comp_medians"] as Dictionary)[str(cid)] = _median(comp_ovrs[cid] as Array)
	_index_buckets(state, pool, cand_ids)
	return state


static func _index_buckets(state: Dictionary, pool: Dictionary, cand_ids: Array) -> void:
	var bucket_ids := {"GK": {}, "DEF": {}, "MID": {}, "FWD": {}}
	for raw_id in cand_ids:
		var cand: Dictionary = pool[raw_id]
		var by_ovr: Dictionary = bucket_ids[str(cand.get("bucket", "MID"))]
		var ovr := int(cand.get("ovr", 0))
		if not by_ovr.has(ovr):
			by_ovr[ovr] = []
		(by_ovr[ovr] as Array).append(cand)
	state["bucket_ids"] = bucket_ids


static func _plan(state: Dictionary, clubs: Dictionary, group: Dictionary, assoc: String,
		window: Dictionary, seed: int) -> Array:
	var moves: Array = []
	var winter := str(window.get("id", "")) == "winter"
	var window_id := str(window.get("window_id", ""))
	for raw in group["clubs"]:
		var buyer := str(raw)
		var comp := str((clubs[buyer] as Dictionary).get("competition_id", ""))
		var senior := int((state["senior"] as Dictionary).get(buyer, 0))
		var mean := float((state["ovr_sum"] as Dictionary).get(buyer, 0)) / maxf(1.0, float(senior))
		var median := int((state["comp_medians"] as Dictionary).get(comp, 60))
		var lo := clampf(mean - 4.0, float(median - 8), float(median + 10))
		var hi := clampf(mean + 5.0, float(median - 8), float(median + 10))
		var key := "%s|%s|%s" % [assoc, window_id, buyer]
		var desired := 0
		if winter:
			desired = 1 if MarketSeed.unit(seed, key, 3) < WINTER_RATE else 0
		else:
			desired = 1 + int(floorf(MarketSeed.unit(seed, key, 3) * 3.0))
		desired = mini(desired, WINTER_MAX if winter else SUMMER_MAX)
		var cap := int(floorf(float((state["comp_senior"] as Dictionary).get(comp, 0))
			* POOL_SHARE))
		var room := cap - int((state["moved_by_comp"] as Dictionary).get(comp, 0))
		desired = mini(desired, room)
		for _i in range(maxi(desired, 0)):
			var pick := _pick(state, buyer, lo, hi, mean)
			if pick.is_empty():
				break
			moves.append(_apply(state, pick, buyer, comp, clubs))
			(state["moved_by_comp"] as Dictionary)[comp] = int(
				(state["moved_by_comp"] as Dictionary).get(comp, 0)) + 1
	return moves


static func _pick(state: Dictionary, buyer: String, lo: float, hi: float,
		mean: float) -> Dictionary:
	var counts: Dictionary = (state["buckets"] as Dictionary)[buyer]
	var gk_short := int((state["gk"] as Dictionary).get(buyer, 0)) < MIN_GK
	var best := {}
	var best_score := -1.0e18
	for bucket in BUCKETS:
		var cand := _bucket_pick(state, buyer, str(bucket), lo, hi, mean)
		if cand.is_empty():
			continue
		var deficit := int(TARGETS.get(bucket, 0)) - int(counts.get(bucket, 0))
		if deficit < 0:
			deficit = 0
		if gk_short and bucket == "GK":
			deficit += 10
		var score := float(deficit) * 1000.0 - absf(float(cand.get("ovr", 0)) - mean)
		if best.is_empty() or score > best_score:
			best = cand
			best_score = score
	return best


static func _bucket_pick(state: Dictionary, buyer: String, bucket: String, lo: float,
		hi: float, mean: float) -> Dictionary:
	var by_ovr: Dictionary = (state["bucket_ids"] as Dictionary).get(bucket, {})
	if by_ovr.is_empty():
		return {}
	var low := int(ceilf(lo))
	var high := int(floorf(hi))
	if low > high:
		return {}
	var start := clampi(int(roundf(mean)), low, high)
	for offset in range(0, 110):
		var left := start - offset
		var right := start + offset
		if left < low and right > high:
			break
		if left >= low:
			var cand := _first_eligible(state, buyer, by_ovr.get(left, []), lo, hi)
			if not cand.is_empty():
				return cand
		if offset > 0 and right <= high:
			var cand := _first_eligible(state, buyer, by_ovr.get(right, []), lo, hi)
			if not cand.is_empty():
				return cand
	return {}


static func _first_eligible(state: Dictionary, buyer: String, rows: Array, lo: float,
		hi: float) -> Dictionary:
	for raw in rows:
		var cand: Dictionary = raw
		if _eligible(state, buyer, cand, lo, hi):
			return cand
	return {}


static func _eligible(state: Dictionary, buyer: String, cand: Dictionary, lo: float,
		hi: float) -> bool:
	var pid := str(cand.get("id", ""))
	if (state["taken"] as Dictionary).has(pid):
		return false
	var ovr := float(cand.get("ovr", 0))
	if ovr < lo or ovr > hi:
		return false
	var seller := str(cand.get("club_id", ""))
	if seller == buyer:
		return false
	if seller == "":
		return true
	if int((state["senior"] as Dictionary).get(seller, 0)) - 1 < MIN_SENIOR:
		return false
	if str(cand.get("bucket", "")) == "GK" \
			and int((state["gk"] as Dictionary).get(seller, 0)) - 1 < MIN_GK:
		return false
	return true


static func _apply(state: Dictionary, cand: Dictionary, buyer: String, comp: String,
		clubs: Dictionary) -> Dictionary:
	var pid := str(cand.get("id", ""))
	var seller := str(cand.get("club_id", ""))
	var bucket := str(cand.get("bucket", ""))
	var ovr := int(cand.get("ovr", 0))
	var number := int(cand.get("number", 0))
	(state["taken"] as Dictionary)[pid] = true
	if seller != "":
		(state["senior"] as Dictionary)[seller] = int(
			(state["senior"] as Dictionary)[seller]) - 1
		if bucket == "GK":
			(state["gk"] as Dictionary)[seller] = int((state["gk"] as Dictionary)[seller]) - 1
		var sold: Dictionary = (state["buckets"] as Dictionary)[seller]
		sold[bucket] = int(sold.get(bucket, 0)) - 1
		(state["ovr_sum"] as Dictionary)[seller] = int(
			(state["ovr_sum"] as Dictionary)[seller]) - ovr
		if number > 0:
			((state["numbers"] as Dictionary)[seller] as Dictionary).erase(number)
		((state["club_squad"] as Dictionary)[seller] as Dictionary).erase(pid)
	(state["senior"] as Dictionary)[buyer] = int((state["senior"] as Dictionary)[buyer]) + 1
	if bucket == "GK":
		(state["gk"] as Dictionary)[buyer] = int((state["gk"] as Dictionary)[buyer]) + 1
	var counts: Dictionary = (state["buckets"] as Dictionary)[buyer]
	counts[bucket] = int(counts.get(bucket, 0)) + 1
	(state["ovr_sum"] as Dictionary)[buyer] = int((state["ovr_sum"] as Dictionary)[buyer]) + ovr
	((state["club_squad"] as Dictionary)[buyer] as Dictionary)[pid] = ovr
	var new_number := _next_number((state["numbers"] as Dictionary)[buyer] as Dictionary)
	var ord := int((state["max_ord"] as Dictionary)[buyer]) + 1
	(state["max_ord"] as Dictionary)[buyer] = ord
	var from_comp := ""
	if seller != "":
		from_comp = str((clubs.get(seller, {}) as Dictionary).get("competition_id", ""))
	return {"player_id": pid, "from_club": seller, "to_club": buyer, "competition_id": comp,
		"role": str(cand.get("role", "")), "ovr": ovr, "number": new_number, "ord": ord,
		"from_competition": from_comp, "start_date": str(cand.get("start", "")) if seller != ""
		else "", "abs": bool(cand.get("abs", false)), "disc": bool(cand.get("disc", false))}


static func _next_number(used: Dictionary) -> int:
	for number in range(1, 100):
		if not used.has(number):
			used[number] = true
			return number
	return 99


static func _median(values: Array) -> int:
	if values.is_empty():
		return 60
	var sorted: Array = values.duplicate()
	sorted.sort()
	return int(sorted[int(sorted.size() / 2)])


static func _bucket(role: String) -> String:
	if role == "GK":
		return "GK"
	if DEF_ROLES.has(role):
		return "DEF"
	if MID_ROLES.has(role):
		return "MID"
	if FWD_ROLES.has(role):
		return "FWD"
	return "MID"
