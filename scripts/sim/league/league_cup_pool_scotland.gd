class_name LeagueCupPoolScotland
extends RefCounted


static func rows(played_index: int, _winners: Dictionary, _runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in LeagueCupPoolRows._stubs("SCUP"):
		rows.append(LeagueCupPoolRows._row("SCUP", club_id, "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier("SCH", played_index):
		rows.append(LeagueCupPoolRows._row("SCUP", club_id, "R1", "CHAMPIONSHIP"))
	for club_id in LeagueCupPoolRows._tier("SPL", played_index):
		rows.append(LeagueCupPoolRows._row("SCUP", club_id, "R32", "PREMIERSHIP"))
	var tier3: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'SCUP' AND stub = 1 AND tier = 3 "
			+ "ORDER BY id LIMIT 5;"):
		tier3.append(str(row["id"]))
	for i in range(mini(5, tier3.size())):
		rows.append(LeagueCupPoolRows._row("SLC", str(tier3[i]), "R1", "STUB SLOT"))
	for club_id in LeagueCupPoolRows._tier("SCH", played_index):
		rows.append(LeagueCupPoolRows._row("SLC", club_id, "R1", "CHAMPIONSHIP"))
	var spl := LeagueCupPoolRows._tier("SPL", played_index)
	var byes := _scottish_byes(spl)
	for club_id in spl:
		rows.append(LeagueCupPoolRows._row("SLC", club_id, "R16" if byes.has(club_id) else "R1",
			"EUROPE" if byes.has(club_id) else "PREMIERSHIP"))
	return rows


static func _scottish_byes(spl: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id IN ('UCL','UEL','UECL') "
			+ "AND member_kind = 'club' AND role NOT LIKE 'drop:%';"):
		var club_id := str(row.get("member_id", ""))
		if spl.has(club_id) and LeagueUefa.association_of(club_id) == "SCO":
			out[club_id] = true
	for club_id in spl:
		if out.size() >= 5:
			break
		out[str(club_id)] = true
	return out
