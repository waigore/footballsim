class_name TurkeyCupPools
extends RefCounted


const COUNTRY := "Turkey"
const LEAGUE := "TSL"
const CUPS := ["TK", "TSK"]


static func rebuild(season: LeagueSeason, played_index: int, winners: Dictionary,
		runners: Dictionary) -> Dictionary:
	var out := {"ok": false, "written": 0}
	if season == null or season.save == null or not season.save.ensure_open():
		return out
	if str(season.save.meta.get("cups", "off")) != "on":
		return out
	var off := str(season.save.meta.get("cups_off", ""))
	if ("," + off + ",").find("," + COUNTRY + ",") >= 0:
		return out
	if not season.save.actives.has(LEAGUE):
		return out
	if LeagueCupPoolRows.places(played_index, LEAGUE).is_empty():
		return out
	var rows := LeagueCupPoolRows.for_country(COUNTRY, played_index, winners, runners)
	if rows.is_empty():
		return out
	_write(rows)
	_merge_entries(season, played_index, rows)
	out["ok"] = true
	out["written"] = rows.size()
	return out


static func _write(rows: Array) -> void:
	var drops: Array = []
	for cid in CUPS:
		drops.append([str(cid)])
	PLDatabase.update_many(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club';",
		drops)
	var inserts: Array = []
	for row in rows:
		inserts.append([str(row["comp"]), "club", str(row["club"]), str(row["role"])])
	PLDatabase.insert_many("competition_member",
		["competition_id", "member_kind", "member_id", "role"], inserts, "IGNORE")


static func _merge_entries(season: LeagueSeason, played_index: int, rows: Array) -> void:
	var all := {}
	var parsed: Variant = JSON.parse_string(
		str(season.save.meta.get(LeagueCupPools.META, "{}")))
	if parsed is Dictionary:
		var existing: Variant = (parsed as Dictionary).get("entries", {})
		if existing is Dictionary:
			all = (existing as Dictionary).duplicate(true)
	for row in rows:
		var cid := str(row["comp"])
		var held: Variant = all.get(cid, {})
		var next: Dictionary = (held as Dictionary).duplicate(true) if held is Dictionary else {}
		next[str(row["club"])] = {"round": str(row["role"]), "source": str(row["source"])}
		all[cid] = next
	season.save.put_meta(LeagueCupPools.META,
		JSON.stringify({"season": played_index, "entries": all}))
	season.save.reload()
