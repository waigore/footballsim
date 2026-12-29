class_name WikiRegistration
extends RefCounted


const INELIGIBLE_TAG := "INELIGIBLE"
const PROVISIONAL_TAG := "PROVISIONAL"
const UNLISTED_TAG := "UNLISTED"
const PARTNER_TAG := "PARTNER NATION EXEMPT"
const FOREIGN_TAG := "FOREIGN"
const CAP_CURRENCY := "AUD"


static func summary(club_id: String) -> Dictionary:
	if club_id == "" or not MarketRegistration.available():
		return {}
	var competition_id := PLRepository.competition_of(club_id)
	if competition_id == "" or MarketEligibility.is_uefa(competition_id):
		return {}
	if not MarketEligibility.is_domestic(competition_id) \
			and not MarketEligibility.is_italy(competition_id):
		return {}
	var counts := MarketRegistration.tally(club_id, competition_id)
	if int(counts.get("slots", 0)) == 0 and int(counts.get("u21", 0)) == 0:
		return {}
	var association := str(counts.get("association_code", ""))
	var cap := MarketEligibility.non_eu_cap(association, competition_id)
	var registration := MarketRules.section("registration")
	var senior := _cap(registration, "senior_non_eu_cap_by_competition", competition_id)
	var matchday := _cap(registration, "matchday_non_eu_cap_by_competition", competition_id)
	var foreign_cap := _cap(registration, "foreign_cap_by_competition", competition_id)
	var senior_foreign_cap := _cap(registration, "senior_foreign_cap_by_competition",
		competition_id)
	var domestic_min := _cap(registration, "domestic_min_by_competition", competition_id)
	var matchday_foreign := _cap(registration, "matchday_foreign_cap_by_competition",
		competition_id)
	var season_one := LeagueSave.current != null \
		and LeagueSave.current.season_index() == 0
	var cup_exemption := season_one and association == MarketTurkey.ASSOCIATION \
		and (competition_id == "TSL" or competition_id == "TL1")
	return {
		"competition_id": competition_id,
		"association_code": association,
		"slots": int(counts.get("slots", 0)),
		"slots_max": MarketEligibility.slots(competition_id),
		"homegrown": int(counts.get("homegrown", 0)),
		"homegrown_min": _homegrown_min(club_id, competition_id),
		"club_trained": int(counts.get("club_trained", 0)),
		"club_trained_min": _club_trained_min(competition_id),
		"association": int(counts.get("association", 0)),
		"association_min": _association_min(competition_id),
		"non_eu": int(counts.get("non_eu", 0)),
		"non_eu_cap": cap,
		"senior_non_eu": int(counts.get("senior_non_eu", 0)),
		"senior_non_eu_cap": int(senior),
		"matchday_non_eu_cap": int(matchday),
		"foreign": int(counts.get("foreign", 0)),
		"foreign_cap": foreign_cap,
		"senior_foreign": int(counts.get("senior_foreign", 0)),
		"senior_foreign_cap": senior_foreign_cap,
		"domestic": int(counts.get("domestic", 0)),
		"domestic_min": domestic_min,
		"matchday_foreign_cap": matchday_foreign,
		"cup_exemption": cup_exemption,
		"non_local": int(counts.get("non_local", 0)),
		"non_local_cap": MarketNorway.non_local_cap(competition_id),
		"permit_floor": MarketEligibility.permit_threshold(association),
		"u21": int(counts.get("u21", 0)),
		"state": MarketRegistration.state_of(club_id, competition_id),
		"visa": int(counts.get("visa", 0)),
		"visa_cap": MarketAustralia.visa_cap(competition_id),
		"visa_u20": int(counts.get("visa_u20", 0)),
		"visa_u20_cap": MarketAustralia.visa_u20_cap(competition_id),
		"roster_min": MarketAustralia.roster_min(competition_id),
		"salary_cap": MarketSalaryCap.cap(competition_id),
		"cap_used": MarketSalaryCap.capped(counts, competition_id),
		"marquee": MarketSalaryCap.marquee_of(club_id, competition_id),
	}


static func merged_lines(registration: Dictionary, reading: Dictionary,
		_club_id: String) -> Array:
	var lines: Array = []
	var state := str(reading.get("state", registration.get("state", ""))).to_upper()
	if state != "" and state != MarketRegistration.REGISTERED.to_upper():
		lines.append(["LIST STATUS", state, true])
	var used := int(reading.get("used", 0))
	var slots := int(reading.get("slots", 0))
	var projection: Dictionary = reading.get("projection", {})
	if used >= slots - 2 or (int(projection.get("lapses", 0)) > 0 \
			and int(projection.get("next_used", 0)) >= slots):
		var slots_text := "%d / %d" % [used, slots]
		if used > slots:
			slots_text += " · OVER LIMIT"
		elif used < slots and slots - used <= 2:
			slots_text += " · %d LEFT" % (slots - used)
		lines.append(["SLOTS", slots_text, false])
	var homegrown := int(reading.get("homegrown", 0))
	var homegrown_min := int(registration.get("homegrown_min", 0))
	if homegrown_min > 0 and homegrown <= homegrown_min + 1:
		lines.append(["HOMEGROWN", "%d / MIN %d" % [homegrown, homegrown_min], false])
	lines.append_array(italy_lines(registration))
	var domestic_min := int(registration.get("domestic_min", -1))
	if domestic_min > 0 and int(registration.get("domestic", 0)) <= domestic_min + 1:
		lines.append(["DOMESTIC", "%d / MIN %d" % [int(registration.get("domestic", 0)),
			domestic_min], false])
	_append_roster_min(lines, registration, used)
	_append_non_local(lines, registration)
	_append_non_eu(lines, registration)
	_append_visa(lines, registration)
	_append_foreign(lines, registration)
	_append_salary_cap(lines, registration)
	return lines


static func merged_notes(registration: Dictionary, reading: Dictionary,
		blocking: String) -> Array:
	var notes: Array = []
	if blocking != "":
		notes.append("BLOCKED BY %s  ·  %s" % [MarketDealCopy.reason(blocking).to_upper(),
			WikiTeamRoster.blocking_note(blocking)])
	var projection: Dictionary = reading.get("projection", {})
	if int(projection.get("lapses", 0)) > 0 \
			and int(projection.get("next_used", 0)) >= int(projection.get("slots", 0)) - 2:
		notes.append(WikiTeamRoster.projection_line(reading))
	var state := str(reading.get("state", registration.get("state", ""))).to_upper()
	if bool(registration.get("cup_exemption", false)) \
			and (state != MarketRegistration.REGISTERED.to_upper() or blocking != ""):
		notes.append("SEASON 1 CUP EXEMPTION  ·  DOMESTIC-UNLISTED AND OVER-CAP SENIORS "
			+ "CAN PLAY IN THE TURKIYE KUPASI")
	return notes


static func italy_lines(registration: Dictionary) -> Array:
	var lines: Array = []
	if not MarketEligibility.is_italy(str(registration.get("competition_id", ""))):
		return lines
	var club_min := int(registration.get("club_trained_min", -1))
	var club_trained := int(registration.get("club_trained", 0))
	if club_min >= 0 and club_trained <= club_min + 1:
		lines.append(["CLUB-TRAINED", "%d / MIN %d" % [club_trained, club_min], false])
	var association_min := int(registration.get("association_min", -1))
	var association := int(registration.get("association", 0))
	if association_min >= 0 and association <= association_min + 1:
		lines.append(["ASSOCIATION-TRAINED", "%d / MIN %d" % [association,
			association_min], false])
	return lines


static func uefa_lines(reading: Dictionary) -> Array:
	var lines: Array = []
	var state := str(reading.get("state", "")).to_upper()
	if state != "" and state != MarketRegistration.REGISTERED.to_upper():
		lines.append(["LIST STATUS", state, true])
	var trained := int(reading.get("trained", 0))
	var trained_min := int(reading.get("trained_min", 0))
	if trained <= trained_min + 1:
		lines.append(["ASSOCIATION-TRAINED", "%d / MIN %d" % [trained, trained_min], false])
	return lines


static func australia_lines(registration: Dictionary,
		reading: Dictionary = {}) -> Array:
	var lines: Array = []
	var used := int(reading.get("used", registration.get("slots", 0)))
	_append_roster_min(lines, registration, used)
	_append_visa(lines, registration)
	_append_salary_cap(lines, registration)
	return lines


static func _append_roster_min(lines: Array, registration: Dictionary, used: int) -> void:
	var roster_min := int(registration.get("roster_min", -1))
	if roster_min < 0 or used > roster_min + 1:
		return
	lines.append(["ROSTER MIN", "%d / MIN %d · AT LEAST %d GOALKEEPERS" % [used,
		roster_min, MarketRepair.KEEPER_MIN], false])


static func _append_non_local(lines: Array, registration: Dictionary) -> void:
	var cap := int(registration.get("non_local_cap", -1))
	if cap < 0:
		return
	var count := int(registration.get("non_local", 0))
	if count < cap - 1:
		return
	var text := "%d / MAX %d" % [count, cap]
	if count > cap:
		text += " · OVER LIMIT"
	lines.append(["NON-LOCAL", text, false])


static func _append_non_eu(lines: Array, registration: Dictionary) -> void:
	var cap := int(registration.get("non_eu_cap", -1))
	if cap < 0:
		return
	var count := int(registration.get("non_eu", 0))
	var senior_cap := int(registration.get("senior_non_eu_cap", -1))
	var senior := int(registration.get("senior_non_eu", 0))
	if cap == 0:
		if count <= 0:
			return
		lines.append(["NON-EU", "%d / MAX 0 · OVER LIMIT" % count, false])
		lines.append(["NON-EU", "NO NON-EU PLACE · A CAP OF ZERO", false])
		return
	if count < cap - 1 and (senior_cap < 0 or senior < senior_cap - 1):
		return
	var text := "%d / MAX %d" % [count, cap]
	if senior_cap >= 0:
		text += " · SENIOR %d / MAX %d" % [senior, senior_cap]
	if count > cap or (senior_cap >= 0 and senior > senior_cap):
		text += " · OVER LIMIT"
	lines.append(["NON-EU", text, false])


static func _append_visa(lines: Array, registration: Dictionary) -> void:
	var cap := int(registration.get("visa_cap", -1))
	if cap < 0:
		return
	var count := int(registration.get("visa", 0))
	var u20_cap := int(registration.get("visa_u20_cap", -1))
	var u20 := int(registration.get("visa_u20", 0))
	if count < cap - 1 and (u20_cap < 0 or u20 < u20_cap - 1):
		return
	var text := "%d / MAX %d" % [count, cap]
	if u20_cap >= 0:
		text += " · U20 %d / MAX %d" % [u20, u20_cap]
	if count > cap or (u20_cap >= 0 and u20 > u20_cap):
		text += " · OVER LIMIT"
	lines.append(["VISA", text, false])


static func _append_foreign(lines: Array, registration: Dictionary) -> void:
	var cap := int(registration.get("foreign_cap", -1))
	if cap < 0:
		return
	var count := int(registration.get("foreign", 0))
	var senior_cap := int(registration.get("senior_foreign_cap", -1))
	var senior := int(registration.get("senior_foreign", 0))
	if count < cap - 1 and (senior_cap < 0 or senior < senior_cap - 1):
		return
	var text := "%d / MAX %d" % [count, cap]
	if senior_cap >= 0:
		text += " · SENIOR %d / MAX %d" % [senior, senior_cap]
	if count > cap or (senior_cap >= 0 and senior > senior_cap):
		text += " · OVER LIMIT"
	lines.append(["FOREIGN", text, false])


static func _append_salary_cap(lines: Array, registration: Dictionary) -> void:
	var cap := int(registration.get("salary_cap", -1))
	if cap < 0:
		return
	var used := int(registration.get("cap_used", 0))
	if used * 10 < cap * 9 and used <= cap:
		return
	var over := used > cap
	var text := "%s / MAX %s" % [MarketCurrency.format(used, CAP_CURRENCY),
		MarketCurrency.format(cap, CAP_CURRENCY)]
	if over:
		text += " · OVER LIMIT"
	lines.append(["SALARY CAP", text, over])


static func japan_lines(registration: Dictionary, club_id: String) -> Array:
	var competition_id := str(registration.get("competition_id", ""))
	if not MarketJapan.applies(competition_id):
		return []
	var partners := 0
	for tag in nation_flags(club_id, competition_id).values():
		if str(tag) == PARTNER_TAG:
			partners += 1
	return [
		["MATCHDAY", "MAX %d FOREIGN · XI + BENCH · CUPS UNCAPPED"
			% MarketJapan.cap(competition_id), false],
		["FOREIGN", "%d · PARTNER NATIONS %d EXEMPT" % [int(registration.get("non_eu", 0)),
			partners], false],
	]


static func korea_lines(registration: Dictionary) -> Array:
	var competition_id := str(registration.get("competition_id", ""))
	if not MarketKorea.CAPS.has(competition_id):
		return []
	var cap := MarketKorea.league_cap(competition_id)
	return [
		["MATCHDAY", "MAX %d FOREIGN · FOREIGN GOALKEEPERS ALLOWED · CUP MAX %d" % [cap, cap],
			false],
		["FOREIGN", "%d · NO REGISTRATION LIMIT" % int(registration.get("non_eu", 0)), false],
		["PLAY-OFFS", "PROMOTION-RELEGATION · MAX %d FOREIGN BOTH SIDES"
			% MarketKorea.cross_cap(), false],
	]


static func sweden_lines(registration: Dictionary, club_id: String) -> Array:
	var competition_id := str(registration.get("competition_id", ""))
	if not MarketSweden.applies(competition_id, club_id):
		return []
	return [
		["MATCHDAY", "MIN %d%% HOMEGROWN · MAX %d NON-HOMEGROWN"
			% [MarketSweden.min_pct(competition_id),
				MarketSweden.non_homegrown_cap(competition_id)], false],
	]


static func nation_flags(club_id: String, competition_id: String) -> Dictionary:
	var out := {}
	if not MarketJapan.applies(competition_id):
		return out
	for row in MarketRegistration.rows_of(club_id, competition_id):
		var nationality := str(row.get("nationality", ""))
		if MarketJapan.is_partner(nationality):
			out[str(row.get("player_id", ""))] = PARTNER_TAG
		elif MarketJapan.is_foreign(nationality):
			out[str(row.get("player_id", ""))] = FOREIGN_TAG
	return out


static func _homegrown_min(club_id: String, competition_id: String) -> int:
	if MarketEligibility.is_italy(competition_id) or MarketEligibility.is_uefa(competition_id):
		return 0
	return MarketLists.homegrown_min(club_id)


static func _club_trained_min(competition_id: String) -> int:
	if MarketEligibility.is_italy(competition_id):
		return MarketEligibility.italy_club_min()
	return -1


static func _association_min(competition_id: String) -> int:
	if MarketEligibility.is_italy(competition_id):
		return MarketEligibility.italy_association_min()
	if MarketEligibility.is_uefa(competition_id):
		return MarketEligibility.association_min()
	return -1


static func _cap(section: Dictionary, key: String, competition_id: String) -> int:
	var table: Variant = section.get(key, {})
	if table is Dictionary and (table as Dictionary).has(competition_id):
		return int((table as Dictionary)[competition_id])
	return -1


static func flags(club_id: String) -> Dictionary:
	var out := {}
	if club_id == "" or not MarketRegistration.available():
		return out
	var competition_id := PLRepository.competition_of(club_id)
	if competition_id == "":
		return out
	for row in MarketRegistration.rows_of(club_id, competition_id):
		var tag := flag_of(row)
		if tag == "":
			continue
		out[str(row.get("player_id", ""))] = tag
	return out


static func flag_of(row: Dictionary) -> String:
	if str(row.get("state", "")) == MarketRegistration.INELIGIBLE:
		return INELIGIBLE_TAG
	if str(row.get("state", "")) == MarketRegistration.PROVISIONAL:
		return PROVISIONAL_TAG
	if str(row.get("state", "")) == MarketRegistration.UNLISTED:
		return UNLISTED_TAG
	return ""
