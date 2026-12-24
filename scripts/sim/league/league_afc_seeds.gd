class_name LeagueAfcSeeds
extends RefCounted


const UNRANKED := 999


static func association_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("country", ""))


static func associations(clubs: Array) -> Dictionary:
	var out := {}
	for club in clubs:
		out[str(club)] = association_of(str(club))
	return out


static func rank_of(association: String) -> int:
	var ranks: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("association_rank", {})
	if ranks is Dictionary and (ranks as Dictionary).has(association):
		return int((ranks as Dictionary)[association])
	return UNRANKED


static func zone_of_association(association: String) -> String:
	var zones: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("zones", {})
	if not zones is Dictionary:
		return ""
	for zone in LeagueAfc.ZONES:
		var members: Variant = (zones as Dictionary).get(zone, [])
		if members is Array and (members as Array).has(association):
			return str(zone)
	return ""


static func zone_of(club_id: String) -> String:
	return zone_of_association(association_of(club_id))


static func in_zone(clubs: Array, zone: String) -> Array:
	var out: Array = []
	for club in clubs:
		if zone_of(str(club)) == zone:
			out.append(str(club))
	return out


static func slots() -> Dictionary:
	var out := LeagueAfcEntries.slots(LeagueSave.current)
	if not out.is_empty() or not PLDatabase.table_exists("afc_club_order"):
		return out
	for row in PLDatabase.rows("SELECT club_id, slot FROM afc_club_order;"):
		out[str(row["club_id"])] = int(row.get("slot", 0))
	return out


static func order(clubs: Array, last: String = "") -> Array:
	var slot_of := slots()
	var assoc := associations(clubs)
	var out: Array = []
	for club in clubs:
		out.append(str(club))
	out.sort_custom(func(a: String, b: String) -> bool:
		var ra := rank_of(str(assoc[a]))
		var rb := rank_of(str(assoc[b]))
		if ra != rb:
			return ra < rb
		if (a == last) != (b == last):
			return b == last
		var sa := int(slot_of.get(a, UNRANKED))
		var sb := int(slot_of.get(b, UNRANKED))
		if sa != sb:
			return sa < sb
		return a < b)
	return out


static func prelim_pairs(clubs: Array, last: String = "") -> Array:
	var seeded := order(clubs, last)
	var assoc := associations(seeded)
	var n := seeded.size()
	if n < 2:
		return []
	var plans: Array = [_mirror(n)]
	if n == 4:
		plans.append([[0, 2], [1, 3]])
		plans.append([[0, 1], [2, 3]])
	var chosen: Array = plans[0]
	for plan in plans:
		if _clean(plan, seeded, assoc):
			chosen = plan
			break
	var out: Array = []
	for pair in chosen:
		out.append({"home": str(seeded[int(pair[0])]), "away": str(seeded[int(pair[1])])})
	return out


static func _mirror(n: int) -> Array:
	var out: Array = []
	for i in range(n / 2):
		out.append([i, n - 1 - i])
	return out


static func _clean(plan: Array, seeded: Array, assoc: Dictionary) -> bool:
	for pair in plan:
		if str(assoc[seeded[int(pair[0])]]) == str(assoc[seeded[int(pair[1])]]):
			return false
	return true


static func league_seeds(direct: Array, title_holder: String, winners: Array) -> Array:
	var out: Array = []
	if direct.has(title_holder) or winners.has(title_holder):
		out.append(title_holder)
	var by_association := {}
	var ranked: Array = []
	for club in order(direct):
		if club == title_holder:
			continue
		var association := association_of(club)
		if not by_association.has(association):
			by_association[association] = []
			ranked.append(association)
		(by_association[association] as Array).append(club)
	var round := 0
	var placed := true
	while placed:
		placed = false
		for association in ranked:
			var members: Array = by_association[association]
			if round < members.size():
				out.append(members[round])
				placed = true
		round += 1
	for club in order(winners):
		if not out.has(club):
			out.append(club)
	return out


static func pots(seeded: Array, count: int) -> Array:
	var out: Array = []
	var size := int(ceil(float(seeded.size()) / float(maxi(count, 1))))
	for p in range(count):
		var start := p * size
		if start >= seeded.size():
			break
		out.append(seeded.slice(start, mini(start + size, seeded.size())))
	return out


static func rng_for(save: LeagueSave, key: String) -> RandomNumberGenerator:
	var base := int(str(save.meta.get("seed", "0"))) if save != null else 0
	var h := 0
	for i in range(key.length()):
		h = int((h * 31 + key.unicode_at(i)) % 2147483647)
	var rng := RandomNumberGenerator.new()
	rng.seed = base * 7919 + h
	return rng


static func shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = swap
