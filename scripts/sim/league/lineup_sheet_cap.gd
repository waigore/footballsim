class_name LineupSheetCap
extends RefCounted


static func cap_of(competition_id: String) -> int:
	return MarketNonEu.matchday_cap(competition_id)


static func limited(pool: Array, competition_id: String, association: String) -> Array:
	var cap := cap_of(competition_id)
	if cap < 0:
		return pool
	var home: Array = []
	var foreign: Array = []
	for raw in pool:
		var player: Dictionary = raw
		if MarketEligibility.is_non_eu(str(player.get("nationality", "")), association):
			foreign.append(player)
		else:
			home.append(player)
	foreign.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := int(a.get("ovr", 0))
		var right := int(b.get("ovr", 0))
		if left != right:
			return left > right
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var keep := maxi(cap, MatchFloor.MIN_PLAYERS - home.size())
	var out: Array = []
	out.append_array(home)
	for index in range(mini(keep, foreign.size())):
		out.append(foreign[index])
	return out
