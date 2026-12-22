class_name LeagueCupPools
extends RefCounted


const META := "cup_pools"
const TOP := {"England": "PL", "Spain": "LL", "Germany": "BL", "Italy": "SA",
	"Netherlands": "ER", "France": "FL", "Portugal": "LP1", "Belgium": "JP",
	"Scotland": "SPL", "Greece": "GSL", "Czechia": "CZ1", "Norway": "ELS",
	"Austria": "ABL", "Poland": "EKS", "Australia": "ALM"}
const CALENDAR_YEAR := ["Norway"]


static func rebuild(season: LeagueSeason, played_index: int, winners: Dictionary,
		runners: Dictionary, hemisphere := "") -> Dictionary:
	var out := {"ok": false, "countries": [], "entries": {}}
	if season == null or season.save == null or not season.save.ensure_open():
		return out
	if str(season.save.meta.get("cups", "off")) != "on":
		return out
	var entries: Dictionary = {}
	var countries: Array = []
	for country in _active_countries(season.save):
		var top := str(TOP.get(country, ""))
		if top == "" or not _in_scope(top, hemisphere):
			continue
		if not CALENDAR_YEAR.has(country) and LeagueCupPoolRows.places(played_index, top).is_empty():
			continue
		var rows := LeagueCupPoolRows.for_country(country, played_index, winners, runners)
		if rows.is_empty():
			continue
		_write(rows)
		countries.append(country)
		for row in rows:
			var cid := str(row["comp"])
			var cell: Dictionary = entries.get(cid, {})
			cell[str(row["club"])] = {"round": str(row["role"]), "source": str(row["source"])}
			entries[cid] = cell
	out["ok"] = true
	out["countries"] = countries
	out["entries"] = entries
	season.save.put_meta(META, JSON.stringify({"season": played_index, "entries": entries}))
	season.save.reload()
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


static func _in_scope(top: String, hemisphere: String) -> bool:
	if hemisphere == "":
		return true
	return (SeasonHemisphere.of(top) == SeasonHemisphere.AUSTRALIA) \
		== (hemisphere == SeasonHemisphere.AUSTRALIA)


static func _active_countries(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueCupActive.ids(save):
		var country := str(PLRepository.shared().competition(str(cid)).get("country", ""))
		if country != "" and not out.has(country):
			out.append(country)
	return out


static func _write(rows: Array) -> void:
	var cups := {}
	for row in rows:
		cups[str(row["comp"])] = true
	var drops: Array = []
	for cid in cups.keys():
		drops.append([str(cid)])
	PLDatabase.update_many(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club';",
		drops)
	var inserts: Array = []
	for row in rows:
		inserts.append([str(row["comp"]), "club", str(row["club"]), str(row["role"])])
	PLDatabase.insert_many("competition_member",
		["competition_id", "member_kind", "member_id", "role"], inserts, "IGNORE")
