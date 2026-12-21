class_name LeagueCupPoolNetherlands
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["ER", "ED"]:
		for club_id in LeagueCupPoolRows._tier(league_id, played_index):
			rows.append(LeagueCupPoolRows._row("KNVB", club_id, "R1", "TIER"))
	for club_id in LeagueCupPoolRows._stubs("KNVB"):
		rows.append(LeagueCupPoolRows._row("KNVB", club_id, "R1", "STUB SLOT"))
	rows.append_array(LeagueCupPoolRows._pair("JCS", played_index, winners, runners))
	return rows
