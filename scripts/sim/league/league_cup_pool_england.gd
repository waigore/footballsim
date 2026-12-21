class_name LeagueCupPoolEngland
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["L1", "L2", "NL"]:
		for club_id in LeagueCupPoolRows._tier(league_id, played_index):
			rows.append(LeagueCupPoolRows._row("FAC", club_id, "R1", "TIER"))
	for club_id in LeagueCupPoolRows._stubs("FAC"):
		rows.append(LeagueCupPoolRows._row("FAC", club_id, "R1", "STUB SLOT"))
	for league_id in ["PL", "CH"]:
		for club_id in LeagueCupPoolRows._tier(league_id, played_index):
			rows.append(LeagueCupPoolRows._row("FAC", club_id, "R3", "TIER"))
	var l2 := LeagueCupPoolRows._tier("L2", played_index)
	var pr := LeagueCupPoolRows._tail(l2, 4)
	for club_id in l2:
		rows.append(LeagueCupPoolRows._row("EFLC", club_id, "PR" if pr.has(club_id) else "R1",
			"L2 TABLE"))
	for league_id in ["L1", "CH"]:
		for club_id in LeagueCupPoolRows._tier(league_id, played_index):
			rows.append(LeagueCupPoolRows._row("EFLC", club_id, "R1", "TIER"))
	var bye := _carabao_bye(played_index)
	for club_id in LeagueCupPoolRows._tier("PL", played_index):
		rows.append(LeagueCupPoolRows._row("EFLC", club_id, "R3" if bye.has(club_id) else "R2",
			"EUROPE" if bye.has(club_id) else "PL"))
	rows.append_array(LeagueCupPoolRows._pair("CS", played_index, winners, runners))
	return rows


static func _carabao_bye(played_index: int) -> Dictionary:
	var need := int((LeagueCup.rules("EFLC").get("entrants", {}) as Dictionary).get("R3", 9))
	var out := {}
	for club_id in _europe_pl():
		out[club_id] = true
	for club_id in LeagueCupPoolRows._tier("PL", played_index):
		if out.size() >= need:
			break
		out[club_id] = true
	return out


static func _europe_pl() -> Array:
	var out: Array = []
	var by_comp: Dictionary = {}
	for row in PLDatabase.select_in(
			"SELECT competition_id, member_id FROM competition_member WHERE",
			"competition_id", LeagueCupPoolRows.UEFA,
			" AND member_kind = 'club' AND role NOT LIKE 'drop:%';"):
		var key := str(row["competition_id"])
		var bucket: Array = by_comp.get(key, [])
		bucket.append(str(row["member_id"]))
		by_comp[key] = bucket
	for cid in LeagueCupPoolRows.UEFA:
		for member_id in (by_comp.get(str(cid), []) as Array):
			var club_id := str(member_id)
			if LeagueUefa.association_of(club_id) != "ENG":
				continue
			if LeaguePyramid.competition_of(club_id) != "PL":
				continue
			if not out.has(club_id):
				out.append(club_id)
	return out
