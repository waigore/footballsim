class_name ScottishSplit
extends RefCounted


const META := "spl_split_lock"
const SPL := "SPL"
const AFTER := 33
const HALF := 6
const ROUNDS := 5
const PRE := 198


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, SPL)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)
	GreekSplit.clear(season)
	CzechSplit.clear(season)
	AustrianSplit.clear(season)


static func pre_split_complete(season: LeagueSeason) -> bool:
	return SplitLock.pre_split_complete(season, SPL, AFTER, PRE)


static func post_installed(season: LeagueSeason) -> bool:
	return SplitLock.post_installed(season, SPL, AFTER)


static func maybe_apply(season: LeagueSeason) -> bool:
	var spl := _maybe_apply_spl(season)
	var gsl := GreekSplit.maybe_apply(season)
	var cz1 := CzechSplit.maybe_apply(season)
	var abl := AustrianSplit.maybe_apply(season)
	return spl or gsl or cz1 or abl


static func _maybe_apply_spl(season: LeagueSeason) -> bool:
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
	return _install(season, {
		"season": season.save.season_index(), "top": top, "bottom": bottom, "settled": false,
	})


static func settle(season: LeagueSeason) -> bool:
	var spl := SplitLock.settle(season, META)
	var gsl := GreekSplit.settle(season)
	var cz1 := CzechSplit.settle(season)
	var abl := AustrianSplit.settle(season)
	return spl or gsl or cz1 or abl


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func _install(season: LeagueSeason, lock: Dictionary) -> bool:
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	if top.size() != HALF or bottom.size() != HALF:
		return false
	var home_of := SplitLock.pair_home_counts(SPL, AFTER)
	var rounds: Array = []
	var top_rounds := _half_rounds(top, home_of)
	var bottom_rounds := _half_rounds(bottom, home_of)
	for r in range(ROUNDS):
		for pair in (top_rounds[r] as Array):
			rounds.append([AFTER + 1 + r, pair[0], pair[1]])
		for pair in (bottom_rounds[r] as Array):
			rounds.append([AFTER + 1 + r, pair[0], pair[1]])
	var kickoffs := SplitLock.dates(season, SPL, AFTER, ROUNDS, "2027-01-01")
	SplitLock.write_fixtures(SPL, "spl-sp", rounds, kickoffs, season.save.season_index(), AFTER)
	season.save.put_meta(META, JSON.stringify(lock))
	return true


static func _half_rounds(clubs: Array, home_of: Dictionary) -> Array:
	var rounds: Array = []
	for round in FixtureCalendar.pairings(clubs):
		var out: Array = []
		for pair in round:
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home := SplitLock.post_home(a, b, home_of)
			out.append([home, b if home == a else a])
		rounds.append(out)
	return rounds
