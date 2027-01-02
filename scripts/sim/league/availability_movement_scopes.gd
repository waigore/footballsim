class_name AvailabilityMovementScopes
extends RefCounted


static func rehome_breaches() -> Array:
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


static func heal_breaches() -> Array:
	var found: Array = []
	var today := ""
	var season := LeagueSeason.active
	if season != null and season.save != null:
		today = str(season.save.current_date())
	for row in PLDatabase.rows(
			"SELECT player_id, days_left, due_on FROM league_absence WHERE kind = ? AND ("
			+ "days_left <= 0 OR (julianday(?) IS NOT NULL AND (due_on = '' "
			+ "OR julianday(due_on) IS NULL OR CAST(julianday(due_on) - julianday(?) "
			+ "AS INTEGER) != days_left)));",
			[AvailabilityConstraints.KIND_INJURY, today, today]):
		var player_id := str(row.get("player_id", ""))
		var days := int(row.get("days_left", 0))
		if days <= 0:
			found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_HEAL,
				"%s's injury has %d days left after a heal tick" % [player_id, days]))
			continue
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_RETURN_DATE,
			"%s's return date %s does not match %d days from %s"
			% [player_id, str(row.get("due_on", "")), days, today]))
	return found


static func boundary_breaches(competitions: Array = []) -> Array:
	var found: Array = []
	var discipline_sql := "SELECT COUNT(*) AS n FROM league_discipline;"
	var binds: Array = []
	if not competitions.is_empty():
		var marks := ConstraintCommon.marks(competitions.size())
		for raw in competitions:
			binds.append(str(raw))
		discipline_sql = "SELECT COUNT(*) AS n FROM league_discipline WHERE competition_id IN (" \
			+ marks + ");"
	var discipline := PLDatabase.row(discipline_sql, binds)
	var marks := int(discipline.get("n", 0))
	if marks > 0:
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY,
			"%d discipline row(s) survived the boundary" % marks))
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE kind = ?;",
			[AvailabilityConstraints.KIND_SUSPENSION]):
		found.append_array(_surviving(row))
	found.append_array(AvailabilityBoundarySnapshot.carried_breaches())
	return found


static func _surviving(row: Dictionary) -> Array:
	var found: Array = []
	var player_id := str(row.get("player_id", ""))
	var club := str(row.get("club_id", ""))
	var competition := str(row.get("competition_id", ""))
	if int(row.get("matches_left", 0)) <= 0:
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY,
			"%s's surviving suspension has no matches left" % player_id))
	if not AvailabilityLedgerScopes.is_known_competition(competition):
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_BOUNDARY,
			"%s's surviving suspension names no known competition (%s)"
			% [player_id, competition]))
	elif BanScope.kind_of(competition) == "" or not BanScope.entered(club, competition):
		found.append(AvailabilityConstraints.breach(AvailabilityConstraints.ID_NO_STRANDED,
			"%s's surviving suspension has no fixture to serve it (%s)"
			% [player_id, competition]))
	return found
