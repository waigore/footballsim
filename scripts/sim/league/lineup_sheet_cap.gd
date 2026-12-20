class_name LineupSheetCap
extends RefCounted


static func cap_of(competition_id: String) -> int:
	return MarketNonEu.matchday_cap(competition_id)


static func limited(pool: Array, competition_id: String, association: String,
		club_id: String = "", stage: String = "") -> Array:
	var cap := _cap_for(competition_id, association, club_id, stage)
	if cap < 0:
		return pool
	var home: Array = []
	var foreign: Array = []
	for raw in pool:
		var player: Dictionary = raw
		if _foreign(str(player.get("nationality", "")), association):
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


static func _cap_for(competition_id: String, association: String, club_id: String,
		_stage: String) -> int:
	if association == MarketTurkey.ASSOCIATION:
		return TurkeyLineupLaw.cap_for(competition_id, club_id)
	return cap_of(competition_id)


static func _foreign(nationality: String, association: String) -> bool:
	if association == MarketTurkey.ASSOCIATION:
		return MarketTurkey.is_foreign(nationality, association)
	return MarketEligibility.is_non_eu(nationality, association)
