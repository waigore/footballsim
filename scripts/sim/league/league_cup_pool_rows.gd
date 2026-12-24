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
	"SPP": {"league": "EKS", "cup": "PP", "role": "F"},
}
const _UEFA := ["UCL", "UEL", "UECL"]
const OPEN := {
	"Germany": {"cup": "DFBP", "super": "DFLS", "steps": [
		["BL", "R1", "TIER"], ["BL2", "R1", "TIER"], ["", "R1", "STUB SLOT"]]},
	"Netherlands": {"cup": "KNVB", "super": "JCS", "steps": [
		["ER", "R1", "TIER"], ["ED", "R1", "TIER"], ["", "R1", "STUB SLOT"]]},
	"France": {"cup": "CDF", "super": "TDC", "steps": [
		["FL2", "R8", "LIGUE 2"], ["", "R8", "STUB SLOT"], ["FL", "R64", "LIGUE 1"]]},
	"Norway": {"cup": "NMC", "super": "", "steps": [
		["ELS", "R1", "ELITESERIEN"], ["OBO", "R1", "OBOS-LIGAEN"], ["", "R1", "STUB SLOT"]]},
	"Poland": {"cup": "PP", "super": "SPP", "steps": [
		["EKS", "R1", "EKSTRAKLASA"], ["PL1", "R1", "I LIGA"], ["", "R1", "STUB SLOT"]]},
	"Australia": {"cup": "AUC", "super": "", "exclude": "NZL", "steps": [
		["ALM", "R32", "A-LEAGUE MEN"], ["", "R32", "STUB SLOT"]]},
}


static func for_country(country: String, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Array:
	if OPEN.has(country):
		return _open(OPEN[country], played_index, winners, runners)
	match country:
		"England":
			return LeagueCupPoolEngland.rows(played_index, winners, runners)
		"Spain":
			return LeagueCupPoolSpain.rows(played_index, winners, runners)
		"Italy":
			return LeagueCupPoolItaly.rows(played_index, winners, runners)
		"Portugal":
			return LeagueCupPoolPortugal.rows(played_index, winners, runners)
		"Belgium":
			return LeagueCupPoolBelgium.rows(played_index, winners, runners)
		"Scotland":
			return LeagueCupPoolScotland.rows(played_index, winners, runners)
		"Turkey":
			return TurkeyCupRows.rows(played_index, winners, runners)
		"Greece":
			return LeagueCupPoolGreece.rows(played_index, winners, runners)
		"Czechia":
			return LeagueCupPoolGreece.stagger(LeagueCupPoolGreece.CZECHIA, played_index)
		"Austria":
			return LeagueCupPoolGreece.stagger(LeagueCupPoolGreece.AUSTRIA, played_index)
		"Japan":
			return LeagueCupPoolJapan.rows(played_index)
		"South Korea":
			return LeagueCupPoolKorea.rows(played_index)
	return []


static func _open(spec: Dictionary, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Array:
	var cup := str(spec["cup"])
	var rows: Array = []
	for step in spec["steps"]:
		var league_id := str(step[0])
		var clubs: Array = stubs(cup) if league_id == "" \
			else tier(league_id, played_index, str(spec.get("exclude", "")))
		for club_id in clubs:
			rows.append(row(cup, club_id, str(step[1]), str(step[2])))
	rows.append_array(pair(str(spec["super"]), played_index, winners, runners))
	return rows


static func resolve_league(league_id: String) -> String:
	if CustomCompetitionSchema.custom_id(league_id) != "":
		return league_id
	for raw in LeaguePyramidLinks.links():
		var link: Dictionary = raw if raw is Dictionary else {}
		if str(link.get("mode", "")) == "replace_tier" \
				and str(link.get("replaces", "")) == league_id:
			return str(link.get("competition_id", league_id))
	return league_id


static func places(played_index: int, league_id: String) -> Array:
	var out: Array = []
	for row in SeasonArchive.table(played_index, resolve_league(league_id)):
		out.append(str(row["club_id"]))
	return out


static func pair(competition_id: String, played_index: int, winners: Dictionary,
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
		row(competition_id, champion, role, "%s 1ST" % str(spec["league"])),
		row(competition_id, other, role, source),
	]


static func supercup_rows(competition_id: String, league_id: String, league_label: String,
		cup_id: String, cup_label: String, played_index: int, winners: Dictionary,
		runners: Dictionary, label_empty_slot: bool = false) -> Array:
	var table := places(played_index, league_id)
	if table.is_empty():
		return []
	var sources: Array = ["%s 1ST" % league_label, "%s 2ND" % league_label,
		"%s WINNER" % cup_label, "%s RUNNER-UP" % cup_label]
	var clubs: Array = [
		str(table[0]) if table.size() > 0 else "",
		str(table[1]) if table.size() > 1 else "",
		str(winners.get(cup_id, "")),
		str(runners.get(cup_id, "")),
	]
	var slots: Array = [null, null, null, null]
	var used := {}
	for i in range(sources.size()):
		var club_id := str(clubs[i])
		if club_id != "" and not used.has(club_id):
			used[club_id] = true
			slots[i] = row(competition_id, club_id, "SF", str(sources[i]))
	var cursor := 0
	for i in range(sources.size()):
		if slots[i] != null:
			continue
		while cursor < table.size() and used.has(str(table[cursor])):
			cursor += 1
		if cursor >= table.size():
			break
		var fallback := str(table[cursor])
		cursor += 1
		used[fallback] = true
		var source := str(sources[i])
		if label_empty_slot or str(clubs[i]) != "":
			var label := "%s %s" % [league_label, LeagueEuropeEntries.ordinal(cursor)]
			source = "%s · %s" % [source, label]
		slots[i] = row(competition_id, fallback, "SF", source)
	var rows: Array = []
	for slot in slots:
		if slot != null:
			rows.append(slot)
	return rows


static func tier(league_id: String, played_index: int, exclude := "") -> Array:
	var present := {}
	var resolved := resolve_league(league_id)
	for entry in PLDatabase.rows(
			"SELECT DISTINCT c.id, c.name, c.country FROM club c WHERE c.stub = 0 "
			+ "AND (c.competition_id = ? OR EXISTS (SELECT 1 FROM competition_member m "
			+ "WHERE m.competition_id = ? AND m.member_kind = 'club' "
			+ "AND m.role = 'member' AND m.member_id = c.id));",
			[resolved, resolved]):
		if exclude != "" and str(entry.get("country", "")) == exclude:
			continue
		present[str(entry["id"])] = str(entry["name"])
	var out: Array = []
	for club_id in places(played_index, league_id):
		if present.has(club_id):
			out.append(club_id)
			present.erase(club_id)
	var rest: Array = present.keys()
	rest.sort_custom(func(a, b): return str(present[a]) < str(present[b]))
	out.append_array(rest)
	return out


static func stubs(cup_id: String) -> Array:
	var out: Array = []
	for entry in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 1 ORDER BY id;", [cup_id]):
		out.append(str(entry["id"]))
	return out


static func head(clubs: Array, count: int) -> Dictionary:
	var out := {}
	for i in range(mini(count, clubs.size())):
		out[str(clubs[i])] = true
	return out


static func tail(clubs: Array, count: int) -> Dictionary:
	var out := {}
	var start := maxi(0, clubs.size() - count)
	for i in range(start, clubs.size()):
		out[str(clubs[i])] = true
	return out


static func filled_to(seed: Array, clubs: Array, need: int) -> Dictionary:
	var out := {}
	for club_id in seed:
		out[str(club_id)] = true
	for club_id in clubs:
		if out.size() >= need:
			break
		out[str(club_id)] = true
	return out


static func uefa_entrants(association: String) -> Array:
	var out: Array = []
	for entry in PLDatabase.select_in(
			"SELECT member_id FROM competition_member WHERE", "competition_id", _UEFA,
			" AND member_kind = 'club' AND role NOT LIKE 'drop:%';"):
		var club_id := str(entry.get("member_id", ""))
		if LeagueUefa.association_of(club_id) != association:
			continue
		if not out.has(club_id):
			out.append(club_id)
	return out


static func row(comp: String, club: String, role: String, source: String) -> Dictionary:
	return {"comp": comp, "club": club, "role": role, "source": source}
