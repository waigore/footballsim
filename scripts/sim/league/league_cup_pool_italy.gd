class_name LeagueCupPoolItaly
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	var sa := LeagueCupPoolRows.tier("SA", played_index)
	var seeded := LeagueCupPoolRows.head(sa, 8)
	for club_id in sa:
		rows.append(LeagueCupPoolRows.row("CI", club_id, "R16" if seeded.has(club_id) else "R1",
			"SERIE A" if seeded.has(club_id) else "SERIE A R1"))
	var sb := LeagueCupPoolRows.tier("SB", played_index)
	var low := LeagueCupPoolRows.tail(sb, 4)
	for club_id in sb:
		rows.append(LeagueCupPoolRows.row("CI", club_id, "PR" if low.has(club_id) else "R1",
			"SERIE B"))
	for club_id in LeagueCupPoolRows.stubs("CI"):
		rows.append(LeagueCupPoolRows.row("CI", club_id, "PR", "STUB SLOT"))
	rows.append_array(LeagueCupPoolRows.pair("SCI", played_index, winners, runners))
	return rows
