class_name GeometrySplitScopes
extends RefCounted


const SPL := "SPL"
const AFTER := 33
const HALF := 6
const ROUNDS := 5


static func split_breaches() -> Array:
	var found: Array = []
	found.append_array(_scotland())
	found.append_array(_greece())
	found.append_array(_czech())
	found.append_array(_austria())
	return found


static func _scotland() -> Array:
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


static func _greece() -> Array:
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
	found.append_array(_band_faults("championship", championship, post, GreekSplit.ROUNDS_SHORT))
	found.append_array(_band_faults("europe", europe, post, GreekSplit.ROUNDS_SHORT))
	found.append_array(_band_faults("relegation", relegation, post, GreekSplit.ROUNDS_LONG))
	found.append_array(_greece_point_deltas(save, lock, championship, europe, relegation))
	return found


static func _greece_point_deltas(save: LeagueSave, lock: Dictionary, championship: Array,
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


static func _czech() -> Array:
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
		return [_split_breach("the Chance Liga field is complete but no band lock was written")]
	if lock.is_empty():
		return found
	var bands: Array = [lock.get("championship", []), lock.get("middle", []),
		lock.get("relegation", [])]
	var sizes := [CzechSplit.CHAMP, CzechSplit.MIDDLE, CzechSplit.REL]
	var band_of := {}
	for i in range(bands.size()):
		if (bands[i] as Array).size() != int(sizes[i]):
			return [_split_breach("the Chance Liga bands are not six, four and six")]
		for club_id in (bands[i] as Array):
			if band_of.has(str(club_id)):
				found.append(_split_breach("%s sits in two Chance Liga bands" % str(club_id)))
			band_of[str(club_id)] = i
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [CzechSplit.CZ1, CzechSplit.AFTER])
	if post.is_empty():
		found.append(_split_breach("the Chance Liga split is locked but not installed"))
		return found
	var homes := {}
	for fx in post:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		homes[home] = int(homes.get(home, 0)) + 1
		var hb := int(band_of.get(home, -1))
		if hb != int(band_of.get(away, -2)) or hb == 1:
			found.append(_split_breach("%s hosts %s outside a playing band" % [home, away]))
	for i in [0, 2]:
		var members: Array = bands[i]
		found.append_array(_band_faults("Chance Liga", members, post, CzechSplit.ROUNDS, 1))
		for seed in range(members.size()):
			var want := 3 if seed < CzechSplit.HOSTS_THREE else 2
			if int(homes.get(str(members[seed]), 0)) != want:
				found.append(_split_breach("%s does not host %d split matches"
					% [str(members[seed]), want]))
	return found


static func _austria() -> Array:
	var save := LeagueSave.current
	if save == null or not save.ensure_open() or not save.actives.has(AustrianSplit.ABL):
		return []
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[AustrianSplit.ABL, AustrianSplit.AFTER])
	var lock := AustrianSplit.locked(save, AustrianSplit.ABL)
	if int(row.get("total", 0)) == AustrianSplit.PRE \
			and int(row.get("done", 0)) == AustrianSplit.PRE and lock.is_empty():
		return [_split_breach("the Bundesliga field is complete but no group lock was written")]
	if lock.is_empty():
		return []
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	if top.size() != AustrianSplit.BAND or bottom.size() != AustrianSplit.BAND:
		return [_split_breach("the Bundesliga groups are not six and six")]
	var found: Array = []
	for club_id in top:
		if bottom.has(club_id):
			found.append(_split_breach("%s sits in both Bundesliga groups" % str(club_id)))
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [AustrianSplit.ABL, AustrianSplit.AFTER])
	if post.is_empty():
		found.append(_split_breach("the Bundesliga split is locked but not installed"))
		return found
	for fx in post:
		if top.has(str(fx["home_club_id"])) != top.has(str(fx["away_club_id"])):
			found.append(_split_breach("%s and %s meet across the Bundesliga groups"
				% [str(fx["home_club_id"]), str(fx["away_club_id"])]))
	found.append_array(_band_faults("Championship Group", top, post, AustrianSplit.ROUNDS, 2))
	found.append_array(_band_faults("Qualification Group", bottom, post, AustrianSplit.ROUNDS, 2))
	return found


static func _split_breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT, detail)


static func _band_faults(label: String, members: Array, rows: Array, rounds: int,
		legs: int = 2) -> Array:
	var found: Array = []
	var inside := {}
	for club_id in members:
		inside[str(club_id)] = true
	var pairs := {}
	var days := {}
	var count := 0
	for raw in rows:
		var fx: Dictionary = raw
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if not inside.has(home) or not inside.has(away):
			continue
		count += 1
		days[int(fx["matchday"])] = true
		var key := home + "|" + away if home < away else away + "|" + home
		pairs[key] = int(pairs.get(key, 0)) + 1
	var want := int(members.size() * (members.size() - 1) / 2)
	var expected := want * legs
	if count != expected:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s band holds %d fixtures, not %d" % [label, count, expected]))
	if days.size() != rounds:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s band is %d matchdays, not %d" % [label, days.size(), rounds]))
	if pairs.size() != want:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
			"the %s band is missing a pair" % label))
	for key in pairs.keys():
		if int(pairs[key]) != legs:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT,
				"%s meets %d times after the split" % [str(key), int(pairs[key])]))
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
