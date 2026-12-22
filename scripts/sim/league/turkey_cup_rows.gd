class_name TurkeyCupRows
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var out: Array = []
	for club_id in _stubs("TK"):
		out.append(_row("TK", club_id, "R1", "STUB SLOT"))
	for club_id in _tier("TL1", played_index):
		out.append(_row("TK", club_id, "R2", "1. LIG"))
	for club_id in _tier("TSL", played_index):
		out.append(_row("TK", club_id, "R32", "SUPER LIG"))
	out.append_array(_supercup(played_index, winners, runners))
	return out


static func _supercup(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var table: Array = []
	for row in SeasonArchive.table(played_index, "TSL"):
		table.append(str(row["club_id"]))
	if table.is_empty():
		return []
	var sources: Array = ["TSL 1ST", "TSL 2ND", "TK WINNER", "TK RUNNER-UP"]
	var clubs: Array = [
		str(table[0]) if table.size() > 0 else "",
		str(table[1]) if table.size() > 1 else "",
		str(winners.get("TK", "")),
		str(runners.get("TK", "")),
	]
	var slots: Array = [null, null, null, null]
	var used := {}
	for i in range(sources.size()):
		var club_id := str(clubs[i])
		if club_id != "" and not used.has(club_id):
			used[club_id] = true
			slots[i] = _row("TSK", club_id, "SF", str(sources[i]))
	var cursor := 0
	for i in range(sources.size()):
		if slots[i] != null:
			continue
		while cursor < table.size() and used.has(str(table[cursor])):
			cursor += 1
		if cursor >= table.size():
			break
		var fallback := str(table[cursor])
		cursor += 1
		used[fallback] = true
		var label := "TSL %s" % LeagueEuropeEntries.ordinal(cursor)
		slots[i] = _row("TSK", fallback, "SF", str(sources[i]) + " · " + label)
	var rows: Array = []
	for slot in slots:
		if slot != null:
			rows.append(slot)
	return rows


static func _tier(league_id: String, played_index: int) -> Array:
	var present := {}
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0;", [league_id]):
		present[str(row["id"])] = str(row["name"])
	var out: Array = []
	for row in SeasonArchive.table(played_index, league_id):
		var club_id := str(row["club_id"])
		if present.has(club_id):
			out.append(club_id)
			present.erase(club_id)
	var rest: Array = present.keys()
	rest.sort_custom(func(a, b): return str(present[a]) < str(present[b]))
	out.append_array(rest)
	return out


static func _stubs(cup_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 1 ORDER BY id;", [cup_id]):
		out.append(str(row["id"]))
	return out


static func _row(comp: String, club: String, role: String, source: String) -> Dictionary:
	return {"comp": comp, "club": club, "role": role, "source": source}
