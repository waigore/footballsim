class_name FriendliesConstraintScopes
extends RefCounted


static func collect() -> Array:
	var found: Array = []
	found.append_array(_double_booked())
	found.append_array(_tie_band())
	found.append_array(_non_effects())
	found.append_array(FriendliesFormatScopes.cup_formats())
	found.append_array(FriendliesCalendarScopes.pairing())
	found.append_array(FriendliesCalendarScopes.no_clash())
	found.append_array(FriendliesCalendarScopes.coverage())
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return FriendliesConstraints.breach(id, detail)


static func _double_booked() -> Array:
	var found: Array = []
	var seen := {}
	for raw in FriendliesScopeQueries.friendly_fixtures():
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			var mark := "%s|%s" % [date, club]
			if seen.has(mark):
				found.append(_breach(FriendliesConstraints.ID_DATE,
					"%s plays two friendly fixtures on %s" % [club, date]))
			seen[mark] = true
	return found


static func _tie_band() -> Array:
	var friendly := FriendliesScopeQueries.friendly_fixtures()
	if friendly.is_empty():
		return []
	var counts := FriendliesScopeQueries.fixture_club_counts(friendly)
	var found: Array = []
	for club in FriendliesScopeQueries.active_clubs():
		var n := int(counts.get(str(club), 0))
		if n < Friendlies.MIN_TIES or n > Friendlies.MAX_TIES:
			found.append(_breach(FriendliesConstraints.ID_BAND,
				"%s plays %d pre-season ties, outside %d-%d"
				% [str(club), n, Friendlies.MIN_TIES, Friendlies.MAX_TIES]))
	return found


static func _non_effects() -> Array:
	var ids := FriendliesScopeQueries.friendly_ids()
	if ids.is_empty():
		return []
	var found: Array = []
	for row in PLDatabase.select_in(
			"SELECT DISTINCT competition_id FROM league_table WHERE", "competition_id", ids,
			" ORDER BY competition_id;"):
		found.append(_breach(FriendliesConstraints.ID_EFFECTS,
			"%s wrote a league table" % str(row["competition_id"])))
	for row in PLDatabase.select_in(
			"SELECT DISTINCT competition_id FROM league_player_stat WHERE",
			"competition_id", ids, " ORDER BY competition_id;"):
		found.append(_breach(FriendliesConstraints.ID_EFFECTS,
			"%s wrote season player stats" % str(row["competition_id"])))
	var marks := ConstraintCommon.marks(ids.size())
	for row in PLDatabase.rows(
			"SELECT COUNT(*) AS n FROM match_event e JOIN league_fixture f "
			+ "ON f.id = e.fixture_id WHERE e.kind = ? AND f.competition_id IN ("
			+ marks + ");", [CupTied.APPEARANCE] + ids):
		if int(row.get("n", 0)) > 0:
			found.append(_breach(FriendliesConstraints.ID_EFFECTS,
				"friendlies wrote %d cup-tied appearances" % int(row["n"])))
	for row in PLDatabase.select_in(
			"SELECT DISTINCT competition_id FROM league_discipline WHERE",
			"competition_id", ids, " ORDER BY competition_id;"):
		found.append(_breach(FriendliesConstraints.ID_CARDS,
			"%s wrote a discipline row" % str(row["competition_id"])))
	for row in PLDatabase.select_in(
			"SELECT competition_id, kind FROM league_absence WHERE",
			"competition_id", ids, " GROUP BY competition_id, kind;"):
		found.append(_breach(FriendliesConstraints.ID_CARDS,
			"%s scoped a %s row to a friendly"
			% [str(row["competition_id"]), str(row["kind"])]))
	return found
