class_name LeagueSplitTable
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
