class_name SeasonMidseasonStats
extends RefCounted


var season_index := 0
var lines := {}


func _init(index: int = 0) -> void:
	season_index = index


func add_side(club_id: String, cid: String, ids: PackedStringArray,
		goals: PackedInt32Array, goal_touch: Array,
		assists: PackedInt32Array, assist_touch: Array, clean_gk: String = "") -> void:
	var key := club_id + "|" + cid
	var stored: Variant = lines.get(key)
	var line: Array
	if stored is Array:
		line = stored
	else:
		var goal_totals := PackedInt32Array()
		goal_totals.resize(ids.size())
		var assist_totals := PackedInt32Array()
		assist_totals.resize(ids.size())
		line = [ids, cid, club_id, 0, goal_totals, assist_totals, {}]
		lines[key] = line
	line[3] = int(line[3]) + 1
	if clean_gk != "":
		var cleaned: Dictionary = line[6]
		cleaned[clean_gk] = int(cleaned.get(clean_gk, 0)) + 1
	var goals_total: PackedInt32Array = line[4]
	for raw in goal_touch:
		var index := int(raw)
		goals_total[index] = goals_total[index] + int(goals[index])
	var assists_total: PackedInt32Array = line[5]
	for raw in assist_touch:
		var index := int(raw)
		assists_total[index] = assists_total[index] + int(assists[index])


func flush(limit: int = 0, cid: String = "") -> int:
	var keys: Array = []
	var estimate := 0
	for key in lines.keys():
		var line: Array = lines[key]
		if cid != "" and str(line[1]) != cid:
			continue
		keys.append(key)
		estimate += (line[0] as PackedStringArray).size()
		if limit > 0 and estimate >= limit:
			break
	if keys.is_empty():
		return 0
	var rows: Array = []
	for key in keys:
		var line: Array = lines[key]
		lines.erase(key)
		var ids: PackedStringArray = line[0]
		var matches := int(line[3])
		var goals: PackedInt32Array = line[4]
		var assists: PackedInt32Array = line[5]
		var cleaned: Dictionary = line[6]
		for i in range(ids.size()):
			rows.append([ids[i], str(line[1]), str(line[2]), season_index,
				matches, int(goals[i]), int(assists[i]), int(goals[i]),
				int(cleaned.get(ids[i], 0))])
	SeasonMidseasonWrite.stats(rows)
	return rows.size()


func clear() -> void:
	lines.clear()
