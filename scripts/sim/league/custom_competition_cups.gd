class_name CustomCompetitionCups
extends RefCounted


static func write_entrants(_save: LeagueSave, cup_id: String) -> Array:
	var rules := CompetitionRules.rules(cup_id)
	var rows := CupEntrantSources.rows(cup_id, -1, {}, rules)
	LeagueCupPools.write_members([cup_id], rows)
	return rows


static func refill(save: LeagueSave, cups: Array) -> Dictionary:
	var out := {"ok": true, "refilled": [], "errors": []}
	var entries := _entries(save)
	for raw in cups:
		var cup_id := str(raw)
		if cup_id == "" or not CompetitionRules.is_cup(cup_id):
			continue
		var rules := CompetitionRules.rules(cup_id)
		var rows: Array = []
		if CupEntrantSources.owns(cup_id):
			rows = CupEntrantSources.rows(cup_id, -1, {}, rules)
		else:
			var row := PLRepository.shared().competition(cup_id)
			var country := str(row.get("country", ""))
			var pool := fill_replacements(save, country, -1,
				LeagueCupPoolRows.for_country(country, -1, {}, {}))
			for candidate in pool:
				if str((candidate as Dictionary).get("comp", "")) == cup_id:
					rows.append(candidate)
		if rows.is_empty():
			continue
		LeagueCupPools.write_members([cup_id], rows)
		entries = LeagueCupPools.merge_entries(entries, rows)
		out["refilled"].append(cup_id)
	_put_entries(save, entries)
	return out


static func refill_after_rollover(save: LeagueSave, played_index: int, winners: Dictionary,
		runners: Dictionary) -> void:
	var countries := {}
	for raw in LeaguePyramidLinks.links():
		var link: Dictionary = raw if raw is Dictionary else {}
		if str(link.get("mode", "")) != "replace_tier":
			continue
		for country in LeaguePyramidLinks.chains():
			if (LeaguePyramidLinks.chains()[country] as Array).has(str(link.get("replaces", ""))):
				countries[str(country)] = true
	if countries.is_empty():
		return
	var entries := _entries(save)
	for country in countries:
		var rows := fill_replacements(save, str(country), played_index,
			LeagueCupPoolRows.for_country(str(country), played_index, winners, runners))
		if rows.is_empty():
			continue
		var cups := {}
		for row in rows:
			cups[str((row as Dictionary).get("comp", ""))] = true
		LeagueCupPools.write_members(cups.keys(), rows)
		entries = LeagueCupPools.merge_entries(entries, rows)
	_put_entries(save, entries)
	save.reload()


static func fill_replacements(_save: LeagueSave, country: String, played_index: int,
		rows_in: Array) -> Array:
	var rows: Array = rows_in.duplicate()
	var chain: Array = LeaguePyramidLinks.chains().get(country, [])
	var custom_tiers: Array = []
	for raw in chain:
		if CustomCompetitionSchema.custom_id(str(raw)) != "":
			custom_tiers.append(str(raw))
	if custom_tiers.is_empty():
		return rows
	var ordered: Array = []
	for tier_id in custom_tiers:
		for club_id in CupEntrantSources._tier(str(tier_id), played_index):
			if not ordered.has(club_id):
				ordered.append(club_id)
	if ordered.is_empty():
		return rows
	var cups_here: Array = []
	for raw in PLRepository.shared().cups():
		var cup_id := str((raw as Dictionary).get("id", ""))
		if cup_id == "" or str((raw as Dictionary).get("country", "")) != country:
			continue
		var rules := CompetitionRules.rules(cup_id)
		var raw_entrants: Variant = rules.get("entrants", {})
		var entrants: Dictionary = raw_entrants if raw_entrants is Dictionary else {}
		if entrants.is_empty():
			continue
		cups_here.append({"id": cup_id, "entrants": entrants})
	var cup_ids: Array = []
	for held in cups_here:
		cup_ids.append(str((held as Dictionary)["id"]))
	var stubs_by := {}
	if not cup_ids.is_empty():
		for stub in PLDatabase.select_in("SELECT id, competition_id FROM club WHERE",
				"competition_id", cup_ids, " AND stub = 1 ORDER BY rowid;"):
			var key := str(stub["competition_id"])
			var list: Array = stubs_by.get(key, [])
			list.append(str(stub["id"]))
			stubs_by[key] = list
	for held in cups_here:
		var cup_id := str((held as Dictionary)["id"])
		var entrants: Dictionary = (held as Dictionary)["entrants"]
		var taken := {}
		var counts := {}
		for row in rows:
			if str((row as Dictionary).get("comp", "")) == cup_id:
				taken[str((row as Dictionary).get("club", ""))] = true
				var role := str((row as Dictionary).get("role", ""))
				counts[role] = int(counts.get(role, 0)) + 1
		for round_id in entrants:
			var missing := int(entrants[round_id]) - int(counts.get(round_id, 0))
			for club_id in ordered:
				if missing <= 0:
					break
				if taken.has(club_id):
					continue
				taken[club_id] = true
				rows.append(LeagueCupPoolRows.row(cup_id, str(club_id), str(round_id), "TIER"))
				missing -= 1
			if missing <= 0:
				continue
			for stub_id in stubs_by.get(cup_id, []):
				if missing <= 0:
					break
				if taken.has(stub_id):
					continue
				taken[stub_id] = true
				rows.append(LeagueCupPoolRows.row(cup_id, stub_id, str(round_id), "STUB SLOT"))
				missing -= 1
	return rows


static func _entries(save: LeagueSave) -> Dictionary:
	var parsed: Variant = JSON.parse_string(str(save.meta.get(LeagueCupPools.META, "{}")))
	if parsed is Dictionary:
		var held: Variant = (parsed as Dictionary).get("entries", {})
		if held is Dictionary:
			return (held as Dictionary).duplicate(true)
	return {}


static func _put_entries(save: LeagueSave, entries: Dictionary) -> void:
	var parsed: Variant = JSON.parse_string(str(save.meta.get(LeagueCupPools.META, "{}")))
	var season := -1
	if parsed is Dictionary:
		season = int((parsed as Dictionary).get("season", -1))
	save.put_meta(LeagueCupPools.META, JSON.stringify({"season": season, "entries": entries}))
