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
	out.append_array(_forced_ties())
	out.append_array(_stale_season())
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


static func _forced_ties() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM deal WHERE reason = ? AND state IN ('failed', 'blocked', "
			+ "'withdrawn') ORDER BY id LIMIT 400;", [CupTied.REASON]):
		out.append(ConstraintCommon.breach("C-ELIG-08",
			"the market refused a deal for cup-tied", str(row.get("id", ""))))
	for row in PLDatabase.rows(
			"SELECT id, player_id, to_club_id FROM deal WHERE state = 'signed' "
			+ "AND god = 'force' ORDER BY id LIMIT 200;"):
		var player_id := str(row.get("player_id", ""))
		var buyer := str(row.get("to_club_id", ""))
		for cup in _buyer_cups(buyer):
			if not CupTied.barred(player_id, cup, buyer):
				continue
			if not _excluded(buyer, cup, player_id):
				out.append(ConstraintCommon.breach("C-ELIG-08",
					"the XI can field a cup-tied player under force",
					str(row.get("id", ""))))
	return out


static func _buyer_cups(club_id: String) -> Array:
	var out: Array = []
	if club_id == "":
		return out
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM competition_member "
			+ "WHERE member_kind = 'club' AND member_id = ?;", [club_id]):
		var competition_id := str(row.get("competition_id", ""))
		if CupTied.family_of(competition_id) != "":
			out.append(competition_id)
	return out


static func _excluded(club_id: String, competition_id: String, player_id: String) -> bool:
	if not MarketRegistration.ineligible_ids(club_id, competition_id).has(player_id):
		return false
	return not MarketRegistration.selectable(player_id, competition_id)


static func _stale_season() -> Array:
	var out: Array = []
	var start := _season_start()
	if start == "":
		return out
	for row in PLDatabase.rows(
			"SELECT DISTINCT e.player_id, f.competition_id FROM match_event e "
			+ "JOIN league_fixture f ON f.id = e.fixture_id "
			+ "WHERE e.kind = ? AND f.kickoff < ? LIMIT 4000;", [CupTied.APPEARANCE, start]):
		var competition_id := str(row.get("competition_id", ""))
		if CupTied.family_of(competition_id) == "":
			continue
		var player_id := str(row.get("player_id", ""))
		if not CupTied.barred(player_id, competition_id):
			continue
		out.append(ConstraintCommon.breach("C-ELIG-09",
			"a cup-tie from an earlier season still bars", player_id))
	return out


static func _season_start() -> String:
	if LeagueSave.current == null:
		return ""
	var start := ""
	for raw in LeagueSave.current.rules_by.values():
		if not raw is Dictionary:
			continue
		var day := str((raw as Dictionary).get("season_start", ""))
		if day == "":
			continue
		if start == "" or day < start:
			start = day
	return start
