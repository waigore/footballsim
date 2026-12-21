class_name LeagueCupPoolGermany
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["BL", "BL2"]:
		for club_id in LeagueCupPoolRows._tier(league_id, played_index):
			rows.append(LeagueCupPoolRows._row("DFBP", club_id, "R1", "TIER"))
	for club_id in LeagueCupPoolRows._stubs("DFBP"):
		rows.append(LeagueCupPoolRows._row("DFBP", club_id, "R1", "STUB SLOT"))
	rows.append_array(LeagueCupPoolRows._pair("DFLS", played_index, winners, runners))
	return rows
