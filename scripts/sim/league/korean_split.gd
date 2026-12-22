class_name KoreanSplit
extends RefCounted


const META := "kl1_split_lock"
const KL1 := "KL1"
const HALVES := {"top": 6, "bottom": 6}
const SPEC := {"meta": META, "competition_id": KL1, "after": 33, "pre": 198, "clubs": 12,
	"prefix": "kl1-sp"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, KL1)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func settle(season: LeagueSeason) -> bool:
	return SplitLock.settle(season, META)


static func maybe_apply(season: LeagueSeason) -> bool:
	return SplitLock.apply_bands(season, SPEC, HALVES, 1, "2026-10-24")
