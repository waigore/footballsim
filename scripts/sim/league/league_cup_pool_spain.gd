class_name LeagueCupPoolSpain
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var four := LeagueCupPoolRows.supercup_rows("SCE", "LL", "LALIGA", "CDR", "COPA",
		played_index, winners, runners)
	var late := {}
	for row in four:
		late[str((row as Dictionary)["club"])] = true
	var rows: Array = []
	for club_id in LeagueCupPoolRows._tier("LL", played_index):
		var placed := late.has(club_id)
		rows.append(LeagueCupPoolRows._row("CDR", club_id, "R32" if placed else "R1",
			"SUPERCOPA" if placed else "LALIGA"))
	for club_id in LeagueCupPoolRows._stubs("CDR"):
		var tier := int(PLRepository.shared().club(club_id).get("tier", 4))
		rows.append(LeagueCupPoolRows._row("CDR", club_id, "PR" if tier >= 5 else "R1",
			"STUB SLOT"))
	rows.append_array(four)
	return rows
