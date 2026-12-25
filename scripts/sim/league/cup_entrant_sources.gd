class_name CupEntrantSources
extends RefCounted


const KEY := "entrant_sources"


static func sources(cup_id: String, rules: Dictionary = {}) -> Array:
	var held := rules if not rules.is_empty() else CompetitionRules.rules(cup_id)
	var raw: Variant = held.get(KEY, [])
	return raw if raw is Array else []


static func owns(cup_id: String) -> bool:
	return not sources(cup_id).is_empty()


static func leagues_of(source: Dictionary) -> Array:
	match str(source.get("kind", "")):
		"all_of_league":
			var raw: Variant = source.get("competitions", [])
			return (raw as Array).map(func(cid): return str(cid)) if raw is Array else []
		"top_n_of_league":
			return [str(source.get("competition", ""))]
		"tier_range":
			var chain: Array = LeaguePyramidLinks.chains().get(str(source.get("country", "")), [])
			return chain.slice(int(source.get("from", 1)) - 1, int(source.get("to", 0)))
		"cup_winner":
			var fallback: Variant = source.get("fallback", {})
			return [str((fallback as Dictionary).get("competition", ""))] \
				if fallback is Dictionary else []
	return []


static func active(actives: Array, cup_id: String, rules: Dictionary = {}) -> bool:
	var named := false
	for source in sources(cup_id, rules):
		for league_id in leagues_of(source):
			named = true
			if actives.has(_resolve(str(league_id))):
				return true
	return not named and not sources(cup_id, rules).is_empty()


static func rows(cup_id: String, played_index: int, winners: Dictionary,
		rules: Dictionary = {}) -> Array:
	var taken := {}
	var out: Array = []
	for raw in sources(cup_id, rules):
		var source: Dictionary = raw if raw is Dictionary else {}
		var need := 1 if str(source.get("kind", "")) == "cup_winner" else -1
		for club_id in clubs_of(source, played_index, winners):
			if need == 0:
				break
			if taken.has(str(club_id)) or str(club_id) == "":
				continue
			taken[str(club_id)] = true
			need -= 1 if need > 0 else 0
			out.append(LeagueCupPoolRows.row(cup_id, str(club_id), str(source.get("round", "")),
				label(source)))
	return out


static func clubs_of(source: Dictionary, played_index: int, winners: Dictionary) -> Array:
	var out: Array = []
	match str(source.get("kind", "")):
		"all_of_league", "tier_range":
			for league_id in leagues_of(source):
				out.append_array(_tier(str(league_id), played_index))
		"top_n_of_league":
			out = _tier(str(source.get("competition", "")), played_index) \
				.slice(0, int(source.get("n", 0)))
		"explicit_clubs":
			var raw: Variant = source.get("clubs", [])
			out = (raw as Array).map(func(club): return str(club)) if raw is Array else []
		"cup_winner":
			out = _winners(source, played_index, winners)
		"stub_pool":
			for row in PLDatabase.rows("SELECT id FROM club WHERE stub = 1 AND country = ? "
					+ "ORDER BY rowid LIMIT ?;", [str(source.get("nation", "")),
					int(source.get("count", 0))]):
				out.append(str(row["id"]))
	return out


static func label(source: Dictionary) -> String:
	match str(source.get("kind", "")):
		"top_n_of_league":
			return "%s TOP %d" % [str(source.get("competition", "")), int(source.get("n", 0))]
		"cup_winner":
			return "%s WINNER" % str(source.get("competition", ""))
		"stub_pool":
			return "STUB SLOT"
		"explicit_clubs":
			return "INVITED"
	return "TIER"


static func _winners(source: Dictionary, played_index: int, winners: Dictionary) -> Array:
	var out: Array = []
	var winner := str(winners.get(str(source.get("competition", "")), ""))
	if winner != "":
		out.append(winner)
	var fallback: Variant = source.get("fallback", {})
	if not fallback is Dictionary:
		return out
	var table := _tier(str((fallback as Dictionary).get("competition", "")), played_index)
	out.append_array(table.slice(maxi(int((fallback as Dictionary).get("rank", 1)) - 1, 0)))
	return out


static func _resolve(league_id: String) -> String:
	if CustomCompetitionSchema.custom_id(league_id) != "":
		return league_id
	for raw in LeaguePyramidLinks.links():
		var link: Dictionary = raw if raw is Dictionary else {}
		if str(link.get("mode", "")) == "replace_tier" \
				and str(link.get("replaces", "")) == league_id:
			return str(link.get("competition_id", league_id))
	return league_id


static func _tier(league_id: String, played_index: int) -> Array:
	var resolved := _resolve(league_id)
	if CustomCompetitionSchema.custom_id(resolved) == "":
		return LeagueCupPoolRows.tier(resolved, played_index)
	var present := {}
	var names := {}
	for row in PLDatabase.rows("SELECT DISTINCT c.id, c.name FROM club c WHERE c.stub = 0 "
			+ "AND (c.competition_id = ? OR EXISTS (SELECT 1 FROM competition_member m "
			+ "WHERE m.competition_id = ? AND m.member_kind = 'club' AND m.role = 'member' "
			+ "AND m.member_id = c.id));", [resolved, resolved]):
		present[str(row["id"])] = true
		names[str(row["id"])] = str(row["name"])
	var out: Array = []
	for row in SeasonArchive.table(played_index, resolved):
		var club_id := str(row["club_id"])
		if present.has(club_id) and not out.has(club_id):
			out.append(club_id)
	var rest: Array = []
	for club_id in present:
		if not out.has(club_id):
			rest.append(club_id)
	rest.sort_custom(func(a, b): return str(names[a]) < str(names[b]))
	out.append_array(rest)
	return out
