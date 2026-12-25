class_name CustomClubPlayerInspector
extends RefCounted


static func rows(draft: CustomClubDraft, wide: bool) -> Array:
	if draft.player < 0:
		return overview(draft)
	return inspector(draft, draft.player, wide)


static func overview(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var errors: int = draft.check()["errors"].size()
	var status: String = "OK — ready to save" if errors == 0 \
		else "%d to fix before saving" % errors
	var strength := CustomClubStature.strength(str(club.get("stature", "")))
	var counts := group_counts(club)
	return [
		CustomClubSteps.head("SQUAD OVERVIEW"),
		CustomClubSteps.info("Status", status),
		CustomClubSteps.info("Squad", "%d players (18–35)" % players.size()),
		CustomClubSteps.info("Strength", "Avg %d / Target %d" % [
			CustomClubPlayers.average_ovr(club), strength]),
		CustomClubSteps.head("POSITIONS"),
		CustomClubSteps.info("GK", "%d (min 2)" % int(counts.get("GK", 0))),
		CustomClubSteps.info("DEF", str(int(counts.get("DEF", 0)))),
		CustomClubSteps.info("MID", str(int(counts.get("MID", 0)))),
		CustomClubSteps.info("FWD", str(int(counts.get("FWD", 0)))),
		CustomClubSteps.note("Select a player to inspect or edit."),
	]


static func inspector(draft: CustomClubDraft, index: int, wide: bool) -> Array:
	var players: Array = draft.club.get("players", []) \
		if draft.club.get("players") is Array else []
	var row: Dictionary = players[index] if index >= 0 and index < players.size() \
		and players[index] is Dictionary else {}
	var base := "players/%d/" % index
	var title := "#%s %s" % [CustomClubDraft.shown(row.get("number")),
		str(row.get("name", ""))]
	var out: Array = [{"kind": "inspector_bar", "id": "act:close",
		"label": "CLOSE" if wide else "‹ BACK TO SQUAD", "title": title,
		"mobile": not wide, "pin": true}]
	if draft.save_error != "":
		var error_note := CustomClubSteps.note(draft.save_error, &"danger")
		error_note["pin"] = true
		out.append(error_note)
	out.append(CustomClubSteps.text(draft, base + "name", "Name"))
	out.append(CustomClubSteps.stepper(draft, base + "number", "Shirt", 1, 99))
	out.append(CustomClubSteps.cycle(draft, base + "role", "Role",
		Formations.CANONICAL_ROLES, "", false))
	out.append(CustomClubSteps.stepper(draft, base + "age", "Age",
		CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE))
	out.append(nation_row(draft, base + "nationality"))
	out.append(CustomClubSteps.stepper(draft, base + "height", "Height (cm)", 160, 210))
	out.append(CustomClubSteps.stepper(draft, base + "ovr", "Target OVR", 1, 99))
	out.append(CustomClubSteps.toggle("act:subs", "Edit sub-stats", draft.show_subs))
	if draft.show_subs:
		for key in FCRatings.sub_stat_keys():
			out.append(CustomClubSteps.stepper(draft, base + "subs/" + str(key),
				str(key).replace("_", " ").capitalize(), 1, 99))
	var at_min: bool = players.size() <= CustomClubPlayers.MIN_PLAYERS
	var remove := CustomClubSteps.action("act:remove", "REMOVE PLAYER", true)
	remove["disabled"] = at_min
	out.append(remove)
	if at_min:
		out.append(CustomClubSteps.note("Minimum 18 players"))
	return out


static func nation_row(draft: CustomClubDraft, path: String) -> Dictionary:
	var raw := draft.text_of(path)
	var shown: String = raw if draft.focus == path else MarketNationalities.label(raw)
	return CustomClubSteps.cycle(draft, path, "Nation",
		CustomClubSquadRows.nationalities(), shown, true)


static func group_counts(club: Dictionary) -> Dictionary:
	var out := {"GK": 0, "DEF": 0, "MID": 0, "FWD": 0}
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	for raw in players:
		if not raw is Dictionary:
			continue
		var chip := CustomClubSquadTable.chip_for_role(str((raw as Dictionary).get("role", "")))
		if out.has(chip):
			out[chip] = int(out[chip]) + 1
	return out
