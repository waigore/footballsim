class_name MarketRepairFloors
extends RefCounted


const KEEPER_MIN := 2


static func shed_safe(club_id: String, competition_id: String, row: Dictionary) -> bool:
	var before := MarketRepair.counts(club_id, competition_id)
	var after := after_counts(before, row)
	return floors_hold(club_id, competition_id, before, after)


static func stacking_block(club_id: String, competition_id: String) -> String:
	if not MarketRepair.over(club_id, competition_id):
		return floor_short(club_id, competition_id)
	return first_floor_broken(club_id, competition_id, {}) if MarketRepair.candidates(club_id,
		competition_id).is_empty() else floor_short(club_id, competition_id)


static func blocking_of(club_id: String, competition_id: String) -> String:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return ""
	if not MarketRepair.over(club_id, competition_id):
		return floor_short(club_id, competition_id)
	var counts_now := MarketRepair.counts(club_id, competition_id)
	if MarketEligibility.breaches(competition_id,
			str(counts_now.get("association_code", "")), counts_now).is_empty():
		return ""
	if MarketRepair.next_candidate(club_id, competition_id) == "":
		return first_floor_broken(club_id, competition_id, {})
	return ""


static func first_floor_broken(club_id: String, competition_id: String,
		row: Dictionary = {}) -> String:
	var before := MarketRepair.counts(club_id, competition_id)
	if row.is_empty():
		var rows := MarketRepair.listed_rows(club_id, competition_id)
		rows.sort_custom(func(a, b): return int(a.get("ovr", 0)) < int(b.get("ovr", 0)))
		if not rows.is_empty():
			row = rows[0]
	var after := after_counts(before, row) if not row.is_empty() else before
	if int(after.get("keepers", 0)) < int(before.get("keepers", 0)) \
			and int(after.get("keepers", 0)) < KEEPER_MIN:
		return "keeper_min"
	var reasons_before := MarketEligibility.breaches(competition_id,
		str(before.get("association_code", "")), before)
	var reasons_after := MarketEligibility.breaches(competition_id,
		str(after.get("association_code", "")), after)
	for code in reasons_after:
		if str(code) == "list_full":
			continue
		if not reasons_before.has(code):
			return str(code)
	return "list_full"


static func floor_short(club_id: String, competition_id: String) -> String:
	var counts_now := MarketRepair.counts(club_id, competition_id)
	var reasons := MarketEligibility.breaches(competition_id,
		str(counts_now.get("association_code", "")), counts_now)
	for code in reasons:
		if str(code) != "list_full":
			return str(code)
	if int(counts_now.get("slots", 0)) >= KEEPER_MIN \
			and int(counts_now.get("keepers", 0)) < KEEPER_MIN:
		return "keeper_min"
	return ""


static func floors_hold(club_id: String, competition_id: String, before: Dictionary,
		after: Dictionary) -> bool:
	if int(after.get("keepers", 0)) < int(before.get("keepers", 0)) \
			and int(after.get("keepers", 0)) < KEEPER_MIN:
		return false
	var reasons_before := MarketEligibility.breaches(competition_id,
		str(before.get("association_code", "")), before)
	var reasons_after := MarketEligibility.breaches(competition_id,
		str(after.get("association_code", "")), after)
	for code in reasons_after:
		if str(code) == "list_full" or MarketAustralia.cures_hard(str(code), reasons_before):
			continue
		if not reasons_before.has(code):
			return false
	return true


static func after_counts(before: Dictionary, row: Dictionary) -> Dictionary:
	var after := before.duplicate()
	var exempt := int(row.get("u21_exempt", 0)) == 1 \
		or MarketLists.young_on(int(row.get("age", 0)), str(row.get("date_of_birth", "")))
	if not exempt or after.has(MarketAustralia.LOCALS):
		after["slots"] = maxi(int(after.get("slots", 0)) - 1, 0)
	MarketAustralia.add(after, row, -1)
	if str(row.get("pos", "")) == "GK":
		after["keepers"] = maxi(int(after.get("keepers", 0)) - 1, 0)
	var association := str(after.get("association_code", ""))
	var owned := str(row.get("homegrown_club_id", "")) != "" \
		and str(row.get("homegrown_club_id", "")) == str(row.get("club_id", ""))
	if owned:
		after["homegrown"] = maxi(int(after.get("homegrown", 0)) - 1, 0)
		after["club_trained"] = maxi(int(after.get("club_trained", 0)) - 1, 0)
	if owned or MarketEligibility.is_association_trained(str(row.get("nationality", "")), association):
		after["association"] = maxi(int(after.get("association", 0)) - 1, 0)
	if MarketEligibility.is_non_eu(str(row.get("nationality", "")), association):
		after["non_eu"] = maxi(int(after.get("non_eu", 0)) - 1, 0)
		if MarketNonEu.is_senior(row):
			after["senior_non_eu"] = maxi(int(after.get("senior_non_eu", 0)) - 1, 0)
	var nationality := str(row.get("nationality", ""))
	if MarketTurkey.is_foreign(nationality, association):
		after["foreign"] = maxi(int(after.get("foreign", 0)) - 1, 0)
		if MarketNonEu.is_senior(row):
			after["senior_foreign"] = maxi(int(after.get("senior_foreign", 0)) - 1, 0)
	if MarketTurkey.is_domestic_player(nationality, association):
		after["domestic"] = maxi(int(after.get("domestic", 0)) - 1, 0)
	return after
