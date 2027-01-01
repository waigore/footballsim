class_name StatHubBestXI
extends RefCounted


const SLOTS := [
	{"slot": 1, "family": "GK", "pair": ""},
	{"slot": 2, "family": "FB", "pair": ""},
	{"slot": 3, "family": "CB", "pair": ""},
	{"slot": 4, "family": "CB", "pair": ""},
	{"slot": 5, "family": "FB", "pair": ""},
	{"slot": 6, "family": "PIVOT", "pair": "CAM"},
	{"slot": 7, "family": "PIVOT", "pair": "CAM"},
	{"slot": 8, "family": "CAM", "pair": "PIVOT"},
	{"slot": 9, "family": "WING", "pair": "ST"},
	{"slot": 10, "family": "ST", "pair": "WING"},
	{"slot": 11, "family": "WING", "pair": "ST"},
]


static func best_xi(scope: String, scope_id: String) -> Dictionary:
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice({"mode": "preseason", "min_apps": 0})
	var store := StatHubStore.shared()
	store.sync()
	var played := store._played_matches(eff, sid)
	var key := "best_xi|%s|%s" % [eff, sid]
	var found: Variant = store.cached(key, func() -> Dictionary:
		return _build(store, eff, sid, played))
	return found if found is Dictionary else StatHubReads.empty_slice(
		{"mode": "preseason", "min_apps": 0})


static func _build(store: StatHubStore, eff: String, scope_id: String,
		played: int) -> Dictionary:
	var mode := "season" if played > 0 else "preseason"
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var stats := store._season_stats()
	var forms := store._forms()
	var values := store._market_values(eff, scope_id)
	var contracts := store._contracts()
	var candidates: Array = []
	for raw in players.keys():
		var pid := str(raw)
		var prow: Dictionary = players[raw]
		var line: Dictionary = stats.get(pid, {})
		var apps := int(round(float(line.get("apps", 0))))
		var goals := int(round(float(line.get("goals", 0))))
		var assists := int(round(float(line.get("assists", 0))))
		var clean := int(round(float(line.get("clean_sheets", 0))))
		var row := StatHubReads.player_identity(pid, prow, clubs)
		row["apps"] = apps
		row["goals"] = goals
		row["assists"] = assists
		row["clean_sheets"] = clean
		row["market_value"] = float(values.get(pid, 0.0))
		row["contract_end"] = str((contracts.get(pid, {}) as Dictionary).get("end_date", ""))
		row["rating"] = float(forms.get(pid, -1.0))
		if mode == "season":
			if forms.has(pid):
				row["score"] = float(forms[pid])
			else:
				row["score"] = 6.0 + (float(goals) * 0.4 + float(assists) * 0.25
					+ float(clean) * 0.3) / float(maxi(apps, 1))
		else:
			row["score"] = float(row["ovr"])
		row["value"] = float(row["score"])
		candidates.append(row)
	var min_apps := 0
	if mode == "season":
		var tables := store._table_rows()
		var most := 0
		for raw in store._club_ids(eff, scope_id):
			var row: Dictionary = tables.get(str(raw), {})
			most = maxi(most, int(row.get("played", 0)))
		min_apps = maxi(1, int(floor(0.25 * float(most))))
	var chosen := {}
	var rows: Array = []
	for raw_slot in SLOTS:
		var slot: Dictionary = raw_slot
		var family := str(slot["family"])
		var pair := str(slot["pair"])
		var pick := _pick(candidates, family, chosen, mode, min_apps)
		if pick.is_empty() and pair != "":
			pick = _pick(candidates, pair, chosen, mode, min_apps)
		if pick.is_empty():
			continue
		chosen[str(pick["id"])] = true
		var row: Dictionary = pick.duplicate()
		row["slot"] = int(slot["slot"])
		row["slot_family"] = family
		rows.append(row)
	return StatHubReads.slice(rows, 1, played, {"mode": mode, "min_apps": min_apps})


static func _pick(candidates: Array, family: String, chosen: Dictionary,
		mode: String, min_apps: int) -> Dictionary:
	var pool: Array = []
	for raw in candidates:
		var c: Dictionary = raw
		if chosen.has(str(c["id"])) or str(c["position_group"]) != family:
			continue
		if mode == "season" and int(c["apps"]) < min_apps:
			continue
		pool.append(c)
	if mode == "season" and pool.is_empty():
		for raw in candidates:
			var c: Dictionary = raw
			if chosen.has(str(c["id"])) or str(c["position_group"]) != family:
				continue
			if int(c["apps"]) < 1:
				continue
			pool.append(c)
	if pool.is_empty():
		return {}
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if mode == "preseason":
			if int(a["ovr"]) != int(b["ovr"]):
				return int(a["ovr"]) > int(b["ovr"])
			if float(a["market_value"]) != float(b["market_value"]):
				return float(a["market_value"]) > float(b["market_value"])
			if int(a["age"]) != int(b["age"]):
				return int(a["age"]) < int(b["age"])
			return StatHubReads.compare_name(a, b) < 0
		return _season_better(a, b)
	)
	return pool[0]


static func _season_better(a: Dictionary, b: Dictionary) -> bool:
	var diff := float(a["score"]) - float(b["score"])
	if absf(diff) > 1e-6:
		return diff > 0.0
	var family := str(a["position_group"])
	if family == "GK":
		if int(a["clean_sheets"]) != int(b["clean_sheets"]):
			return int(a["clean_sheets"]) > int(b["clean_sheets"])
		if int(a["apps"]) != int(b["apps"]):
			return int(a["apps"]) > int(b["apps"])
	elif family == "CB" or family == "FB":
		if int(a["apps"]) != int(b["apps"]):
			return int(a["apps"]) > int(b["apps"])
	else:
		var ag := int(a["goals"]) + int(a["assists"])
		var bg := int(b["goals"]) + int(b["assists"])
		if ag != bg:
			return ag > bg
		if int(a["goals"]) != int(b["goals"]):
			return int(a["goals"]) > int(b["goals"])
	if int(a["apps"]) != int(b["apps"]):
		return int(a["apps"]) > int(b["apps"])
	if int(a["ovr"]) != int(b["ovr"]):
		return int(a["ovr"]) > int(b["ovr"])
	return StatHubReads.compare_name(a, b) < 0
