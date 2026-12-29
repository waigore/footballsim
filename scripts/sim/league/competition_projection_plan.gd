class_name CompetitionProjectionPlan
extends RefCounted


static func build(rules: Dictionary, rows: Array, competition_id: String = "",
		parent_tiers: Dictionary = {}) -> Dictionary:
	var up := int(rules.get("promotion_places", 0))
	var up_playoff := int(rules.get("promotion_playoff_places", 0))
	var grouped := LeagueGroups.grouped(rules)
	var italy := grouped and LeagueTiers.country_of(competition_id) == "Italy"
	var target := LeagueTiers.above(competition_id)
	var groups: Array = _groups(rows) if grouped else [""]
	var open := _playoff_open(rules, rows)
	var automatic: Array = []
	var playoff: Array = []
	var last_by_group := {}
	for raw_group in groups:
		var eligible := _eligible_indexes(rows, str(raw_group), grouped, italy, target,
			parent_tiers)
		var auto_indexes: Array = eligible.slice(0, up)
		var playoff_indexes: Array = eligible.slice(up, up + up_playoff) if open else []
		automatic.append_array(_club_ids(rows, auto_indexes))
		playoff.append_array(_club_ids(rows, playoff_indexes))
		_note_last(rows, auto_indexes, last_by_group)
		_note_last(rows, playoff_indexes, last_by_group)
	return {"automatic": automatic, "playoff": playoff,
		"last_by_group": last_by_group, "window": up + up_playoff}


static func is_filial(row: Dictionary) -> bool:
	if bool(row.get("filial", false)):
		return true
	return str(row.get("club_reserve_of", "")) != ""


static func _groups(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		var group := str((raw as Dictionary).get("group", ""))
		if not out.has(group):
			out.append(group)
	return out


static func _eligible_indexes(rows: Array, group: String, grouped: bool, italy: bool,
		target: String, parent_tiers: Dictionary) -> Array:
	var out: Array = []
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		if grouped and str(row.get("group", "")) != group:
			continue
		var club := str(row.get("club_id", ""))
		if italy:
			var senior := str(row.get("club_reserve_of", ""))
			var parent_tier: String = str(parent_tiers.get(senior, "")) \
				if senior != "" else ""
			if not LeagueItalyPyramid.eligible(club, target, parent_tier):
				continue
		elif is_filial(row):
			continue
		out.append(index)
	return out


static func _note_last(rows: Array, indexes: Array, out: Dictionary) -> void:
	for raw in indexes:
		var index := int(raw)
		var row: Dictionary = rows[index]
		var group := str(row.get("group", ""))
		var position := int(row.get("position", index + 1))
		out[group] = maxi(int(out.get(group, 0)), position)


static func _club_ids(rows: Array, indexes: Array) -> Array:
	var out: Array = []
	for index in indexes:
		out.append(str((rows[int(index)] as Dictionary).get("club_id", "")))
	return out


static func _playoff_open(rules: Dictionary, rows: Array) -> bool:
	var gap := int(rules.get("promotion_skip_gap", 0))
	var at := int(rules.get("promotion_places", 0))
	if gap <= 0 or rows.size() <= at + 1:
		return true
	return int((rows[at] as Dictionary).get("points", 0)) \
		- int((rows[at + 1] as Dictionary).get("points", 0)) < gap
