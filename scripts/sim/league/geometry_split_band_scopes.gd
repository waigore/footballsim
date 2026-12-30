class_name GeometrySplitBandScopes
extends RefCounted


static func two_band_breaches(spec: Dictionary) -> Array:
	var save := LeagueSave.current
	var cid := str(spec["cid"])
	var name := str(spec["name"])
	if save == null or not save.ensure_open() or not save.actives.has(cid):
		return []
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[cid, int(spec["after"])])
	var lock: Dictionary = (spec["lock"] as Callable).call(save, cid)
	if int(row.get("total", 0)) == int(spec["pre"]) \
			and int(row.get("done", 0)) == int(spec["pre"]) and lock.is_empty():
		return [breach("the %s field is complete but no group lock was written" % name)]
	if lock.is_empty():
		return []
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	var band := int(spec["band"])
	if top.size() != band or bottom.size() != band:
		return [breach("the %s groups are not %d and %d" % [name, band, band])]
	var found: Array = []
	for club_id in top:
		if bottom.has(club_id):
			found.append(breach("%s sits in both %s groups" % [str(club_id), name]))
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [cid, int(spec["after"])])
	if post.is_empty():
		found.append(breach("the %s split is locked but not installed" % name))
		return found
	for fx in post:
		if top.has(str(fx["home_club_id"])) != top.has(str(fx["away_club_id"])):
			found.append(breach("%s and %s meet across the %s groups"
				% [str(fx["home_club_id"]), str(fx["away_club_id"]), name]))
	var labels: Array = spec["labels"]
	found.append_array(band_faults(str(labels[0]), top, post, int(spec["rounds"]),
		int(spec["legs"])))
	found.append_array(band_faults(str(labels[1]), bottom, post, int(spec["rounds"]),
		int(spec["legs"])))
	return found


static func band_faults(label: String, members: Array, rows: Array, rounds: int,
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
		found.append(breach(
			"the %s band holds %d fixtures, not %d" % [label, count, expected]))
	if days.size() != rounds:
		found.append(breach(
			"the %s band is %d matchdays, not %d" % [label, days.size(), rounds]))
	if pairs.size() != want:
		found.append(breach("the %s band is missing a pair" % label))
	for key in pairs.keys():
		if int(pairs[key]) != legs:
			found.append(breach(
				"%s meets %d times after the split" % [str(key), int(pairs[key])]))
	return found


static func breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SPLIT, detail)
