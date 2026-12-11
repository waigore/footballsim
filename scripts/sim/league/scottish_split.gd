class_name ScottishSplit
extends RefCounted


const META := "spl_split_lock"
const SPL := "SPL"
const AFTER := 33
const HALF := 6
const ROUNDS := 5


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null or competition_id != SPL:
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
	if not season.save.actives.has(SPL):
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[SPL, AFTER])
	var total := int(row.get("total", 0))
	return total == 198 and int(row.get("done", 0)) == total


static func post_installed(season: LeagueSeason) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND matchday > ?;",
		[SPL, AFTER])
	return int(row.get("n", 0)) > 0


static func maybe_apply(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.actives.has(SPL):
		return false
	var lock := locked(season.save, SPL)
	if not lock.is_empty():
		if post_installed(season):
			return false
		return _install(season, lock)
	if not pre_split_complete(season):
		return false
	var rows: Array = season.record.standings.table(SPL)
	if rows.size() < HALF * 2:
		return false
	var top: Array = []
	var bottom: Array = []
	for i in range(rows.size()):
		var club := str((rows[i] as Dictionary)["club_id"])
		if i < HALF:
			top.append(club)
		else:
			bottom.append(club)
	var lock_rows := {
		"season": season.save.season_index(), "top": top, "bottom": bottom, "settled": false,
	}
	return _install(season, lock_rows)


static func settle(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	var lock := locked(season.save, SPL)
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
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	if top.size() != HALF or bottom.size() != HALF:
		return false
	var home_of := _pair_home_counts(season)
	var rounds: Array = []
	var top_rounds := _half_rounds(top, home_of)
	var bottom_rounds := _half_rounds(bottom, home_of)
	var dates := _dates(season, ROUNDS)
	for r in range(ROUNDS):
		for pair in (top_rounds[r] as Array):
			rounds.append([AFTER + 1 + r, pair[0], pair[1]])
		for pair in (bottom_rounds[r] as Array):
			rounds.append([AFTER + 1 + r, pair[0], pair[1]])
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
			"spl-sp%02d-%s-%s" % [matchday, home, away], SPL, matchday, date, kickoff,
			home, away, season_index,
		])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES " + ", ".join(values) + ";", binds)
	season.save.put_meta(META, JSON.stringify(lock))
	return true


static func _half_rounds(clubs: Array, home_of: Dictionary) -> Array:
	var rounds: Array = []
	for round in FixtureCalendar.pairings(clubs):
		var out: Array = []
		for pair in round:
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home := _post_home(a, b, home_of)
			out.append([home, b if home == a else a])
		rounds.append(out)
	return rounds


static func _post_home(a: String, b: String, home_of: Dictionary) -> String:
	var key := _pair_key(a, b)
	var counts: Dictionary = home_of.get(key, {})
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
			+ "AND matchday <= ?;", [SPL, AFTER]):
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
		[SPL, AFTER])
	var base := str(row.get("d", ""))
	if base == "":
		base = str(season.save.current_date())
	if base == "":
		base = str(season.save.rules_for(SPL).get("season_start", "2027-01-01"))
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
