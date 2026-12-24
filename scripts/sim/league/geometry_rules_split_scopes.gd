class_name GeometryRulesSplitScopes
extends RefCounted


static func split_breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var season := LeagueSeason.new()
	season.save = save
	for cid in RulesSplit.ids(season):
		found.append_array(league_breaches(save, str(cid)))
	return found


static func league_breaches(save: LeagueSave, competition_id: String) -> Array:
	var rules := save.rules_for(competition_id)
	var plan := RulesSplit.spec(competition_id, rules)
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[competition_id, int(plan["after"])])
	var lock := LeagueStandingsLocks.lock_of(save, competition_id)
	var total := int(row.get("total", 0))
	if lock.is_empty():
		if total == int(plan["pre"]) and int(row.get("done", 0)) == total:
			return [_breach("%s finished its pre-split rounds but wrote no band lock"
				% competition_id)]
		return []
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [competition_id, int(plan["after"])])
	return lock_breaches(competition_id, rules, lock, post)


static func lock_breaches(competition_id: String, rules: Dictionary, lock: Dictionary,
		post: Array) -> Array:
	var sizes := RulesSplit.sizes(rules)
	var band_of := {}
	var found: Array = []
	var want := 0
	var legs := RulesSplit.legs(rules, sizes)
	for band in sizes:
		var members: Array = lock.get(band, [])
		var size := int(sizes[band])
		want += legs * int(size * (size - 1) / 2)
		if members.size() != size:
			found.append(_breach("%s's %s holds %d clubs, not %d"
				% [competition_id, band, members.size(), size]))
		for club_id in members:
			if band_of.has(str(club_id)):
				found.append(_breach("%s sits in two of %s's bands" % [str(club_id), competition_id]))
			band_of[str(club_id)] = band
	for fx in post:
		var home := str((fx as Dictionary)["home_club_id"])
		var away := str((fx as Dictionary)["away_club_id"])
		if not band_of.has(home) or band_of.get(home) != band_of.get(away):
			found.append(_breach("%s and %s meet across %s's split" % [home, away, competition_id]))
	if found.is_empty() and post.size() != want:
		found.append(_breach("%s's split holds %d fixtures, not %d"
			% [competition_id, post.size(), want]))
	return found


static func _breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_RULES_SPLIT, detail)
