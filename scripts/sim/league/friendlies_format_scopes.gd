class_name FriendliesFormatScopes
extends RefCounted


static func cup_formats() -> Array:
	var found: Array = []
	for cid in FriendliesScopeQueries.friendly_ids():
		var shape := Friendlies.format(str(cid))
		if shape == Friendlies.FORMAT_AUDI:
			found.append_array(_audi_breaches(str(cid)))
		elif shape == Friendlies.FORMAT_EMIRATES:
			found.append_array(_emirates_breaches(str(cid)))
		elif shape == Friendlies.FORMAT_ICC:
			found.append_array(_icc_breaches(str(cid)))
	return found


static func _breach(detail: String) -> Dictionary:
	return FriendliesConstraints.breach(FriendliesConstraints.ID_FORMATS, detail)


static func _level_tie_detail(fx: Dictionary) -> String:
	if str(fx.get("status", "")) != "played":
		return ""
	if int(fx.get("home_goals", 0)) != int(fx.get("away_goals", 0)):
		return ""
	var ph := int(fx.get("pens_home", -1))
	var pa := int(fx.get("pens_away", -1))
	if ph < 0 or pa < 0 or ph == pa:
		return "%s level tie took no kicks" % str(fx["id"])
	return ""


static func _host_problem(cid: String, rules: Dictionary) -> String:
	var host := str(rules.get("host_club_id", ""))
	if host == "":
		return "%s names no host club" % cid
	var leagues := FriendliesScopeQueries.club_leagues()
	if not leagues.has(host):
		return "%s host %s is unknown" % [cid, host]
	var league := str(leagues[host])
	var demand := {}
	for raw in FriendliesScopeQueries.active_leagues():
		demand[str(raw)] = true
	if not demand.has(league):
		return "%s host %s is not a Full-detail club" % [cid, host]
	if LeagueTiers.tier_of(league) != 0:
		return "%s host %s is not top flight" % [cid, host]
	var modern: Variant = FriendliesCalendarScopes.modern_windows()
	if modern is Dictionary:
		var win: Dictionary = (modern as Dictionary).get(league, {})
		if not FriendliesCalendarScopes.window_contains(win, str(win.get("start", ""))):
			return "%s host %s has no opening window" % [cid, host]
		for raw in FriendliesScopeQueries.comp_fixtures(cid):
			var date := str((raw as Dictionary).get("kickoff", ""))
			if not FriendliesCalendarScopes.window_contains(win, date):
				return "%s host %s falls outside its window" % [cid, host]
	return ""


static func _audi_breaches(cid: String) -> Array:
	var found: Array = []
	var rules := Friendlies.rules(cid)
	var host_problem := _host_problem(cid, rules)
	if host_problem != "":
		found.append(_breach(host_problem))
	var known := FriendliesScopeQueries.known_clubs()
	var ties := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'SF' "
		+ "ORDER BY tie_index;", [cid])
	if ties.size() != 2:
		found.append(_breach("%s has %d semi-finals, not two" % [cid, ties.size()]))
		return found
	var clubs := {}
	for raw in ties:
		var tie: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(tie.get(key, ""))
			if not known.has(club):
				found.append(_breach("%s names unknown club %s" % [cid, club]))
			clubs[club] = true
	if clubs.size() != 4:
		found.append(_breach("%s semi-finals hold %d clubs, not four" % [cid, clubs.size()]))
	if str(rules.get("host_venue", "")) == "":
		found.append(_breach("%s names no host stadium" % cid))
	for raw in FriendliesScopeQueries.comp_fixtures(cid):
		var fx: Dictionary = raw
		if int(fx.get("extra_time", 0)) == 1:
			found.append(_breach("%s played extra time" % str(fx["id"])))
		if str(fx.get("venue", "")) == "":
			found.append(_breach("%s has no venue" % str(fx["id"])))
		var level := _level_tie_detail(fx)
		if level != "":
			found.append(_breach(level))
	var finals := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'F';", [cid])
	var thirds := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = 'TP';", [cid])
	if finals.size() > 1 or thirds.size() > 1:
		found.append(_breach("%s installed duplicate finals" % cid))
	if not finals.is_empty():
		var final_clubs := {}
		for raw in finals + thirds:
			var tie: Dictionary = raw
			final_clubs[str(tie["home_club_id"])] = true
			final_clubs[str(tie["away_club_id"])] = true
		if final_clubs.size() != 4:
			found.append(_breach(
				"%s finals day holds %d clubs, not four" % [cid, final_clubs.size()]))
	return found


static func _emirates_breaches(cid: String) -> Array:
	var found: Array = []
	var rules := Friendlies.rules(cid)
	var host_problem := _host_problem(cid, rules)
	if host_problem != "":
		found.append(_breach(host_problem))
	var fixtures := FriendliesScopeQueries.comp_fixtures(cid)
	if fixtures.size() != 4:
		found.append(_breach("%s holds %d fixtures, not four" % [cid, fixtures.size()]))
		return found
	for raw in fixtures:
		var fx: Dictionary = raw
		if str(fx.get("venue", "")) == "":
			found.append(_breach("%s has no venue" % str(fx["id"])))
		if int(fx.get("extra_time", 0)) == 1:
			found.append(_breach("%s played extra time" % str(fx["id"])))
	var counts := FriendliesScopeQueries.fixture_club_counts(fixtures)
	if counts.size() != 4:
		found.append(_breach("%s holds %d clubs, not four" % [cid, counts.size()]))
	for club in counts:
		if int(counts[club]) != 2:
			found.append(_breach("%s plays %d games, not two"
				% [str(club), int(counts[club])]))
	return found


static func _icc_breaches(cid: String) -> Array:
	var found: Array = []
	var fixtures := FriendliesScopeQueries.comp_fixtures(cid)
	var venues := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		var venue := str(fx.get("venue", ""))
		if venue == "":
			found.append(_breach("%s has no neutral venue" % str(fx["id"])))
		venues[venue] = true
		if int(fx.get("extra_time", 0)) == 1:
			found.append(_breach("%s played extra time" % str(fx["id"])))
		var level := _level_tie_detail(fx)
		if level != "":
			found.append(_breach(level))
	var counts := FriendliesScopeQueries.fixture_club_counts(fixtures)
	if counts.size() < 6 or counts.size() > 8:
		found.append(_breach("%s holds %d clubs, outside 6-8" % [cid, counts.size()]))
	for club in counts:
		if int(counts[club]) != 3:
			found.append(_breach("%s plays %d games, not three"
				% [str(club), int(counts[club])]))
	if venues.size() < 2:
		found.append(_breach("%s uses fewer than two venues" % cid))
	return found
