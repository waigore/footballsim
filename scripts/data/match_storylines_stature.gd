class_name MatchStorylinesStature
extends RefCounted


const TOP_N := 11


static func load(club_ids: Array, continental: bool, confederations: Array) -> Dictionary:
	var out := {"strength": {}, "uefa": {}, "conmebol": {}, "afc": {}}
	if club_ids.is_empty():
		return out
	out["strength"] = strength_for(club_ids)
	if not continental:
		return out
	if confederations.has("UEFA"):
		out["uefa"] = uefa_for(club_ids)
	if confederations.has("CONMEBOL"):
		out["conmebol"] = conmebol_for(club_ids)
	if confederations.has("AFC"):
		out["afc"] = afc_for(club_ids)
	return out


static func strength_for(club_ids: Array) -> Dictionary:
	var out := {}
	for club in club_ids:
		out[str(club)] = 0.0
	if not PLDatabase.table_exists("player"):
		return out
	var grouped := {}
	for row in PLDatabase.select_in("SELECT club_id, ovr FROM player WHERE", "club_id", club_ids):
		var record: Dictionary = row
		var club := str(record.get("club_id", ""))
		if not grouped.has(club):
			grouped[club] = []
		(grouped[club] as Array).append(float(record.get("ovr", 0)))
	for club in grouped.keys():
		var ratings: Array = grouped[club]
		ratings.sort_custom(func(a: float, b: float) -> bool: return a > b)
		var take := mini(TOP_N, ratings.size())
		var total := 0.0
		for i in range(take):
			total += float(ratings[i])
		out[str(club)] = total / float(take)
	return out


static func uefa_for(club_ids: Array) -> Dictionary:
	var out := {}
	for club in club_ids:
		out[str(club)] = 0.0
	if not PLDatabase.table_exists("uefa_club_coefficient") \
			or not PLDatabase.table_exists("uefa_association_coefficient"):
		return out
	var span := LeagueUefaTable.window_span(_season_index())
	var start := int(span[0])
	var end := int(span[1])
	var sql := "SELECT club_id, total FROM uefa_club_coefficient "
	sql += "WHERE season_index BETWEEN %d AND %d AND" % [start, end]
	for row in PLDatabase.select_in(sql, "club_id", club_ids):
		var record: Dictionary = row
		var club := str(record.get("club_id", ""))
		out[club] = float(out.get(club, 0.0)) + float(record.get("total", 0.0))
	var prior_end := mini(end, -1)
	if PLDatabase.table_exists("uefa_club_prior") and prior_end >= start:
		var prior_sql := "SELECT club_id, coefficient FROM uefa_club_prior "
		prior_sql += "WHERE season_index BETWEEN %d AND %d AND" % [start, prior_end]
		for row in PLDatabase.select_in(prior_sql, "club_id", club_ids):
			var record: Dictionary = row
			var club := str(record.get("club_id", ""))
			out[club] = float(out.get(club, 0.0)) + float(record.get("coefficient", 0.0))
	for club in out.keys():
		out[club] = snappedf(float(out[club]), 0.001)
	return out


static func conmebol_for(club_ids: Array) -> Dictionary:
	var out := {}
	for club in club_ids:
		out[str(club)] = 0.0
	if not PLDatabase.table_exists("conmebol_club_ranking"):
		return out
	var scores := {}
	var low := 0.0
	var high := 0.0
	var first := true
	for row in PLDatabase.rows("SELECT club_id, score FROM conmebol_club_ranking;"):
		var record: Dictionary = row
		var score := float(record.get("score", 0.0))
		scores[str(record.get("club_id", ""))] = score
		if first or score < low:
			low = score
		if first or score > high:
			high = score
		first = false
	for club in club_ids:
		var key := str(club)
		if not scores.has(key):
			continue
		var normalized := 100.0
		if high > low:
			normalized = ((float(scores[key]) - low) / (high - low)) * 100.0
		out[key] = clampf(normalized, 0.0, 100.0)
	return out


static func afc_for(club_ids: Array) -> Dictionary:
	var out := {}
	for club in club_ids:
		out[str(club)] = 0.0
	if not PLDatabase.table_exists("afc_club_order"):
		return out
	var slots := {}
	for row in PLDatabase.rows("SELECT club_id, slot FROM afc_club_order;"):
		var record: Dictionary = row
		slots[str(record.get("club_id", ""))] = int(record.get("slot", 0))
	for club in club_ids:
		var key := str(club)
		if not slots.has(key):
			continue
		var slot := float(slots[key])
		out[key] = clampf((7.0 - slot) / 6.0, 0.0, 1.0) * 100.0
	return out


static func _season_index() -> int:
	if not PLDatabase.table_exists("save_meta"):
		return 0
	var value := str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'season_index';").get("value", "0"))
	return int(value) if value != "" else 0
