class_name MarketSalaryCap
extends RefCounted


const SALARY := "salary_cap"
const WAGES := "cap_wages"
const PINNED := "cap_marquee"
const KEY := "marquee_%s"
const PRIORITY := 1
const WEEKS := 52


static func cap(competition_id: String) -> int:
	return MarketTurkey.cap("salary_cap_by_competition", competition_id)


static func marquees(competition_id: String) -> int:
	return maxi(MarketTurkey.cap("marquee_by_competition", competition_id), 0)


static func applies(competition_id: String) -> bool:
	return cap(competition_id) >= 0


static func prime(out: Dictionary, club_id: String, competition_id: String) -> void:
	if not applies(competition_id):
		return
	var wages := {}
	for row in PLDatabase.rows(
			"SELECT r.player_id, COALESCE(c.wage, 0) AS wage FROM player_registration r "
			+ "LEFT JOIN player_contract c ON c.player_id = r.player_id AND c.status = 'active' "
			+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'registered';",
			[club_id, competition_id]):
		wages[str(row.get("player_id", ""))] = int(row.get("wage", 0)) * WEEKS
	out[WAGES] = wages
	out[PINNED] = pinned(club_id)


static func add(out: Dictionary, row: Dictionary, sign: int) -> void:
	var player_id := str(row.get("player_id", ""))
	if not out.has(WAGES) or player_id == "":
		return
	var wages: Dictionary = (out[WAGES] as Dictionary).duplicate()
	if sign > 0:
		wages[player_id] = _weekly(row, player_id) * WEEKS
	else:
		wages.erase(player_id)
	out[WAGES] = wages


static func capped(counts: Dictionary, competition_id: String) -> int:
	var wages: Dictionary = counts.get(WAGES, {})
	var pin := str(counts.get(PINNED, ""))
	var free := marquees(competition_id)
	var total := 0
	var rest: Array = []
	for player_id in wages:
		var wage := int(wages[player_id])
		total += wage
		if free > 0 and str(player_id) == pin:
			free -= 1
			total -= wage
		else:
			rest.append(wage)
	rest.sort()
	rest.reverse()
	for i in mini(free, rest.size()):
		total -= int(rest[i])
	return total


static func reasons(competition_id: String, counts: Dictionary) -> Array:
	if not counts.has(WAGES) or capped(counts, competition_id) <= cap(competition_id):
		return []
	return [SALARY]


static func headroom(club_id: String, competition_id: String) -> int:
	if not applies(competition_id):
		return 0
	var counts := {}
	prime(counts, club_id, competition_id)
	return cap(competition_id) - capped(counts, competition_id)


static func marquee_of(club_id: String, competition_id: String) -> String:
	if not applies(competition_id) or marquees(competition_id) <= 0:
		return ""
	var pin := pinned(club_id)
	if pin != "" and _registered(club_id, competition_id, pin):
		return pin
	return str(PLDatabase.row(
		"SELECT r.player_id FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "LEFT JOIN player_contract c ON c.player_id = r.player_id AND c.status = 'active' "
		+ "WHERE r.club_id = ? AND r.competition_id = ? AND r.state = 'registered' "
		+ "ORDER BY COALESCE(c.wage, 0) DESC, p.ovr DESC, r.player_id LIMIT 1;",
		[club_id, competition_id]).get("player_id", ""))


static func pinned(club_id: String) -> String:
	if LeagueSave.current == null:
		return ""
	return str(LeagueSave.current.meta.get(KEY % club_id, ""))


static func pin(club_id: String, player_id: String) -> bool:
	var competition_id := PLRepository.competition_of(club_id)
	if LeagueSave.current == null or not applies(competition_id):
		return false
	if player_id != "" and not _registered(club_id, competition_id, player_id):
		return false
	return LeagueSave.current.put_meta(KEY % club_id, player_id)


static func priority(row: Dictionary, caps: Array, marquee: String) -> int:
	if not caps.has(SALARY) or str(row.get("state", "")) != MarketRegistration.REGISTERED:
		return 0
	if str(row.get("player_id", "")) == marquee or int(row.get("wage", 0)) <= 0:
		return 0
	return PRIORITY


static func fit(competition_id: String, wages: Dictionary) -> Dictionary:
	var ceiling := cap(competition_id)
	if ceiling < 0 or wages.is_empty():
		return wages
	var ranked: Array = wages.keys()
	ranked.sort_custom(func(a, b): return int(wages[a]) > int(wages[b]))
	var rest := 0
	for i in range(mini(marquees(competition_id), ranked.size()), ranked.size()):
		rest += int(wages[ranked[i]]) * WEEKS
	if rest <= ceiling:
		return wages
	var out := wages.duplicate()
	for i in range(mini(marquees(competition_id), ranked.size()), ranked.size()):
		var id: Variant = ranked[i]
		out[id] = int(floor(float(int(wages[id])) * float(ceiling) / float(rest)))
	return out


static func persists(club_id: String, competition_id: String) -> bool:
	return applies(competition_id) \
		and MarketRegistration.state_of(club_id, competition_id) == MarketRegistration.PROVISIONAL \
		and MarketRepair.cap_breaches(club_id, competition_id).has(SALARY)


static func _weekly(row: Dictionary, player_id: String) -> int:
	if row.has("wage"):
		return int(row["wage"])
	return int(MarketContracts.active_of_player(player_id).get("wage", 0))


static func _registered(club_id: String, competition_id: String, player_id: String) -> bool:
	return not PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE club_id = ? AND competition_id = ? "
		+ "AND player_id = ? AND state = 'registered';",
		[club_id, competition_id, player_id]).is_empty()
