class_name MarketEligibility
extends RefCounted


const ITALY := ["SA", "SB", "SC3", "SD"]


static func slots(competition_id: String = "") -> int:
	var by_comp := MarketTurkey.cap("slots_by_competition", competition_id)
	if by_comp >= 0:
		return by_comp
	return MarketRules.count("registration", "slots", 25)


static func homegrown_min() -> int:
	return MarketRules.count("registration", "homegrown_min", 8)


static func u21_age() -> int:
	return MarketRules.count("registration", "u21_age", 21)


static func association_min() -> int:
	return MarketRules.count("registration", "uefa_association_trained_min", 4)


static func italy_club_min() -> int:
	return MarketRules.count("registration", "italy_club_trained_min", 4)


static func italy_association_min() -> int:
	return MarketRules.count("registration", "italy_association_trained_min", 8)


static func association_of_club(club: Dictionary) -> String:
	return MarketWindows.country_of_club(club)


static func association_of_nationality(nationality: String) -> String:
	return MarketNationalities.association_of(nationality)


static func is_non_eu(nationality: String, association: String, player_id: String = "") -> bool:
	if nationality.strip_edges() == "":
		return false
	if MarketNationalities.exempt(nationality, association):
		return false
	return not MarketResidency.exempt(player_id, association)


static func is_association_trained(nationality: String, association: String) -> bool:
	return association != "" and MarketNationalities.association_of(nationality) == association


static func is_homegrown(player: Dictionary, club_id: String) -> bool:
	var trained := str(player.get("homegrown_club_id", ""))
	return trained != "" and trained == club_id


static func is_u21(player: Dictionary) -> bool:
	var age := int(player.get("age", 0))
	return age > 0 and age < u21_age()


static func non_eu_cap(association: String, competition_id: String = "") -> int:
	var section := MarketRules.section("registration")
	if competition_id != "":
		var by_comp: Variant = section.get("non_eu_cap_by_competition", {})
		if by_comp is Dictionary and (by_comp as Dictionary).has(competition_id):
			return int((by_comp as Dictionary)[competition_id])
	var caps: Variant = section.get("non_eu_cap", {})
	if caps is Dictionary:
		return int((caps as Dictionary).get(association, -1))
	return -1


static func permit_threshold(association: String) -> int:
	return MarketNationalities.permit_floor(association)


static func is_uefa(competition_id: String) -> bool:
	return PLRepository.shared().competition_kind(competition_id) == "continental"


static func is_afc(competition_id: String) -> bool:
	return is_uefa(competition_id) \
		and str(CompetitionRules.rules(competition_id).get("confederation", "")) == "AFC"


static func is_italy(competition_id: String) -> bool:
	return ITALY.has(competition_id)


static func is_domestic(competition_id: String) -> bool:
	return LeagueTiers.order().has(competition_id)


static func tally(players: Array, club_id: String, competition_id: String,
		association: String) -> Dictionary:
	var out := {"slots": 0, "homegrown": 0, "association": 0, "non_eu": 0, "senior_non_eu": 0,
		"foreign": 0, "senior_foreign": 0, "domestic": 0, "u21": 0, "club_trained": 0,
		"keepers": 0, "non_local": 0}
	var capped := MarketNorway.non_local_cap(competition_id) >= 0
	var roster_all := MarketAustralia.prime(out, club_id, competition_id)
	for raw in players:
		var row: Dictionary = raw
		var nationality := str(row.get("nationality", ""))
		var owned := is_homegrown(row, club_id)
		MarketAustralia.add(out, row, 1)
		if str(row.get("pos", "")) == "GK":
			out["keepers"] = int(out["keepers"]) + 1
		if (bool(row.get("exempt", false)) or is_u21(row)) and not roster_all:
			out["u21"] = int(out["u21"]) + 1
		else:
			out["slots"] = int(out["slots"]) + 1
		if owned:
			out["homegrown"] = int(out["homegrown"]) + 1
			out["club_trained"] = int(out["club_trained"]) + 1
		if owned or is_association_trained(nationality, association):
			out["association"] = int(out["association"]) + 1
		if is_non_eu(nationality, association, str(row.get("player_id", row.get("id", "")))):
			out["non_eu"] = int(out["non_eu"]) + 1
			if MarketNonEu.is_senior(row):
				out["senior_non_eu"] = int(out["senior_non_eu"]) + 1
		if MarketTurkey.is_foreign(nationality, association):
			out["foreign"] = int(out["foreign"]) + 1
			if MarketNonEu.is_senior(row):
				out["senior_foreign"] = int(out["senior_foreign"]) + 1
		if MarketTurkey.is_domestic_player(nationality, association):
			out["domestic"] = int(out["domestic"]) + 1
		if capped and not MarketNorway.is_local(row, club_id, association):
			out["non_local"] = int(out["non_local"]) + 1
	return out


static func breaches(competition_id: String, association: String, counts: Dictionary) -> Array:
	var reasons: Array = []
	var size := int(counts.get("slots", 0))
	var cap := slots(competition_id)
	if size > cap:
		reasons.append("list_full")
	if is_afc(competition_id):
		return reasons
	if is_italy(competition_id):
		if int(counts.get("club_trained", 0)) < italy_club_min():
			reasons.append("italy_club_min")
		if int(counts.get("association", 0)) < italy_association_min():
			reasons.append("italy_association_min")
		return reasons
	if is_uefa(competition_id):
		if int(counts.get("association", 0)) < association_min():
			reasons.append("association_trained_min")
		return reasons
	if is_domestic(competition_id) and homegrown_applies(association):
		if int(counts.get("homegrown", 0)) < homegrown_min():
			reasons.append("homegrown_min")
	var floor_min := MarketTurkey.domestic_min(competition_id)
	if floor_min >= 0 and int(counts.get("domestic", 0)) < floor_min:
		reasons.append("domestic_min")
	reasons.append_array(_cap_reasons(competition_id, association, counts))
	reasons.append_array(MarketAustralia.floor_reasons(competition_id, counts))
	return reasons


static func non_eu_code(cap: int) -> String:
	return "no_non_eu_place" if cap == 0 else "non_eu_cap"


static func admits(competition_id: String, association: String, counts: Dictionary,
		incoming: Dictionary) -> Array:
	var after: Dictionary = counts.duplicate()
	var nationality := str(incoming.get("nationality", ""))
	MarketAustralia.add(after, incoming, 1)
	if (not is_u21(incoming) and not bool(incoming.get("exempt", false))) \
			or after.has(MarketAustralia.LOCALS):
		after["slots"] = int(after.get("slots", 0)) + 1
	if is_homegrown(incoming, str(incoming.get("club_id", ""))):
		after["homegrown"] = int(after.get("homegrown", 0)) + 1
		after["club_trained"] = int(after.get("club_trained", 0)) + 1
	if is_association_trained(nationality, association) \
			or is_homegrown(incoming, str(incoming.get("club_id", ""))):
		after["association"] = int(after.get("association", 0)) + 1
	if is_non_eu(nationality, association,
			str(incoming.get("player_id", incoming.get("id", "")))):
		after["non_eu"] = int(after.get("non_eu", 0)) + 1
		if MarketNonEu.is_senior(incoming):
			after["senior_non_eu"] = int(after.get("senior_non_eu", 0)) + 1
	if MarketTurkey.is_foreign(nationality, association):
		after["foreign"] = int(after.get("foreign", 0)) + 1
		if MarketNonEu.is_senior(incoming):
			after["senior_foreign"] = int(after.get("senior_foreign", 0)) + 1
	if MarketTurkey.is_domestic_player(nationality, association):
		after["domestic"] = int(after.get("domestic", 0)) + 1
	if MarketNorway.non_local_cap(competition_id) >= 0 \
			and not MarketNorway.is_local(incoming, str(incoming.get("club_id", "")), association):
		after["non_local"] = int(after.get("non_local", 0)) + 1
	var reasons := bands(competition_id, association, after)
	var floor_min := MarketTurkey.domestic_min(competition_id)
	if floor_min >= 0 and int(after.get("domestic", 0)) < floor_min \
			and not MarketTurkey.is_domestic_player(nationality, association) \
			and not reasons.has("domestic_min"):
		reasons.append("domestic_min")
	return reasons


static func bands(competition_id: String, association: String, counts: Dictionary) -> Array:
	var reasons: Array = []
	var size := int(counts.get("slots", 0))
	var cap := slots(competition_id)
	if size > cap:
		reasons.append("list_full")
	if is_afc(competition_id):
		return reasons
	if is_italy(competition_id):
		if size - int(counts.get("club_trained", 0)) > cap - italy_club_min():
			reasons.append("italy_club_min")
		if size - int(counts.get("association", 0)) > cap - italy_association_min():
			reasons.append("italy_association_min")
		return reasons
	if is_uefa(competition_id):
		if size - int(counts.get("association", 0)) > cap - association_min():
			reasons.append("association_trained_min")
		return reasons
	if is_domestic(competition_id) and homegrown_applies(association):
		if size - int(counts.get("homegrown", 0)) > cap - homegrown_min():
			reasons.append("homegrown_min")
	var floor_min := MarketTurkey.domestic_min(competition_id)
	if floor_min >= 0 and size - int(counts.get("domestic", 0)) > cap - floor_min:
		reasons.append("domestic_min")
	reasons.append_array(_cap_reasons(competition_id, association, counts))
	return reasons


static func homegrown_applies(association: String) -> bool:
	return association != "GRE" and association != MarketTurkey.ASSOCIATION \
		and association != MarketNorway.ASSOCIATION and association != MarketAustralia.ASSOCIATION


static func _cap_reasons(competition_id: String, association: String, counts: Dictionary) -> Array:
	var reasons: Array = MarketAustralia.reasons(competition_id, counts)
	if association == MarketTurkey.ASSOCIATION:
		var foreign := MarketTurkey.foreign_cap(competition_id)
		if foreign >= 0 and int(counts.get("foreign", 0)) > foreign:
			reasons.append("foreign_cap")
		var senior_foreign := MarketTurkey.senior_foreign_cap(competition_id)
		if senior_foreign >= 0 and int(counts.get("senior_foreign", 0)) > senior_foreign:
			reasons.append("senior_foreign_cap")
		return reasons
	var local_cap := MarketNorway.non_local_cap(competition_id)
	if local_cap >= 0 and int(counts.get("non_local", 0)) > local_cap:
		reasons.append("non_local_cap")
	var cap := non_eu_cap(association, competition_id)
	if cap >= 0 and int(counts.get("non_eu", 0)) > cap:
		reasons.append(non_eu_code(cap))
	var senior := MarketNonEu.senior_cap(competition_id)
	if senior >= 0 and int(counts.get("senior_non_eu", 0)) > senior:
		reasons.append("senior_non_eu_cap")
	return reasons
