class_name SeasonMidseasonStats
extends RefCounted


var season_index := 0
var lines := {}


func _init(index: int = 0) -> void:
	season_index = index


func begin(club_id: String, cid: String, ids: PackedStringArray) -> Array:
	var key := "%s|%s" % [club_id, cid]
	if lines.has(key):
		return lines[key]
	var count := ids.size()
	var apps := PackedInt32Array()
	apps.resize(count)
	var goals := PackedInt32Array()
	goals.resize(count)
	var assists := PackedInt32Array()
	assists.resize(count)
	var line: Array = [ids, cid, club_id, apps, goals, assists]
	lines[key] = line
	return line


func flush(limit: int = 0, cid: String = "") -> int:
	var keys: Array = []
	for key in lines.keys():
		var line: Array = lines[key]
		if cid != "" and str(line[1]) != cid:
			continue
		keys.append(key)
		if limit > 0 and keys.size() >= limit:
			break
	if keys.is_empty():
		return 0
	var rows: Array = []
	for key in keys:
		var line: Array = lines[key]
		lines.erase(key)
		var ids: PackedStringArray = line[0]
		var apps: PackedInt32Array = line[3]
		var goals: PackedInt32Array = line[4]
		var assists: PackedInt32Array = line[5]
		for i in range(ids.size()):
			rows.append([ids[i], str(line[1]), str(line[2]), season_index,
				int(apps[i]), int(goals[i]), int(assists[i]), int(goals[i])])
	SeasonMidseasonWrite.stats(rows)
	return rows.size()


func clear() -> void:
	lines.clear()
