class_name MarketJapan
extends RefCounted


const ASSOCIATION := "JPN"
const ID := "C-ELIG-21"
const GROUP := "jleague_partner"
const SHEETS := "jleague_sheets"
const LEAGUES := {"J1L": 5, "J2L": 4}
const CUPS := ["EMPC", "LEVC"]
const PARTNERS := ["THA", "VIE", "MYA", "CAM", "SIN", "IDN", "MAS", "QAT"]


static func applies(competition_id: String) -> bool:
	return LEAGUES.has(competition_id)


static func cap(competition_id: String) -> int:
	return MarketNonEu.matchday_cap(competition_id)


static func is_foreign(nationality: String) -> bool:
	return MarketEligibility.is_non_eu(nationality, ASSOCIATION)


static func is_partner(nationality: String) -> bool:
	return PARTNERS.has(MarketNationalities.code_of(nationality))


static func foreign_count(players: Array) -> int:
	var out := 0
	for raw in players:
		var nationality := str((raw as Dictionary).get("nationality", "")) \
			if raw is Dictionary else str(raw)
		if is_foreign(nationality):
			out += 1
	return out


static func allowed(competition_id: String, home: int) -> int:
	var limit := cap(competition_id)
	return limit if limit < 0 else maxi(limit, MatchFloor.MIN_PLAYERS - home)


static func breaches(ctx: Dictionary = {}) -> Array:
	var out := law_breaches()
	var sheets: Variant = ctx.get(SHEETS, [])
	if sheets is Array:
		for sheet in sheets:
			if sheet is Dictionary:
				out.append_array(sheet_breaches(sheet))
	return out


static func law_breaches() -> Array:
	var out: Array = []
	for competition_id in LEAGUES:
		if cap(str(competition_id)) != int(LEAGUES[competition_id]):
			out.append(_breach("%s carries a matchday cap of %d, not %d" % [competition_id,
				cap(str(competition_id)), int(LEAGUES[competition_id])]))
	for competition_id in CUPS:
		if cap(str(competition_id)) >= 0:
			out.append(_breach("%s carries a matchday cap" % competition_id))
	for code in PARTNERS + [ASSOCIATION]:
		if is_foreign(str(code)):
			out.append(_breach("%s counts as foreign in Japan" % code))
	var group := MarketNationalities.treaty_group(GROUP)
	for code in PARTNERS:
		if not group.has(code):
			out.append(_breach("%s is missing from the Partner Nations" % code))
	return out


static func sheet_breaches(sheet: Dictionary) -> Array:
	var competition_id := str(sheet.get("competition_id", ""))
	var named: Array = sheet.get("named", [])
	var limit := allowed(competition_id, int(sheet.get("home", MatchFloor.MIN_PLAYERS)))
	var fielded := foreign_count(named)
	if limit < 0 or fielded <= limit:
		return []
	return [_breach("%s names %d foreigners in %s against %d allowed" % [
		str(sheet.get("club_id", "")), fielded, competition_id, limit])]


static func _breach(detail: String) -> Dictionary:
	return ConstraintCommon.breach(ID, detail)
