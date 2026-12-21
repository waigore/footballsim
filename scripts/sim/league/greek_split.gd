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
const SPEC := {"meta": META, "competition_id": GSL, "after": AFTER, "pre": PRE,
	"clubs": CLUBS, "prefix": "gsl-sp"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, GSL)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func pre_split_complete(season: LeagueSeason) -> bool:
	return SplitLock.pre_split_complete(season, GSL, AFTER, PRE)


static func post_installed(season: LeagueSeason) -> bool:
	return SplitLock.post_installed(season, GSL, AFTER)


static func maybe_apply(season: LeagueSeason) -> bool:
	var step := SplitLock.next_step(season, SPEC)
	if step.has("lock"):
		return _install(season, step["lock"])
	if step.has("rows"):
		return _install(season, _bands(season, step["rows"]))
	return false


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
	var host := func(a: String, b: String) -> String: return SplitLock.post_home(a, b, home_of)
	var bands: Array = [
		_double(SplitLock.orient(championship, host)),
		_double(SplitLock.orient(europe, host)),
		_double(SplitLock.orient(relegation, host)),
	]
	return SplitLock.install(season, SPEC, bands, lock, "2026-08-22")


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


static func _double(first: Array) -> Array:
	var rounds: Array = first.duplicate(true)
	for round in first:
		var flipped: Array = []
		for pair in round:
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		rounds.append(flipped)
	return rounds
