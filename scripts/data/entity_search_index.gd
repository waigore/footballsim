class_name EntitySearchIndex
extends RefCounted


static func build() -> Array:
	var out: Array = []
	var cups := cup_ids()
	var names := {}
	for row in PLDatabase.rows("SELECT id, name, short_name, country, rules FROM competition ORDER BY id;"):
		var cid := str(row.get("id", ""))
		if cid == "":
			continue
		var raw_rules: Variant = row.get("rules", "{}")
		var parsed_rules: Variant = raw_rules if raw_rules is Dictionary \
			else JSON.parse_string(str(raw_rules))
		if parsed_rules is Dictionary \
				and str((parsed_rules as Dictionary).get("kind", "")) == "friendly":
			continue
		names[cid] = str(row.get("short_name", cid))
		var comp_type: String = EntitySearch.CUP if cups.has(cid) else EntitySearch.LEAGUE
		out.append(row_of(comp_type, cid, str(row.get("name", cid)),
			str(row.get("short_name", "")), "", "", str(row.get("country", ""))))
	var abbrs := {}
	for row in PLDatabase.rows(
			"SELECT id, name, short, abbr, nickname, competition_id FROM club ORDER BY id;"):
		var club_id := str(row.get("id", ""))
		abbrs[club_id] = str(row.get("abbr", ""))
		out.append(row_of(EntitySearch.CLUB, club_id, str(row.get("name", "")),
			str(row.get("short", "")), str(row.get("abbr", "")), str(row.get("nickname", "")),
			str(names.get(str(row.get("competition_id", "")), ""))))
	player_rows(out, abbrs)
	manager_rows(out, abbrs)
	return out


static func player_rows(out: Array, abbrs: Dictionary) -> void:
	for row in PLDatabase.rows("SELECT id, name, club_id, pos FROM player ORDER BY id;"):
		var club_id := str(row.get("club_id", ""))
		var abbr := str(abbrs.get(club_id, ""))
		var caption: String = EntitySearch.FREE_AGENT if club_id == "" else \
			"%s · %s" % [abbr, str(row.get("pos", ""))]
		out.append(row_of(EntitySearch.PLAYER, str(row.get("id", "")), str(row.get("name", "")),
			abbr, str(row.get("pos", "")), "", caption))


static func manager_rows(out: Array, abbrs: Dictionary) -> void:
	if not PLDatabase.table_exists("manager"):
		return
	var seats := {}
	for row in PLDatabase.rows(
			"SELECT club_id, state, manager_id, caretaker_id FROM club_seat;"):
		var seated := str(row.get("manager_id", ""))
		if seated == "" and str(row.get("state", "")) == "vacant":
			seated = str(row.get("caretaker_id", ""))
		if seated != "":
			seats[seated] = str(row.get("club_id", ""))
	for row in PLDatabase.rows(
			"SELECT manager_id, name, status FROM manager ORDER BY manager_id;"):
		var manager_id := str(row.get("manager_id", ""))
		var status := str(row.get("status", ""))
		var caption: String = EntitySearch.RETIRED if status == "retired" else EntitySearch.UNEMPLOYED
		if seats.has(manager_id):
			caption = str(abbrs.get(str(seats[manager_id]), ""))
		out.append(row_of(EntitySearch.MANAGER, manager_id, str(row.get("name", "")), status, "",
			"", caption))


static func row_of(type: String, id: String, name: String, short: String, abbr: String,
		nickname: String, caption: String) -> Dictionary:
	return {"type": type, "id": id, "name": name, "short": short, "abbr": abbr,
		"nickname": nickname, "label": name, "caption": caption,
		"f_name": EntitySearchText.fold(name), "f_short": EntitySearchText.fold(short),
		"f_abbr": EntitySearchText.fold(abbr),
		"f_hay": EntitySearchText.fold("%s %s %s" % [name, short, abbr]),
		"type_rank": EntitySearch.TYPES.find(type)}


static func cup_ids() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY id;"):
		var rules: Variant = row.get("rules", "{}")
		var parsed: Variant = rules if rules is Dictionary else JSON.parse_string(str(rules))
		if not parsed is Dictionary:
			continue
		var kind := str((parsed as Dictionary).get("kind", "league"))
		if kind == "cup" or kind == "supercup":
			out[str(row.get("id", ""))] = true
	return out
