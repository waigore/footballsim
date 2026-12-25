class_name SplitLock
extends RefCounted


static func locked(save: LeagueSave, meta: String, competition_id: String,
		expected: String) -> Dictionary:
	if save == null or competition_id != expected:
		return {}
	var raw := str(save.meta.get(meta, ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func clear(season: LeagueSeason, meta: String) -> void:
	if season == null or season.save == null:
		return
	if str(season.save.meta.get(meta, "")) != "":
		season.save.put_meta(meta, "{}")


static func pre_split_complete(season: LeagueSeason, competition_id: String,
		after: int, expected: int) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	if not season.save.actives.has(competition_id):
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[competition_id, after])
	var total := int(row.get("total", 0))
	return total == expected and int(row.get("done", 0)) == total


static func post_installed(season: LeagueSeason, competition_id: String, after: int) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND matchday > ?;",
		[competition_id, after])
	return int(row.get("n", 0)) > 0


static func next_step(season: LeagueSeason, spec: Dictionary) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {}
	var cid := str(spec["competition_id"])
	var after := int(spec["after"])
	if not season.save.actives.has(cid):
		return {}
	var lock := locked(season.save, str(spec["meta"]), cid, cid)
	if not lock.is_empty():
		return {} if post_installed(season, cid, after) else {"lock": lock}
	if not pre_split_complete(season, cid, after, int(spec["pre"])):
		return {}
	var rows: Array = season.record.standings.table(cid)
	return {"rows": rows} if rows.size() >= int(spec["clubs"]) else {}


static func install(season: LeagueSeason, spec: Dictionary, bands: Array,
		lock: Dictionary, fallback: String) -> bool:
	var cid := str(spec["competition_id"])
	var after := int(spec["after"])
	var longest := 0
	for band in bands:
		longest = maxi(longest, (band as Array).size())
	var rounds: Array = []
	for r in range(longest):
		for band in bands:
			if r >= (band as Array).size():
				continue
			for pair in (band[r] as Array):
				rounds.append([after + 1 + r, (pair as Array)[0], (pair as Array)[1]])
	var kickoffs := dates(season, cid, after, longest, fallback)
	if not write_fixtures(cid, str(spec["prefix"]), rounds, kickoffs,
			season.save.season_index(), after):
		return false
	season.save.put_meta(str(spec["meta"]), JSON.stringify(lock))
	season.record.standings.recompute()
	return true


static func apply_bands(season: LeagueSeason, spec: Dictionary, sizes: Dictionary,
		legs: int, fallback: String) -> bool:
	var lock := next_lock(season, spec, sizes)
	if lock.is_empty():
		return false
	return install_bands(season, spec, sizes, lock, legs, fallback)


static func install_bands(season: LeagueSeason, spec: Dictionary, sizes: Dictionary,
		lock: Dictionary, legs: int, fallback: String) -> bool:
	var home_of := pair_home_counts(str(spec["competition_id"]), int(spec["after"]))
	var host := func(a: String, b: String) -> String: return post_home(a, b, home_of)
	var bands: Array = []
	for band in sizes:
		var first := orient(lock[band], host)
		bands.append(double(first) if legs > 1 else first)
	return install(season, spec, bands, lock, fallback)


static func orient(clubs: Array, host: Callable) -> Array:
	var out: Array = []
	for round in FixtureCalendar.pairings(clubs):
		var oriented: Array = []
		for pair in round:
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home := str(host.call(a, b))
			oriented.append([home, b if home == a else a])
		out.append(oriented)
	return out


static func next_lock(season: LeagueSeason, spec: Dictionary, bands: Dictionary) -> Dictionary:
	var step := next_step(season, spec)
	if step.has("rows"):
		step["lock"] = _cut(season, step["rows"], bands)
	var lock: Dictionary = step.get("lock", {})
	for band in bands:
		if (lock.get(band, []) as Array).size() != int(bands[band]):
			return {}
	return lock


static func _cut(season: LeagueSeason, rows: Array, bands: Dictionary) -> Dictionary:
	var lock := {"season": season.save.season_index(), "settled": false}
	var at := 0
	for band in bands:
		var ids: Array = []
		for row in rows.slice(at, at + int(bands[band])):
			ids.append(str((row as Dictionary)["club_id"]))
		lock[band] = ids
		at += int(bands[band])
	return lock


static func double(first: Array) -> Array:
	var rounds: Array = first.duplicate(true)
	for round in first:
		var flipped: Array = []
		for pair in round:
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		rounds.append(flipped)
	return rounds


static func settle(season: LeagueSeason, meta: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	var raw := str(season.save.meta.get(meta, ""))
	if raw == "":
		return false
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary) or (parsed as Dictionary).is_empty():
		return false
	var lock: Dictionary = parsed
	if bool(lock.get("settled", false)):
		return false
	season.record.standings.recompute()
	FixtureScheduler.apply(season.save)
	lock["settled"] = true
	season.save.put_meta(meta, JSON.stringify(lock))
	return true


static func pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func post_home(a: String, b: String, home_of: Dictionary) -> String:
	var counts: Dictionary = home_of.get(pair_key(a, b), {})
	var homes_a := int(counts.get(a, 0))
	var homes_b := int(counts.get(b, 0))
	if homes_a == homes_b:
		return a
	return a if homes_a < homes_b else b


static func pair_home_counts(competition_id: String, after: int) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "AND matchday <= ?;", [competition_id, after]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var key := pair_key(home, away)
		var cell: Dictionary = out.get(key, {})
		cell[home] = int(cell.get(home, 0)) + 1
		out[key] = cell
	return out


static func dates(season: LeagueSeason, competition_id: String, after: int, count: int,
		fallback: String) -> Array:
	var row := PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[competition_id, after])
	var base := str(row.get("d", ""))
	if base == "":
		base = str(season.save.current_date())
	if base == "":
		base = str(season.save.rules_for(competition_id).get("season_start", fallback))
	var out: Array = []
	var day := FixtureCalendar.days_from(base)
	var guard := 0
	while out.size() < count and guard < 180:
		guard += 1
		day += 1
		if FixtureCalendar.weekday_of(day) == 6:
			out.append(FixtureCalendar.date_from(day))
	while out.size() < count:
		out.append(FixtureCalendar.date_from(day + 7 * (out.size() + 1)))
	return out


static func write_fixtures(competition_id: String, id_prefix: String, rounds: Array,
		kickoffs: Array, season_index: int, after: int) -> bool:
	if rounds.is_empty() or kickoffs.is_empty():
		return false
	var values: Array = []
	var binds: Array = []
	for i in range(rounds.size()):
		var row: Array = rounds[i]
		var matchday := int(row[0])
		var home := str(row[1])
		var away := str(row[2])
		var date: String = kickoffs[mini(matchday - after - 1, kickoffs.size() - 1)]
		var kickoff: String = str(FixtureCalendar.KICKOFF_TIMES[
			i % FixtureCalendar.KICKOFF_TIMES.size()])
		values.append("(?, ?, ?, ?, ?, ?, ?, 'pending', 0, 0, '', 0, ?)")
		binds.append_array([
			"%s%02d-%s-%s" % [id_prefix, matchday, home, away], competition_id, matchday,
			date, kickoff, home, away, season_index,
		])
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES " + ", ".join(values) + ";", binds)
