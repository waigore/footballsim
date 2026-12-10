class_name AvailabilityLedgerScopes
extends RefCounted


static func ban_breaches(club_id: String) -> Array:
	var found: Array = []
	var ledger := rows(club_id)
	var actual := {}
	for row in ledger:
		if str(row.get("kind", "")) != AvailabilityConstraints.KIND_SUSPENSION:
			continue
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		if not is_known_competition(competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SCOPED_BAN,
				"%s's ban names no known competition (%s)" % [player_id, competition]))
			continue
		if not unavailable(club, competition, actual).has(player_id):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SCOPED_BAN,
				"%s's %s ban does not apply in %s" % [player_id, competition, competition]))
		for other in _competition_ids():
			if str(other) == competition:
				continue
			if not unavailable(club, str(other), actual).has(player_id):
				continue
			if _covered_elsewhere(ledger, player_id, str(other)):
				continue
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SCOPED_BAN,
				"%s's %s ban leaks into %s" % [player_id, competition, str(other)]))
	return found


static func injury_row_breaches() -> Array:
	var found: Array = []
	var per_player := {}
	for row in rows(""):
		if str(row.get("kind", "")) != AvailabilityConstraints.KIND_INJURY:
			continue
		var player_id := str(row.get("player_id", ""))
		per_player[player_id] = int(per_player.get(player_id, 0)) + 1
		var rate := float(row.get("rate", 1.0))
		if rate < SeasonAvailability.RATE_MIN or rate > SeasonAvailability.RATE_MAX:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_INJURY_ROW,
				"%s's injury rate %.2f sits outside %.2f-%.2f"
				% [player_id, rate, SeasonAvailability.RATE_MIN, SeasonAvailability.RATE_MAX]))
	for player_id in per_player:
		if int(per_player[player_id]) <= 1:
			continue
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_INJURY_ROW,
			"%s holds %d stored injury rows" % [str(player_id), int(per_player[player_id])]))
	return found


static func injury_breaches(club_id: String) -> Array:
	var found: Array = []
	var actual := {}
	for row in rows(club_id):
		if str(row.get("kind", "")) != AvailabilityConstraints.KIND_INJURY:
			continue
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		if competition != "":
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BODY_INJURY,
				"%s's injury is scoped to %s, not the body" % [player_id, competition]))
		if int(row.get("days_left", 0)) <= 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BODY_INJURY,
				"%s's injury has no days left but is still listed" % player_id))
		for other in _competition_ids():
			if unavailable(club, str(other), actual).has(player_id):
				continue
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BODY_INJURY,
				"%s's injury does not apply in %s" % [player_id, str(other)]))
			break
	return found


static func out_breaches(club_id: String) -> Array:
	var found: Array = []
	if club_id == "":
		return found
	var competition := PLRepository.competition_of(club_id)
	if competition == "":
		return found
	var expected := {}
	for row in rows(club_id):
		var kind := str(row.get("kind", ""))
		var row_competition := str(row.get("competition_id", ""))
		if kind != AvailabilityConstraints.KIND_INJURY and not (
				kind == AvailabilityConstraints.KIND_SUSPENSION and row_competition == competition):
			continue
		expected[_row_key(row)] = true
	var listed := {}
	for absence in SeasonAvailability.absences(club_id, competition):
		var key := "%s|%s|%s" % [str(absence.get("player_id", "")),
			str(absence.get("kind", "")), str(absence.get("competition_id", ""))]
		if not expected.has(key):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_OUT_LIST,
				"%s lists %s as out for %s but no row applies"
				% [club_id, str(absence.get("player_id", "")), competition]))
		listed[key] = true
	for key in expected:
		if listed.has(key):
			continue
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_OUT_LIST,
			"%s omits an applicable %s absence (%s)" % [club_id, competition, str(key)]))
	return found


static func settle_breaches() -> Array:
	var found: Array = []
	for row in rows(""):
		found.append_array(_settle_row(row))
	for row in PLDatabase.rows("SELECT * FROM league_discipline;"):
		var player_id := str(row.get("player_id", ""))
		var competition := str(row.get("competition_id", ""))
		if not is_known_competition(competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's yellow tally names no known competition (%s)" % [player_id, competition]))
		if int(row.get("yellows", 0)) < 0 or int(row.get("yellow_mark", 0)) < 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's yellow tally is negative" % player_id))
	return found


static func _settle_row(row: Dictionary) -> Array:
	var found: Array = []
	var player_id := str(row.get("player_id", ""))
	var club := str(row.get("club_id", ""))
	var kind := str(row.get("kind", ""))
	var competition := str(row.get("competition_id", ""))
	var days := int(row.get("days_left", 0))
	var matches := int(row.get("matches_left", 0))
	if player_id == "" or club == "":
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
			"an absence row has no player or club"))
		return found
	if PLDatabase.row("SELECT 1 AS n FROM player WHERE id = ?;", [player_id]).is_empty():
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
			"%s is not a player" % player_id))
	if PLDatabase.row("SELECT 1 AS n FROM club WHERE id = ?;", [club]).is_empty():
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
			"%s is not a club" % club))
	if kind == AvailabilityConstraints.KIND_INJURY:
		if competition != "":
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's injury is scoped to %s" % [player_id, competition]))
		if matches != 0 or days <= 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's injury is not a positive day count with no matches (%d/%d)"
				% [player_id, days, matches]))
	elif kind == AvailabilityConstraints.KIND_SUSPENSION:
		if not is_known_competition(competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's suspension names no known competition (%s)" % [player_id, competition]))
		if matches <= 0 or days != 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's suspension is not a positive match count with no days (%d/%d)"
				% [player_id, matches, days]))
	else:
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
			"%s's absence kind %s is unknown" % [player_id, kind]))
	return found


static func rows(club_id: String = "") -> Array:
	var sql := "SELECT * FROM league_absence"
	var bindings: Array = []
	if club_id != "":
		sql += " WHERE club_id = ?"
		bindings.append(club_id)
	return PLDatabase.rows(sql + " ORDER BY club_id, player_id, competition_id;", bindings)


static func _row_key(row: Dictionary) -> String:
	return "%s|%s|%s" % [str(row.get("player_id", "")), str(row.get("kind", "")),
		str(row.get("competition_id", ""))]


static func _covered_elsewhere(rows: Array, player_id: String, competition_id: String) -> bool:
	for row in rows:
		if str(row.get("player_id", "")) != player_id:
			continue
		if str(row.get("kind", "")) == AvailabilityConstraints.KIND_INJURY:
			return true
		if str(row.get("kind", "")) == AvailabilityConstraints.KIND_SUSPENSION \
				and str(row.get("competition_id", "")) == competition_id:
			return true
	return false


static func _competition_ids() -> Array:
	var out: Array = []
	for row in PLRepository.shared().competitions():
		var cid := str(row.get("id", ""))
		if cid != "" and not out.has(cid):
			out.append(cid)
	if out.is_empty():
		out.append_array(LeagueTiers.order())
		out.append_array(LeagueUefa.IDS)
	return out


static func is_known_competition(competition_id: String) -> bool:
	if competition_id == "":
		return false
	return not PLRepository.shared().competition(competition_id).is_empty()


static func unavailable(club_id: String, competition_id: String,
		cache: Dictionary) -> Dictionary:
	var key := "%s|%s" % [club_id, competition_id]
	if not cache.has(key):
		cache[key] = SeasonAvailability.unavailable(club_id, competition_id)
	return cache[key]
