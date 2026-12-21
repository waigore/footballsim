class_name LeagueCupPoolPortugal
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in LeagueCupPoolRows._stubs("TDP"):
		rows.append(LeagueCupPoolRows._row("TDP", club_id, "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier("LP2", played_index):
		if PortugalBTeams.is_filial(club_id):
			continue
		rows.append(LeagueCupPoolRows._row("TDP", club_id, "R2", "LIGA PORTUGAL 2"))
	for club_id in LeagueCupPoolRows._tier("LP1", played_index):
		rows.append(LeagueCupPoolRows._row("TDP", club_id, "R3", "LIGA PORTUGAL"))
	rows.append_array(_taca_da_liga(played_index))
	rows.append_array(LeagueCupPoolRows._pair("SCO", played_index, winners, runners))
	return rows


static func _taca_da_liga(played_index: int) -> Array:
	var lp1 := LeagueCupPoolRows._tier("LP1", played_index)
	var lp2 := LeagueCupPoolRows._tier("LP2", played_index)
	var field: Array = []
	for i in range(mini(6, lp1.size())):
		field.append(str(lp1[i]))
	var eligible_lp2: Array = []
	for club_id in lp2:
		if PortugalBTeams.is_filial(club_id):
			continue
		eligible_lp2.append(club_id)
	for i in range(mini(2, eligible_lp2.size())):
		field.append(str(eligible_lp2[i]))
	var cursor := 6
	while field.size() < 8 and cursor < lp1.size():
		field.append(str(lp1[cursor]))
		cursor += 1
	var rows: Array = []
	for club_id in field:
		rows.append(LeagueCupPoolRows._row("TDL", str(club_id), "QF", "PRIOR PLACE"))
	return rows
