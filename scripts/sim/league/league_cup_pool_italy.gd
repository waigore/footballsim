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
	var sc3: Array = []
	var pool: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'SC3' AND stub = 0 "
			+ "AND reserve_of = '' ORDER BY name;"):
		pool.append({"id": str(row["id"]), "name": str(row["name"])})
	for name in ["Catania", "Potenza", "Ravenna", "Union Brescia"]:
		for entry in pool:
			if str((entry as Dictionary).get("name", "")) == str(name):
				var club_id := str((entry as Dictionary).get("id", ""))
				if not sc3.has(club_id):
					sc3.append(club_id)
				break
	for entry in pool:
		if sc3.size() >= 4:
			break
		var club_id := str((entry as Dictionary).get("id", ""))
		if not sc3.has(club_id):
			sc3.append(club_id)
	for club_id in sc3:
		rows.append(LeagueCupPoolRows.row("CI", club_id, "PR", "SERIE C"))
	rows.append_array(LeagueCupPoolRows.pair("SCI", played_index, winners, runners))
	return rows
