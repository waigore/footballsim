class_name CzechSplit
extends RefCounted


const META := "cz1_split_lock"
const CZ1 := "CZ1"
const AFTER := 30
const CHAMP := 6
const MIDDLE := 4
const REL := 6
const CLUBS := 16
const PRE := 240
const ROUNDS := 5
const HOSTS_THREE := 3


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, CZ1)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func pre_split_complete(season: LeagueSeason) -> bool:
	return SplitLock.pre_split_complete(season, CZ1, AFTER, PRE)


static func post_installed(season: LeagueSeason) -> bool:
	return SplitLock.post_installed(season, CZ1, AFTER)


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
	if rows.size() < CLUBS:
		return false
	return _install(season, _bands(season, rows))


static func settle(season: LeagueSeason) -> bool:
	return SplitLock.settle(season, META)


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func host(seed_a: int, seed_b: int) -> int:
	var top_a := seed_a < HOSTS_THREE
	var top_b := seed_b < HOSTS_THREE
	if top_a == top_b:
		return seed_a if posmod(seed_b - seed_a, HOSTS_THREE) == 1 else seed_b
	var top := seed_a if top_a else seed_b
	var low := seed_b if top_a else seed_a
	return low if low == top + HOSTS_THREE else top


static func _install(season: LeagueSeason, lock: Dictionary) -> bool:
	var championship: Array = lock.get("championship", [])
	var middle: Array = lock.get("middle", [])
	var relegation: Array = lock.get("relegation", [])
	if championship.size() != CHAMP or middle.size() != MIDDLE or relegation.size() != REL:
		return false
	var bands: Array = [_band_rounds(championship), _band_rounds(relegation)]
	var rounds: Array = []
	for r in range(ROUNDS):
		for band in bands:
			for pair in (band[r] as Array):
				rounds.append([AFTER + 1 + r, (pair as Array)[0], (pair as Array)[1]])
	var kickoffs := SplitLock.dates(season, CZ1, AFTER, ROUNDS, "2026-07-18")
	if not SplitLock.write_fixtures(
			CZ1, "cz1-sp", rounds, kickoffs, season.save.season_index(), AFTER):
		return false
	season.save.put_meta(META, JSON.stringify(lock))
	season.record.standings.recompute()
	return true


static func _bands(season: LeagueSeason, rows: Array) -> Dictionary:
	var championship: Array = []
	var middle: Array = []
	var relegation: Array = []
	for i in range(CLUBS):
		var club := str((rows[i] as Dictionary)["club_id"])
		if i < CHAMP:
			championship.append(club)
		elif i < CHAMP + MIDDLE:
			middle.append(club)
		else:
			relegation.append(club)
	return {
		"season": season.save.season_index(),
		"championship": championship,
		"middle": middle,
		"relegation": relegation,
		"settled": false,
	}


static func _band_rounds(clubs: Array) -> Array:
	var seed_of := {}
	for i in range(clubs.size()):
		seed_of[str(clubs[i])] = i
	var rounds: Array = []
	for round in FixtureCalendar.pairings(clubs):
		var oriented: Array = []
		for pair in round:
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home_seed := host(int(seed_of[a]), int(seed_of[b]))
			var home := str(clubs[home_seed])
			oriented.append([home, b if home == a else a])
		rounds.append(oriented)
	return rounds
