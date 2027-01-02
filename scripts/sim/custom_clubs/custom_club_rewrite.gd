class_name CustomClubRewrite
extends RefCounted


const STAT_TABLES := ["league_player_stat", "player_season_archive", "player_history",
	"player_form"]
const PLAYER_COLUMNS := ["id", "club_id", "name", "full_name", "number", "role", "pos", "ovr",
	"pac", "sho", "pas", "dri", "def", "phy", "height", "gk_div", "gk_han", "gk_kic", "gk_ref",
	"gk_spd", "squad", "ord", "age", "nationality", "date_of_birth", "subs", "extras",
	"ratings_matched", "homegrown_club_id", "roster"]
const STARTERS := 11


static func apply(save: LeagueSave, placements: Array) -> Dictionary:
	if placements.is_empty():
		return {"ok": true, "plan": [], "removed": []}
	if save == null or not save.ensure_open():
		return {"ok": false, "error": "no save is open"}
	var double_use := _placed_twice(save, placements)
	if double_use != "":
		return {"ok": false, "error": double_use}
	var loaded := _load(save, placements)
	if loaded.has("error"):
		return {"ok": false, "error": str(loaded["error"])}
	var clubs := PLDatabase.rows("SELECT id, competition_id, stub FROM club;")
	var bad := CustomClubPlacement.problems(placements, clubs, save.full_competition_ids(),
		loaded["ids"], save.fast_competition_ids())
	if not bad.is_empty():
		return {"ok": false, "error": "; ".join(PackedStringArray(bad))}
	var removed: Array = []
	var taken := {}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for item in loaded["items"]:
		removed.append_array(_rewrite(save, item, taken))
	PLDatabase.transaction("COMMIT;")
	add_entries(save, entries(loaded["items"]))
	refresh()
	_bump_fast_roster_gen()
	return {"ok": true, "plan": loaded["items"], "removed": removed}


static func _bump_fast_roster_gen() -> void:
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")


static func _placed_twice(save: LeagueSave, placements: Array) -> String:
	var taken_customs := _competition_customs(save)
	for raw in placements:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var custom := str(entry.get("custom_club_id", ""))
		if taken_customs.has(custom):
			return "custom club %s already plays in a custom competition in this save" % custom
	return ""


static func _competition_customs(save: LeagueSave) -> Dictionary:
	var out := {}
	var json := JSON.new()
	if json.parse(str(save.meta.get("custom_competition_clubs", "[]"))) != OK \
			or not json.data is Array:
		return out
	for raw in (json.data as Array):
		if raw is Dictionary:
			out[str((raw as Dictionary).get("custom_club_id", ""))] = true
		else:
			out[str(raw)] = true
	return out


static func add_entries(save: LeagueSave, entries_in: Array) -> void:
	if save == null:
		return
	var by_id := {}
	for raw in _meta_entries(save):
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("custom_club_id", ""))] = raw
	for raw in entries_in:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("custom_club_id", ""))] = raw
	save.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify(by_id.values()))


static func _meta_entries(save: LeagueSave) -> Array:
	var json := JSON.new()
	if json.parse(str(save.meta.get(CustomClubLoadCheck.META_KEY, "[]"))) != OK \
			or not json.data is Array:
		return []
	return json.data


static func insert_club(club: Dictionary, competition_id: String, country: String,
		taken: Dictionary, region: String = "") -> void:
	var slot := str(club["id"])
	PLDatabase.execute("INSERT OR REPLACE INTO club (id, competition_id, country, name, short, "
		+ "abbr, nickname, manager, stadium, city, capacity, formation, color, color_dark, "
		+ "color_light, shorts, gk_color, text_color, style_possession, style_tempo, style_press, "
		+ "style_line, style_width, style_directness, style_crossing, style_aggression, stub, "
		+ "tier, region, reserve_of, preferred_formation, second_formation, formation_source, "
		+ "formation_note, formation_profile) VALUES (?, ?, ?, '', '', '', '', '', '', '', 0, '', "
		+ "'', '', '', '', '', '', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ?, '', '', '', '', '', '{}');",
		[slot, competition_id, country, region])
	_club_row(slot, club)
	PLDatabase.insert_many("player", PLAYER_COLUMNS, _player_rows(slot, club, taken))


static func forget_club(club_id: String) -> Array:
	return _excise(club_id)


static func _load(save: LeagueSave, placements: Array) -> Dictionary:
	var items: Array = []
	var ids: Array = []
	for raw in placements:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var read := CustomClubStore.read(str(entry.get("custom_club_id", "")))
		if not bool(read["ok"]):
			return {"error": "custom club %s: %s" % [str(entry.get("custom_club_id", "")),
				"; ".join(PackedStringArray(read["errors"]))]}
		var slot := str(entry.get("slot_id", ""))
		var cid := PLRepository.competition_of(slot)
		var club: Dictionary = read["club"]
		ids.append(str(club["id"]))
		items.append({"slot_id": slot, "competition_id": cid, "club": club,
			"fingerprint": str(read["fingerprint"]),
			"finances": CustomClubStature.finances(club, cid,
				int(save.rules_for(cid).get("clubs", 20)), entry.get("finance_overrides"))})
	return {"items": items, "ids": ids}


static func entries(plan: Array) -> Array:
	var out: Array = []
	for item in plan:
		var club: Dictionary = item["club"]
		out.append({"slot_id": str(item["slot_id"]), "custom_club_id": str(club["id"]),
			"club_name": str((club["identity"] as Dictionary)["name"]),
			"fingerprint": str(item["fingerprint"]), "version": int(club["version"])})
	return out


static func _rewrite(save: LeagueSave, item: Dictionary, taken: Dictionary) -> Array:
	var slot := str(item["slot_id"])
	var club: Dictionary = item["club"]
	PLDatabase.execute("UPDATE club SET reserve_of = '' WHERE id = ? OR reserve_of = ?;",
		[slot, slot])
	_club_row(slot, club)
	var removed := _excise(slot)
	PLDatabase.insert_many("player", PLAYER_COLUMNS, _player_rows(slot, club, taken))
	item["manager_id"] = CustomClubStaff.seat(save, item)
	return removed


static func _club_row(slot: String, club: Dictionary) -> void:
	var identity: Dictionary = club["identity"]
	var stadium: Dictionary = club["stadium"]
	var tactics: Dictionary = club["tactics"]
	var shades := colours(club["colours"])
	var kits := away_kits_json(club["colours"])
	var binds: Array = [str(identity["name"]), str(identity["short"]), str(identity["abbr"]),
		str(identity.get("nickname", "")), str((club["manager"] as Dictionary)["name"]),
		str(stadium["name"]), str(identity.get("city", "")), int(stadium["capacity"]),
		str(tactics["formation"]), shades["color"], shades["color_dark"], shades["color_light"],
		shades["shorts"], shades["gk_color"], shades["text_color"], kits]
	for key in CustomClubSchema.STYLE_KEYS:
		binds.append(float(tactics[key]))
	binds.append_array([str(tactics["formation"]), str(tactics.get("second_formation", "")),
		ManagerData.CUSTOM_SOURCE, JSON.stringify(CustomClubStaff.persona(club)), slot])
	PLDatabase.execute("UPDATE club SET name = ?, short = ?, abbr = ?, nickname = ?, "
		+ "manager = ?, stadium = ?, city = ?, capacity = ?, formation = ?, color = ?, "
		+ "color_dark = ?, color_light = ?, shorts = ?, gk_color = ?, text_color = ?, "
		+ "away_kits = ?, style_possession = ?, style_tempo = ?, style_press = ?, style_line = ?, "
		+ "style_width = ?, style_directness = ?, style_crossing = ?, style_aggression = ?, "
		+ "preferred_formation = ?, second_formation = ?, formation_source = ?, "
		+ "formation_note = '', formation_profile = ? WHERE id = ?;", binds)


static func away_kits_json(raw: Variant) -> String:
	return CustomClubAwayKits.json_text(raw)


static func colours(block: Dictionary) -> Dictionary:
	var primary := Color(str(block["primary"]))
	var text: Color = Color.BLACK if primary.get_luminance() > 0.55 else Color.WHITE
	return {
		"color": "#" + primary.to_html(false),
		"color_dark": str(block.get("dark", "#" + primary.darkened(0.35).to_html(false))),
		"color_light": str(block.get("light", "#" + primary.lightened(0.45).to_html(false))),
		"shorts": str(block["shorts"]),
		"gk_color": str(block["gk"]),
		"text_color": str(block.get("text", "#" + text.to_html(false))),
	}


static func _excise(slot: String) -> Array:
	var removed: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ?;", [slot]):
		removed.append(str(row["id"]))
	var owned := "(SELECT id FROM player WHERE club_id = ?)"
	if PLDatabase.table_exists("league_player_stat"):
		PLDatabase.execute("DELETE FROM league_player_stat WHERE player_id IN %s;" % owned,
			[slot])
	if PLDatabase.table_exists("player_season_archive"):
		PLDatabase.execute("DELETE FROM player_season_archive WHERE player_id IN %s;" % owned,
			[slot])
	if PLDatabase.table_exists("player_history"):
		PLDatabase.execute("DELETE FROM player_history WHERE player_id IN %s;" % owned,
			[slot])
	if PLDatabase.table_exists("player_form"):
		PLDatabase.execute("DELETE FROM player_form WHERE player_id IN %s;" % owned, [slot])
	PLDatabase.execute("DELETE FROM player WHERE club_id = ?;", [slot])
	return removed


static func _player_rows(slot: String, club: Dictionary, taken: Dictionary) -> Array:
	var rows: Array = []
	var players: Array = club["players"]
	var wanted: Array = []
	for p in players:
		wanted.append(str((p as Dictionary)["id"]))
	for row in PLDatabase.select_in("SELECT id FROM player WHERE", "id", wanted):
		taken[str(row["id"])] = true
	for i in range(players.size()):
		var p: Dictionary = players[i]
		var id := _fresh_id(str(p["id"]), taken)
		var full := str(p.get("full_name", "")).strip_edges()
		if full == "":
			full = str(p["name"])
		rows.append([id, slot, str(p["name"]), full, int(p["number"]), str(p["role"]),
			str(p["pos"]), int(p["ovr"]), int(p["pac"]), int(p["sho"]), int(p["pas"]),
			int(p["dri"]), int(p["def"]), int(p["phy"]), int(p["height"]), int(p["gk_div"]),
			int(p["gk_han"]), int(p["gk_kic"]), int(p["gk_ref"]), int(p["gk_spd"]),
			"starter" if i < STARTERS else "bench", i, int(p["age"]), str(p["nationality"]),
			str(p["date_of_birth"]), JSON.stringify(p["subs"]), JSON.stringify(p["extras"]), 1,
			slot, "senior"])
	return rows


static func _fresh_id(wanted: String, taken: Dictionary) -> String:
	var id := wanted
	while taken.has(id):
		id = CustomClubSchema.new_uuid()
	taken[id] = true
	return id


static func refresh() -> void:
	PLDatabase.forget_tables()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()


static func snapshot(removed: Array, plan: Array) -> Dictionary:
	var present: Array = []
	for table in ["player"] + STAT_TABLES:
		var column: String = "id" if table == "player" else "player_id"
		for row in PLDatabase.select_in("SELECT %s AS pid FROM %s WHERE" % [column, table],
				column, removed):
			present.append(str(row["pid"]))
	var slots := {}
	var seats := {}
	var ties: Array = []
	for item in plan:
		var slot := str(item["slot_id"])
		slots[slot] = str(item.get("manager_id", ""))
		seats[slot] = CustomClubStaff.seated(slot)
		ties.append_array(CustomClubStaff.ties(slot))
	return {"removed": removed, "present": present, "slots": slots, "seats": seats, "ties": ties}
