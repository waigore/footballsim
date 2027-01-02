class_name LeagueConmebolEntries
extends RefCounted


const META := "conmebol_entries"

const ASSOCIATIONS := ["BRA", "ARG", "BOL", "CHI", "COL", "ECU", "PAR", "PER", "URU", "VEN"]
const PLAYABLE := ["BRA", "ARG", "COL", "URU", "ECU", "CHI"]
const ASSOCIATION_NAMES := {
	"BRA": "Brazil", "ARG": "Argentina", "BOL": "Bolivia", "CHI": "Chile",
	"COL": "Colombia", "ECU": "Ecuador", "PAR": "Paraguay", "PER": "Peru",
	"URU": "Uruguay", "VEN": "Venezuela",
}

const LIB_ROUNDS := ["GS", "F2", "F1"]
const SUD_ROUNDS := ["GS", "F1"]

const LIB_SLOTS := {
	"GS": {"BRA": 5, "ARG": 5, "BOL": 2, "CHI": 2, "COL": 2, "ECU": 2,
		"PAR": 2, "PER": 2, "URU": 2, "VEN": 2},
	"F2": {"BRA": 2, "ARG": 1, "CHI": 2, "COL": 2, "BOL": 1, "ECU": 1,
		"PAR": 1, "PER": 1, "URU": 1, "VEN": 1},
	"F1": {"BOL": 1, "ECU": 1, "PAR": 1, "PER": 1, "URU": 1, "VEN": 1},
}

const SUD_SLOTS := {
	"GS": {"BRA": 6, "ARG": 6},
	"F1": {"BOL": 4, "CHI": 4, "COL": 4, "ECU": 4, "PAR": 4, "PER": 4, "URU": 4, "VEN": 4},
}


static func regenerate(season: LeagueSeason, played_index: int,
		overrides: Dictionary = {}) -> Dictionary:
	if season == null or season.save == null:
		return {"written": 0}
	if LeagueConmebol.active_ids(season.save).is_empty():
		return {"written": 0}
	if PLRepository.shared().competition("LIB").is_empty():
		return {"written": 0}
	var tables := _archived_tables(season, played_index)
	var planned := plan(season, tables, overrides)
	var written := 0
	for cid in LeagueConmebol.IDS:
		var competition_id := str(cid)
		if not _has_rounds(competition_id):
			continue
		var by_round: Dictionary = planned.get(competition_id, {})
		for round_id in by_round.keys():
			var clubs: Array = []
			for row in (by_round[round_id] as Array):
				clubs.append(str((row as Dictionary).get("club_id", "")))
			written += _write(competition_id, str(round_id), clubs)
	season.save.put_meta(META, str(played_index + 1))
	return {"written": written}


static func plan(season: LeagueSeason, tables_by_iso: Dictionary,
		overrides: Dictionary = {}) -> Dictionary:
	return plan_for(season.save if season != null else null, tables_by_iso, overrides)


static func plan_for(save: LeagueSave, tables_by_iso: Dictionary,
		overrides: Dictionary = {}) -> Dictionary:
	var cup_winners := _cup_winners(overrides)
	var holders := _title_holders(overrides)
	var lib := {"GS": [], "F2": [], "F1": []}
	var sud := {"GS": [], "F1": []}
	var stubs := _stub_rows()
	var world := save != null and save.is_world()
	for iso in ASSOCIATIONS:
		var code := str(iso)
		var entry: Dictionary = tables_by_iso.get(code, {})
		var rows: Array = entry.get("rows", []) if entry is Dictionary else []
		var league_id := str(entry.get("league_id", "")) if entry is Dictionary else ""
		var cups := cup_winners
		var shipped := world and PLAYABLE.has(code)
		if rows.is_empty() and not shipped:
			rows = _ranked_pool(code)
			cups = {}
		if rows.is_empty():
			if not shipped:
				_carry_stubs(code, "LIB", LIB_ROUNDS, lib, stubs)
				_carry_stubs(code, "SUD", SUD_ROUNDS, sud, stubs)
			continue
		_fill_association(code, league_id, rows, cups, holders, lib, sud)
	return {
		"LIB": lib,
		"SUD": sud,
		"REC": {"F": _recopa_rows(holders)},
	}


static func top_flight_for(save: LeagueSave, iso: String) -> String:
	if save == null:
		return ""
	var country := str(ASSOCIATION_NAMES.get(iso, ""))
	if country == "":
		return ""
	var best_id := ""
	var best_tier := 999
	for cid in save.actives:
		var league_id := str(cid)
		if LeagueTiers.country_of(league_id) != country:
			continue
		var tier := LeagueTiers.tier_of(league_id)
		if tier <= 0:
			tier = 1
		if tier < best_tier:
			best_tier = tier
			best_id = league_id
	return best_id


static func carried(save: LeagueSave, played_index: int) -> Dictionary:
	var out := {}
	if save == null:
		return out
	var tables := {}
	for iso in ASSOCIATIONS:
		var code := str(iso)
		var league_id := top_flight_for(save, code)
		if league_id == "":
			continue
		var rows := SeasonArchive.table(played_index, league_id)
		if not rows.is_empty():
			tables[code] = {"league_id": league_id, "rows": rows}
	var planned := plan_for(save, tables)
	for cid in ["LIB", "SUD"]:
		var by_round: Dictionary = planned.get(cid, {})
		for round_id in by_round.keys():
			for row in (by_round[round_id] as Array):
				if str((row as Dictionary).get("reason", "")) != "CARRIED OVER":
					continue
				var iso := _club_country(str((row as Dictionary).get("club_id", "")))
				out[iso] = int(out.get(iso, 0)) + 1
	return out


static func _archived_tables(season: LeagueSeason, played_index: int) -> Dictionary:
	var out := {}
	for iso in ASSOCIATIONS:
		var code := str(iso)
		var league_id := top_flight_for(season.save, code)
		if league_id == "":
			continue
		var rows := SeasonArchive.table(played_index, league_id)
		if not rows.is_empty():
			out[code] = {"league_id": league_id, "rows": rows}
	return out


static func _cup_winners(overrides: Dictionary) -> Dictionary:
	var out := {}
	var custom: Variant = overrides.get("cup_winners", {})
	var captured: Variant = overrides.get("winners", null)
	var by_country := _competitions_by_country()
	for iso in ASSOCIATIONS:
		var code := str(iso)
		if custom is Dictionary and (custom as Dictionary).has(code):
			out[code] = (custom as Dictionary)[code]
			continue
		var country := str(ASSOCIATION_NAMES.get(code, ""))
		for cid_value in (by_country.get(country, []) as Array):
			var cid := str(cid_value)
			if PLRepository.shared().competition_kind(cid) != "cup":
				continue
			var rules: Variant = PLRepository.shared().competition(cid).get("rules", {})
			if not (rules is Dictionary):
				continue
			var continental: Variant = (rules as Dictionary).get("europe", {})
			if not (continental is Dictionary) or str((continental as Dictionary).get("competition", "")) != "LIB":
				continue
			var winner := ""
			if captured is Dictionary:
				winner = str((captured as Dictionary).get(cid, ""))
			else:
				winner = str(LeagueCupState.winner(cid))
			if winner != "":
				out[code] = {"club_id": winner, "cup_id": cid}
				break
	return out


static func _competitions_by_country() -> Dictionary:
	var out := {}
	var rows := PLDatabase.select_in("SELECT id, country FROM competition WHERE", "country",
		ASSOCIATION_NAMES.values(), " ORDER BY id;")
	for row in rows:
		var country := str((row as Dictionary).get("country", ""))
		if not out.has(country):
			out[country] = []
		(out[country] as Array).append(str((row as Dictionary).get("id", "")))
	return out


static func _title_holders(overrides: Dictionary) -> Dictionary:
	var captured: Variant = overrides.get("winners", null)
	var lib := str(LeagueCupState.winner("LIB"))
	var sud := str(LeagueCupState.winner("SUD"))
	if captured is Dictionary:
		lib = str((captured as Dictionary).get("LIB", ""))
		sud = str((captured as Dictionary).get("SUD", ""))
	lib = str(overrides.get("LIB_holder", lib))
	sud = str(overrides.get("SUD_holder", sud))
	return {"LIB": lib, "SUD": sud}


static func _ranked_pool(iso: String) -> Array:
	var out: Array = []
	var at := 0
	for row in PLDatabase.rows(
			"SELECT r.club_id FROM conmebol_club_ranking r JOIN club c ON c.id = r.club_id "
			+ "WHERE r.association = ? ORDER BY r.score DESC, r.club_id;", [iso]):
		at += 1
		out.append({"club_id": str(row["club_id"]), "position": at})
	return out


static func _fill_association(iso: String, league_id: String, rows: Array,
		cup_winners: Dictionary, holders: Dictionary, lib: Dictionary, sud: Dictionary) -> void:
	var taken := {}
	var gs_need := int((LIB_SLOTS["GS"] as Dictionary).get(iso, 0))
	var gs_got := 0
	for holder_comp in ["LIB", "SUD"]:
		var club_id := str(holders.get(holder_comp, ""))
		if club_id == "" or _club_country(club_id) != iso:
			continue
		gs_need += 1
		if taken.has(club_id):
			continue
		taken[club_id] = true
		(lib["GS"] as Array).append(_row("LIB", "GS", club_id, "%s HOLDER" % str(holder_comp)))
		gs_got += 1
	var cup_info: Variant = cup_winners.get(iso, {})
	if cup_info is Dictionary and gs_got < gs_need:
		var cup_club := str((cup_info as Dictionary).get("club_id", ""))
		var cup_id := str((cup_info as Dictionary).get("cup_id", ""))
		if cup_club != "" and not taken.has(cup_club):
			taken[cup_club] = true
			(lib["GS"] as Array).append(_row("LIB", "GS", cup_club, "%s WINNER" % cup_id))
			gs_got += 1
	gs_got += _take_from_table("LIB", "GS", league_id, rows, gs_need - gs_got, taken, lib["GS"])
	_take_from_table("LIB", "F2", league_id, rows,
		int((LIB_SLOTS["F2"] as Dictionary).get(iso, 0)), taken, lib["F2"])
	_take_from_table("LIB", "F1", league_id, rows,
		int((LIB_SLOTS["F1"] as Dictionary).get(iso, 0)), taken, lib["F1"])
	for round_id in SUD_ROUNDS:
		var need := int((SUD_SLOTS[round_id] as Dictionary).get(iso, 0))
		if need > 0:
			_take_from_table("SUD", str(round_id), league_id, rows, need, taken, sud[round_id])


static func _take_from_table(competition_id: String, round_id: String, league_id: String,
		rows: Array, need: int, taken: Dictionary, dest: Array) -> int:
	if need <= 0:
		return 0
	var added := 0
	var at := 0
	for row in rows:
		at += 1
		if added >= need:
			break
		var club_id := str((row as Dictionary).get("club_id", ""))
		if club_id == "" or taken.has(club_id):
			continue
		taken[club_id] = true
		var pos := int((row as Dictionary).get("position", at))
		var reason := "CARRIED OVER" if league_id == "" \
			else "%s %s" % [league_id, LeagueEuropePicks.ordinal(pos)]
		dest.append(_row(competition_id, round_id, club_id, reason))
		added += 1
	return added


static func _stub_rows() -> Array:
	return PLDatabase.rows(
		"SELECT m.competition_id, m.role, m.member_id, c.country FROM competition_member m "
		+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id IN ('LIB', 'SUD') "
		+ "AND m.member_kind = 'club' ORDER BY m.member_id;", [])


static func _carry_stubs(iso: String, competition_id: String, rounds: Array,
		dest_by_round: Dictionary, stubs: Array) -> void:
	for round_id in rounds:
		var rid := str(round_id)
		for row in stubs:
			var stub := row as Dictionary
			if str(stub.get("competition_id", "")) != competition_id \
					or str(stub.get("role", "")) != rid or str(stub.get("country", "")) != iso:
				continue
			(dest_by_round[rid] as Array).append(
				_row(competition_id, rid, str(row["member_id"]), "CARRIED OVER"))


static func _recopa_rows(holders: Dictionary) -> Array:
	var out: Array = []
	var lib := str(holders.get("LIB", ""))
	var sud := str(holders.get("SUD", ""))
	if lib != "":
		out.append(_row("REC", "F", lib, "LIB WINNER"))
	if sud != "" and sud != lib:
		out.append(_row("REC", "F", sud, "SUD WINNER"))
	return out


static func _club_country(club_id: String) -> String:
	return PLRepository.shared().club_country(club_id)


static func _row(competition_id: String, round_id: String, club_id: String,
		reason: String) -> Dictionary:
	return {
		"club_id": club_id,
		"competition": competition_id,
		"round": round_id,
		"round_label": LeagueEurope.badge(round_id),
		"reason": reason,
		"provisional": false,
	}


static func _has_rounds(competition_id: String) -> bool:
	return not LeagueConmebol.round_ids(competition_id).is_empty()


static func _write(competition_id: String, round_id: String, clubs: Array) -> int:
	if not LeagueMembership.replace_role(competition_id, round_id, clubs):
		return 0
	return clubs.size()
