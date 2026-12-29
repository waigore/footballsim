class_name GeometryGreeceScopes
extends RefCounted


static func breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open() or not save.actives.has(GreekSplit.GSL):
		return found
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[GreekSplit.GSL, GreekSplit.AFTER])
	var total := int(row.get("total", 0))
	var done := int(row.get("done", 0))
	var lock := GreekSplit.locked(save, GreekSplit.GSL)
	if total == GreekSplit.PRE and done == total and lock.is_empty():
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the pre-split field is complete but no band lock was written"))
		return found
	if lock.is_empty():
		return found
	var championship: Array = lock.get("championship", [])
	var europe: Array = lock.get("europe", [])
	var relegation: Array = lock.get("relegation", [])
	if championship.size() != GreekSplit.CHAMP or europe.size() != GreekSplit.EUROPE \
			or relegation.size() != GreekSplit.REL:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the locked bands are not four, four and six"))
		return found
	var seen := {}
	for club_id in championship + europe + relegation:
		var key := str(club_id)
		if seen.has(key):
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s sits in two bands" % key))
		seen[key] = true
	if seen.size() != GreekSplit.CLUBS:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the locked bands are not the fourteen clubs"))
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [GreekSplit.GSL, GreekSplit.AFTER])
	if post.is_empty():
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the split is locked but its band rounds are not installed"))
		return found
	var post_n := GreekSplit.CHAMP * (GreekSplit.CHAMP - 1) \
		+ GreekSplit.EUROPE * (GreekSplit.EUROPE - 1) \
		+ GreekSplit.REL * (GreekSplit.REL - 1)
	if post.size() != post_n:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the split holds %d fixtures, not %d" % [post.size(), post_n]))
	var band_of := {}
	for club_id in championship:
		band_of[str(club_id)] = "championship"
	for club_id in europe:
		band_of[str(club_id)] = "europe"
	for club_id in relegation:
		band_of[str(club_id)] = "relegation"
	for fx in post:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var home_band := str(band_of.get(home, ""))
		var away_band := str(band_of.get(away, ""))
		if home_band == "" or away_band == "" or home_band != away_band:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s and %s meet across the bands" % [home, away]))
	found.append_array(GeometrySplitBandScopes.band_faults("championship", championship, post,
		GreekSplit.ROUNDS_SHORT))
	found.append_array(GeometrySplitBandScopes.band_faults("europe", europe, post,
		GreekSplit.ROUNDS_SHORT))
	found.append_array(GeometrySplitBandScopes.band_faults("relegation", relegation, post,
		GreekSplit.ROUNDS_LONG))
	found.append_array(_point_deltas(save, lock, championship, europe, relegation))
	return found


static func _point_deltas(save: LeagueSave, lock: Dictionary, championship: Array,
		europe: Array, relegation: Array) -> Array:
	var found: Array = []
	var points := _regular_points(save.rules_for(GreekSplit.GSL))
	var deltas: Dictionary = lock.get("pts_delta", {})
	for club_id in championship + relegation:
		if int(deltas.get(str(club_id), 0)) != 0:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s carries a split deduction" % str(club_id)))
	for club_id in europe:
		var reg := int(points.get(str(club_id), 0))
		var expected := int((reg + 1) / 2) - reg
		var actual := int(deltas.get(str(club_id), 0))
		if actual != expected:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s carries %d split points, not %d" % [str(club_id), actual, expected]))
	return found


static func _regular_points(rules: Dictionary) -> Dictionary:
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
			+ "WHERE competition_id = ? AND matchday <= ? AND status = 'played';",
			[GreekSplit.GSL, GreekSplit.AFTER]):
		var fx: Dictionary = raw
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var home_goals := int(fx["home_goals"])
		var away_goals := int(fx["away_goals"])
		out[home] = int(out.get(home, 0)) + LeagueRules.points(home_goals, away_goals, rules)
		out[away] = int(out.get(away, 0)) + LeagueRules.points(away_goals, home_goals, rules)
	return out
