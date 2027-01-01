class_name FriendliesConstraintScopes
extends RefCounted


static func collect() -> Array:
	var found: Array = []
	found.append_array(_double_booked())
	found.append_array(_tie_band())
	found.append_array(_non_effects())
	found.append_array(FriendliesFormatScopes.cup_formats())
	found.append_array(FriendliesOneoffScopes.pairing())
	found.append_array(FriendliesOneoffScopes.balance())
	found.append_array(FriendliesCalendarScopes.no_clash())
	found.append_array(FriendliesCalendarScopes.coverage())
	found.append_array(FriendliesGuestScopes.eligibility())
	found.append_array(FriendliesGuestScopes.quality())
	found.append_array(_midseason_clean())
	found.append_array(_scoped_tags())
	found.append_array(_opening_clock())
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
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		for club in FriendliesScopeQueries.active_clubs():
			var n := int(counts.get(str(club), 0))
			if n < Friendlies.MIN_TIES or n > Friendlies.MAX_TIES:
				found.append(_breach(FriendliesConstraints.ID_BAND,
					"%s plays %d pre-season ties, outside %d-%d"
					% [str(club), n, Friendlies.MIN_TIES, Friendlies.MAX_TIES]))
		return found
	var windows: Dictionary = modern
	var supercup := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT f.kickoff, f.competition_id FROM league_fixture f "
			+ "WHERE f.status <> 'played' AND f.stage <> ?;", [TieReports.STAGE]):
		if LeagueCup.kind(str(row.get("competition_id", ""))) == "supercup":
			supercup[str(row["kickoff"])] = true
	var leagues := FriendliesCalendarScopes.club_leagues()
	var demand_leagues := {}
	for cid in FriendliesScopeQueries.active_leagues():
		demand_leagues[str(cid)] = true
	for club in FriendliesScopeQueries.active_clubs():
		var league := str(leagues.get(str(club), ""))
		var win: Dictionary = windows.get(league, {})
		if win.is_empty() or str(win.get("start", "")) > str(win.get("end", "")):
			continue
		var free := 0
		var day := str(win["start"])
		var last := str(win["end"])
		while day <= last:
			if not supercup.has(day):
				free += 1
			day = FixtureCalendar.add_days(day, 1)
		var n := int(counts.get(str(club), 0))
		if free < Friendlies.MIN_TIES:
			if n > free:
				found.append(_breach(FriendliesConstraints.ID_BAND,
					"%s plays %d pre-season ties on %d free dates"
					% [str(club), n, free]))
		elif n < Friendlies.MIN_TIES or n > Friendlies.MAX_TIES:
			found.append(_breach(FriendliesConstraints.ID_BAND,
				"%s plays %d pre-season ties, outside %d-%d"
				% [str(club), n, Friendlies.MIN_TIES, Friendlies.MAX_TIES]))
	var pool := FriendliesScopeQueries.non_stub_clubs()
	for raw in pool.keys():
		var club_id := str(raw)
		var league := str(pool[raw])
		if demand_leagues.has(league):
			continue
		if not windows.has(league):
			continue
		if not LeaguePyramidLinks.is_shipped(league):
			continue
		var n := int(counts.get(club_id, 0))
		if n > Friendlies.GUEST_MAX_TIES:
			found.append(_breach(FriendliesConstraints.ID_BAND,
				"%s plays %d pre-season ties, above the guest cap %d"
				% [club_id, n, Friendlies.GUEST_MAX_TIES]))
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


static func _midseason_clean() -> Array:
	var found: Array = []
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return found
	var windows: Dictionary = modern
	var opening := {}
	for league in windows.keys():
		opening[str(league)] = windows[league]
	var mid := {}
	var align: Variant = {}
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'season_alignment';")
	if not row.is_empty():
		align = JSON.parse_string(str(row.get("value", "{}")))
	if align is Dictionary:
		for cid in (align as Dictionary).keys():
			var info: Variant = (align as Dictionary)[cid]
			if info is Dictionary and str((info as Dictionary).get("mode", "")) == "midseason":
				mid[str(cid)] = true
	var leagues := FriendliesCalendarScopes.club_leagues()
	for raw in FriendliesScopeQueries.friendly_fixtures():
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			var league := str(leagues.get(club, ""))
			if not opening.has(league):
				if mid.has(league):
					found.append(_breach(FriendliesConstraints.ID_MIDSEASON,
						"%s is a mid-season club with friendly %s"
						% [club, str(fx.get("id", ""))]))
				elif not mid.has(league):
					found.append(_breach(FriendliesConstraints.ID_MIDSEASON,
						"%s has no pre-season window for %s"
						% [club, str(fx.get("id", ""))]))
				continue
			if not FriendliesCalendarScopes.window_contains(opening[league], date):
				found.append(_breach(FriendliesConstraints.ID_MIDSEASON,
					"%s is outside %s's window for %s"
					% [club, league, str(fx.get("id", ""))]))
	return found


static func _scoped_tags() -> Array:
	var found: Array = []
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return found
	for raw in FriendliesScopeQueries.friendly_ids():
		var cid := str(raw)
		var rules := Friendlies.rules(cid)
		if not rules.has("cycle") or not rules.has("season_index"):
			found.append(_breach(FriendliesConstraints.ID_SCOPED,
				"%s has no cycle or season tag" % cid))
			continue
		var cycle := str(rules.get("cycle", ""))
		var shape := Friendlies.format(cid)
		if shape == Friendlies.FORMAT_ONEOFF and cid != FriendliesWindows.one_off_id(cycle):
			found.append(_breach(FriendliesConstraints.ID_SCOPED,
				"%s does not match its cycle one-off id %s"
				% [cid, FriendliesWindows.one_off_id(cycle)]))
		if bool(rules.get("hosted", false)) \
				and cid.begins_with(Friendlies.HOSTED_PREFIX):
			var top := cid.substr(Friendlies.HOSTED_PREFIX.length())
			if cycle != SeasonHemisphere.of(top):
				found.append(_breach(FriendliesConstraints.ID_SCOPED,
					"%s is tagged %s instead of its top-flight cycle" % [cid, cycle]))
		if bool(rules.get("tour", false)) and cycle == "":
			found.append(_breach(FriendliesConstraints.ID_SCOPED,
				"%s tour cup has no cycle" % cid))
	return found


static func _opening_clock() -> Array:
	var found: Array = []
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if not modern is Dictionary:
		return found
	var epoch := FriendliesCalendarScopes.opening_date()
	var clock_row := PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'current_date';")
	if epoch == "" or clock_row.is_empty():
		return found
	var clock := str(clock_row.get("value", ""))
	var min_row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
	var expected := epoch
	if min_row.get("d", null) != null and str(min_row["d"]) > epoch:
		expected = str(min_row["d"])
	if clock != expected:
		found.append(_breach(FriendliesConstraints.ID_CLOCK,
			"the clock %s is not the opening fixture %s" % [clock, expected]))
	var pre := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' AND kickoff < ?;",
		[clock])
	if int(pre.get("n", 0)) > 0:
		found.append(_breach(FriendliesConstraints.ID_CLOCK,
			"%d unplayed fixtures sit before the clock %s" % [int(pre["n"]), clock]))
	return found
