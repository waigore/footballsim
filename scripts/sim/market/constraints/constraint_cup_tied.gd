class_name ConstraintCupTied
extends RefCounted


static func ids() -> Array:
	return [
		"C-ELIG-02", "C-ELIG-03", "C-ELIG-04", "C-ELIG-05", "C-ELIG-06",
		"C-ELIG-07", "C-ELIG-08", "C-ELIG-09",
	]


static func check(_ctx: Dictionary) -> Array:
	var out: Array = []
	if not CupTied.available():
		return out
	out.append_array(_appearance_integrity())
	out.append_array(_club_counts())
	out.append_array(_selection_filter())
	return out


static func _appearance_integrity() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT e.player_id, e.club_id, f.competition_id, f.home_club_id, f.away_club_id "
			+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
			+ "WHERE e.kind = ? LIMIT 4000;", [CupTied.APPEARANCE]):
		var club := str(row.get("club_id", ""))
		if club != str(row.get("home_club_id", "")) \
				and club != str(row.get("away_club_id", "")):
			out.append(ConstraintCommon.breach("C-ELIG-03",
				"an appearance names a club that did not play the fixture", club))
		var competition_id := str(row.get("competition_id", ""))
		var family := CupTied.family_of(competition_id)
		if family == "":
			out.append(ConstraintCommon.breach("C-ELIG-02",
				"a match outside a cup recorded a cup-tied appearance", competition_id))
	return out


static func _club_counts() -> Array:
	var out: Array = []
	var grouped := {}
	for row in PLDatabase.rows(
			"SELECT e.player_id, e.club_id, f.competition_id, f.stage "
			+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
			+ "WHERE e.kind = ? ORDER BY f.kickoff, f.id LIMIT 4000;", [CupTied.APPEARANCE]):
		var family := CupTied.family_of(str(row.get("competition_id", "")))
		if family == "":
			continue
		var key := "%s|%s" % [str(row.get("player_id", "")), family]
		if not grouped.has(key):
			grouped[key] = {"family": family, "clubs": {}, "stages": {}, "player": key}
		var entry: Dictionary = grouped[key]
		(entry["clubs"] as Dictionary)[str(row.get("club_id", ""))] = true
		var stage := str(row.get("stage", ""))
		if not (entry["stages"] as Dictionary).has(stage):
			(entry["stages"] as Dictionary)[stage] = {}
		((entry["stages"] as Dictionary)[stage] as Dictionary)[str(row.get("club_id", ""))] = true
	for key in grouped:
		var entry: Dictionary = grouped[key]
		var family := str(entry.get("family", ""))
		var clubs: Dictionary = entry["clubs"]
		if family == CupTied.POOL:
			for stage in (entry["stages"] as Dictionary):
				if ((entry["stages"] as Dictionary)[stage] as Dictionary).size() > 1:
					out.append(ConstraintCommon.breach("C-ELIG-06",
						"two clubs fielded in the same UEFA stage %s" % str(stage), str(key)))
			continue
		if clubs.size() > 2:
			var id := "C-ELIG-05" if family == CupTied.EFL else "C-ELIG-04"
			out.append(ConstraintCommon.breach(id,
				"a third club appeared in %s" % family, str(key)))
		if family == CupTied.EFL:
			var sf: Dictionary = (entry["stages"] as Dictionary).get("SF", {})
			if sf.size() > 1:
				out.append(ConstraintCommon.breach("C-ELIG-05",
					"two clubs appeared in the EFL semi-finals", str(key)))
	return out


static func _selection_filter() -> Array:
	var out: Array = []
	if not MarketRegistration.available():
		return out
	for row in PLDatabase.rows(
			"SELECT r.player_id, r.competition_id, r.club_id "
			+ "FROM player_registration r WHERE r.state NOT IN ('ineligible', 'pending', 'unlisted') "
			+ "AND r.competition_id IN (SELECT id FROM competition) LIMIT 4000;"):
		var competition_id := str(row.get("competition_id", ""))
		if CupTied.family_of(competition_id) == "":
			continue
		var player_id := str(row.get("player_id", ""))
		if CupTied.barred(player_id, competition_id, str(row.get("club_id", ""))) \
				and MarketRegistration.selectable(player_id, competition_id):
			out.append(ConstraintCommon.breach("C-ELIG-07",
				"a cup-tied player reads selectable", competition_id))
	return out
