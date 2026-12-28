class_name IsraeliSplit
extends RefCounted


const IPL := "IPL"
const IL2 := "IL2"
const META := {"IPL": "ipl_split_lock", "IL2": "il2_split_lock"}
const SPECS := {
	"IPL": {"meta": "ipl_split_lock", "competition_id": "IPL", "after": 26, "pre": 182,
		"clubs": 14, "prefix": "ipl-sp"},
	"IL2": {"meta": "il2_split_lock", "competition_id": "IL2", "after": 30, "pre": 240,
		"clubs": 16, "prefix": "il2-sp"},
}
const SIZES := {
	"IPL": {"top": 6, "bottom": 8},
	"IL2": {"top": 8, "bottom": 8},
}
const LEGS := {
	"IPL": {"top": 2, "bottom": 1},
	"IL2": {"top": 1, "bottom": 1},
}
const FALLBACK := {"IPL": "2026-08-22", "IL2": "2026-08-29"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	if not META.has(competition_id):
		return {}
	return SplitLock.locked(save, str(META[competition_id]), competition_id,
		competition_id)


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
	if not SPECS.has(competition_id):
		return false
	var spec: Dictionary = SPECS[competition_id]
	var sizes: Dictionary = SIZES[competition_id]
	var lock := SplitLock.next_lock(season, spec, sizes)
	if lock.is_empty():
		return false
	var legs: Dictionary = LEGS[competition_id]
	var bands: Array = []
	for band in sizes.keys():
		var members: Array = lock[band]
		var oriented := SplitLock.orient(members, _higher_host(members))
		bands.append(SplitLock.double(oriented) if int(legs[band]) > 1 else oriented)
	return SplitLock.install(season, spec, bands, lock, str(FALLBACK[competition_id]))


static func _higher_host(members: Array) -> Callable:
	var rank := {}
	for i in range(members.size()):
		rank[str(members[i])] = i
	return func(a: String, b: String) -> String:
		return a if int(rank.get(a, 0)) < int(rank.get(b, 0)) else b
