class_name CzechSplit
extends RefCounted


const META := "cz1_split_lock"
const CZ1 := "CZ1"
const AFTER := 30
const CHAMP := 6
const MIDDLE := 4
const RELEG := 6
const ROUNDS := 5
const PRE_TOTAL := 240


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null or competition_id != CZ1:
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
	if not season.save.actives.has(CZ1):
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS total, SUM(CASE WHEN status = 'played' THEN 1 ELSE 0 END) AS done "
		+ "FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[CZ1, AFTER])
	var total := int(row.get("total", 0))
	return total == PRE_TOTAL and int(row.get("done", 0)) == total


static func post_installed(season: LeagueSeason) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? AND matchday > ?;",
		[CZ1, AFTER])
	return int(row.get("n", 0)) > 0


static func maybe_apply(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.actives.has(CZ1):
		return false
	var lock := locked(season.save, CZ1)
	if not lock.is_empty():
		if post_installed(season):
			return false
		return _install(season, lock)
	if not pre_split_complete(season):
		return false
	var rows: Array = season.record.standings.table(CZ1)
	if rows.size() < CHAMP + MIDDLE + RELEG:
		return false
	var championship: Array = []
	var locked_mid: Array = []
	var relegation: Array = []
	for i in range(rows.size()):
		var club := str((rows[i] as Dictionary)["club_id"])
		if i < CHAMP:
			championship.append(club)
		elif i < CHAMP + MIDDLE:
			locked_mid.append(club)
		else:
			relegation.append(club)
	var lock_rows := {
		"season": season.save.season_index(),
		"championship": championship,
		"locked": locked_mid,
		"relegation": relegation,
		"settled": false,
	}
	return _install(season, lock_rows)


static func settle(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	var lock := locked(season.save, CZ1)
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
	var locked_mid: Array = lock.get("locked", [])
	var relegation: Array = lock.get("relegation", [])
	if championship.size() != CHAMP or locked_mid.size() != MIDDLE \
			or relegation.size() != RELEG:
		return false
	var rounds: Array = []
	var champ_rounds := _band_rounds(championship)
	var releg_rounds := _band_rounds(relegation)
	var dates := _dates(season, ROUNDS)
	for r in range(ROUNDS):
		for pair in (champ_rounds[r] as Array):
			rounds.append([AFTER + 1 + r, pair[0], pair[1]])
		for pair in (releg_rounds[r] as Array):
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
			"cz1-sp%02d-%s-%s" % [matchday, home, away], CZ1, matchday, date, kickoff,
			home, away, season_index,
		])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES " + ", ".join(values) + ";", binds)
	season.save.put_meta(META, JSON.stringify(lock))
	return true


static func _band_rounds(clubs: Array) -> Array:
	var host_of := _quota_hosts(clubs)
	var rounds: Array = []
	for round in FixtureCalendar.pairings(clubs):
		var out: Array = []
		for pair in round:
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home := str(host_of.get(_pair_key(a, b), a))
			out.append([home, b if home == a else a])
		rounds.append(out)
	return rounds


static func _quota_hosts(clubs: Array) -> Dictionary:
	var quotas: Dictionary = {}
	var seed_of: Dictionary = {}
	for i in range(clubs.size()):
		var club_id := str(clubs[i])
		quotas[club_id] = 3 if i < 3 else 2
		seed_of[club_id] = i
	var pending: Dictionary = {}
	for i in range(clubs.size()):
		for j in range(i + 1, clubs.size()):
			pending[_pair_key(str(clubs[i]), str(clubs[j]))] = true
	var host_of: Dictionary = {}
	while not pending.is_empty():
		var best_key := ""
		var best_rank: Array = []
		for key in pending.keys():
			var parts: PackedStringArray = str(key).split("|")
			var a := str(parts[0])
			var b := str(parts[1])
			var qa := int(quotas.get(a, 0))
			var qb := int(quotas.get(b, 0))
			var rank: Array = [maxi(qa, qb), mini(qa, qb),
				mini(int(seed_of.get(a, 0)), int(seed_of.get(b, 0))),
				maxi(int(seed_of.get(a, 0)), int(seed_of.get(b, 0)))]
			if best_key == "" or _rank_less(rank, best_rank):
				best_key = str(key)
				best_rank = rank
		pending.erase(best_key)
		var ends: PackedStringArray = best_key.split("|")
		var left := str(ends[0])
		var right := str(ends[1])
		var home := _quota_home(left, right, quotas, seed_of)
		host_of[best_key] = home
		quotas[home] = int(quotas.get(home, 0)) - 1
	return host_of


static func _rank_less(a: Array, b: Array) -> bool:
	for i in range(mini(a.size(), b.size())):
		if int(a[i]) != int(b[i]):
			return int(a[i]) < int(b[i])
	return a.size() < b.size()


static func _quota_home(a: String, b: String, quotas: Dictionary, seed_of: Dictionary) -> String:
	var qa := int(quotas.get(a, 0))
	var qb := int(quotas.get(b, 0))
	if qa != qb:
		return a if qa > qb else b
	return a if int(seed_of.get(a, 0)) <= int(seed_of.get(b, 0)) else b


static func _pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func _dates(season: LeagueSeason, count: int) -> Array:
	var row := PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id = ? AND matchday <= ?;",
		[CZ1, AFTER])
	var base := str(row.get("d", ""))
	if base == "":
		base = str(season.save.current_date())
	if base == "":
		base = str(season.save.rules_for(CZ1).get("season_start", "2026-07-18"))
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
