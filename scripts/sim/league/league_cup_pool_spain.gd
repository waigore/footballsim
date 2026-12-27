class_name LeagueCupPoolSpain
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var four := LeagueCupPoolRows.supercup_rows("SCE", "LL", "LALIGA", "CDR", "COPA",
		played_index, winners, runners)
	var late := {}
	for row in four:
		late[str((row as Dictionary)["club"])] = true
	var rows: Array = []
	for club_id in LeagueCupPoolRows.tier("LL", played_index):
		var placed := late.has(club_id)
		rows.append(LeagueCupPoolRows.row("CDR", club_id, "R32" if placed else "R1",
			"SUPERCOPA" if placed else "LALIGA"))
	for club_id in LeagueCupPoolRows.stubs("CDR"):
		rows.append(LeagueCupPoolRows.row("CDR", club_id, "R1", "STUB SLOT"))
	rows.append_array(four)
	return rows
