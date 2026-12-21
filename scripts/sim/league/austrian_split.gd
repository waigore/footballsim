class_name AustrianSplit
extends RefCounted


const META := "abl_split_lock"
const ABL := "ABL"
const AFTER := 22
const BAND := 6
const CLUBS := 12
const PRE := 132
const ROUNDS := 10
const SPEC := {"meta": META, "competition_id": ABL, "after": AFTER, "pre": PRE,
	"clubs": CLUBS, "prefix": "abl-sp"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, ABL)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func settle(season: LeagueSeason) -> bool:
	return SplitLock.settle(season, META)


static func maybe_apply(season: LeagueSeason) -> bool:
	var lock := SplitLock.next_lock(season, SPEC, {"top": BAND, "bottom": BAND})
	if lock.is_empty():
		return false
	var home_of := SplitLock.pair_home_counts(ABL, AFTER)
	var host := func(a: String, b: String) -> String: return SplitLock.post_home(a, b, home_of)
	var bands: Array = [
		SplitLock.double(SplitLock.orient(lock["top"], host)),
		SplitLock.double(SplitLock.orient(lock["bottom"], host)),
	]
	return SplitLock.install(season, SPEC, bands, lock, "2026-07-24")
