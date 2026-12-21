class_name LeagueCupPoolSpain
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var four := _supercopa(played_index, winners, runners)
	var rows: Array = []
	for club_id in LeagueCupPoolRows._tier("LL", played_index):
		var late := four.has(club_id)
		rows.append(LeagueCupPoolRows._row("CDR", club_id, "R32" if late else "R1",
			"SUPERCOPA" if late else "LALIGA"))
	for club_id in LeagueCupPoolRows._stubs("CDR"):
		var tier := int(PLRepository.shared().club(club_id).get("tier", 4))
		rows.append(LeagueCupPoolRows._row("CDR", club_id, "PR" if tier >= 5 else "R1",
			"STUB SLOT"))
	for club_id in four.keys():
		rows.append(LeagueCupPoolRows._row("SCE", str(club_id), "SF", str(four[club_id])))
	return rows


static func _supercopa(played_index: int, winners: Dictionary, runners: Dictionary) -> Dictionary:
	var table := LeagueCupPoolRows.places(played_index, "LL")
	var out := {}
	var cursor := 0
	var wanted: Array = [
		[str(table[0]) if table.size() > 0 else "", "LALIGA 1ST"],
		[str(table[1]) if table.size() > 1 else "", "LALIGA 2ND"],
		[str(winners.get("CDR", "")), "COPA WINNER"],
		[str(runners.get("CDR", "")), "COPA RUNNER-UP"],
	]
	for cell in wanted:
		var club := str((cell as Array)[0])
		var source := str((cell as Array)[1])
		if club != "" and not out.has(club):
			out[club] = source
			continue
		while cursor < table.size() and out.has(str(table[cursor])):
			cursor += 1
		if cursor >= table.size():
			break
		var fallback := str(table[cursor])
		cursor += 1
		var label := "LALIGA %s" % LeagueEuropeEntries.ordinal(cursor)
		out[fallback] = source if club == "" else source + " · " + label
	return out
