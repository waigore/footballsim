class_name LeagueCupPoolFrance
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in LeagueCupPoolRows._tier("FL2", played_index):
		rows.append(LeagueCupPoolRows._row("CDF", club_id, "R8", "LIGUE 2"))
	for club_id in LeagueCupPoolRows._stubs("CDF"):
		rows.append(LeagueCupPoolRows._row("CDF", club_id, "R8", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier("FL", played_index):
		rows.append(LeagueCupPoolRows._row("CDF", club_id, "R64", "LIGUE 1"))
	rows.append_array(LeagueCupPoolRows._pair("TDC", played_index, winners, runners))
	return rows
