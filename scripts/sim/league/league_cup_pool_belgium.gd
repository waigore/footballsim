class_name LeagueCupPoolBelgium
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in LeagueCupPoolRows._stubs("CC"):
		rows.append(LeagueCupPoolRows._row("CC", club_id, "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier("CPL", played_index):
		if ReserveBTeams.is_filial(club_id):
			continue
		rows.append(LeagueCupPoolRows._row("CC", club_id, "R1", "CHALLENGER PRO LEAGUE"))
	var jp := LeagueCupPoolRows._tier("JP", played_index)
	var early := _belgium_early(jp, played_index)
	for club_id in early:
		rows.append(LeagueCupPoolRows._row("CC", club_id, "R1", "PRO LEAGUE"))
	for club_id in jp:
		if early.has(club_id):
			continue
		rows.append(LeagueCupPoolRows._row("CC", club_id, "R2", "PRO LEAGUE"))
	rows.append_array(LeagueCupPoolRows._pair("BSC", played_index, winners, runners))
	return rows


static func _belgium_early(jp: Array, played_index: int) -> Array:
	var early: Array = []
	var prior_cpl := {}
	for row in SeasonArchive.table(played_index, "CPL"):
		prior_cpl[str(row["club_id"])] = true
	for club_id in jp:
		if early.size() >= 2:
			break
		if prior_cpl.has(str(club_id)):
			early.append(str(club_id))
	for i in range(jp.size() - 1, -1, -1):
		if early.size() >= 2:
			break
		var club_id := str(jp[i])
		if not early.has(club_id):
			early.append(club_id)
	return early
