class_name CustomClubPlacement
extends RefCounted


static func blank_finance() -> Dictionary:
	return {"cash": null, "revenue_base": null, "wage_budget": null, "reputation": null}


static func has_finance_overrides(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	for key in CustomClubSchema.FINANCE_KEYS:
		if (raw as Dictionary).get(key) != null:
			return true
	return false


static func eligible(actives: Array) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name, short, abbr, competition_id, country, stub FROM club "
			+ "WHERE stub = 0 ORDER BY competition_id, name;"):
		if actives.has(str(row.get("competition_id", ""))):
			out.append(row)
	return out


static func club_slot(club_id: String) -> Dictionary:
	var row := PLRepository.shared().club_row(club_id)
	if row.is_empty():
		return {}
	return {
		"id": str(row.get("id", "")),
		"name": str(row.get("name", "")),
		"short": str(row.get("short", "")),
		"abbr": str(row.get("abbr", "")),
		"competition_id": str(row.get("competition_id", "")),
		"country": str(row.get("country", "")),
		"stub": int(row.get("stub", 0)),
	}


static func problems(placements: Array, clubs: Array, actives: Array, customs: Array) -> Array:
	var by_id := {}
	for raw in clubs:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("id", ""))] = raw
	var errors: Array = []
	var slots := {}
	var used := {}
	for raw in placements:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var slot := str(entry.get("slot_id", ""))
		var custom := str(entry.get("custom_club_id", ""))
		if slots.has(slot):
			errors.append("slot %s is replaced twice" % slot)
		if used.has(custom):
			errors.append("custom club %s is placed twice" % custom)
		slots[slot] = true
		used[custom] = true
		if not customs.has(custom):
			errors.append("custom club %s is not a valid custom club" % custom)
		for line in CustomClubSchema.finance_problems(entry.get("finance_overrides")):
			errors.append("slot %s %s" % [slot, line])
		errors.append_array(_slot(by_id.get(slot, {}), slot, actives))
	return errors


static func _slot(club: Dictionary, slot: String, actives: Array) -> Array:
	if club.is_empty():
		return ["slot %s is not a club in this save" % slot]
	if int(club.get("stub", 0)) != 0:
		return ["slot %s is a cup or continental stub" % slot]
	if not actives.has(str(club.get("competition_id", ""))):
		return ["slot %s is not in an active league" % slot]
	return []


static func counts(clubs: Array) -> Dictionary:
	var out := {}
	for raw in clubs:
		var cid := str((raw as Dictionary).get("competition_id", ""))
		out[cid] = int(out.get(cid, 0)) + 1
	return out


static func prune(placements: Array, clubs: Array, actives: Array) -> Dictionary:
	var by_id := {}
	for raw in clubs:
		by_id[str((raw as Dictionary).get("id", ""))] = raw
	var kept: Array = []
	var dropped: Array = []
	for raw in placements:
		var slot := str((raw as Dictionary).get("slot_id", ""))
		var club: Dictionary = by_id.get(slot, {})
		if actives.has(str(club.get("competition_id", ""))):
			kept.append(raw)
		else:
			dropped.append(raw)
	return {"kept": kept, "dropped": dropped}
