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
const SPEC := {"meta": META, "competition_id": CZ1, "after": AFTER, "pre": PRE,
	"clubs": CLUBS, "prefix": "cz1-sp"}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, META, competition_id, CZ1)


static func clear(season: LeagueSeason) -> void:
	SplitLock.clear(season, META)


static func settle(season: LeagueSeason) -> bool:
	return SplitLock.settle(season, META)


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func maybe_apply(season: LeagueSeason) -> bool:
	var step := SplitLock.next_step(season, SPEC)
	if step.has("rows"):
		var rows: Array = step["rows"]
		var ids: Array = []
		for i in range(CLUBS):
			ids.append(str((rows[i] as Dictionary)["club_id"]))
		step["lock"] = {"season": season.save.season_index(), "settled": false,
			"championship": ids.slice(0, CHAMP), "middle": ids.slice(CHAMP, CHAMP + MIDDLE),
			"relegation": ids.slice(CHAMP + MIDDLE, CLUBS)}
	if not step.has("lock"):
		return false
	var lock: Dictionary = step["lock"]
	var top: Array = lock.get("championship", [])
	var low: Array = lock.get("relegation", [])
	if top.size() != CHAMP or (lock.get("middle", []) as Array).size() != MIDDLE \
			or low.size() != REL:
		return false
	return SplitLock.install(season, SPEC, [_seeded(top), _seeded(low)], lock, "2026-07-18")


static func host(seed_a: int, seed_b: int) -> int:
	var top_a := seed_a < HOSTS_THREE
	var top_b := seed_b < HOSTS_THREE
	if top_a == top_b:
		return seed_a if posmod(seed_b - seed_a, HOSTS_THREE) == 1 else seed_b
	var top := seed_a if top_a else seed_b
	var low := seed_b if top_a else seed_a
	return low if low == top + HOSTS_THREE else top


static func _seeded(clubs: Array) -> Array:
	return SplitLock.orient(clubs, func(a: String, b: String) -> String:
		return str(clubs[host(clubs.find(a), clubs.find(b))]))
