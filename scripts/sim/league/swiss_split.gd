class_name SwissSplit
extends RefCounted


const META := "ssl_split_lock"
const SSL := "SSL"
const AFTER := 33
const HALF := 6
const ROUNDS := 5
const PRE := 198
const HALVES := {"top": HALF, "bottom": HALF}
const SPEC := {"meta": META, "competition_id": SSL, "after": AFTER, "pre": PRE, "clubs": 12,
	"prefix": "ssl-sp"}
const FALLBACK := "2027-04-25"


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, SSL)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func settle(season: LeagueSeason) -> bool:
	return SplitLock.settle(season, META)


static func maybe_apply(season: LeagueSeason) -> bool:
	return SplitLock.apply_bands(season, SPEC, HALVES, 1, FALLBACK)
