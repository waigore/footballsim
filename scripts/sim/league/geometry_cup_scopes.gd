class_name GeometryCupScopes
extends RefCounted


const FIELDS := {
	"GFC": 50, "CZC": 48, "OFC": 64, "PP": 64, "CCO": 36, "CAU": 32, "CEC": 32, "CCH": 32,
	"AUC": 32, "LEVC": 60, "KORC": 32, "SCUP": 52, "SLC": 27, "SC": 64, "ISC": 64,
	"ISSC": 2, "CI": 44,
}
const NO_SUPER_CUP := ["Czechia", "Austria", "Colombia", "Uruguay", "Ecuador", "Chile",
	"Australia", "Japan", "South Korea", "Switzerland"]


static func cup_breaches() -> Array:
	var found: Array = []
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		if LeagueCup.kind(cid) == "supercup" and NO_SUPER_CUP.has(str(row.get("country", ""))):
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
				"%s ships a super cup but %s plays none" % [cid, str(row.get("country", ""))]))
		var rules: Variant = (row as Dictionary).get("rules", {})
		if not (rules is Dictionary):
			continue
		var entrants: Dictionary = (rules as Dictionary).get("entrants", {})
		var rounds := cup_rounds(cid)
		if rounds.is_empty():
			continue
		var seen := {}
		for rnd in rounds.keys():
			for club in (rounds[rnd] as Array):
				var key := str(club)
				if seen.has(key):
					found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
						"%s enters %s twice (%s and %s)" % [key, cid, str(seen[key]), str(rnd)]))
					continue
				seen[key] = str(rnd)
		for rnd in entrants.keys():
			var want := int((entrants as Dictionary)[rnd])
			if want <= 0:
				continue
			var have := (rounds.get(str(rnd), []) as Array).size()
			if have != want:
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
					"%s %s holds %d clubs but the rules say %d" % [cid, str(rnd), have, want]))
		var known := {}
		for club_row in PLDatabase.select_in("SELECT id FROM club WHERE", "id", seen.keys()):
			known[str(club_row["id"])] = true
		for club in seen.keys():
			if not known.has(str(club)):
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
					"%s enters %s but is not a club" % [str(club), cid]))
			if FIELDS.has(cid) and ReserveBTeams.is_filial(str(club)):
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
					"reserve side %s enters %s" % [str(club), cid]))
		if FIELDS.has(cid):
			var total := 0
			for rnd in rounds.keys():
				total += (rounds[rnd] as Array).size()
			if total != int(FIELDS[cid]):
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
					"%s holds %d entrants but its %d-club field says %d"
					% [cid, total, int(FIELDS[cid]), int(FIELDS[cid])]))
	found.append_array(_host_breaches())
	found.append_array(australia_cup_breaches())
	found.append_array(italy_cup_breaches())
	return found


static func italy_cup_breaches() -> Array:
	var found: Array = []
	var rounds := cup_rounds("CI")
	if rounds.is_empty():
		return found
	var preliminary: Array = rounds.get("PR", [])
	if preliminary.size() != 8:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"the Coppa Italia preliminary round holds %d entrants, not 8"
			% preliminary.size()))
	var sb := 0
	var sc3 := 0
	var info := {}
	for row in PLDatabase.select_in(
			"SELECT id, competition_id, reserve_of FROM club WHERE", "id", preliminary):
		info[str(row["id"])] = row
	for raw in preliminary:
		var club := str(raw)
		var row: Dictionary = info.get(club, {})
		if str(row.get("reserve_of", "")) != "":
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
				"reserve side %s enters the Coppa Italia preliminary round" % club))
		var cid := str(row.get("competition_id", ""))
		if cid == "SB":
			sb += 1
		elif cid == "SC3":
			sc3 += 1
		else:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
				"Coppa Italia preliminary entrant %s is not Serie B or Serie C" % club))
	if sb != 4 or sc3 != 4:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"the Coppa Italia preliminary round is not four Serie B plus four Serie C clubs"))
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'CI' AND stub = 1;"):
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"Coppa Italia stub %s remains" % str(row["id"])))
	var total := 0
	for role in rounds.keys():
		total += (rounds[role] as Array).size()
	if total != 44:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"the Coppa Italia holds %d entrants, not 44" % total))
	return found


static func australia_cup_breaches() -> Array:
	var found: Array = []
	var rounds := cup_rounds("AUC")
	if rounds.is_empty():
		return found
	var field: Array = rounds.get("R32", [])
	if field.size() != 32 or rounds.size() != 1:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_AUSTRALIA_CUP,
			"AUC seeds %d clubs over %d rounds, not 32 in the round of 32"
			% [field.size(), rounds.size()]))
	for row in PLDatabase.select_in("SELECT id, country FROM club WHERE", "id", field):
		if str(row.get("country", "")) == "NZL":
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_AUSTRALIA_CUP,
				"New Zealand club %s enters the Australia Cup" % str(row["id"])))
	return found


static func _host_breaches() -> Array:
	var found: Array = []
	for rid in SeasonGeometryConstraints.FAC_EARLY:
		var rule := LeagueCup.round_rule("FAC", rid)
		if rule.is_empty():
			continue
		var host := str(rule.get("host", "draw"))
		if host != "draw":
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_HOST,
				"FA Cup %s is marked %s, but its early rounds keep the first club drawn at home"
				% [rid, host]))
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		var pair := _tier_pair(cid)
		if pair.is_empty():
			continue
		for entry in LeagueCup.rounds(cid):
			var rnd: Dictionary = entry
			var rid := str(rnd.get("id", ""))
			var host := str(rnd.get("host", "draw"))
			for probe in [[pair[0], pair[1]], [pair[1], pair[0]]]:
				var first := str((probe as Array)[0])
				var second := str((probe as Array)[1])
				var order := LeagueCup.host_order(cid, rid, first, second)
				var want := host_home(host, first, second, cid)
				if str(order[0]) != want:
					found.append(SeasonGeometryConstraints.breach(
						SeasonGeometryConstraints.ID_HOST,
						"%s %s hosts %s under its %s rule" % [cid, rid, str(order[0]), host]))
	return found


static func host_home(host: String, first: String, second: String,
		competition_id: String = "") -> String:
	if host == "champion":
		return second if _pool_first(competition_id, second) \
			and not _pool_first(competition_id, first) else first
	if host == "lower_two":
		return second if LeagueCup.tier_of(second) - LeagueCup.tier_of(first) >= 2 else first
	if host != "lower":
		return first
	var tier_first := LeagueCup.tier_of(first)
	var tier_second := LeagueCup.tier_of(second)
	if tier_first == tier_second:
		return first
	return first if tier_first > tier_second else second


static func _pool_first(competition_id: String, club_id: String) -> bool:
	var row: Variant = LeagueCupPools.reading(LeagueSave.current, competition_id).get(club_id, {})
	return row is Dictionary and str((row as Dictionary).get("source", "")).ends_with(" 1ST")


static func _tier_pair(competition_id: String) -> Array:
	var picks: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY member_id;", [competition_id]):
		var club := str(row.get("member_id", ""))
		if club == "" or picks.has(club):
			continue
		if picks.is_empty():
			picks.append(club)
			continue
		if LeagueCup.tier_of(club) != LeagueCup.tier_of(str(picks[0])):
			return [str(picks[0]), club]
	return []


static func cup_rounds(competition_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT role, member_id FROM competition_member "
			+ "WHERE competition_id = ? AND member_kind = 'club' ORDER BY role, member_id;",
			[competition_id]):
		var role := str(row.get("role", ""))
		if role == "" or role.begins_with("drop:"):
			continue
		var cell: Variant = out.get(role, [])
		var list: Array = cell if cell is Array else []
		list.append(str(row.get("member_id", "")))
		out[role] = list
	return out
