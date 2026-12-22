class_name MarketJapan
extends RefCounted


const ASSOCIATION := "JPN"
const ID := "C-ELIG-21"
const GROUP := "jleague_partner"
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
		if raw is Dictionary and is_foreign(str((raw as Dictionary).get("nationality", ""))):
			out += 1
	return out


static func allowed(competition_id: String, home: int) -> int:
	var limit := cap(competition_id)
	return limit if limit < 0 else maxi(limit, MatchFloor.MIN_PLAYERS - home)


static func breaches() -> Array:
	return law_breaches() + sheet_breaches()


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


static func sheet_breaches() -> Array:
	var out: Array = []
	var exempt := exempt_keys()
	var marks := ", ".join(PackedStringArray(exempt.map(func(_key): return "?")))
	var bindings: Array = ["appearance"] + LEAGUES.keys() + exempt \
		+ [mini(int(LEAGUES["J1L"]), int(LEAGUES["J2L"]))]
	for row in PLDatabase.rows(
			"SELECT e.fixture_id, e.club_id, f.competition_id, COUNT(DISTINCT e.player_id) AS n "
			+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
			+ "JOIN player p ON p.id = e.player_id WHERE e.kind = ? AND f.status = 'played' "
			+ "AND f.competition_id IN (?, ?) AND TRIM(p.nationality) <> '' "
			+ "AND LOWER(TRIM(p.nationality)) NOT IN (" + marks + ") "
			+ "GROUP BY e.fixture_id, e.club_id HAVING n > ? LIMIT 400;", bindings):
		var competition_id := str(row.get("competition_id", ""))
		var club_id := str(row.get("club_id", ""))
		var limit := allowed(competition_id, home_count(club_id))
		if limit >= 0 and int(row.get("n", 0)) > limit:
			out.append(_breach("%s fielded %d foreigners in %s fixture %s against %d allowed"
				% [club_id, int(row.get("n", 0)), competition_id,
					str(row.get("fixture_id", "")), limit]))
	return out


static func home_count(club_id: String) -> int:
	var out := 0
	for row in PLDatabase.rows("SELECT nationality FROM player WHERE club_id = ?;", [club_id]):
		if not is_foreign(str(row.get("nationality", ""))):
			out += 1
	return out


static func exempt_keys() -> Array:
	var out: Array = []
	for row in MarketNationalities.rows():
		var name := str((row as Dictionary).get("name", ""))
		if name != "" and not is_foreign(name):
			out.append(name.to_lower())
			out.append(str((row as Dictionary).get("code", "")).to_lower())
	return out


static func _breach(detail: String) -> Dictionary:
	return ConstraintCommon.breach(ID, detail)
