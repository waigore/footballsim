class_name SimulationDetailReads
extends RefCounted


const FULL := "full"
const FAST := "fast"
const CODE_CUSTOM_CLUB := "custom_club"
const CODE_CUSTOM_COMPETITION := "custom_competition"


static func effective_detail(save: LeagueSave, competition_id: String) -> String:
	if save == null:
		return FULL
	var pending: String = save.pending_detail_of(competition_id)
	if pending != "":
		return pending
	return save.detail_of(competition_id)


static func summary(save: LeagueSave) -> Dictionary:
	var out := {"regions": [], "pending_count": 0, "pending_items": []}
	if save == null or save.actives.is_empty():
		return out
	out["regions"] = _regions(save, hosts_of(save))
	var pending_items: Array = out["pending_items"]
	for raw in save.actives:
		var cid: String = str(raw)
		var pending: String = save.pending_detail_of(cid)
		if pending == "":
			continue
		var boundary := next_boundary(save, cid)
		pending_items.append({"competition_id": cid,
			"name": PLRepository.shared().competition_name(cid), "country": nation_of(cid),
			"cycle": str(boundary["cycle"]), "current_detail": save.detail_of(cid),
			"pending_detail": pending, "next_season_label": str(boundary["next_season_label"]),
			"next_rollover_date": str(boundary["estimated_date"])})
	out["pending_count"] = pending_items.size()
	return out


static func lock_of(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null:
		return _rule(false, "", "", [])
	return lock_against(competition_id, hosts_of(save))


static func next_boundary(save: LeagueSave, competition_id: String) -> Dictionary:
	if save == null:
		return {"cycle": SeasonHemisphere.EUROPE, "next_season_index": 0, "next_season_label": "",
			"estimated_date": ""}
	var cycle: String = SeasonHemisphere.of(competition_id)
	if not SeasonHemisphere.CYCLES.has(cycle):
		cycle = SeasonHemisphere.EUROPE
	var label: String = SeasonHemisphere.next_season_label(save, cycle)
	return {"cycle": cycle, "next_season_index": SeasonHemisphere.index_of(save, cycle) + 1,
		"next_season_label": label,
		"estimated_date": _boundary(save, competition_id, cycle, label)}


static func effective_map(save: LeagueSave) -> Dictionary:
	var out := {}
	for raw in save.actives:
		var cid: String = str(raw)
		out[cid] = effective_detail(save, cid)
	return out


static func active_chain(save: LeagueSave, country: String) -> Array:
	var out: Array = []
	for raw in LeagueTiers.chain(country):
		var cid: String = str(raw)
		if save.actives.has(cid):
			out.append(cid)
	return out


static func nation_of(competition_id: String) -> String:
	var country: String = LeagueTiers.country_of(competition_id)
	if country != "" and LeaguePyramidLinks.BUILT_IN.has(country):
		return country
	var row := PLRepository.shared().competition(competition_id)
	var fallback: String = str(row.get("country", ""))
	if fallback != "":
		return fallback
	return country


static func hosts_of(save: LeagueSave) -> Dictionary:
	var out := {}
	var json := JSON.new()
	if json.parse(str(save.meta.get(CustomClubLoadCheck.META_KEY, "[]"))) != OK \
			or not json.data is Array:
		return out
	var parsed: Variant = json.data
	var names := {}
	for raw in (parsed as Array):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		var slot: String = str(entry.get("slot_id", ""))
		if slot != "":
			names[slot] = str(entry.get("club_name", ""))
	if names.is_empty():
		return out
	var rows := PLDatabase.select_in(
		"SELECT id, competition_id, name FROM club WHERE", "id", names.keys())
	for raw in rows:
		var row: Dictionary = raw
		var club: String = str(row.get("id", ""))
		var competition: String = str(row.get("competition_id", ""))
		if competition == "":
			continue
		var label: String = str(names.get(club, ""))
		if label == "":
			label = str(row.get("name", club))
		if not out.has(competition): out[competition] = []
		var held: Array = out[competition]
		if not held.has(label): held.append(label)
	for raw in out.keys():
		(out[raw] as Array).sort()
	return out


static func lock_against(competition_id: String, hosts: Dictionary) -> Dictionary:
	if CustomCompetitionSchema.custom_id(competition_id) != "":
		return _rule(true, CODE_CUSTOM_COMPETITION, "Locked to Full: custom competition", [])
	if hosts.has(competition_id):
		var names: Array = (hosts[competition_id] as Array).duplicate()
		var noun: String = "clubs" if names.size() > 1 else "club"
		return _rule(true, CODE_CUSTOM_CLUB,
			"Locked to Full: hosts custom %s %s" % [noun, ", ".join(names)], names)
	var country: String = LeagueTiers.country_of(competition_id)
	if country == "": return _rule(false, "", "", [])
	var tier: int = LeagueTiers.tier_of(competition_id)
	var chain: Array = LeagueTiers.chain(country)
	for i in range(tier + 1, chain.size()):
		var lower: String = str(chain[i])
		if not hosts.has(lower): continue
		var lower_names: Array = (hosts[lower] as Array).duplicate()
		var lower_noun: String = "clubs" if lower_names.size() > 1 else "club"
		var label: String = LeagueFloors.competition_label(lower)
		return _rule(true, CODE_CUSTOM_CLUB,
			"Locked to Full: required above %s (hosts custom %s %s)" % [
				label, lower_noun, ", ".join(lower_names)], lower_names)
	return _rule(false, "", "", [])


static func _regions(save: LeagueSave, hosts: Dictionary) -> Array:
	var grouped := {}
	for raw in save.actives:
		var cid: String = str(raw)
		var country: String = nation_of(cid)
		if not grouped.has(country):
			grouped[country] = []
		(grouped[country] as Array).append(cid)
	var out: Array = []
	var placed := {}
	for raw in LeagueRegions.regions():
		var region: Dictionary = raw
		var nations: Array = []
		for country_raw in region.get("countries", []):
			var country: String = str(country_raw)
			if grouped.has(country):
				placed[country] = true
				nations.append(_nation(save, country, grouped[country] as Array, hosts))
		if nations.is_empty():
			continue
		out.append({"id": str(region.get("id", "")), "label": str(region.get("label", "")),
			"cycle": str(region.get("cycle", region.get("id", ""))), "nations": nations})
	var loose: Array = []
	for raw in grouped.keys():
		var country: String = str(raw)
		if not placed.has(country):
			loose.append(_nation(save, country, grouped[country] as Array, hosts))
	if not loose.is_empty():
		out.append({"id": LeagueRegions.UNGROUPED, "label": LeagueRegions.UNGROUPED,
			"cycle": SeasonHemisphere.EUROPE, "nations": loose})
	return out


static func _nation(save: LeagueSave, country: String, ids: Array,
		hosts: Dictionary) -> Dictionary:
	var chain := active_chain(save, country)
	var ordered: Array = []
	for raw in LeagueTiers.chain(country):
		var cid: String = str(raw)
		if ids.has(cid) and not ordered.has(cid):
			ordered.append(cid)
	for raw in ids:
		var cid: String = str(raw)
		if not ordered.has(cid):
			ordered.append(cid)
	var cycle: String = _nation_cycle(ordered)
	var has_pending := false
	var competitions: Array = []
	var locked_floor: String = ""
	var lock_reason: String = ""
	var next_date: String = ""
	for raw in ordered:
		var cid: String = str(raw)
		var pending: String = save.pending_detail_of(cid)
		if pending != "":
			has_pending = true
		var held := lock_against(cid, hosts)
		var locked: bool = bool(held["locked"])
		if locked:
			locked_floor = cid
			lock_reason = str(held["reason"])
		competitions.append({"competition_id": cid,
			"name": PLRepository.shared().competition_name(cid),
			"detail": save.detail_of(cid), "pending_detail": pending,
			"effective_detail": effective_detail(save, cid), "locked": locked,
			"lock_code": str(held["code"]), "lock_reason": str(held["reason"])})
		var boundary := next_boundary(save, cid)
		if str(boundary["estimated_date"]) > next_date:
			next_date = str(boundary["estimated_date"])
	return {"country": country, "cycle": cycle,
		"current_floor": _floor_of(save, chain, false),
		"target_floor": _floor_of(save, chain, true), "has_pending": has_pending,
		"next_season_label": SeasonHemisphere.next_season_label(save, cycle),
		"next_rollover_date": next_date,
		"locked_floor": locked_floor, "lock_reason": lock_reason, "competitions": competitions}


static func _floor_of(save: LeagueSave, chain: Array, pending: bool) -> String:
	var out: String = ""
	for raw in chain:
		var cid: String = str(raw)
		var detail: String = ""
		if pending:
			detail = effective_detail(save, cid)
		else:
			detail = save.detail_of(cid)
		if detail == FULL:
			out = cid
	return out


static func _nation_cycle(ids: Array) -> String:
	if ids.is_empty():
		return SeasonHemisphere.EUROPE
	return SeasonHemisphere.of(str(ids[0]))


static func _boundary(save: LeagueSave, competition_id: String, cycle: String,
		label: String) -> String:
	var day: String = str(SeasonHemisphere.ROLLOVER_DAY.get(cycle, ""))
	if day != "" and label.length() >= 4:
		return "%s-%s" % [label.left(4), day]
	var rules := save.rules_for(competition_id)
	return str(rules.get("season_end", ""))


static func _rule(locked: bool, code: String, reason: String, clubs: Array) -> Dictionary:
	return {"locked": locked, "code": code, "reason": reason, "custom_clubs": clubs}
