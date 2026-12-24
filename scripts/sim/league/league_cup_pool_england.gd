class_name LeagueCupPoolEngland
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["L1", "L2", "NL"]:
		for club_id in LeagueCupPoolRows.tier(league_id, played_index):
			rows.append(LeagueCupPoolRows.row("FAC", club_id, "R1", "TIER"))
	for club_id in LeagueCupPoolRows.stubs("FAC"):
		rows.append(LeagueCupPoolRows.row("FAC", club_id, "R1", "STUB SLOT"))
	for league_id in ["PL", "CH"]:
		for club_id in LeagueCupPoolRows.tier(league_id, played_index):
			rows.append(LeagueCupPoolRows.row("FAC", club_id, "R3", "TIER"))
	var l2 := LeagueCupPoolRows.tier("L2", played_index)
	var pr := LeagueCupPoolRows.tail(l2, 4)
	for club_id in l2:
		rows.append(LeagueCupPoolRows.row("EFLC", club_id, "PR" if pr.has(club_id) else "R1",
			"L2 TABLE"))
	for league_id in ["L1", "CH"]:
		for club_id in LeagueCupPoolRows.tier(league_id, played_index):
			rows.append(LeagueCupPoolRows.row("EFLC", club_id, "R1", "TIER"))
	var bye := _carabao_bye(played_index)
	for club_id in LeagueCupPoolRows.tier("PL", played_index):
		rows.append(LeagueCupPoolRows.row("EFLC", club_id, "R3" if bye.has(club_id) else "R2",
			"EUROPE" if bye.has(club_id) else "PL"))
	rows.append_array(LeagueCupPoolRows.pair("CS", played_index, winners, runners))
	return rows


static func _carabao_bye(played_index: int) -> Dictionary:
	var need := int((LeagueCup.rules("EFLC").get("entrants", {}) as Dictionary).get("R3", 9))
	var seed: Array = []
	for club_id in LeagueCupPoolRows.uefa_entrants("ENG"):
		if LeaguePyramid.competition_of(club_id) == "PL":
			seed.append(club_id)
	return LeagueCupPoolRows.filled_to(seed, LeagueCupPoolRows.tier("PL", played_index), need)
