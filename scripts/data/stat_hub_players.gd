class_name StatHubPlayers
extends RefCounted


const SEASON_KINDS := ["goals", "assists", "contributions", "clean_sheets", "cards", "rating"]
const CAREER_KINDS := ["goals", "assists", "contributions", "apps", "clean_sheets"]


static func season_leaders(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not SEASON_KINDS.has(kind):
		return StatHubReads.empty_slice()
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	if kind == "clean_sheets" \
			and not StatCohortPlayerReads.clean_sheets_available("season"):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "players_season|%s|%s|%s" % [eff, sid, kind]
	var found: Variant = store.cached(key, func() -> Array:
		return _season_rows(store, eff, sid, kind))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func career_leaders(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not CAREER_KINDS.has(kind):
		return StatHubReads.empty_slice()
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	if kind == "clean_sheets" \
			and not StatCohortPlayerReads.clean_sheets_available("career"):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "players_career|%s|%s|%s" % [eff, sid, kind]
	var found: Variant = store.cached(key, func() -> Array:
		return _career_rows(store, eff, sid, kind))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func _season_rows(store: StatHubStore, eff: String, scope_id: String,
		kind: String) -> Array:
	var stats := store._season_stats()
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var forms := store._forms()
	var rows: Array = []
	for raw in players.keys():
		var pid := str(raw)
		if not stats.has(pid):
			continue
		var line: Dictionary = stats[pid]
		var apps := int(round(float(line.get("apps", 0))))
		if apps <= 0:
			continue
		var prow: Dictionary = players[raw]
		if kind == "clean_sheets" and not StatHubReads.is_keeper(prow):
			continue
		if kind == "rating" and not forms.has(pid):
			continue
		var goals := int(round(float(line.get("goals", 0))))
		var assists := int(round(float(line.get("assists", 0))))
		var clean := int(round(float(line.get("clean_sheets", 0))))
		var yellow := int(round(float(line.get("yellow", 0))))
		var red := int(round(float(line.get("red", 0))))
		var value := 0.0
		if kind == "goals":
			value = float(goals)
		elif kind == "assists":
			value = float(assists)
		elif kind == "contributions":
			value = float(goals + assists)
		elif kind == "clean_sheets":
			value = float(clean)
		elif kind == "cards":
			value = float(yellow + red)
		else:
			value = float(forms[pid])
		var row := StatHubReads.player_identity(pid, prow, clubs)
		row["apps"] = apps
		row["goals"] = goals
		row["assists"] = assists
		row["clean_sheets"] = clean
		row["yellow"] = yellow
		row["red"] = red
		row["cards"] = yellow + red
		row["form"] = float(forms.get(pid, -1.0))
		row["value"] = value
		rows.append(row)
	_sort_leaders(rows, kind)
	return StatHubReads.assign_ranks(rows)


static func _career_rows(store: StatHubStore, eff: String, scope_id: String,
		kind: String) -> Array:
	var stats := store._career_stats()
	var players := store._players(eff, scope_id)
	var clubs := store._clubs()
	var rows: Array = []
	for raw in players.keys():
		var pid := str(raw)
		if not stats.has(pid):
			continue
		var line: Dictionary = stats[pid]
		var apps := int(round(float(line.get("apps", 0))))
		if apps <= 0:
			continue
		var prow: Dictionary = players[raw]
		if kind == "clean_sheets" and not StatHubReads.is_keeper(prow):
			continue
		var goals := int(round(float(line.get("goals", 0))))
		var assists := int(round(float(line.get("assists", 0))))
		var clean := int(round(float(line.get("clean_sheets", 0))))
		var value := 0.0
		if kind == "goals":
			value = float(goals)
		elif kind == "assists":
			value = float(assists)
		elif kind == "contributions":
			value = float(goals + assists)
		elif kind == "apps":
			value = float(apps)
		else:
			value = float(clean)
		var row := StatHubReads.player_identity(pid, prow, clubs)
		row["apps"] = apps
		row["goals"] = goals
		row["assists"] = assists
		row["clean_sheets"] = clean
		row["value"] = value
		rows.append(row)
	_sort_leaders(rows, kind)
	return StatHubReads.assign_ranks(rows)


static func _sort_leaders(rows: Array, kind: String) -> void:
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := float(a["value"])
		var bv := float(b["value"])
		if av != bv:
			return av > bv
		if kind == "cards":
			if int(a["red"]) != int(b["red"]):
				return int(a["red"]) > int(b["red"])
			if int(a["yellow"]) != int(b["yellow"]):
				return int(a["yellow"]) > int(b["yellow"])
			if int(a["apps"]) != int(b["apps"]):
				return int(a["apps"]) < int(b["apps"])
		return StatHubReads.compare_name(a, b) < 0
	)
