class_name GeometryCzechScopes
extends RefCounted


static func breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open() or not save.actives.has(CzechSplit.CZ1):
		return found
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[CzechSplit.CZ1, CzechSplit.AFTER])
	var lock := CzechSplit.locked(save, CzechSplit.CZ1)
	if int(row.get("total", 0)) == CzechSplit.PRE and int(row.get("done", 0)) == CzechSplit.PRE \
			and lock.is_empty():
		return [GeometrySplitBandScopes.breach(
			"the Chance Liga field is complete but no band lock was written")]
	if lock.is_empty():
		return found
	var bands: Array = [lock.get("championship", []), lock.get("middle", []),
		lock.get("relegation", [])]
	var sizes := [CzechSplit.CHAMP, CzechSplit.MIDDLE, CzechSplit.REL]
	var band_of := {}
	for i in range(bands.size()):
		if (bands[i] as Array).size() != int(sizes[i]):
			return [GeometrySplitBandScopes.breach(
				"the Chance Liga bands are not six, four and six")]
		for club_id in (bands[i] as Array):
			if band_of.has(str(club_id)):
				found.append(GeometrySplitBandScopes.breach(
					"%s sits in two Chance Liga bands" % str(club_id)))
			band_of[str(club_id)] = i
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [CzechSplit.CZ1, CzechSplit.AFTER])
	if post.is_empty():
		found.append(GeometrySplitBandScopes.breach(
			"the Chance Liga split is locked but not installed"))
		return found
	var homes := {}
	for fx in post:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		homes[home] = int(homes.get(home, 0)) + 1
		var hb := int(band_of.get(home, -1))
		if hb != int(band_of.get(away, -2)) or hb == 1:
			found.append(GeometrySplitBandScopes.breach(
				"%s hosts %s outside a playing band" % [home, away]))
	for i in [0, 2]:
		var members: Array = bands[i]
		found.append_array(GeometrySplitBandScopes.band_faults("Chance Liga", members, post,
			CzechSplit.ROUNDS, 1))
		for seed in range(members.size()):
			var want := 3 if seed < CzechSplit.HOSTS_THREE else 2
			if int(homes.get(str(members[seed]), 0)) != want:
				found.append(GeometrySplitBandScopes.breach(
					"%s does not host %d split matches"
					% [str(members[seed]), want]))
	return found
