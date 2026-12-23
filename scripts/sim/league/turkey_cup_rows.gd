class_name TurkeyCupRows
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var out: Array = []
	for club_id in LeagueCupPoolRows._stubs("TK"):
		out.append(LeagueCupPoolRows._row("TK", club_id, "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier("TL1", played_index):
		out.append(LeagueCupPoolRows._row("TK", club_id, "R2", "1. LIG"))
	for club_id in LeagueCupPoolRows._tier("TSL", played_index):
		out.append(LeagueCupPoolRows._row("TK", club_id, "R32", "SUPER LIG"))
	out.append_array(LeagueCupPoolRows.supercup_rows("TSK", "TSL", "TSL", "TK", "TK",
		played_index, winners, runners, true))
	return out
