class_name LeagueStandingsLocks
extends RefCounted


static func apply_points(save: LeagueSave, acc: Dictionary) -> void:
	if save == null:
		return
	var parsed: Variant = JSON.parse_string(str(save.meta.get("slg_split_lock", "{}")))
	if not (parsed is Dictionary):
		return
	var deltas: Variant = (parsed as Dictionary).get("pts_delta", {})
	if not (deltas is Dictionary):
		return
	for club_id in (deltas as Dictionary).keys():
		var key := "%s|GSL" % str(club_id)
		if not acc.has(key):
			continue
		var row: Dictionary = acc[key]
		row["points"] = int(row.get("points", 0)) + int((deltas as Dictionary)[club_id])


static func lock_of(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null:
		return {}
	var key := ""
	if competition_id == "SPL":
		key = "spl_split_lock"
	elif competition_id == "GSL":
		key = "slg_split_lock"
	else:
		return {}
	var raw := str(save.meta.get(key, ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func half_locked(competition_id: String, rows: Array, lock: Dictionary) -> Array:
	var band := {}
	var tail := 2
	if lock.has("championship"):
		tail = 3
		for club_id in (lock.get("championship", []) as Array):
			band[str(club_id)] = 0
		for club_id in (lock.get("europe", []) as Array):
			band[str(club_id)] = 1
		for club_id in (lock.get("relegation", []) as Array):
			band[str(club_id)] = 2
	else:
		for club_id in (lock.get("top", []) as Array):
			band[str(club_id)] = 0
		for club_id in (lock.get("bottom", []) as Array):
			band[str(club_id)] = 1
	var cmp := LeagueStandingsRank.rank_order(LeagueStandingsOrder.wins_before_gd(competition_id))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ha := int(band.get(str(a.get("club_id", "")), tail))
		var hb := int(band.get(str(b.get("club_id", "")), tail))
		if ha != hb:
			return ha < hb
		return bool(cmp.call(a, b))
	)
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows
