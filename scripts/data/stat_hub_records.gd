class_name StatHubRecords
extends RefCounted


const STREAK_KINDS := {"win": "longest_win", "unbeaten": "longest_unbeaten"}


static func biggest_wins(scope: String, scope_id: String, page: int = 1) -> Dictionary:
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "records_wins|%s|%s" % [eff, sid]
	var found: Variant = store.cached(key, func() -> Array:
		return _win_rows(store, eff, sid))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func highest_scoring(scope: String, scope_id: String,
		page: int = 1) -> Dictionary:
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "records_scoring|%s|%s" % [eff, sid]
	var found: Variant = store.cached(key, func() -> Array:
		return _scoring_rows(store, eff, sid))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid))


static func longest_streaks(scope: String, scope_id: String, kind: String,
		page: int = 1) -> Dictionary:
	if not STREAK_KINDS.has(kind):
		return StatHubReads.empty_slice()
	var bounds := StatHubReads.resolve(scope, scope_id)
	var eff: String = bounds[0]
	var sid: String = bounds[1]
	if not StatHubReads.valid_scope(eff, sid) \
			or not PLDatabase.table_exists("league_fixture"):
		return StatHubReads.empty_slice()
	var store := StatHubStore.shared()
	store.sync()
	var key := "records_streaks|%s|%s|%s" % [eff, sid, kind]
	var found: Variant = store.cached(key, func() -> Array:
		return _streak_rows(store, eff, sid, kind))
	var full: Array = found if found is Array else []
	return store.slice(full, page, store._played_matches(eff, sid), {"kind": kind})


static func _qualifying(store: StatHubStore, eff: String, scope_id: String) -> Array:
	var out: Array = []
	var clubs := store._clubs()
	for raw in store._fixtures(eff, scope_id):
		var row: Dictionary = raw
		if str(row.get("result_kind", "")) == "void":
			continue
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		if not clubs.has(home) or not clubs.has(away):
			continue
		var home_goals := int(row.get("home_goals", 0))
		var away_goals := int(row.get("away_goals", 0))
		out.append({
			"fixture_id": str(row.get("id", "")),
			"competition_id": str(row.get("competition_id", "")),
			"matchday": int(row.get("matchday", 0)),
			"kickoff": str(row.get("kickoff", "")),
			"kickoff_time": str(row.get("kickoff_time", "")),
			"home_club_id": home,
			"home_name": str((clubs[home] as Dictionary).get("name", "")),
			"home_abbr": str((clubs[home] as Dictionary).get("abbr", "")),
			"away_club_id": away,
			"away_name": str((clubs[away] as Dictionary).get("name", "")),
			"away_abbr": str((clubs[away] as Dictionary).get("abbr", "")),
			"home_goals": home_goals, "away_goals": away_goals,
			"margin": absi(home_goals - away_goals),
			"winner_goals": maxi(home_goals, away_goals),
			"total_goals": home_goals + away_goals,
		})
	return out


static func _win_rows(store: StatHubStore, eff: String, scope_id: String) -> Array:
	var rows: Array = []
	for raw in _qualifying(store, eff, scope_id):
		var row: Dictionary = raw
		if int(row["margin"]) <= 0:
			continue
		row["value"] = float(row["margin"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["margin"]) != int(b["margin"]):
			return int(a["margin"]) > int(b["margin"])
		if int(a["winner_goals"]) != int(b["winner_goals"]):
			return int(a["winner_goals"]) > int(b["winner_goals"])
		if int(a["total_goals"]) != int(b["total_goals"]):
			return int(a["total_goals"]) > int(b["total_goals"])
		var at := StatHubReads.fixture_time(a)
		var bt := StatHubReads.fixture_time(b)
		if at != bt:
			return at > bt
		return str(a["fixture_id"]) < str(b["fixture_id"])
	)
	return StatHubReads.assign_ranks(rows)


static func _scoring_rows(store: StatHubStore, eff: String, scope_id: String) -> Array:
	var rows: Array = []
	for raw in _qualifying(store, eff, scope_id):
		var row: Dictionary = raw
		if int(row["total_goals"]) <= 0:
			continue
		row["value"] = float(row["total_goals"])
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["total_goals"]) != int(b["total_goals"]):
			return int(a["total_goals"]) > int(b["total_goals"])
		if int(a["margin"]) != int(b["margin"]):
			return int(a["margin"]) < int(b["margin"])
		var at := StatHubReads.fixture_time(a)
		var bt := StatHubReads.fixture_time(b)
		if at != bt:
			return at > bt
		return str(a["fixture_id"]) < str(b["fixture_id"])
	)
	return StatHubReads.assign_ranks(rows)


static func _streak_rows(store: StatHubStore, eff: String, scope_id: String,
		kind: String) -> Array:
	var field := str(STREAK_KINDS[kind])
	var clubs := store._clubs()
	var scans := store._streaks(eff, scope_id)
	var rows: Array = []
	for raw in store._club_ids(eff, scope_id):
		var cid := str(raw)
		var entry: Dictionary = scans.get(cid, {})
		var value := int(entry.get(field, 0))
		if value < 2:
			continue
		var row := StatHubReads.club_identity(cid, clubs)
		row["streak"] = value
		row["value"] = float(value)
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["streak"]) != int(b["streak"]):
			return int(a["streak"]) > int(b["streak"])
		return StatHubReads.compare_name(a, b) < 0
	)
	return StatHubReads.assign_ranks(rows)
