class_name CountryCupPools
extends RefCounted


const SOLO := {
	"Turkey": {"league": "TSL", "cups": ["TK", "TSK"]},
	"Australia": {"league": "ALM", "cups": ["AUC"]},
	"Japan": {"league": "J1L", "cups": ["EMPC", "LEVC"]},
	"South Korea": {"league": "KL1", "cups": ["KORC"]},
}


static func rebuild(season: LeagueSeason, country: String, played_index: int,
		winners: Dictionary, runners: Dictionary) -> Dictionary:
	var out := {"ok": false, "written": 0}
	var spec: Dictionary = SOLO.get(country, {})
	if spec.is_empty() or season == null or season.save == null or not season.save.ensure_open():
		return out
	if not LeagueCup.country_cups_enabled(season.save, country) and not season.save.is_world():
		return out
	var league := str(spec["league"])
	if not season.save.actives.has(league):
		return out
	if LeagueCupPoolRows.places(played_index, league).is_empty():
		return out
	var rows := LeagueCupPoolRows.for_country(country, played_index, winners, runners)
	if rows.is_empty():
		return out
	LeagueCupPools.write_members(spec["cups"], rows)
	_merge_entries(season, played_index, rows)
	out["ok"] = true
	out["written"] = rows.size()
	return out


static func _merge_entries(season: LeagueSeason, played_index: int, rows: Array) -> void:
	var all := {}
	var parsed: Variant = JSON.parse_string(
		str(season.save.meta.get(LeagueCupPools.META, "{}")))
	if parsed is Dictionary:
		var existing: Variant = (parsed as Dictionary).get("entries", {})
		if existing is Dictionary:
			all = (existing as Dictionary).duplicate(true)
	LeagueCupPools.store(season.save, played_index, LeagueCupPools.merge_entries(all, rows))
