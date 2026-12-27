class_name LeagueCupPools
extends RefCounted


const META := "cup_pools"
const TOP := {"England": "PL", "Spain": "LL", "Germany": "BL", "Italy": "SA",
	"Netherlands": "ER", "France": "FL", "Portugal": "LP1", "Belgium": "JP",
	"Scotland": "SPL", "Greece": "GSL", "Czechia": "CZ1", "Norway": "ELS",
	"Austria": "ABL", "Poland": "EKS", "Denmark": "DSL", "Switzerland": "SSL",
	"Sweden": "ASV", "Israel": "IPL"}
const CALENDAR_YEAR := ["Norway", "Sweden"]


static func rebuild(season: LeagueSeason, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Dictionary:
	var out := {"ok": false, "countries": [], "entries": {}}
	if season == null or season.save == null or not season.save.ensure_open():
		return out
	if not LeagueCup.cups_enabled(season.save):
		return out
	var entries: Dictionary = {}
	var countries: Array = []
	for country in _active_countries(season.save):
		var top := str(TOP.get(country, ""))
		if top == "":
			continue
		if not CALENDAR_YEAR.has(country) and LeagueCupPoolRows.places(played_index, top).is_empty():
			continue
		var rows := LeagueCupPoolRows.for_country(country, played_index, winners, runners)
		if rows.is_empty():
			continue
		var cups := {}
		for row in rows:
			cups[str(row["comp"])] = true
		write_members(cups.keys(), rows)
		countries.append(country)
		entries = merge_entries(entries, rows)
	for cid in LeagueCupActive.sourced(season.save):
		var sourced := CupEntrantSources.rows(str(cid), played_index, winners)
		write_members([cid], sourced)
		entries = merge_entries(entries, sourced)
	out["ok"] = true
	out["countries"] = countries
	out["entries"] = entries
	store(season.save, played_index, entries)
	return out


static func reading(save: LeagueSave, competition_id: String) -> Dictionary:
	var parsed: Variant = {} if save == null else JSON.parse_string(str(save.meta.get(META, "{}")))
	if not (parsed is Dictionary):
		return {}
	var rows: Variant = (parsed as Dictionary).get("entries", {})
	if not (rows is Dictionary):
		return {}
	var cell: Variant = (rows as Dictionary).get(competition_id, {})
	return cell if cell is Dictionary else {}


static func field_line(save: LeagueSave, competition_id: String) -> String:
	if LeagueCup.kind(competition_id) != "supercup":
		return ""
	var rows := reading(save, competition_id)
	if rows.is_empty():
		return ""
	var parts: Array = []
	for club_id in _field_order(save, competition_id, rows):
		var row: Dictionary = rows[str(club_id)]
		parts.append("%s · %s" % [LeagueCup.name_of(str(club_id)).to_upper(),
			str(row.get("source", ""))])
	if parts.is_empty():
		return ""
	return "FIELD  " + "  /  ".join(PackedStringArray(parts))


static func _field_order(save: LeagueSave, competition_id: String, rows: Dictionary) -> Array:
	var out: Array = []
	for row in LeagueCup.rounds(competition_id):
		var round_id := str((row as Dictionary).get("id", ""))
		for club_id in LeagueCup.entrants(competition_id, round_id):
			if rows.has(club_id) and not out.has(club_id):
				out.append(club_id)
	for club_id in rows.keys():
		if not out.has(str(club_id)):
			out.append(str(club_id))
	return out


static func _active_countries(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueCupActive.ids(save):
		var country := str(PLRepository.shared().competition(str(cid)).get("country", ""))
		if country != "" and not out.has(country):
			out.append(country)
	return out


static func write_members(cups: Array, rows: Array) -> void:
	LeagueMembership.clear_competitions(cups)
	var entries: Array = []
	for row in rows:
		entries.append([str(row["comp"]), str(row["club"]), str(row["role"])])
	LeagueMembership.add_roles(entries, false)


static func merge_entries(entries: Dictionary, rows: Array) -> Dictionary:
	var out := entries.duplicate(true)
	for row in rows:
		var cid := str(row["comp"])
		var held: Variant = out.get(cid, {})
		var cell: Dictionary = (held as Dictionary).duplicate(true) if held is Dictionary else {}
		cell[str(row["club"])] = {"round": str(row["role"]), "source": str(row["source"])}
		out[cid] = cell
	return out


static func store(save: LeagueSave, played_index: int, entries: Dictionary) -> void:
	save.put_meta(META, JSON.stringify({"season": played_index, "entries": entries}))
	save.reload()
