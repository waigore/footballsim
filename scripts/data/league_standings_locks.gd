class_name LeagueStandingsLocks
extends RefCounted

const SPLIT_META := {"SPL": "spl_split_lock", "GSL": "slg_split_lock", "CZ1": "cz1_split_lock",
	"ABL": "abl_split_lock", "KL1": "kl1_split_lock"}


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
	if save == null or not SPLIT_META.has(competition_id):
		return {}
	var raw := str(save.meta.get(SPLIT_META[competition_id], ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func half_locked(competition_id: String, rows: Array, lock: Dictionary) -> Array:
	var band := {}
	var band_rows := TffHeadToHead.bands(lock)
	var tail := band_rows.size()
	for index in range(tail):
		for club_id in (band_rows[index] as Array):
			band[str(club_id)] = index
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


static func ladder_locked(competition_id: String, rows: Array, lock: Dictionary,
		rules: Dictionary, seed: int) -> Array:
	var band := {}
	var band_rows := TffHeadToHead.bands(lock)
	for index in range(band_rows.size()):
		for club_id in (band_rows[index] as Array):
			band[str(club_id)] = index
	var groups: Array = []
	for _i in range(band_rows.size() + 1):
		groups.append([])
	for raw in rows:
		var row: Dictionary = raw
		(groups[int(band.get(str(row.get("club_id", "")), band_rows.size()))] as Array).append(row)
	var out: Array = []
	for group in groups:
		out.append_array(LadderTiebreak.sort_table(competition_id, group, rules, seed))
	for i in range(out.size()):
		(out[i] as Dictionary)["position"] = i + 1
	return out
