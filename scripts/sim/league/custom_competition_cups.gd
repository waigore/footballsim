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
			for candidate in LeagueCupPoolRows.for_country(country, -1, {}, {}):
				if str((candidate as Dictionary).get("comp", "")) == cup_id:
					rows.append(candidate)
		if rows.is_empty():
			continue
		LeagueCupPools.write_members([cup_id], rows)
		entries = LeagueCupPools.merge_entries(entries, rows)
		out["refilled"].append(cup_id)
	_put_entries(save, entries)
	return out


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
