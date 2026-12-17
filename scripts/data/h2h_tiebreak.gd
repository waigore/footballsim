class_name H2HTiebreak
extends RefCounted


static func enabled(competition_id: String, rules: Dictionary) -> bool:
	if rules.has("h2h_tiebreak"):
		return bool(rules["h2h_tiebreak"])
	return bool(LeagueRules.template(competition_id).get("h2h_tiebreak", false))


static func apply(rows: Array, competition_id: String, rules: Dictionary,
		lock: Dictionary = {}) -> Array:
	if rows.size() < 2 or not enabled(competition_id, rules):
		return rows
	var bands := _bands(rows, lock)
	var tied := _tied_ids(bands)
	if tied.is_empty():
		return rows
	var meetings := _meetings(competition_id, tied)
	var reg := _reg_index(competition_id, lock)
	var out: Array = []
	for band in bands:
		out.append_array(_order_band(band, meetings, reg, rules))
	return out


static func order_tied(group: Array, meetings: Array, reg: Dictionary,
		rules: Dictionary) -> Array:
	var ids: Array = []
	for row in group:
		ids.append(str((row as Dictionary).get("club_id", "")))
	var complete := _both_legs(ids, meetings)
	var mini := _mini(ids, meetings, rules) if complete else {}
	var copy: Array = group.duplicate()
	copy.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _before(a, b, complete, mini, reg)
	)
	return copy


static func _bands(rows: Array, lock: Dictionary) -> Array:
	if not lock.has("championship"):
		return [rows]
	var championship := {}
	var europe := {}
	var relegation := {}
	for club_id in (lock.get("championship", []) as Array):
		championship[str(club_id)] = true
	for club_id in (lock.get("europe", []) as Array):
		europe[str(club_id)] = true
	for club_id in (lock.get("relegation", []) as Array):
		relegation[str(club_id)] = true
	var top: Array = []
	var mid: Array = []
	var bottom: Array = []
	var rest: Array = []
	for row in rows:
		var club_id := str((row as Dictionary).get("club_id", ""))
		if championship.has(club_id):
			top.append(row)
		elif europe.has(club_id):
			mid.append(row)
		elif relegation.has(club_id):
			bottom.append(row)
		else:
			rest.append(row)
	var bands: Array = [top, mid, bottom]
	if not rest.is_empty():
		bands.append(rest)
	return bands


static func _tied_ids(bands: Array) -> Array:
	var seen := {}
	var ids: Array = []
	for band in bands:
		var rows: Array = band
		var index := 0
		while index < rows.size():
			var points := int((rows[index] as Dictionary).get("points", 0))
			var end := index + 1
			while end < rows.size() and int((rows[end] as Dictionary).get("points", 0)) == points:
				end += 1
			if end - index >= 2:
				for at in range(index, end):
					var club_id := str((rows[at] as Dictionary).get("club_id", ""))
					if club_id != "" and not seen.has(club_id):
						seen[club_id] = true
						ids.append(club_id)
			index = end
	return ids


static func _order_band(band: Array, meetings: Array, reg: Dictionary,
		rules: Dictionary) -> Array:
	var out: Array = []
	var index := 0
	while index < band.size():
		var points := int((band[index] as Dictionary).get("points", 0))
		var end := index + 1
		while end < band.size() and int((band[end] as Dictionary).get("points", 0)) == points:
			end += 1
		var group: Array = band.slice(index, end)
		if group.size() >= 2:
			group = order_tied(group, meetings, reg, rules)
		out.append_array(group)
		index = end
	return out


static func _reg_index(competition_id: String, lock: Dictionary) -> Dictionary:
	if competition_id != "GSL" or not lock.has("championship"):
		return {}
	var out := {}
	var index := 0
	for key in ["championship", "europe", "relegation"]:
		for club_id in (lock.get(key, []) as Array):
			out[str(club_id)] = index
			index += 1
	return out


static func _meetings(competition_id: String, ids: Array) -> Array:
	var marks := PackedStringArray()
	marks.resize(ids.size())
	marks.fill("?")
	var listed := ",".join(marks)
	var sql := ("SELECT home_club_id, away_club_id, home_goals, away_goals "
		+ "FROM league_fixture WHERE competition_id = ? AND status = 'played' "
		+ "AND home_club_id IN (%s) AND away_club_id IN (%s);" % [listed, listed])
	var binds: Array = [competition_id]
	binds.append_array(ids)
	binds.append_array(ids)
	var out: Array = []
	for row in PLDatabase.rows(sql, binds):
		out.append({
			"home": str(row["home_club_id"]),
			"away": str(row["away_club_id"]),
			"hg": int(row["home_goals"]),
			"ag": int(row["away_goals"]),
		})
	return out


static func _both_legs(ids: Array, meetings: Array) -> bool:
	if ids.size() < 2:
		return false
	var member := {}
	for id in ids:
		member[str(id)] = true
	var played := {}
	for raw in meetings:
		var meeting := raw as Dictionary
		var home := str(meeting.get("home", ""))
		var away := str(meeting.get("away", ""))
		if not member.has(home) or not member.has(away):
			continue
		var key := "%s|%s" % [home, away]
		played[key] = int(played.get(key, 0)) + 1
	for left_at in range(ids.size()):
		for right_at in range(left_at + 1, ids.size()):
			var left := str(ids[left_at])
			var right := str(ids[right_at])
			if int(played.get("%s|%s" % [left, right], 0)) < 1:
				return false
			if int(played.get("%s|%s" % [right, left], 0)) < 1:
				return false
	return true


static func _mini(ids: Array, meetings: Array, rules: Dictionary) -> Dictionary:
	var member := {}
	var acc := {}
	for id in ids:
		var club_id := str(id)
		member[club_id] = true
		acc[club_id] = {"pts": 0, "gd": 0}
	for raw in meetings:
		var meeting := raw as Dictionary
		var home := str(meeting.get("home", ""))
		var away := str(meeting.get("away", ""))
		if not member.has(home) or not member.has(away) or home == away:
			continue
		var home_goals := int(meeting.get("hg", 0))
		var away_goals := int(meeting.get("ag", 0))
		var home_row: Dictionary = acc[home]
		var away_row: Dictionary = acc[away]
		home_row["pts"] = int(home_row["pts"]) + LeagueRules.points(home_goals, away_goals, rules)
		away_row["pts"] = int(away_row["pts"]) + LeagueRules.points(away_goals, home_goals, rules)
		home_row["gd"] = int(home_row["gd"]) + home_goals - away_goals
		away_row["gd"] = int(away_row["gd"]) + away_goals - home_goals
	return acc


static func _before(a: Dictionary, b: Dictionary, complete: bool, mini: Dictionary,
		reg: Dictionary) -> bool:
	var left := str(a.get("club_id", ""))
	var right := str(b.get("club_id", ""))
	if complete:
		var left_mini: Dictionary = mini[left]
		var right_mini: Dictionary = mini[right]
		var left_pts := int(left_mini.get("pts", 0))
		var right_pts := int(right_mini.get("pts", 0))
		if left_pts != right_pts:
			return left_pts > right_pts
		var left_gd := int(left_mini.get("gd", 0))
		var right_gd := int(right_mini.get("gd", 0))
		if left_gd != right_gd:
			return left_gd > right_gd
	if not reg.is_empty():
		var left_index := int(reg.get(left, 9999))
		var right_index := int(reg.get(right, 9999))
		if left_index != right_index:
			return left_index < right_index
	var left_overall := _overall_gd(a)
	var right_overall := _overall_gd(b)
	if left_overall != right_overall:
		return left_overall > right_overall
	var left_for := int(a.get("gf", 0))
	var right_for := int(b.get("gf", 0))
	if left_for != right_for:
		return left_for > right_for
	return str(a.get("club_name", left)) < str(b.get("club_name", right))


static func _overall_gd(row: Dictionary) -> int:
	if row.has("gd"):
		return int(row["gd"])
	return int(row.get("gf", 0)) - int(row.get("ga", 0))
