class_name CustomCompetitionRoster
extends RefCounted


static func install(save: LeagueSave, doc: Dictionary, competition_id: String,
		rules: Dictionary, taken: Dictionary) -> Dictionary:
	var out := {"ok": true, "error": "", "plan": [], "custom_entries": [],
		"custom_club_ids": [], "club_ids": [], "warnings": []}
	var kind := str(doc.get("kind", ""))
	var league := kind == "league"
	var scale := _scale(doc, rules)
	var slots: Array = doc.get("participants", []) if doc.get("participants") is Array else []
	for raw in slots:
		if not raw is Dictionary:
			continue
		var slot: Dictionary = raw
		var slot_kind := str(slot.get("kind", ""))
		var made := {}
		if slot_kind == "custom_club":
			made = _custom_club(save, slot, competition_id, scale, taken)
		elif slot_kind == "inline_club":
			made = _inline_club(save, slot, competition_id, scale, taken)
		elif slot_kind == "existing_club":
			made = _existing_club(save, doc, slot, competition_id, league)
		if made.has("error"):
			out["ok"] = false
			out["error"] = str(made["error"])
			return out
		if made.has("plan"):
			var item: Dictionary = made["plan"]
			out["plan"].append(item)
			out["club_ids"].append(str(item["slot_id"]))
		if made.has("club_id"):
			out["club_ids"].append(str(made["club_id"]))
		if made.has("custom_entry"):
			out["custom_entries"].append(made["custom_entry"])
			out["custom_club_ids"].append(str(made["custom_club_id"]))
		if made.has("warning"):
			out["warnings"].append(str(made["warning"]))
		if league and made.has("member"):
			LeagueMembership.add_roles([[competition_id, str(made["member"]), "member"]], false)
	return out


static func _scale(doc: Dictionary, rules: Dictionary) -> int:
	if str(doc.get("kind", "")) == "league":
		return CustomCompetitionLeagueRules.total(rules)
	var entrants: Variant = rules.get("entrants", {})
	var total := 0
	if entrants is Dictionary:
		for round in (entrants as Dictionary):
			total += int((entrants as Dictionary)[round])
	if total > 0:
		return total
	var slots: Variant = doc.get("participants", [])
	return (slots as Array).size() if slots is Array else 1


static func _inline_club(save: LeagueSave, slot: Dictionary, competition_id: String,
		scale: int, taken: Dictionary) -> Dictionary:
	var club: Variant = slot.get("club")
	if not club is Dictionary:
		return {"error": "inline club is missing"}
	return _new_club(save, club as Dictionary, competition_id, scale, taken,
		str((club as Dictionary).get("stature", "")), {},
		slot.get("finance_overrides"))


static func _custom_club(save: LeagueSave, slot: Dictionary, competition_id: String,
		scale: int, taken: Dictionary) -> Dictionary:
	var uuid := str(slot.get("custom_club_id", ""))
	var read := CustomClubStore.read(uuid)
	if not bool(read.get("ok", false)):
		return {"error": "custom club %s: %s" % [uuid,
			"; ".join(PackedStringArray(read.get("errors", [])))]}
	var club: Dictionary = read["club"]
	var made := _new_club(save, club, competition_id, scale, taken,
		str((club.get("identity", {}) as Dictionary).get("nation", "")),
		{"fingerprint": str(read.get("fingerprint", ""))}, slot.get("finance_overrides"))
	if made.has("error"):
		return made
	made["custom_club_id"] = str(club["id"])
	made["custom_entry"] = CustomClubRewrite.entries([made["plan"]])[0]
	return made


static func _new_club(_save: LeagueSave, club: Dictionary, competition_id: String, scale: int,
		taken: Dictionary, _nation: String, extra: Dictionary = {},
		overrides: Variant = null) -> Dictionary:
	var slot := str(club.get("id", ""))
	if slot == "":
		return {"error": "club has no id"}
	if taken.has(slot):
		return {"error": "club %s is already in this save" % slot}
	var identity: Dictionary = club.get("identity", {}) if club.get("identity") is Dictionary \
		else {}
	var nation := str(identity.get("nation", CustomClubDefaults.NATION))
	CustomClubRewrite.insert_club(club, competition_id, nation, taken)
	var item := {
		"slot_id": slot, "competition_id": competition_id, "club": club,
		"fingerprint": str(extra.get("fingerprint",
			CustomClubSchema.fingerprint(club))),
		"finances": CustomClubStature.finances(club, competition_id, scale, overrides),
	}
	item["manager_id"] = CustomClubStaff.seat(_save, item)
	return {"plan": item, "member": slot}


static func _existing_club(_save: LeagueSave, doc: Dictionary, slot: Dictionary,
		competition_id: String, league: bool) -> Dictionary:
	var club_id := str(slot.get("club_id", ""))
	if PLDatabase.row("SELECT id FROM club WHERE id = ?;", [club_id]).is_empty():
		return {"error": "existing club %s is not in this save" % club_id}
	var home := PLRepository.competition_of(club_id)
	var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
	var mode := str(link.get("mode", ""))
	var replaces := str(link.get("replaces", ""))
	var bind := bool(slot.get("claim", false)) or (mode == "replace_tier" and home == replaces)
	if bind:
		LeagueMembership.move_club(club_id, competition_id, true)
		return {"member": club_id, "club_id": club_id}
	var out := {"member": club_id if league else "", "club_id": club_id}
	if league and home != "" and home != competition_id:
		out["warning"] = "%s also plays in %s, so its fixtures may pile up" % [club_id, home]
	return out


static func excise(_save: LeagueSave, original: Array, retained: Dictionary) -> Dictionary:
	var out := {"removed": [], "clubs": [], "cups": []}
	var present := {}
	for raw in PLDatabase.select_in("SELECT id FROM club WHERE", "id", original):
		present[str(raw["id"])] = true
	var doomed: Array = []
	for raw in original:
		var club_id := str(raw)
		if retained.has(club_id) or not present.has(club_id):
			continue
		doomed.append(club_id)
	var cups_by_club := {}
	if not doomed.is_empty():
		var rows := PLDatabase.select_in(
			"SELECT DISTINCT competition_id, member_id FROM competition_member "
			+ "WHERE member_kind = 'club' AND competition_id IN (SELECT id FROM competition "
			+ "WHERE json_extract(rules, '$.kind') IN ('cup', 'supercup')) AND",
			"member_id", doomed)
		for row in rows:
			var member_id := str(row["member_id"])
			var cup_ids: Array = cups_by_club.get(member_id, [])
			cup_ids.append(str(row["competition_id"]))
			cups_by_club[member_id] = cup_ids
	for raw in doomed:
		var club_id := str(raw)
		for cup_id in cups_by_club.get(club_id, []):
			if not out["cups"].has(str(cup_id)):
				out["cups"].append(str(cup_id))
		out["removed"].append_array(CustomClubRewrite.forget_club(club_id))
		_remove_club(club_id)
		out["clubs"].append(club_id)
	return out


static func _remove_club(club_id: String) -> void:
	LeagueMembership.clear_club(club_id, false)
	PLDatabase.execute("DELETE FROM club_academy WHERE club_id = ?;", [club_id])
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id = ?;", [club_id])
	PLDatabase.execute("DELETE FROM league_table WHERE club_id = ?;", [club_id])
	if PLDatabase.table_exists("club_link"):
		PLDatabase.execute("DELETE FROM club_link WHERE parent_club_id = ? "
			+ "OR feeder_club_id = ?;", [club_id, club_id])
	PLDatabase.execute("DELETE FROM club WHERE id = ?;", [club_id])


static func original_clubs(_save: LeagueSave, competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ?;",
			[competition_id]):
		out.append(str(row["id"]))
	return out
