class_name MarketAustralia
extends RefCounted


const ASSOCIATION := "AUS"
const VISA := "visa_cap"
const VISA_U20 := "visa_u20_cap"
const ROSTER_MIN := "roster_min"
const HARD := [VISA, VISA_U20, "salary_cap"]
const LOCALS := "visa_locals"
const SENIOR_FLOOR := 15


static func applies(competition_id: String) -> bool:
	return visa_cap(competition_id) >= 0


static func visa_cap(competition_id: String) -> int:
	return MarketTurkey.cap("visa_cap_by_competition", competition_id)


static func visa_u20_cap(competition_id: String) -> int:
	return MarketTurkey.cap("visa_u20_cap_by_competition", competition_id)


static func roster_min(competition_id: String) -> int:
	return MarketTurkey.cap("roster_min_by_competition", competition_id)


static func u20_age() -> int:
	return MarketRules.count("registration", "visa_u20_age", 20)


static func locals_of(club_id: String) -> Array:
	var country := str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id])
		.get("country", ""))
	var table: Variant = MarketRules.section("registration").get("visa_local_by_country", {})
	var found: Variant = (table as Dictionary).get(country, [ASSOCIATION]) \
		if table is Dictionary else [ASSOCIATION]
	return found if found is Array else [ASSOCIATION]


static func is_visa(nationality: String, locals: Array) -> bool:
	var known := nationality.strip_edges()
	if known == "" or known == MarketNationalities.STATELESS:
		return false
	return not locals.has(MarketNationalities.association_of(known))


static func is_u20(row: Dictionary) -> bool:
	var age := int(row.get("age", 0))
	return age >= SENIOR_FLOOR and age < u20_age()


static func prime(out: Dictionary, club_id: String, competition_id: String) -> bool:
	if not applies(competition_id):
		return false
	out["visa"] = int(out.get("visa", 0))
	out["visa_u20"] = int(out.get("visa_u20", 0))
	out[LOCALS] = locals_of(club_id)
	MarketSalaryCap.prime(out, club_id, competition_id)
	return true


static func add(out: Dictionary, row: Dictionary, sign: int) -> void:
	MarketSalaryCap.add(out, row, sign)
	var locals: Variant = out.get(LOCALS, null)
	if not (locals is Array) or not is_visa(str(row.get("nationality", "")), locals):
		return
	out["visa"] = maxi(int(out.get("visa", 0)) + sign, 0)
	if is_u20(row):
		out["visa_u20"] = maxi(int(out.get("visa_u20", 0)) + sign, 0)


static func reasons(competition_id: String, counts: Dictionary) -> Array:
	var out: Array = []
	if not counts.has(LOCALS):
		return out
	if int(counts.get("visa", 0)) > visa_cap(competition_id):
		out.append(VISA)
	var young := visa_u20_cap(competition_id)
	if young >= 0 and int(counts.get("visa_u20", 0)) > young:
		out.append(VISA_U20)
	out.append_array(MarketSalaryCap.reasons(competition_id, counts))
	return out


static func floor_reasons(competition_id: String, counts: Dictionary) -> Array:
	var floor := roster_min(competition_id)
	if not counts.has(LOCALS) or floor < 0 or int(counts.get("slots", 0)) >= floor:
		return []
	return [ROSTER_MIN]


static func priority(row: Dictionary, caps: Array, locals: Array, marquee: String = "") -> int:
	var salary := MarketSalaryCap.priority(row, caps, marquee)
	if not is_visa(str(row.get("nationality", "")), locals):
		return salary
	if caps.has(VISA_U20) and is_u20(row):
		return 3
	return 2 if caps.has(VISA) else salary


static func room_of(club_id: String) -> Dictionary:
	var competition_id := PLRepository.competition_of(club_id)
	if not applies(competition_id):
		return {}
	var out := MarketRegistration.tally(club_id, competition_id)
	out["competition_id"] = competition_id
	out["marquee_ovr"] = int(PLDatabase.row(
		"SELECT ovr FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1 OFFSET 1;",
		[club_id]).get("ovr", 0))
	return out


static func admissible(room: Dictionary, player_id: String, player: Dictionary,
		weekly: int) -> bool:
	if room.is_empty():
		return true
	var incoming := player.duplicate()
	incoming["player_id"] = player_id
	incoming["wage"] = weekly
	var wages: Dictionary = room.get(MarketSalaryCap.WAGES, {})
	var top := 0
	for wage in wages.values():
		top = maxi(top, int(wage))
	if weekly * MarketSalaryCap.WEEKS > top \
			and int(player.get("ovr", 0)) < int(room.get("marquee_ovr", 0)):
		return false
	var after := room.duplicate()
	add(after, incoming, 1)
	return reasons(str(room["competition_id"]), after).is_empty()


static func comply(actives: Array, date: String) -> int:
	var shed := 0
	var leagues: Array = []
	for cid in actives:
		if applies(str(cid)):
			leagues.append(str(cid))
	var rows := PLDatabase.select_in("SELECT id, competition_id FROM club WHERE stub = 0 AND",
		"competition_id", leagues, " ORDER BY id;")
	for cid in leagues:
		for row in rows:
			if str((row as Dictionary).get("competition_id", "")) != cid:
				continue
			shed += int(MarketRepair.repair(str(row["id"]), str(cid), date).get("shed", 0))
	return shed


static func cures_hard(code: String, reasons_before: Array) -> bool:
	if code != ROSTER_MIN:
		return false
	for hard in HARD:
		if reasons_before.has(hard):
			return true
	return false
