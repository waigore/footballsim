class_name LeagueGroups
extends RefCounted


static func grouped(rules: Dictionary) -> bool:
	return int(rules.get("groups", 1)) > 1


static func letters(count: int) -> Array:
	var out: Array = []
	for i in range(count):
		out.append(char(65 + (i % 26)))
	return out


static func split(clubs: Array, count: int) -> Array:
	var groups: Array = []
	for i in range(count):
		groups.append([])
	if clubs.is_empty():
		return groups
	var per := int(ceil(float(clubs.size()) / float(maxi(count, 1))))
	for i in range(clubs.size()):
		var slot := mini(int(i / per), count - 1)
		(groups[slot] as Array).append(str(clubs[i]))
	return groups


static func groups_of(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT group_id FROM group_member WHERE competition_id = ? "
			+ "ORDER BY group_id;", [competition_id]):
		out.append(str(row["group_id"]))
	return out


static func members(competition_id: String, group_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM group_member WHERE competition_id = ? AND group_id = ? "
			+ "ORDER BY club_id;", [competition_id, group_id]):
		out.append(str(row["club_id"]))
	return out


static func group_of(competition_id: String, club_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT group_id FROM group_member WHERE competition_id = ? AND club_id = ?;",
		[competition_id, club_id])
	return str(row.get("group_id", ""))


static func installed(competition_id: String) -> bool:
	return not groups_of(competition_id).is_empty()


static func build(competition_id: String, rules: Dictionary, seed: int) -> Dictionary:
	var clubs := TeamData.team_ids(competition_id)
	var count := maxi(int(rules.get("groups", 1)), 1)
	var split := split(clubs, count)
	var letter_of := letters(count)
	var fixtures: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var start := str(rules.get("season_start", "2026-08-21"))
	var end := str(rules.get("season_end", "2027-05-30"))
	var midweek := int(rules.get("midweek_matchdays", 6))
	for g in range(count):
		var ids: Array = (split[g] as Array).duplicate()
		_shuffle(ids, rng)
		var pairs := FixtureCalendar.pairings(ids)
		var rounds: Array = pairs.duplicate(true)
		for pair in pairs:
			var mirrored: Array = []
			for seat in pair:
				mirrored.append([str((seat as Array)[1]), str((seat as Array)[0])])
			rounds.append(mirrored)
		var dates := FixtureCalendar.round_dates(start, end, rounds.size(), midweek)
		for r in range(rounds.size()):
			var round_pairs: Array = rounds[r]
			var date: String = dates[mini(r, dates.size() - 1)]
			for k in range(round_pairs.size()):
				var match: Array = round_pairs[k]
				fixtures.append({
					"id": "%s-%s-%02d-%d" % [competition_id.to_lower(), letter_of[g], r + 1, k],
					"matchday": r + 1,
					"kickoff": date,
					"kickoff_time": str(FixtureCalendar.KICKOFF_TIMES[k % FixtureCalendar.KICKOFF_TIMES.size()]),
					"home": str(match[0]), "away": str(match[1]),
				})
	fixtures.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a["kickoff"]) != str(b["kickoff"]):
			return str(a["kickoff"]) < str(b["kickoff"])
		return str(a["id"]) < str(b["id"]))
	return {"groups": split, "fixtures": fixtures}


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp


static func table(competition_id: String, group_id: String) -> Array:
	var acc := {}
	var names := {}
	for row in PLDatabase.rows("SELECT id, name, reserve_of FROM club;", []):
		names[str(row["id"])] = {"name": str(row["name"]),
			"filial": str(row.get("reserve_of", "")) != ""}
	for club_id in members(competition_id, group_id):
		acc[club_id] = {"club_id": club_id, "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0}
	for row in PLDatabase.rows(
			"SELECT club_id, played, won, drawn, lost, gf, ga, points FROM league_table "
			+ "WHERE competition_id = ?;", [competition_id]):
		var club_id := str(row["club_id"])
		if not acc.has(club_id):
			continue
		var s: Dictionary = acc[club_id]
		for key in ["played", "won", "drawn", "lost", "gf", "ga", "points"]:
			s[key] = int(row.get(key, 0))
	var rows: Array = acc.values()
	for row in rows:
		var info: Dictionary = names.get(str((row as Dictionary)["club_id"]), {})
		(row as Dictionary)["club_name"] = str(info.get("name", ""))
		(row as Dictionary)["filial"] = bool(info.get("filial", false))
		(row as Dictionary)["group"] = group_id
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		var gd_a := int(a["gf"]) - int(a["ga"])
		var gd_b := int(b["gf"]) - int(b["ga"])
		if gd_a != gd_b:
			return gd_a > gd_b
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		return str(a["club_id"]) < str(b["club_id"]))
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


static func all_tables(competition_id: String) -> Dictionary:
	var out := {}
	for group_id in groups_of(competition_id):
		out[str(group_id)] = table(competition_id, str(group_id))
	return out


static func ranked(competition_id: String) -> Array:
	var out: Array = []
	for group_id in groups_of(competition_id):
		out.append_array(table(competition_id, str(group_id)))
	return out
