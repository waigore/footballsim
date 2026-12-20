class_name TurkeyLineupLaw
extends RefCounted


const TURKEY_CUP := "TK"
const TOP_TIER := "TSL"
const SECOND_TIER := "TL1"
const REGISTERED := "registered"
const INELIGIBLE := "ineligible"
const PENDING := "pending"
const UNLISTED := "unlisted"
const CUP_EXEMPT_REASONS := ["foreign_cap", "senior_foreign_cap"]


static func cap_for(competition_id: String, club_id: String) -> int:
	var cap := MarketTurkey.matchday_cap(competition_id)
	if cap >= 0:
		return cap
	if competition_id != TURKEY_CUP or _season_index() != 0 or club_id == "":
		return -1
	if PLRepository.competition_of(club_id) != SECOND_TIER:
		return -1
	return MarketTurkey.matchday_cap(SECOND_TIER)


static func team_of(club_id: String) -> Dictionary:
	return PLRepository.shared().team(club_id)


static func refresh() -> void:
	PLRepository.shared().invalidate()


static func foreign_ids(club_id: String) -> Dictionary:
	var out := {}
	var nations := _nationalities(club_id)
	for id in nations:
		if _foreign(str(nations[id])):
			out[str(id)] = true
	return out


static func pitch_breaches(club_id: String, competition_id: String, xi: Array,
		pool: Array, ineligible: Dictionary, unavailable: Dictionary) -> Array:
	var cap := cap_for(competition_id, club_id)
	if cap < 0:
		return []
	var nations := _nationalities(club_id)
	var home := 0
	for raw in pool:
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "" or ineligible.has(id) or unavailable.has(id):
			continue
		if not _foreign(str(nations.get(id, ""))):
			home += 1
	var allowed := maxi(cap, MatchFloor.MIN_PLAYERS - home)
	var fielded := 0
	for raw in xi:
		var row: Dictionary = raw
		if _foreign(str(nations.get(str(row.get("id", "")), ""))):
			fielded += 1
	if fielded <= allowed:
		return []
	return ["the %s eleven fields %d foreigners against %d allowed"
		% [competition_id, fielded, allowed]]


static func cup_breaches(club_id: String, stage: String, ineligible: Dictionary) -> Array:
	var tier := PLRepository.competition_of(club_id)
	if tier != TOP_TIER and tier != SECOND_TIER:
		return []
	var expected := {}
	_base_cup(expected, club_id, stage)
	if _season_index() == 0:
		_expected_season_one(expected, club_id, tier)
	else:
		_expected_later(expected, club_id, tier, stage)
	var out: Array = []
	for id in expected:
		if not ineligible.has(str(id)):
			out.append("%s is barred by Turkey's cup law but reads selectable" % str(id))
	for id in ineligible:
		if not expected.has(str(id)):
			out.append("%s is not barred by Turkey's cup law but reads ineligible" % str(id))
	return out


static func _base_cup(expected: Dictionary, club_id: String, stage: String) -> void:
	for id in SquadList.ineligible_ids(club_id, TURKEY_CUP):
		expected[str(id)] = true
	for id in MarketRegistration.ineligible_ids(club_id, TURKEY_CUP, stage):
		expected[str(id)] = true
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.academy() + ";",
			[club_id]):
		expected[str(row.get("id", ""))] = true


static func _expected_season_one(expected: Dictionary, club_id: String, tier: String) -> void:
	for row in _tier_rows(club_id, tier):
		var id := str(row.get("player_id", ""))
		var state := str(row.get("state", ""))
		if id == "" or state == REGISTERED:
			continue
		if _season_one_exempt(state, str(row.get("reason", ""))):
			continue
		expected[id] = true


static func _expected_later(expected: Dictionary, club_id: String, tier: String,
		stage: String) -> void:
	for row in _tier_rows(club_id, tier):
		var id := str(row.get("player_id", ""))
		var state := str(row.get("state", ""))
		if id != "" and [INELIGIBLE, PENDING, UNLISTED].has(state):
			expected[id] = true
	for id in CupTied.ids(club_id, tier, stage):
		expected[str(id)] = true


static func _tier_rows(club_id: String, tier: String) -> Array:
	return PLDatabase.rows(
		"SELECT player_id, state, reason FROM player_registration "
		+ "WHERE club_id = ? AND competition_id = ? AND state <> 'closed';",
		[club_id, tier])


static func _season_one_exempt(state: String, reason: String) -> bool:
	if state == UNLISTED:
		return true
	return state == INELIGIBLE and CUP_EXEMPT_REASONS.has(reason)


static func _nationalities(club_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, nationality FROM player WHERE club_id = ?;", [club_id]):
		out[str(row.get("id", ""))] = str(row.get("nationality", ""))
	return out


static func _foreign(nationality: String) -> bool:
	return MarketTurkey.is_foreign(nationality, MarketTurkey.ASSOCIATION)


static func _season_index() -> int:
	return LeagueSave.current.season_index() if LeagueSave.current != null else 0
