class_name ScottishSplit
extends RefCounted


const META := "spl_split_lock"
const SPL := "SPL"
const AFTER := 33
const HALF := 6
const PRE := 198
const SPEC := {"meta": META, "competition_id": SPL, "after": AFTER, "pre": PRE,
	"clubs": HALF * 2, "prefix": "spl-sp"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, SPL)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func pre_split_complete(season: LeagueSeason) -> bool:
	return SplitLock.pre_split_complete(season, SPL, AFTER, PRE)


static func post_installed(season: LeagueSeason) -> bool:
	return SplitLock.post_installed(season, SPL, AFTER)


static func maybe_apply(season: LeagueSeason) -> bool:
	var step := SplitLock.next_step(season, SPEC)
	if step.has("lock"):
		return _install(season, step["lock"])
	if step.has("rows"):
		var rows: Array = step["rows"]
		var top: Array = []
		var bottom: Array = []
		for i in range(HALF * 2):
			var club := str((rows[i] as Dictionary)["club_id"])
			if i < HALF:
				top.append(club)
			else:
				bottom.append(club)
		return _install(season, {
			"season": season.save.season_index(), "top": top, "bottom": bottom,
			"settled": false,
		})
	return false


static func settle(season: LeagueSeason) -> bool:
	return SplitLock.settle(season, META)


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func _install(season: LeagueSeason, lock: Dictionary) -> bool:
	var top: Array = lock.get("top", [])
	var bottom: Array = lock.get("bottom", [])
	if top.size() != HALF or bottom.size() != HALF:
		return false
	var home_of := SplitLock.pair_home_counts(SPL, AFTER)
	var host := func(a: String, b: String) -> String: return SplitLock.post_home(a, b, home_of)
	return SplitLock.install(season, SPEC,
		[SplitLock.orient(top, host), SplitLock.orient(bottom, host)], lock, "2027-01-01")
