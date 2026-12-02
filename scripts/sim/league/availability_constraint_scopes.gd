class_name AvailabilityConstraintScopes
extends RefCounted


const BOUNDARY_KEY := "availability_boundary_injuries"


static func snapshot_boundary_prior(season: LeagueSeason) -> void:
	if season == null or season.save == null:
		return
	var injuries := {}
	for row in PLDatabase.rows("SELECT * FROM league_absence WHERE kind = ?;",
			[AvailabilityConstraints.KIND_INJURY]):
		injuries[str(row.get("player_id", ""))] = {
			"days": int(row.get("days_left", 0)),
			"rate": float(row.get("rate", 1.0)),
			"club": str(row.get("club_id", "")),
		}
	season.save.put_meta(BOUNDARY_KEY, JSON.stringify({
		"date": str(season.save.current_date()), "injuries": injuries}))


static func collect(scope: String, club_id: String) -> Array:
	match scope:
		"ban":
			return _ban_breaches(club_id)
		"injury":
			return _injury_breaches(club_id)
		"out":
			return _out_breaches(club_id)
		"settle":
			return _settle_breaches()
		"boundary":
			return _boundary_breaches()
		"heal":
			return _heal_breaches()
		"yellow":
			return AvailabilityYellow.breaches()
		"rehome":
			return _rehome_breaches()
	return []


static func _ban_breaches(club_id: String) -> Array:
	var found: Array = []
	var rows := _rows(club_id)
	var actual := {}
	for row in rows:
		if str(row.get("kind", "")) != AvailabilityConstraints.KIND_SUSPENSION:
			continue
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		if not _known_competition(competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SCOPED_BAN,
				"%s's ban names no known competition (%s)" % [player_id, competition]))
			continue
		if not _unavailable(club, competition, actual).has(player_id):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SCOPED_BAN,
				"%s's %s ban does not apply in %s" % [player_id, competition, competition]))
		for other in _competition_ids():
			if str(other) == competition:
				continue
			if not _unavailable(club, str(other), actual).has(player_id):
				continue
			if _covered_elsewhere(rows, player_id, str(other)):
				continue
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SCOPED_BAN,
				"%s's %s ban leaks into %s" % [player_id, competition, str(other)]))
	return found


static func _injury_breaches(club_id: String) -> Array:
	var found: Array = []
	var actual := {}
	for row in _rows(club_id):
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
			if _unavailable(club, str(other), actual).has(player_id):
				continue
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BODY_INJURY,
				"%s's injury does not apply in %s" % [player_id, str(other)]))
			break
	return found


static func _out_breaches(club_id: String) -> Array:
	var found: Array = []
	if club_id == "":
		return found
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	var competition := str(club.get("competition_id", ""))
	if competition == "":
		return found
	var expected := {}
	for row in _rows(club_id):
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


static func _settle_breaches() -> Array:
	var found: Array = []
	for row in _rows(""):
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var kind := str(row.get("kind", ""))
		var competition := str(row.get("competition_id", ""))
		var days := int(row.get("days_left", 0))
		var matches := int(row.get("matches_left", 0))
		if player_id == "" or club == "":
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"an absence row has no player or club"))
			continue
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
			if not _known_competition(competition):
				found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
					"%s's suspension names no known competition (%s)" % [player_id, competition]))
			if matches <= 0 or days != 0:
				found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
					"%s's suspension is not a positive match count with no days (%d/%d)"
					% [player_id, matches, days]))
		else:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's absence kind %s is unknown" % [player_id, kind]))
	for row in PLDatabase.rows("SELECT * FROM league_discipline;"):
		var player_id := str(row.get("player_id", ""))
		var competition := str(row.get("competition_id", ""))
		if not _known_competition(competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's yellow tally names no known competition (%s)" % [player_id, competition]))
		if int(row.get("yellows", 0)) < 0 or int(row.get("yellow_mark", 0)) < 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SETTLE,
				"%s's yellow tally is negative" % player_id))
	return found


static func _rehome_breaches() -> Array:
	var found: Array = []
	var rows := PLDatabase.rows(
		"SELECT a.*, p.club_id AS current_club FROM league_absence a "
		+ "LEFT JOIN player p ON p.id = a.player_id WHERE a.kind = ? "
		+ "ORDER BY a.player_id, a.competition_id;",
		[AvailabilityConstraints.KIND_SUSPENSION])
	var families := {}
	for row in rows:
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		var current := str(row.get("current_club", ""))
		if player_id == "" or current == "":
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_NO_STRANDED,
				"a suspension row has no player or club (%s)" % player_id))
			continue
		if current != club:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_PRINT_PITCH,
				"%s's BAN names %s but the player is at %s" % [player_id, club, current]))
			continue
		var kind := BanScope.kind_of(competition)
		if kind == "":
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_NO_STRANDED,
				"%s's ban names no known competition (%s)" % [player_id, competition]))
			continue
		if int(row.get("matches_left", 0)) <= 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SERVED_ONCE,
				"%s's ban has no matches left" % player_id))
		var key := player_id + "|" + kind
		if families.has(key):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_SERVED_ONCE,
				"%s holds two %s bans at once" % [player_id, kind]))
		families[key] = true
		if not BanScope.entered(club, competition):
			var target := BanScope.replacement(club, kind)
			if target != "":
				found.append(AvailabilityConstraints.breach(
					AvailabilityConstraints.ID_NO_STRANDED,
					"%s's %s ban is stranded; it could serve in %s"
					% [player_id, competition, target]))
		if kind == BanScope.KIND_LEAGUE and str(row.get("grade", "")) == "yellow":
			var booked := BanScope.country_of(competition)
			var club_country := BanScope.country_of_club(club)
			if booked != "" and club_country != "" and booked != club_country:
				found.append(AvailabilityConstraints.breach(
					AvailabilityConstraints.ID_ASSOCIATION,
					"%s's accumulation ban leaves its association (%s)"
					% [player_id, competition]))
		if not SeasonAvailability.unavailable(club, competition).has(player_id):
			found.append(AvailabilityConstraints.breach(
				AvailabilityConstraints.ID_PRINT_PITCH,
				"%s's BAN line is not enforced in %s" % [player_id, competition]))
	return found


static func _heal_breaches() -> Array:
	var found: Array = []
	var today := ""
	var season := LeagueSeason.active
	if season != null and season.save != null:
		today = str(season.save.current_date())
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE kind = ?;",
			[AvailabilityConstraints.KIND_INJURY]):
		var player_id := str(row.get("player_id", ""))
		var days := int(row.get("days_left", 0))
		if days <= 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_HEAL,
				"%s's injury has %d days left after a heal tick" % [player_id, days]))
			continue
		if today == "":
			continue
		var due := str(row.get("due_on", ""))
		if due == "" or due != FixtureCalendar.add_days(today, days):
			found.append(AvailabilityConstraints.breach(
				AvailabilityConstraints.ID_RETURN_DATE,
				"%s's return date %s does not match %d days from %s"
				% [player_id, due, days, today]))
	return found


static func _boundary_breaches() -> Array:
	var found: Array = []
	var discipline := PLDatabase.row("SELECT COUNT(*) AS n FROM league_discipline;")
	var marks := int(discipline.get("n", 0))
	if marks > 0:
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY,
			"%d discipline row(s) survived the boundary" % marks))
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE kind = ?;",
			[AvailabilityConstraints.KIND_SUSPENSION]):
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		if int(row.get("matches_left", 0)) <= 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY,
				"%s's surviving suspension has no matches left" % player_id))
		if not _known_competition(competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY,
				"%s's surviving suspension names no known competition (%s)"
				% [player_id, competition]))
		elif BanScope.kind_of(competition) == "" or not BanScope.entered(club, competition):
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_NO_STRANDED,
				"%s's surviving suspension has no fixture to serve it (%s)"
				% [player_id, competition]))
	found.append_array(_carried_injury_breaches())
	return found


static func _carried_injury_breaches() -> Array:
	var found: Array = []
	var season := LeagueSeason.active
	if season == null or season.save == null:
		return found
	var raw := str(PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		[AvailabilityConstraintScopes.BOUNDARY_KEY]).get("value", ""))
	if raw == "":
		return found
	var snapshot: Dictionary = JSON.parse_string(raw)
	var prior: Dictionary = snapshot.get("injuries", {})
	var today := str(season.save.current_date())
	var from := str(snapshot.get("date", ""))
	var elapsed := 0
	if from != "" and today != "":
		elapsed = maxi(FixtureCalendar.days_from(today) - FixtureCalendar.days_from(from), 0)
	for player_id in prior:
		var record: Dictionary = prior[player_id]
		var left := int(record.get("days", 0)) \
			- int(round(float(elapsed) * float(record.get("rate", 1.0))))
		if left <= 0:
			continue
		if not _still_rostered(str(player_id), str(record.get("club", ""))):
			continue
		var row := PLDatabase.row(
			"SELECT days_left FROM league_absence WHERE player_id = ? AND kind = ?;",
			[str(player_id), AvailabilityConstraints.KIND_INJURY])
		if row.is_empty():
			found.append(AvailabilityConstraints.breach(
				AvailabilityConstraints.ID_BOUNDARY,
				"%s's open injury (%d days left) was wiped at the boundary"
				% [str(player_id), left]))
			continue
		if int(row.get("days_left", -1)) != left:
			found.append(AvailabilityConstraints.breach(
				AvailabilityConstraints.ID_BOUNDARY,
				"%s's carried injury holds %d days, not the %d the crossing tick leaves"
				% [str(player_id), int(row.get("days_left", -1)), left]))
	return found


static func _still_rostered(player_id: String, club_id: String) -> bool:
	var row := PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id])
	if row.is_empty():
		return false
	return club_id == "" or str(row.get("club_id", "")) == club_id


static func _rows(club_id: String = "") -> Array:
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


static func _known_competition(competition_id: String) -> bool:
	if competition_id == "":
		return false
	return not PLRepository.shared().competition(competition_id).is_empty()


static func _unavailable(club_id: String, competition_id: String,
		cache: Dictionary) -> Dictionary:
	var key := "%s|%s" % [club_id, competition_id]
	if not cache.has(key):
		cache[key] = SeasonAvailability.unavailable(club_id, competition_id)
	return cache[key]
