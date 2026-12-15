class_name FriendliesCalendarScopes
extends RefCounted


static func _breach(id: String, detail: String) -> Dictionary:
	return FriendliesConstraints.breach(id, detail)


static func pairing() -> Array:
	var found: Array = []
	var oneoffs: Array = []
	for cid in FriendliesScopeQueries.friendly_ids():
		if Friendlies.format(str(cid)) == Friendlies.FORMAT_ONEOFF:
			oneoffs.append_array(FriendliesScopeQueries.comp_fixtures(str(cid)))
	if oneoffs.is_empty():
		return found
	var nations := {}
	for cid in FriendliesScopeQueries.active_leagues():
		var country := LeagueTiers.country_of(str(cid))
		if country != "":
			nations[country] = true
	var clubs := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		clubs[str(row["id"])] = LeagueTiers.country_of(str(row["competition_id"]))
	var multi := nations.size() > 1
	var cross := false
	for raw in oneoffs:
		var fx: Dictionary = raw
		if str(fx.get("venue", "")) == "":
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s has no neutral venue" % str(fx["id"])))
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		var hn := str(clubs.get(home, ""))
		var an := str(clubs.get(away, ""))
		if hn != "" and an != "" and hn != an:
			cross = true
		if not multi and hn != "" and an != "" and hn != an:
			found.append(_breach(FriendliesConstraints.ID_PAIRING,
				"%s paired two nations in a single-nation save" % str(fx["id"])))
	if multi and not cross:
		found.append(_breach(FriendliesConstraints.ID_PAIRING,
			"no one-off friendly paired across nations"))
	return found


static func no_clash() -> Array:
	var found: Array = []
	var supercup := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT f.kickoff, f.competition_id FROM league_fixture f "
			+ "WHERE f.status <> 'played' AND f.stage <> ?;", [TieReports.STAGE]):
		if LeagueCup.kind(str(row.get("competition_id", ""))) == "supercup":
			supercup[str(row["kickoff"])] = true
	var first_league := {}
	for row in PLDatabase.rows(
			"SELECT kickoff, home_club_id, away_club_id, competition_id FROM league_fixture "
			+ "WHERE stage <> ?;", [TieReports.STAGE]):
		var cid := str(row.get("competition_id", ""))
		if Friendlies.is_friendly(cid) or LeagueCup.kind(cid) != "league":
			continue
		var date := str(row["kickoff"])
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			if not first_league.has(club) or date < str(first_league[club]):
				first_league[club] = date
	for raw in FriendliesScopeQueries.friendly_fixtures():
		var fx: Dictionary = raw
		var date := str(fx.get("kickoff", ""))
		if supercup.has(date):
			found.append(_breach(FriendliesConstraints.ID_CLASH,
				"%s clashes with a supercup date %s" % [str(fx["id"]), date]))
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			if first_league.has(club) and date >= str(first_league[club]):
				found.append(_breach(FriendliesConstraints.ID_CLASH,
					"%s is not before matchweek one for %s" % [str(fx["id"]), club]))
	return found


static func coverage() -> Array:
	var found: Array = []
	var hosted := {}
	var tours := {}
	for cid in FriendliesScopeQueries.friendly_ids():
		var rules := Friendlies.rules(str(cid))
		if bool(rules.get("hosted", false)):
			hosted[str(rules.get("country", ""))] = true
		if bool(rules.get("tour", false)):
			var shape := str(rules.get("format", ""))
			tours[shape] = int(tours.get(shape, 0)) + 1
	for cid in FriendliesScopeQueries.active_leagues():
		if LeagueTiers.tier_of(str(cid)) != 0:
			continue
		var country := LeagueTiers.country_of(str(cid))
		if country != "" and not hosted.has(country):
			found.append(_breach(FriendliesConstraints.ID_COVER,
				"%s has no hosted friendly cup" % country))
	for shape in [Friendlies.FORMAT_AUDI, Friendlies.FORMAT_EMIRATES, Friendlies.FORMAT_ICC]:
		if int(tours.get(shape, 0)) != 1:
			found.append(_breach(FriendliesConstraints.ID_COVER,
				"%d %s tour cups, not one" % [int(tours.get(shape, 0)), shape]))
	if tours.size() > 3:
		found.append(_breach(FriendliesConstraints.ID_COVER,
			"found %d tour cup styles, not three" % tours.size()))
	return found
