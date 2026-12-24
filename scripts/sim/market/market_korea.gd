class_name MarketKorea
extends RefCounted


const ID := "C-ELIG-22"
const ASSOCIATION := "KOR"
const CTX_KEY := "kleague_sheets"
const CAPS := {"KL1": 5, "KL2": 4}
const CUP := "KORC"
const TIE_TIER := "KL2"
const CROSS_STAGE := "PROMOTION-RELEGATION"
const CROSS_CAP := 4


static func league_cap(competition_id: String) -> int:
	return MarketNonEu.matchday_cap(competition_id)


static func cup_cap_for_league(competition_id: String) -> int:
	return int(CAPS.get(competition_id, -1))


static func cup_cap(club_id: String) -> int:
	if club_id == "":
		return -1
	return cup_cap_for_league(PLRepository.competition_of(club_id))


static func cap_for(competition_id: String, club_id: String = "", stage: String = "") -> int:
	if stage == CROSS_STAGE:
		return cross_cap()
	if competition_id == CUP:
		return cup_cap(club_id)
	return league_cap(competition_id)


static func sheet_cap(competition_id: String, stage: String, club_id: String = "") -> int:
	if stage == CROSS_STAGE:
		return cross_cap()
	if competition_id == CUP:
		return cup_cap(club_id)
	return league_cap(competition_id)


static func cross_cap() -> int:
	var plan: Dictionary = (tie_rules().get("playoff", {}) as Dictionary).get("cross_tier", {})
	return int(plan.get("foreign_cap", -1))


static func tie_rules() -> Dictionary:
	if LeagueSave.current != null and LeagueSave.current.competition_ids().has(TIE_TIER):
		return LeagueSave.current.rules_for(TIE_TIER)
	return LeagueRulesTemplates.template(TIE_TIER)


static func counts_foreign(nationality: String) -> bool:
	return MarketEligibility.is_non_eu(nationality, ASSOCIATION)


static func foreigners(named: Array) -> int:
	var total := 0
	for raw in named:
		var nationality: String = str((raw as Dictionary).get("nationality", "")) \
			if raw is Dictionary else str(raw)
		total += 1 if counts_foreign(nationality) else 0
	return total


static func breaches(ctx: Dictionary = {}) -> Array:
	var out := rule_breaches()
	var raw: Variant = ctx.get(CTX_KEY, [])
	for sheet in (raw as Array if raw is Array else []):
		if sheet is Dictionary:
			out.append_array(squad_breaches(sheet))
	return out


static func rule_breaches() -> Array:
	var out: Array = []
	for competition_id in CAPS:
		var expected := int(CAPS[competition_id])
		if league_cap(competition_id) != expected:
			out.append(ConstraintCommon.breach(ID, "%s reads a foreign cap of %d against %d"
				% [competition_id, league_cap(competition_id), expected]))
	if league_cap(CUP) >= 0:
		out.append(ConstraintCommon.breach(ID, "the Korea Cup reads one foreign cap"))
	if cup_cap_for_league(CUP) >= 0 or cup_cap_for_league("KL1") != int(CAPS["KL1"]) \
			or cup_cap_for_league("KL2") != int(CAPS["KL2"]):
		out.append(ConstraintCommon.breach(ID, "the Korea Cup clubs do not keep their league caps"))
	if cross_cap() != CROSS_CAP or league_cap(TIE_TIER) != CROSS_CAP:
		out.append(ConstraintCommon.breach(ID, "the promotion-relegation ties read cap %d under %s"
			% [cross_cap(), TIE_TIER]))
	if counts_foreign("South Korea") or counts_foreign(ASSOCIATION):
		out.append(ConstraintCommon.breach(ID, "a Korean national counts as foreign"))
	return out


static func squad_breaches(sheet: Dictionary) -> Array:
	var named: Array = sheet.get("named", [])
	var cap := sheet_cap(str(sheet.get("competition_id", "")), str(sheet.get("stage", "")),
		str(sheet.get("club_id", "")))
	if cap < 0:
		return []
	var home := int(sheet.get("home", named.size() - foreigners(named)))
	var ceiling := maxi(cap, MatchFloor.MIN_PLAYERS - home)
	if foreigners(named) <= ceiling:
		return []
	return [ConstraintCommon.breach(ID, "%s names %d foreigners for %s %s against %d"
		% [str(sheet.get("club_id", "")), foreigners(named), str(sheet.get("competition_id", "")),
			str(sheet.get("stage", "")), ceiling])]
