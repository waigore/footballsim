class_name StatHubTalent
extends RefCounted


const MARKET_KINDS := ["value", "wage"]
const FAMILIES := ["GK", "CB", "FB", "PIVOT", "WING", "CAM", "ST"]


static func market(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not MARKET_KINDS.has(kind):
		return StatHubReads.empty_slice()
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "talent_market|%s|%s|%s" % [eff, sid, kind]
	var found: Variant = store.cached(key, func() -> Array:
		return _market_rows(store, eff, sid, kind))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func rated(scope: String, scope_id: String, family: String = "",
		page: int = 1) -> Dictionary:
	if family != "" and not FAMILIES.has(family):
		return StatHubReads.empty_slice()
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "talent_rated|%s|%s|%s" % [eff, sid, family]
	var found: Variant = store.cached(key, func() -> Array:
		return _rated_rows(store, eff, sid, family))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func youngsters(scope: String, scope_id: String, page: int = 1) -> Dictionary:
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "talent_young|%s|%s" % [eff, sid]
	var found: Variant = store.cached(key, func() -> Array:
		return _young_rows(store, eff, sid))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func risers(scope: String, scope_id: String, page: int = 1) -> Dictionary:
	return _change(scope, scope_id, true, page)


static func fallers(scope: String, scope_id: String, page: int = 1) -> Dictionary:
	return _change(scope, scope_id, false, page)


static func _change(scope: String, scope_id: String, positive: bool,
		page: int) -> Dictionary:
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	if not PLDatabase.table_exists("player_development"):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "talent_change|%s|%s|%s" % [eff, sid, str(positive)]
	var found: Variant = store.cached(key, func() -> Array:
		return _change_rows(store, eff, sid, positive))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func _market_rows(store: StatHubStore, eff: String, scope_id: String,
		kind: String) -> Array:
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var values := store._market_values(eff, scope_id)
	var contracts := store._contracts()
	var rows: Array = []
	for raw in players.keys():
		var pid := str(raw)
		var contract: Dictionary = contracts.get(pid, {})
		if kind == "wage" and contract.is_empty():
			continue
		var row := StatHubReads.player_identity(pid, players[raw], clubs)
		var market_value := float(values.get(pid, 0.0))
		var wage := float(contract.get("wage", 0.0))
		row["market_value"] = market_value
		row["wage"] = wage
		row["contract_end"] = str(contract.get("end_date", ""))
		row["value"] = market_value if kind == "value" else wage
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["value"]) != float(b["value"]):
			return float(a["value"]) > float(b["value"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _rated_rows(store: StatHubStore, eff: String, scope_id: String,
		family: String) -> Array:
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var forms := store._forms()
	var rows: Array = []
	for raw in players.keys():
		var pid := str(raw)
		var prow: Dictionary = players[raw]
		if family != "" and StatHubReads.position_group(prow) != family:
			continue
		var row := StatHubReads.player_identity(pid, prow, clubs)
		row["form"] = float(forms.get(pid, -1.0))
		row["value"] = float(row["ovr"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ovr"]) != int(b["ovr"]):
			return int(a["ovr"]) > int(b["ovr"])
		if float(a["form"]) != float(b["form"]):
			return float(a["form"]) > float(b["form"])
		if int(a["age"]) != int(b["age"]):
			return int(a["age"]) < int(b["age"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _young_rows(store: StatHubStore, eff: String, scope_id: String) -> Array:
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var values := store._market_values(eff, scope_id)
	var rows: Array = []
	for raw in players.keys():
		var pid := str(raw)
		var prow: Dictionary = players[raw]
		var age: Variant = prow.get("age", null)
		var years := int(age) if age != null else 0
		if years < 1 or years > 21:
			continue
		var row := StatHubReads.player_identity(pid, prow, clubs)
		row["market_value"] = float(values.get(pid, 0.0))
		row["value"] = float(row["ovr"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ovr"]) != int(b["ovr"]):
			return int(a["ovr"]) > int(b["ovr"])
		if int(a["age"]) != int(b["age"]):
			return int(a["age"]) < int(b["age"])
		if float(a["market_value"]) != float(b["market_value"]):
			return float(a["market_value"]) > float(b["market_value"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)


static func _change_rows(store: StatHubStore, eff: String, scope_id: String,
		positive: bool) -> Array:
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var baseline := store._dev_baselines(eff, scope_id)
	var rows: Array = []
	for raw in players.keys():
		var pid := str(raw)
		if not baseline.has(pid):
			continue
		var prow: Dictionary = players[raw]
		var current := float(prow.get("ovr", 0))
		var change := current - float(baseline[pid])
		if positive and change <= 0.0:
			continue
		if not positive and change >= 0.0:
			continue
		var row := StatHubReads.player_identity(pid, prow, clubs)
		row["ovr_change"] = change
		row["value"] = change
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := float(a["ovr_change"])
		var bv := float(b["ovr_change"])
		if av != bv:
			return av > bv if positive else av < bv
		if int(a["ovr"]) != int(b["ovr"]):
			return int(a["ovr"]) > int(b["ovr"]) if positive else int(a["ovr"]) < int(b["ovr"])
		if int(a["age"]) != int(b["age"]):
			return int(a["age"]) < int(b["age"]) if positive else int(a["age"]) > int(b["age"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)
