class_name LeagueGeometryScopes
extends RefCounted


static func active_leagues() -> Array:
	var out: Array = []
	var known := LeagueTiers.order()
	for row in PLDatabase.rows(
			"SELECT competition_id FROM save_competition WHERE active = 1 "
			+ "ORDER BY position, competition_id;"):
		var cid := str(row.get("competition_id", ""))
		if known.has(cid) and not out.has(cid):
			out.append(cid)
	if not out.is_empty():
		return out
	for cid in known:
		if clubs_in(str(cid)) > 0:
			out.append(str(cid))
	return out


static func clubs_in(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[competition_id]).get("n", 0))


static func membership_breaches() -> Array:
	var found: Array = []
	for cid in active_leagues():
		var rules := LeagueRules.read(str(cid))
		var want := int(rules.get("clubs", 0)) * maxi(int(rules.get("groups", 1)), 1)
		if want <= 0:
			continue
		var have := clubs_in(str(cid))
		if have != want:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_MEMBERSHIP,
				"%s holds %d clubs but the rules say %d" % [str(cid), have, want]))
		if LeagueGroups.grouped(rules):
			var want_groups := maxi(int(rules.get("groups", 1)), 1)
			var groups := LeagueGroups.groups_of(str(cid))
			if groups.size() != want_groups:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_MEMBERSHIP,
					"%s holds %d groups but the rules say %d"
					% [str(cid), groups.size(), want_groups]))
			for group in groups:
				var held := LeagueGroups.members(str(cid), str(group)).size()
				if held != int(rules.get("clubs", 0)):
					found.append(SeasonGeometryConstraints.breach(
						SeasonGeometryConstraints.ID_MEMBERSHIP,
						"%s group %s holds %d clubs but the rules say %d"
						% [str(cid), str(group), held, int(rules.get("clubs", 0))]))
	var known := {}
	for cid in LeagueTiers.order():
		known[str(cid)] = true
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		var comp := str(row.get("competition_id", ""))
		if not known.has(comp):
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_DEEPEST,
				"%s sits in %s, outside every league tier" % [str(row.get("id", "")), comp]))
	return found
