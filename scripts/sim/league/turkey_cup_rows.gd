class_name TurkeyCupRows
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var out: Array = []
	for club_id in LeagueCupPoolRows.stubs("TK"):
		out.append(LeagueCupPoolRows.row("TK", club_id, "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows.tier("TL1", played_index):
		out.append(LeagueCupPoolRows.row("TK", club_id, "R2", "1. LIG"))
	for club_id in LeagueCupPoolRows.tier("TSL", played_index):
		out.append(LeagueCupPoolRows.row("TK", club_id, "R32", "SUPER LIG"))
	out.append_array(super_cup_rows(played_index, winners, runners))
	return out


static func super_cup_rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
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
			slots[i] = LeagueCupPoolRows.row("TSK", club_id, "SF", str(sources[i]))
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
		slots[i] = LeagueCupPoolRows.row("TSK", fallback, "SF", str(sources[i]) + " · " + label)
	var rows: Array = []
	for slot in slots:
		if slot != null:
			rows.append(slot)
	return rows
