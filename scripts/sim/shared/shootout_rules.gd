class_name ShootoutRules
extends RefCounted


const ROUND := 5


static func chance(sho: float) -> float:
	return clampf(0.74 + sho * 0.0016, 0.55, 0.94)


static func strength(entry: Dictionary) -> float:
	var attr: Dictionary = entry.get("attr", {})
	var sho := float(attr.get("sho", entry.get("sho", 50)))
	var ovr := float(attr.get("ovr", entry.get("ovr", 50)))
	return sho * 1.4 + ovr


static func ordered(entries: Array) -> Array:
	var out: Array = []
	for entry in entries:
		if entry is Dictionary:
			out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return strength(a) > strength(b))
	return out


static func limit_for(home_takers: int, away_takers: int) -> int:
	return mini(ROUND, mini(home_takers, away_takers))


static func decided(score: Array, taken: Array, limit: int) -> bool:
	var a := int(score[0])
	var b := int(score[1])
	var ta := int(taken[0])
	var tb := int(taken[1])
	if ta < limit or tb < limit:
		if a > b + maxi(limit - tb, 0):
			return true
		if b > a + maxi(limit - ta, 0):
			return true
		return false
	return ta == tb and a != b


static func winner_of(pens: Vector2i, home: String, away: String) -> String:
	return home if pens.x > pens.y else away