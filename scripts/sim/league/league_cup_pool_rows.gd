class_name LeagueCupPoolRows
extends RefCounted


const PAIR := {
	"CS": {"league": "PL", "cup": "FAC", "role": "F"},
	"DFLS": {"league": "BL", "cup": "DFBP", "role": "F"},
	"SCI": {"league": "SA", "cup": "CI", "role": "F"},
	"JCS": {"league": "ER", "cup": "KNVB", "role": "F"},
	"TDC": {"league": "FL", "cup": "CDF", "role": "F"},
	"SCO": {"league": "LP1", "cup": "TDP", "role": "F"},
	"BSC": {"league": "JP", "cup": "CC", "role": "F"},
}
const UEFA := ["UCL", "UEL", "UECL"]


static func for_country(country: String, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Array:
	match country:
		"England":
			return _england(played_index, winners, runners)
		"Spain":
			return _spain(played_index, winners, runners)
		"Germany":
			return _germany(played_index, winners, runners)
		"Italy":
			return _italy(played_index, winners, runners)
		"Netherlands":
			return _netherlands(played_index, winners, runners)
		"France":
			return _france(played_index, winners, runners)
		"Portugal":
			return _portugal(played_index, winners, runners)
		"Belgium":
			return _belgium(played_index, winners, runners)
		"Scotland":
			return _scotland(played_index, winners, runners)
		"Czechia":
			return _czechia(played_index, winners, runners)
	return []


static func places(played_index: int, league_id: String) -> Array:
	var out: Array = []
	for row in SeasonArchive.table(played_index, league_id):
		out.append(str(row["club_id"]))
	return out


static func _england(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["L1", "L2", "NL"]:
		for club_id in _tier(league_id, played_index):
			rows.append(_row("FAC", club_id, "R1", "TIER"))
	for club_id in _stubs("FAC"):
		rows.append(_row("FAC", club_id, "R1", "STUB SLOT"))
	for league_id in ["PL", "CH"]:
		for club_id in _tier(league_id, played_index):
			rows.append(_row("FAC", club_id, "R3", "TIER"))
	var l2 := _tier("L2", played_index)
	var pr := _tail(l2, 4)
	for club_id in l2:
		rows.append(_row("EFLC", club_id, "PR" if pr.has(club_id) else "R1", "L2 TABLE"))
	for league_id in ["L1", "CH"]:
		for club_id in _tier(league_id, played_index):
			rows.append(_row("EFLC", club_id, "R1", "TIER"))
	var bye := _carabao_bye(played_index)
	for club_id in _tier("PL", played_index):
		rows.append(_row("EFLC", club_id, "R3" if bye.has(club_id) else "R2",
			"EUROPE" if bye.has(club_id) else "PL"))
	rows.append_array(_pair("CS", played_index, winners, runners))
	return rows


static func _spain(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var four := _supercopa(played_index, winners, runners)
	var rows: Array = []
	for club_id in _tier("LL", played_index):
		var late := four.has(club_id)
		rows.append(_row("CDR", club_id, "R32" if late else "R1",
			"SUPERCOPA" if late else "LALIGA"))
	for club_id in _stubs("CDR"):
		var tier := int(PLRepository.shared().club(club_id).get("tier", 4))
		rows.append(_row("CDR", club_id, "PR" if tier >= 5 else "R1", "STUB SLOT"))
	for club_id in four.keys():
		rows.append(_row("SCE", str(club_id), "SF", str(four[club_id])))
	return rows


static func _germany(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["BL", "BL2"]:
		for club_id in _tier(league_id, played_index):
			rows.append(_row("DFBP", club_id, "R1", "TIER"))
	for club_id in _stubs("DFBP"):
		rows.append(_row("DFBP", club_id, "R1", "STUB SLOT"))
	rows.append_array(_pair("DFLS", played_index, winners, runners))
	return rows


static func _italy(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	var sa := _tier("SA", played_index)
	var seeded := _head(sa, 8)
	for club_id in sa:
		rows.append(_row("CI", club_id, "R16" if seeded.has(club_id) else "R1",
			"SERIE A" if seeded.has(club_id) else "SERIE A R1"))
	var sb := _tier("SB", played_index)
	var low := _tail(sb, 4)
	for club_id in sb:
		rows.append(_row("CI", club_id, "PR" if low.has(club_id) else "R1", "SERIE B"))
	for club_id in _stubs("CI"):
		rows.append(_row("CI", club_id, "PR", "STUB SLOT"))
	rows.append_array(_pair("SCI", played_index, winners, runners))
	return rows


static func _netherlands(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for league_id in ["ER", "ED"]:
		for club_id in _tier(league_id, played_index):
			rows.append(_row("KNVB", club_id, "R1", "TIER"))
	for club_id in _stubs("KNVB"):
		rows.append(_row("KNVB", club_id, "R1", "STUB SLOT"))
	rows.append_array(_pair("JCS", played_index, winners, runners))
	return rows


static func _france(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in _tier("FL2", played_index):
		rows.append(_row("CDF", club_id, "R8", "LIGUE 2"))
	for club_id in _stubs("CDF"):
		rows.append(_row("CDF", club_id, "R8", "STUB SLOT"))
	for club_id in _tier("FL", played_index):
		rows.append(_row("CDF", club_id, "R64", "LIGUE 1"))
	rows.append_array(_pair("TDC", played_index, winners, runners))
	return rows


static func _portugal(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in _stubs("TDP"):
		rows.append(_row("TDP", club_id, "R1", "STUB SLOT"))
	for club_id in _tier("LP2", played_index):
		if PortugalBTeams.is_filial(club_id):
			continue
		rows.append(_row("TDP", club_id, "R2", "LIGA PORTUGAL 2"))
	for club_id in _tier("LP1", played_index):
		rows.append(_row("TDP", club_id, "R3", "LIGA PORTUGAL"))
	rows.append_array(_taca_da_liga(played_index))
	rows.append_array(_pair("SCO", played_index, winners, runners))
	return rows


static func _belgium(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in _stubs("CC"):
		rows.append(_row("CC", club_id, "R1", "STUB SLOT"))
	for club_id in _tier("CPL", played_index):
		if ReserveBTeams.is_filial(club_id):
			continue
		rows.append(_row("CC", club_id, "R1", "CHALLENGER PRO LEAGUE"))
	var jp := _tier("JP", played_index)
	var early := _belgium_early(jp, played_index)
	for club_id in early:
		rows.append(_row("CC", club_id, "R1", "PRO LEAGUE"))
	for club_id in jp:
		if early.has(club_id):
			continue
		rows.append(_row("CC", club_id, "R2", "PRO LEAGUE"))
	rows.append_array(_pair("BSC", played_index, winners, runners))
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


static func _taca_da_liga(played_index: int) -> Array:
	var lp1 := _tier("LP1", played_index)
	var lp2 := _tier("LP2", played_index)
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
		rows.append(_row("TDL", str(club_id), "QF", "PRIOR PLACE"))
	return rows


static func _scotland(played_index: int, _winners: Dictionary, _runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in _stubs("SCUP"):
		rows.append(_row("SCUP", club_id, "R1", "STUB SLOT"))
	for club_id in _tier("SCH", played_index):
		rows.append(_row("SCUP", club_id, "R1", "CHAMPIONSHIP"))
	for club_id in _tier("SPL", played_index):
		rows.append(_row("SCUP", club_id, "R32", "PREMIERSHIP"))
	var tier3: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'SCUP' AND stub = 1 AND tier = 3 "
			+ "ORDER BY id LIMIT 5;"):
		tier3.append(str(row["id"]))
	for i in range(mini(5, tier3.size())):
		rows.append(_row("SLC", str(tier3[i]), "R1", "STUB SLOT"))
	for club_id in _tier("SCH", played_index):
		rows.append(_row("SLC", club_id, "R1", "CHAMPIONSHIP"))
	var spl := _tier("SPL", played_index)
	var byes := _scottish_byes(spl)
	for club_id in spl:
		rows.append(_row("SLC", club_id, "R16" if byes.has(club_id) else "R1",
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


static func _czechia(played_index: int, _winners: Dictionary, _runners: Dictionary) -> Array:
	var rows: Array = []
	for club_id in _stubs("CZC"):
		rows.append(_row("CZC", club_id, "R1", "STUB SLOT"))
	for club_id in _tier("CZ2", played_index):
		if ReserveBTeams.is_filial(club_id):
			continue
		rows.append(_row("CZC", club_id, "R1", "CHANCE NARODNI LIGA"))
	for club_id in _tier("CZ1", played_index):
		rows.append(_row("CZC", club_id, "R32", "CHANCE LIGA"))
	return rows


static func _pair(competition_id: String, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Array:
	var spec: Dictionary = PAIR.get(competition_id, {})
	if spec.is_empty():
		return []
	var table := places(played_index, str(spec["league"]))
	if table.is_empty():
		return []
	var champion := str(table[0])
	var cup := str(spec["cup"])
	var winner := str(winners.get(cup, ""))
	var source := "%s WINNER" % cup
	var other := winner
	if (other == "" or other == champion) and competition_id == "BSC":
		var runner := str(runners.get(cup, ""))
		if runner != "" and runner != champion:
			other = runner
			source = "DOUBLE · CC RUNNER-UP" if winner != "" else "CC OFF · CC RUNNER-UP"
	if other == "" or other == champion:
		other = str(table[1]) if table.size() > 1 else ""
		if winner == "":
			source = "%s OFF · %s 2ND" % [cup, str(spec["league"])]
		else:
			source = "DOUBLE · %s 2ND" % str(spec["league"])
	if other == "" or other == champion:
		return []
	var role := str(spec["role"])
	return [
		_row(competition_id, champion, role, "%s 1ST" % str(spec["league"])),
		_row(competition_id, other, role, source),
	]


static func _supercopa(played_index: int, winners: Dictionary, runners: Dictionary) -> Dictionary:
	var table := places(played_index, "LL")
	var out := {}
	var cursor := 0
	var wanted: Array = [
		[str(table[0]) if table.size() > 0 else "", "LALIGA 1ST"],
		[str(table[1]) if table.size() > 1 else "", "LALIGA 2ND"],
		[str(winners.get("CDR", "")), "COPA WINNER"],
		[str(runners.get("CDR", "")), "COPA RUNNER-UP"],
	]
	for cell in wanted:
		var club := str((cell as Array)[0])
		var source := str((cell as Array)[1])
		if club != "" and not out.has(club):
			out[club] = source
			continue
		while cursor < table.size() and out.has(str(table[cursor])):
			cursor += 1
		if cursor >= table.size():
			break
		var fallback := str(table[cursor])
		cursor += 1
		var label := "LALIGA %s" % LeagueEuropeEntries.ordinal(cursor)
		out[fallback] = source if club == "" else source + " · " + label
	return out


static func _carabao_bye(played_index: int) -> Dictionary:
	var need := int((LeagueCup.rules("EFLC").get("entrants", {}) as Dictionary).get("R3", 9))
	var out := {}
	for club_id in _europe_pl():
		out[club_id] = true
	for club_id in _tier("PL", played_index):
		if out.size() >= need:
			break
		out[club_id] = true
	return out


static func _europe_pl() -> Array:
	var out: Array = []
	var by_comp: Dictionary = {}
	for row in PLDatabase.select_in(
			"SELECT competition_id, member_id FROM competition_member WHERE",
			"competition_id", UEFA,
			" AND member_kind = 'club' AND role NOT LIKE 'drop:%';"):
		var key := str(row["competition_id"])
		var bucket: Array = by_comp.get(key, [])
		bucket.append(str(row["member_id"]))
		by_comp[key] = bucket
	for cid in UEFA:
		for member_id in (by_comp.get(str(cid), []) as Array):
			var club_id := str(member_id)
			if LeagueUefa.association_of(club_id) != "ENG":
				continue
			if LeaguePyramid.competition_of(club_id) != "PL":
				continue
			if not out.has(club_id):
				out.append(club_id)
	return out


static func _tier(league_id: String, played_index: int) -> Array:
	var present := {}
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0;", [league_id]):
		present[str(row["id"])] = str(row["name"])
	var out: Array = []
	for club_id in places(played_index, league_id):
		if present.has(club_id):
			out.append(club_id)
			present.erase(club_id)
	var rest: Array = present.keys()
	rest.sort_custom(func(a, b): return str(present[a]) < str(present[b]))
	out.append_array(rest)
	return out


static func _stubs(cup_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 1 ORDER BY id;", [cup_id]):
		out.append(str(row["id"]))
	return out


static func _head(clubs: Array, count: int) -> Dictionary:
	var out := {}
	for i in range(mini(count, clubs.size())):
		out[str(clubs[i])] = true
	return out


static func _tail(clubs: Array, count: int) -> Dictionary:
	var out := {}
	var start := maxi(0, clubs.size() - count)
	for i in range(start, clubs.size()):
		out[str(clubs[i])] = true
	return out


static func _row(comp: String, club: String, role: String, source: String) -> Dictionary:
	return {"comp": comp, "club": club, "role": role, "source": source}
