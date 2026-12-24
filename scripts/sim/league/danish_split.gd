class_name DanishSplit
extends RefCounted


const AFTER := 22
const BAND := 6
const CLUBS := 12
const PRE := 132
const ROUNDS := 10
const BANDS := {"top": BAND, "bottom": BAND}
const META := {"DSL": "split_lock_dsl", "DSL2": "split_lock_dsl2"}
const FALLBACK := "2026-07-24"
const NAMES := {"DSL": "3F Superliga", "DSL2": "Betinia Liga"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, str(META.get(competition_id, "")), competition_id,
		competition_id)


static func spec(competition_id: String) -> Dictionary:
	return {"meta": str(META.get(competition_id, "")), "competition_id": competition_id,
		"after": AFTER, "pre": PRE, "clubs": CLUBS,
		"prefix": "%s-sp" % competition_id.to_lower()}


static func clear(season: LeagueSeason) -> void:
	for cid in META.keys():
		SplitLock.clear(season, str(META[cid]))


static func settle(season: LeagueSeason) -> bool:
	var out := false
	for cid in META.keys():
		if SplitLock.settle(season, str(META[cid])):
			out = true
	return out


static func maybe_apply(season: LeagueSeason, competition_id: String) -> bool:
	if not META.has(competition_id):
		return false
	return SplitLock.apply_bands(season, spec(competition_id), BANDS, 2, FALLBACK)
