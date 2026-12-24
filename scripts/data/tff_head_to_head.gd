class_name TffHeadToHead
extends RefCounted


static func applies(competition_id: String, rules: Dictionary = {}) -> bool:
	if bool(rules.get("h2h_tiebreak", false)):
		return true
	if competition_id == "":
		return false
	return bool(CompetitionRules.rules(competition_id).get("h2h_tiebreak", false))


static func sort_table(competition_id: String, rows: Array, rules: Dictionary = {},
		seats: Dictionary = {}) -> Array:
	if rows.size() < 2:
		return rows
	var late := bool(rules.get("gd_gf_before_h2h", false))
	var groups := _groups(rows, late)
	if groups.is_empty():
		return rows
	var country := LeagueTiers.country_of(competition_id)
	var greek := country == "Greece"
	var austrian := country == "Austria"
	var ids: Array = []
	for group in groups:
		for row in (group as Array):
			ids.append(str((row as Dictionary).get("club_id", "")))
	var matches := _matches(competition_id, ids)
	var out: Array = []
	for group in groups:
		var batch: Array = group
		if batch.size() < 2:
			out.append_array(batch)
			continue
		var active := _activated(batch, matches)
		var losses := _forfeit_losses(batch, matches) if country == "Turkey" else {}
		var mini := _mini_table(batch, matches, rules) if active else {}
		var away := _away_record(batch, matches) if austrian else {}
		batch.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _before(a, b, active, mini, losses, seats, greek, away)
		)
		out.append_array(batch)
	return out


static func sort_all(rows: Array, rules_for: Callable) -> Array:
	var out: Array = []
	var start := 0
	while start < rows.size():
		var cid := str((rows[start] as Dictionary).get("competition_id", ""))
		var stop := start + 1
		while stop < rows.size() \
				and str((rows[stop] as Dictionary).get("competition_id", "")) == cid:
			stop += 1
		var slice: Array = rows.slice(start, stop)
		var rules: Dictionary = rules_for.call(cid)
		if int(rules.get("groups", 1)) <= 1 and applies(cid, rules):
			slice = sort_table(cid, slice, rules)
		out.append_array(slice)
		start = stop
	return out


static func _groups(rows: Array, late: bool = false) -> Array:
	var groups: Array = []
	var current: Array = []
	var level: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var p := _level(row, late)
		if current.is_empty():
			current.append(row)
			level = p
		elif p == level:
			current.append(row)
		else:
			groups.append(current)
			current = [row]
			level = p
	if not current.is_empty():
		groups.append(current)
	var tied := false
	for group in groups:
		if (group as Array).size() > 1:
			tied = true
			break
	if not tied:
		return []
	return groups


static func _level(row: Dictionary, late: bool) -> Array:
	var points := int(row.get("points", 0))
	if not late:
		return [points]
	var gf := int(row.get("gf", 0))
	return [points, gf - int(row.get("ga", 0)), gf]


static func _matches(competition_id: String, ids: Array) -> Array:
	var marks := PackedStringArray()
	var binds: Array = [competition_id, CompetitionRules.TIE_STAGE]
	for _id in ids:
		marks.append("?")
	var list := ",".join(marks)
	for id in ids:
		binds.append(str(id))
	for id in ids:
		binds.append(str(id))
	var sql := ("SELECT home_club_id, away_club_id, home_goals, away_goals, result_kind "
		+ "FROM league_fixture WHERE competition_id = ? AND status = 'played' "
		+ "AND stage <> ? AND (home_club_id IN (" + list + ") "
		+ "OR away_club_id IN (" + list + "));")
	return PLDatabase.rows(sql, binds)


static func _activated(group: Array, matches: Array) -> bool:
	var members := {}
	for raw in group:
		members[str((raw as Dictionary).get("club_id", ""))] = true
	var counts := {}
	for raw in matches:
		var fx: Dictionary = raw
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		if not members.has(home) or not members.has(away):
			continue
		var pair: Array = [home, away]
		pair.sort()
		var key := "%s|%s" % [str(pair[0]), str(pair[1])]
		counts[key] = int(counts.get(key, 0)) + 1
	for i in range(group.size()):
		for j in range(i + 1, group.size()):
			var pair: Array = [str((group[i] as Dictionary)["club_id"]),
				str((group[j] as Dictionary)["club_id"])]
			pair.sort()
			if int(counts.get("%s|%s" % [str(pair[0]), str(pair[1])], 0)) < 2:
				return false
	return true


static func _mini_table(group: Array, matches: Array, rules: Dictionary) -> Dictionary:
	var out := {}
	for raw in group:
		out[str((raw as Dictionary)["club_id"])] = {"points": 0, "gd": 0, "gf": 0}
	for raw in matches:
		var fx: Dictionary = raw
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		if not out.has(home) or not out.has(away):
			continue
		var hg := int(fx.get("home_goals", 0))
		var ag := int(fx.get("away_goals", 0))
		var hp := _points(hg, ag, rules)
		var ap := _points(ag, hg, rules)
		_add(out[home], hp, hg, ag)
		_add(out[away], ap, ag, hg)
	return out


static func _add(cell: Dictionary, points: int, gf: int, ga: int) -> void:
	cell["points"] = int(cell.get("points", 0)) + points
	cell["gf"] = int(cell.get("gf", 0)) + gf
	cell["gd"] = int(cell.get("gd", 0)) + gf - ga


static func _points(gf: int, ga: int, rules: Dictionary) -> int:
	if gf > ga:
		return int(rules.get("win_points", 3))
	if gf == ga:
		return int(rules.get("draw_points", 1))
	return 0


static func _forfeit_losses(group: Array, matches: Array) -> Dictionary:
	var out := {}
	for raw in group:
		out[str((raw as Dictionary)["club_id"])] = 0
	for raw in matches:
		var fx: Dictionary = raw
		if str(fx.get("result_kind", "")) != "forfeit":
			continue
		var home := str(fx.get("home_club_id", ""))
		var away := str(fx.get("away_club_id", ""))
		var hg := int(fx.get("home_goals", 0))
		var ag := int(fx.get("away_goals", 0))
		if hg < ag and out.has(home):
			out[home] = int(out[home]) + 1
		elif ag < hg and out.has(away):
			out[away] = int(out[away]) + 1
	return out


static func _before(a: Dictionary, b: Dictionary, active: bool, mini: Dictionary,
		losses: Dictionary, seats: Dictionary = {}, greek: bool = false,
		away: Dictionary = {}) -> bool:
	if active:
		var va: Dictionary = mini.get(str(a.get("club_id", "")), {})
		var vb: Dictionary = mini.get(str(b.get("club_id", "")), {})
		if int(va.get("points", 0)) != int(vb.get("points", 0)):
			return int(va.get("points", 0)) > int(vb.get("points", 0))
		if int(va.get("gd", 0)) != int(vb.get("gd", 0)):
			return int(va.get("gd", 0)) > int(vb.get("gd", 0))
		if not greek and int(va.get("gf", 0)) != int(vb.get("gf", 0)):
			return int(va.get("gf", 0)) > int(vb.get("gf", 0))
	if greek and not seats.is_empty():
		var sa := int(seats.get(str(a.get("club_id", "")), 0))
		var sb := int(seats.get(str(b.get("club_id", "")), 0))
		if sa > 0 and sb > 0 and sa != sb:
			return sa < sb
	var gda := int(a.get("gf", 0)) - int(a.get("ga", 0))
	var gdb := int(b.get("gf", 0)) - int(b.get("ga", 0))
	if gda != gdb:
		return gda > gdb
	if int(a.get("gf", 0)) != int(b.get("gf", 0)):
		return int(a.get("gf", 0)) > int(b.get("gf", 0))
	if not away.is_empty():
		return _away_before(a, b, away)
	if not greek:
		var la := int(losses.get(str(a.get("club_id", "")), 0))
		var lb := int(losses.get(str(b.get("club_id", "")), 0))
		if la != lb:
			return la < lb
	return str(a.get("club_name", a.get("club_id", ""))) \
		< str(b.get("club_name", b.get("club_id", "")))

static func _away_record(group: Array, matches: Array) -> Dictionary:
	var out := {}
	for raw in group:
		out[str((raw as Dictionary)["club_id"])] = {"wins": 0, "gf": 0}
	for raw in matches:
		var fx: Dictionary = raw
		var club := str(fx.get("away_club_id", ""))
		if not out.has(club):
			continue
		var hg := int(fx.get("home_goals", 0))
		var ag := int(fx.get("away_goals", 0))
		var cell: Dictionary = out[club]
		cell["gf"] = int(cell["gf"]) + ag
		if ag > hg:
			cell["wins"] = int(cell["wins"]) + 1
	return out


static func _away_before(a: Dictionary, b: Dictionary, away: Dictionary) -> bool:
	if int(a.get("won", 0)) != int(b.get("won", 0)):
		return int(a.get("won", 0)) > int(b.get("won", 0))
	var va: Dictionary = away.get(str(a.get("club_id", "")), {})
	var vb: Dictionary = away.get(str(b.get("club_id", "")), {})
	if int(va.get("wins", 0)) != int(vb.get("wins", 0)):
		return int(va.get("wins", 0)) > int(vb.get("wins", 0))
	if int(va.get("gf", 0)) != int(vb.get("gf", 0)):
		return int(va.get("gf", 0)) > int(vb.get("gf", 0))
	return str(a.get("club_name", a.get("club_id", ""))) \
		< str(b.get("club_name", b.get("club_id", "")))


static func bands(lock: Dictionary) -> Array:
	if lock.has("band1"):
		var out: Array = []
		while lock.has("band%d" % (out.size() + 1)):
			out.append(lock["band%d" % (out.size() + 1)])
		return out
	if lock.has("championship"):
		return [lock.get("championship", []), lock.get("europe", lock.get("middle", [])),
			lock.get("relegation", [])]
	return [lock.get("top", []), lock.get("bottom", [])]


static func sort_locked(competition_id: String, rows: Array, rules: Dictionary,
		lock: Dictionary) -> Array:
	var band_rows := bands(lock)
	var band_of := {}
	var seats := {}
	var seat := 0
	for index in range(band_rows.size()):
		for club_id in (band_rows[index] as Array):
			seat += 1
			band_of[str(club_id)] = index
			seats[str(club_id)] = seat
	var out: Array = []
	var bucket: Array = []
	var current := -1
	for row in rows:
		var band := int(band_of.get(str((row as Dictionary).get("club_id", "")), 999))
		if bucket.is_empty():
			bucket = [row]
			current = band
			continue
		if band == current:
			bucket.append(row)
			continue
		out.append_array(sort_table(competition_id, bucket, rules, seats))
		bucket = [row]
		current = band
	if not bucket.is_empty():
		out.append_array(sort_table(competition_id, bucket, rules, seats))
	return out
