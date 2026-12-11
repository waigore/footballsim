class_name GeometrySplitScopes
extends RefCounted


const SPL := "SPL"
const AFTER := 33
const HALF := 6
const ROUNDS := 5


static func split_breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	if not save.actives.has(SPL):
		return found
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;", [SPL, AFTER])
	var total := int(row.get("total", 0))
	var done := int(row.get("done", 0))
	var lock := ScottishSplit.locked(save, SPL)
	if total == 198 and done == total and lock.is_empty():
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the pre-split field is complete but no half-table lock was written"))
		return found
	if lock.is_empty():
		return found
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	if top.size() != HALF or bottom.size() != HALF:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the locked halves are not six and six"))
		return found
	for club_id in top:
		if bottom.has(club_id):
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s sits in both halves" % str(club_id)))
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [SPL, AFTER])
	if post.is_empty():
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the split is locked but its five rounds are not installed"))
		return found
	if post.size() != HALF * ROUNDS:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the split holds %d fixtures, not %d" % [post.size(), HALF * ROUNDS]))
	var matchdays := {}
	var pairs := {}
	for fx in post:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		matchdays[int(fx["matchday"])] = true
		var key := home + "|" + away if home < away else away + "|" + home
		pairs[key] = int(pairs.get(key, 0)) + 1
		var home_top := top.has(home)
		var away_top := top.has(away)
		if home_top != away_top:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s and %s meet across the split" % [home, away]))
	if matchdays.size() != ROUNDS:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the split is %d matchdays, not %d" % [matchdays.size(), ROUNDS]))
	for key in pairs.keys():
		if int(pairs[key]) != 1:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s meets %d times after the split" % [str(key), int(pairs[key])]))
	return found
