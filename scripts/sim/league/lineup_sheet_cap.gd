class_name LineupSheetCap
extends RefCounted


static func cap_of(competition_id: String) -> int:
	return MarketNonEu.matchday_cap(competition_id)


static func cap_for(competition_id: String, association: String, club_id: String = "",
		stage: String = "") -> int:
	return _cap_for(competition_id, association, club_id, stage)


static func limited(pool: Array, competition_id: String, association: String,
		club_id: String = "", stage: String = "") -> Array:
	if _swedish(competition_id, association, club_id):
		return _swedish_limited(pool, competition_id, club_id)
	var cap := _cap_for(competition_id, association, club_id, stage)
	if cap < 0:
		return pool
	var home: Array = []
	var foreign: Array = []
	for raw in pool:
		var player: Dictionary = raw
		if _foreign(str(player.get("nationality", "")), association, str(player.get("id", ""))):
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


static func sheet_breaches(competition_id: String, association: String, xi: Array,
		pool: Array, blocked: Dictionary, club_id: String = "", stage: String = "") -> Array:
	if association == "" or association == MarketTurkey.ASSOCIATION:
		return []
	if _swedish(competition_id, association, club_id):
		return _swedish_breaches(competition_id, xi, pool, blocked, club_id)
	var cap := _cap_for(competition_id, association, club_id, stage)
	if cap < 0:
		return []
	var home := 0
	for raw in pool:
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "" or blocked.has(id):
			continue
		if not _foreign(str(row.get("nationality", "")), association, id):
			home += 1
	var allowed := maxi(cap, MatchFloor.MIN_PLAYERS - home)
	var fielded := 0
	for raw in xi:
		var row: Dictionary = raw
		if _foreign(str(row.get("nationality", "")), association, str(row.get("id", ""))):
			fielded += 1
	if fielded <= allowed:
		return []
	return ["the %s eleven fields %d non-EU players against %d allowed"
		% [competition_id, fielded, allowed]]


static func _swedish(competition_id: String, association: String, club_id: String) -> bool:
	return association == MarketSweden.ASSOCIATION \
		and MarketSweden.applies(competition_id, club_id)


static func _swedish_limited(pool: Array, competition_id: String, club_id: String) -> Array:
	var home_ids := _swedish_home_ids(pool, club_id)
	var home: Array = []
	var foreign: Array = []
	for raw in pool:
		var player: Dictionary = raw
		if _swedish_home(player, home_ids):
			home.append(player)
		else:
			foreign.append(player)
	var cap := MarketSweden.selection_cap(competition_id, home.size())
	if cap < 0:
		return pool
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


static func _swedish_breaches(competition_id: String, xi: Array, pool: Array,
		blocked: Dictionary, club_id: String) -> Array:
	var home_ids := _swedish_home_ids(pool + xi, club_id)
	var home := 0
	for raw in pool:
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "" or blocked.has(id):
			continue
		if _swedish_home(row, home_ids):
			home += 1
	var fielded := 0
	for raw in xi:
		var row: Dictionary = raw
		if not _swedish_home(row, home_ids):
			fielded += 1
	var size := maxi(xi.size(), 1)
	var allowed := MarketSweden.allowed_non_homegrown(size, competition_id, home)
	if allowed < 0 or fielded <= allowed:
		return []
	return ["the %s eleven fields %d non-homegrown players against %d allowed"
		% [competition_id, fielded, allowed]]


static func _swedish_home_ids(rows: Array, club_id: String) -> Dictionary:
	for raw in rows:
		if raw is Dictionary and not (raw as Dictionary).has("homegrown"):
			return MarketSweden.homegrown_ids(club_id)
	return {}


static func _swedish_home(row: Dictionary, home_ids: Dictionary) -> bool:
	if row.has("homegrown"):
		return bool(row["homegrown"])
	return home_ids.has(str(row.get("id", "")))


static func _cap_for(competition_id: String, association: String, club_id: String,
		stage: String) -> int:
	if association == MarketTurkey.ASSOCIATION:
		return TurkeyLineupLaw.cap_for(competition_id, club_id)
	if association == MarketKorea.ASSOCIATION:
		return MarketKorea.cap_for(competition_id, club_id, stage)
	if _swedish(competition_id, association, club_id):
		return MarketSweden.xi_cap(competition_id)
	return cap_of(competition_id)


static func _foreign(nationality: String, association: String, player_id: String = "") -> bool:
	if association == MarketTurkey.ASSOCIATION:
		return MarketTurkey.is_foreign(nationality, association)
	return MarketEligibility.is_non_eu(nationality, association, player_id)
