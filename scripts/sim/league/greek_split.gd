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
	return SplitLock.locked(save, META, competition_id, GSL)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func pre_split_complete(season: LeagueSeason) -> bool:
	return SplitLock.pre_split_complete(season, GSL, AFTER, PRE)


static func post_installed(season: LeagueSeason) -> bool:
	return SplitLock.post_installed(season, GSL, AFTER)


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
	return SplitLock.settle(season, META)


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func _install(season: LeagueSeason, lock: Dictionary) -> bool:
	var championship: Array = lock.get("championship", [])
	var europe: Array = lock.get("europe", [])
	var relegation: Array = lock.get("relegation", [])
	if championship.size() != CHAMP or europe.size() != EUROPE or relegation.size() != REL:
		return false
	var home_of := SplitLock.pair_home_counts(GSL, AFTER)
	var rounds := _rounds(championship, europe, relegation, home_of)
	var kickoffs := SplitLock.dates(season, GSL, AFTER, ROUNDS_LONG, "2026-08-22")
	if not SplitLock.write_fixtures(
			GSL, "gsl-sp", rounds, kickoffs, season.save.season_index(), AFTER):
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
			var home := SplitLock.post_home(a, b, home_of)
			oriented.append([home, b if home == a else a])
		first.append(oriented)
	var rounds: Array = first.duplicate(true)
	for round in first:
		var flipped: Array = []
		for pair in round:
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		rounds.append(flipped)
	return rounds
