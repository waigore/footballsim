class_name GreekSplit
extends RefCounted


const META := "slg_split_lock"
const GSL := "GSL"
const AFTER := 26
const CHAMP := 4
const EUROPE := 4
const REL := 6
const CLUBS := 14
const PRE := 182
const ROUNDS_SHORT := 6
const ROUNDS_LONG := 10


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null or competition_id != GSL:
		return {}
	var raw := str(save.meta.get(META, ""))
	if raw == "":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


static func clear(season: LeagueSeason) -> void:
	if season == null or season.save == null:
		return
	if str(season.save.meta.get(META, "")) != "":
		season.save.put_meta(META, "{}")


static func pre_split_complete(season: LeagueSeason) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	if not season.save.actives.has(GSL):
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[GSL, AFTER])
	var total := int(row.get("total", 0))
	return total == PRE and int(row.get("done", 0)) == total


static func post_installed(season: LeagueSeason) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND matchday > ?;",
		[GSL, AFTER])
	return int(row.get("n", 0)) > 0


static func maybe_apply(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.actives.has(GSL):
		return false
	var lock := locked(season.save, GSL)
	if not lock.is_empty():
		if post_installed(season):
			return false
		return _install(season, lock)
	if not pre_split_complete(season):
		return false
	var rows: Array = season.record.standings.table(GSL)
	if rows.size() < CLUBS:
		return false
	return _install(season, _bands(season, rows))


static func settle(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	var lock := locked(season.save, GSL)
	if lock.is_empty() or bool(lock.get("settled", false)):
		return false
	season.record.standings.recompute()
	FixtureScheduler.apply(season.save)
	lock["settled"] = true
	season.save.put_meta(META, JSON.stringify(lock))
	return true


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func _install(season: LeagueSeason, lock: Dictionary) -> bool:
	var championship: Array = lock.get("championship", [])
	var europe: Array = lock.get("europe", [])
	var relegation: Array = lock.get("relegation", [])
	if championship.size() != CHAMP or europe.size() != EUROPE or relegation.size() != REL:
		return false
	var home_of := _pair_home_counts(season)
	var rounds := _rounds(championship, europe, relegation, home_of)
	if not _write(season, rounds):
		return false
	season.save.put_meta(META, JSON.stringify(lock))
	season.record.standings.recompute()
	return true


static func _bands(season: LeagueSeason, rows: Array) -> Dictionary:
	var championship: Array = []
	var europe: Array = []
	var relegation: Array = []
	var pts_delta: Dictionary = {}
	for i in range(CLUBS):
		var row: Dictionary = rows[i]
		var club := str(row["club_id"])
		if i < CHAMP:
			championship.append(club)
		elif i < CHAMP + EUROPE:
			europe.append(club)
			var reg := int(row.get("points", 0))
			var start := int((reg + 1) / 2)
			pts_delta[club] = start - reg
		else:
			relegation.append(club)
	return {
		"season": season.save.season_index(),
		"championship": championship,
		"europe": europe,
		"relegation": relegation,
		"pts_delta": pts_delta,
		"settled": false,
	}


static func _rounds(championship: Array, europe: Array, relegation: Array,
		home_of: Dictionary) -> Array:
	var bands: Array = [
		_band_rounds(championship, home_of),
		_band_rounds(europe, home_of),
		_band_rounds(relegation, home_of),
	]
	var out: Array = []
	for r in range(ROUNDS_LONG):
		for band in bands:
			if r >= (band as Array).size():
				continue
			for pair in (band[r] as Array):
				out.append([AFTER + 1 + r, (pair as Array)[0], (pair as Array)[1]])
	return out


static func _band_rounds(clubs: Array, home_of: Dictionary) -> Array:
	var first: Array = []
	for round in FixtureCalendar.pairings(clubs):
		var oriented: Array = []
		for pair in round:
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home := _post_home(a, b, home_of)
			oriented.append([home, b if home == a else a])
		first.append(oriented)
	var rounds: Array = first.duplicate(true)
	for round in first:
		var flipped: Array = []
		for pair in round:
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		rounds.append(flipped)
	return rounds


static func _write(season: LeagueSeason, rounds: Array) -> bool:
	if rounds.is_empty():
		return false
	var dates := _dates(season, ROUNDS_LONG)
	var season_index := season.save.season_index()
	var values: Array = []
	var binds: Array = []
	for i in range(rounds.size()):
		var row: Array = rounds[i]
		var matchday := int(row[0])
		var home := str(row[1])
		var away := str(row[2])
		var date: String = dates[mini(matchday - AFTER - 1, dates.size() - 1)]
		var kickoff: String = str(FixtureCalendar.KICKOFF_TIMES[
			i % FixtureCalendar.KICKOFF_TIMES.size()])
		values.append("(?, ?, ?, ?, ?, ?, ?, 'pending', 0, 0, '', 0, ?)")
		binds.append_array([
			"gsl-sp%02d-%s-%s" % [matchday, home, away], GSL, matchday, date, kickoff,
			home, away, season_index,
		])
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES " + ", ".join(values) + ";", binds)


static func _post_home(a: String, b: String, home_of: Dictionary) -> String:
	var counts: Dictionary = home_of.get(_pair_key(a, b), {})
	var homes_a := int(counts.get(a, 0))
	var homes_b := int(counts.get(b, 0))
	if homes_a == homes_b:
		return a
	return a if homes_a < homes_b else b


static func _pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func _pair_home_counts(season: LeagueSeason) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "AND matchday <= ?;", [GSL, AFTER]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var key := _pair_key(home, away)
		var cell: Dictionary = out.get(key, {})
		cell[home] = int(cell.get(home, 0)) + 1
		out[key] = cell
	return out


static func _dates(season: LeagueSeason, count: int) -> Array:
	var row := PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[GSL, AFTER])
	var base := str(row.get("d", ""))
	if base == "":
		base = str(season.save.current_date())
	if base == "":
		base = str(season.save.rules_for(GSL).get("season_start", "2026-08-22"))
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
