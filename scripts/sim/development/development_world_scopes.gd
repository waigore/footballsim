class_name DevelopmentWorldScopes
extends RefCounted


static func shapes() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT d.player_id, d.peak_age, p.role FROM player_development d "
			+ "JOIN player p ON p.id = d.player_id;"):
		var peak := float(row.get("peak_age", 0.0))
		var keeper := str(row.get("role", "")) == "GK"
		var low := 25.0 if keeper else 23.0
		var high := 35.0 if keeper else 33.0
		if peak < low or peak > high:
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_SHAPE,
				"%s has peak age %f" % [str(row.get("player_id", "")), peak]))
	for row in PLDatabase.rows("SELECT club_id, facilities, coaching, mentoring FROM club_academy;"):
		for axis in ["facilities", "coaching", "mentoring"]:
			var grade := int(row.get(axis, 0))
			if grade < 1 or grade > 5:
				found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_SHAPE,
					"%s has %s at %d" % [str(row.get("club_id", "")), axis, grade]))
	for key in DevelopmentConstraints.SUB_KEYS:
		if DevelopmentFamilies.family_of(key) == "":
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_SHAPE,
				"%s maps to no family" % key))
	if DevelopmentFamilies.keys().size() != DevelopmentConstraints.SUB_KEYS.size():
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_SHAPE,
			"the family partition is not thirty-four sub-stats"))
	return found


static func isolations() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.squad FROM player p WHERE p.roster = 'academy';"):
		var id := str(row.get("id", ""))
		var club_id := str(row.get("club_id", ""))
		if str(row.get("squad", "")) != "academy":
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ISOLATION,
				"%s is academy on squad %s" % [id, str(row.get("squad", ""))]))
		if not PLDatabase.row(
				"SELECT player_id FROM player_registration WHERE player_id = ? "
				+ "AND state <> 'closed';", [id]).is_empty():
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ISOLATION,
				"%s holds a senior registration" % id))
		if not PLDatabase.row(
				"SELECT player_id FROM player_contract WHERE player_id = ? AND status = 'active';",
				[id]).is_empty():
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ISOLATION,
				"%s holds a senior contract" % id))
		if not PLDatabase.row(
				"SELECT id FROM player WHERE id = ? AND squad = 'starters';", [id]).is_empty():
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ISOLATION,
				"%s sits in the starting XI" % id))
		if club_id == "":
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ISOLATION,
				"%s is an unattached academy player" % id))
	for row in PLDatabase.rows(
			"SELECT r.player_id FROM player_registration r JOIN player p ON p.id = r.player_id "
			+ "WHERE p.roster = 'academy' AND r.u21_exempt = 0;"):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_ISOLATION,
			"%s counts against the 25" % str(row.get("player_id", ""))))
	return found


static func intakes() -> Array:
	var found: Array = []
	var has_full := LeagueSaveSchema.columns("player").has("full_name")
	var extra := "p.full_name, " if has_full else ""
	var select: String = "SELECT p.id, p.club_id, p.roster, p.homegrown_club_id, p.name, " \
		+ "p.nationality, " + extra \
		+ "d.player_id AS dev FROM player p " \
		+ "LEFT JOIN player_development d ON d.player_id = p.id " \
		+ "WHERE p.id LIKE 'Y%-%';"
	var managers := {}
	for row in PLDatabase.rows(select):
		var id := str(row.get("id", ""))
		if str(row.get("roster", "")) != "academy":
			continue
		if row.get("dev") == null or str(row.get("dev", "")) == "":
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
				"%s carries no development row" % id))
		if str(row.get("homegrown_club_id", "")) != str(row.get("club_id", "")):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
				"%s is not homegrown at his club" % id))
		if not PLDatabase.row(
				"SELECT player_id FROM player_registration WHERE player_id = ?;",
				[id]).is_empty():
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
				"%s took a senior registration" % id))
		if has_full:
			found.append_array(_intake_name_problems(row, managers))
	var samples := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE roster = 'academy' "
		+ "AND id NOT LIKE 'Y%-%';").get("n", 0))
	if samples > 0:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
			"%d academy rows did not come from intake" % samples))
	return found


static func _intake_name_problems(row: Dictionary, managers: Dictionary) -> Array:
	var found: Array = []
	var id := str(row.get("id", ""))
	var club_id := str(row.get("club_id", ""))
	var player_name := str(row.get("name", ""))
	var full_name := str(row.get("full_name", ""))
	var nationality := str(row.get("nationality", ""))
	if player_name == "" or player_name.length() > PlayerNameRules.NAME_CAP:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
			"%s carries no valid display name" % id))
	if full_name == "" or full_name.length() > PlayerNameRules.FULL_CAP \
			or full_name == player_name:
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
			"%s carries no valid full name" % id))
	if not PlayerNameGen.pair_valid_for_pool(player_name, full_name, nationality):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
			"%s name pair does not fit its nationality pool" % id))
	if not managers.has(club_id):
		managers[club_id] = JobPeople.club_names(club_id)
	var manager_names: Array = managers[club_id]
	if JobPeople.clashes(player_name, manager_names) \
			or JobPeople.clashes(full_name, manager_names):
		found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
			"%s clashes with his club manager's name" % id))
	return found


static func promotion_shapes() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id FROM player p WHERE p.roster = 'senior';"):
		var id := str(row.get("id", ""))
		if not PLDatabase.row(
				"SELECT player_id FROM player_contract WHERE player_id = ? AND status = 'active';",
				[id]).is_empty():
			continue
		if str(row.get("club_id", "")) == "":
			continue
		if id.begins_with("Y"):
			found.append(DevelopmentConstraints.breach(DevelopmentConstraints.ID_INTAKE,
				"%s is a contracted-less intake youth" % id))
	return found
