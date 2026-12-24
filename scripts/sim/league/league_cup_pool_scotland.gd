class_name LeagueCupPoolScotland
extends RefCounted


static func rows(played_index: int, _winners: Dictionary, _runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in LeagueCupPoolRows.stubs("SCUP"):
		rows.append(LeagueCupPoolRows.row("SCUP", club_id, "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows.tier("SCH", played_index):
		rows.append(LeagueCupPoolRows.row("SCUP", club_id, "R1", "CHAMPIONSHIP"))
	for club_id in LeagueCupPoolRows.tier("SL1", played_index):
		rows.append(LeagueCupPoolRows.row("SCUP", club_id, "R1", "LEAGUE ONE"))
	for club_id in LeagueCupPoolRows.tier("SL2", played_index):
		rows.append(LeagueCupPoolRows.row("SCUP", club_id, "R1", "LEAGUE TWO"))
	for club_id in LeagueCupPoolRows.tier("SPL", played_index):
		rows.append(LeagueCupPoolRows.row("SCUP", club_id, "R32", "PREMIERSHIP"))
	var sl1 := LeagueCupPoolRows.tier("SL1", played_index)
	for club_id in sl1.slice(0, mini(5, sl1.size())):
		rows.append(LeagueCupPoolRows.row("SLC", club_id, "R1", "LEAGUE ONE"))
	for club_id in LeagueCupPoolRows.tier("SCH", played_index):
		rows.append(LeagueCupPoolRows.row("SLC", club_id, "R1", "CHAMPIONSHIP"))
	var spl := LeagueCupPoolRows.tier("SPL", played_index)
	var byes := _scottish_byes(spl)
	for club_id in spl:
		rows.append(LeagueCupPoolRows.row("SLC", club_id, "R16" if byes.has(club_id) else "R1",
			"EUROPE" if byes.has(club_id) else "PREMIERSHIP"))
	return rows


static func _scottish_byes(spl: Array) -> Dictionary:
	var seed: Array = []
	for club_id in LeagueCupPoolRows.uefa_entrants("SCO"):
		if spl.has(club_id):
			seed.append(club_id)
	return LeagueCupPoolRows.filled_to(seed, spl, 5)
