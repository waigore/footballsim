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
	var target := MarketEligibility.homegrown_min()
	if MarketEligibility.is_italy(competition_id):
		target = MarketEligibility.italy_association_min()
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
		"slots": int(counts.get("slots", 0)),
		"slots_max": MarketEligibility.slots(competition_id),
		"homegrown": int(counts.get("homegrown", 0)),
		"homegrown_min": target,
		"association": int(counts.get("association", 0)),
		"association_min": MarketEligibility.association_min(),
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
		club_id: String) -> Array:
	var lines: Array = [
		["STATE", str(reading.get("state", registration.get("state", ""))).to_upper(), true],
		["SLOTS", "%d / %d" % [int(reading.get("used", 0)), int(reading.get("slots", 0))],
			false],
	]
	if int(reading.get("homegrown_min", 0)) > 0:
		lines.append(["HOMEGROWN", "%d / %d" % [int(reading.get("homegrown", 0)),
			int(reading.get("homegrown_min", 0))], false])
	lines.append(["ASSOCIATION", "%d / %d" % [int(registration.get("association", 0)),
		int(registration.get("association_min", 0))], false])
	lines.append_array(australia_lines(registration))
	if int(registration.get("non_local_cap", -1)) >= 0:
		lines.append(["NON-LOCAL", "%d / MAX %d" % [int(registration["non_local"]),
			int(registration["non_local_cap"])], false])
	if int(registration["non_eu_cap"]) >= 0:
		var non_eu_label := "%d / %d" % [int(registration["non_eu"]),
			int(registration["non_eu_cap"])]
		if int(registration.get("senior_non_eu_cap", -1)) >= 0:
			non_eu_label = "%s · SENIOR %d / %d" % [non_eu_label,
				int(registration.get("senior_non_eu", 0)),
				int(registration["senior_non_eu_cap"])]
		lines.append(["NON-EU", non_eu_label, false])
		if int(registration["non_eu_cap"]) == 0:
			lines.append(["NON-EU", "NO NON-EU PLACE · A CAP OF ZERO", false])
	var asia := japan_lines(registration, club_id)
	asia.append_array(korea_lines(registration))
	asia.append_array(sweden_lines(registration, club_id))
	lines.append_array(asia)
	if int(registration.get("matchday_non_eu_cap", -1)) >= 0 and asia.is_empty():
		lines.append(["MATCHDAY", "MAX %d NON-EU" % int(registration["matchday_non_eu_cap"]),
			false])
	if int(registration.get("foreign_cap", -1)) >= 0:
		var foreign_label := "%d / %d" % [int(registration["foreign"]),
			int(registration["foreign_cap"])]
		if int(registration.get("senior_foreign_cap", -1)) >= 0:
			var young := maxi(int(registration["foreign_cap"])
				- int(registration["senior_foreign_cap"]), 0)
			foreign_label = "%d / %d (%d+%d)" % [int(registration["foreign"]),
				int(registration["foreign_cap"]), int(registration["senior_foreign_cap"]),
				young]
		lines.append(["FOREIGN", foreign_label, false])
	if int(registration.get("domestic_min", -1)) >= 0:
		lines.append(["DOMESTIC", "%d / %d" % [int(registration["domestic"]),
			int(registration["domestic_min"])], false])
	if int(registration.get("matchday_foreign_cap", -1)) >= 0:
		lines.append(["MATCHDAY", "MAX %d FOREIGNERS ON PITCH"
			% int(registration["matchday_foreign_cap"]), false])
	return lines


static func merged_notes(registration: Dictionary, reading: Dictionary,
		blocking: String) -> Array:
	var notes: Array = []
	if blocking != "":
		notes.append("BLOCKED BY %s  ·  %s" % [MarketDealCopy.reason(blocking).to_upper(),
			WikiTeamRoster.blocking_note(blocking)])
	var projection: Dictionary = reading.get("projection", {})
	if int(projection.get("lapses", 0)) > 0:
		notes.append(WikiTeamRoster.projection_line(reading))
	if bool(registration.get("cup_exemption", false)):
		notes.append("SEASON 1 CUP EXEMPTION  ·  DOMESTIC-UNLISTED AND OVER-CAP SENIORS "
			+ "CAN PLAY IN THE TURKIYE KUPASI")
	return notes


static func australia_lines(registration: Dictionary) -> Array:
	if int(registration.get("visa_cap", -1)) < 0:
		return []
	var lines: Array = [
		["ROSTER MIN", "%d · AT LEAST %d GOALKEEPERS" % [int(registration["roster_min"]),
			MarketRepair.KEEPER_MIN], false],
		["VISA", "%d / %d · U20 %d / %d" % [int(registration["visa"]),
			int(registration["visa_cap"]), int(registration["visa_u20"]),
			int(registration["visa_u20_cap"])], false],
	]
	var cap := int(registration.get("salary_cap", -1))
	if cap < 0:
		return lines
	var used := int(registration["cap_used"])
	lines.append(["SALARY CAP", "%s / %s" % [MarketCurrency.format(used, CAP_CURRENCY),
		MarketCurrency.format(cap, CAP_CURRENCY)], used > cap])
	lines.append(["HEADROOM", MarketCurrency.format(cap - used, CAP_CURRENCY), false])
	var marquee := str(registration.get("marquee", ""))
	var name := WikiModel.repo().player_name(marquee) if marquee != "" else ""
	lines.append(["MARQUEE", name.to_upper() if name != "" else "NONE", false])
	return lines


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
