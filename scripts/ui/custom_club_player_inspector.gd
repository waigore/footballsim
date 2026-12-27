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
		CustomWizardRows.head("SQUAD OVERVIEW"),
		CustomWizardRows.info("Status", status),
		CustomWizardRows.info("Squad", "%d players (18–35)" % players.size()),
		CustomWizardRows.info("Strength", "Avg %d / Target %d" % [
			CustomClubPlayers.average_ovr(club), strength]),
		CustomWizardRows.head("POSITIONS"),
		CustomWizardRows.info("GK", "%d (min 2)" % int(counts.get("GK", 0))),
		CustomWizardRows.info("DEF", str(int(counts.get("DEF", 0)))),
		CustomWizardRows.info("MID", str(int(counts.get("MID", 0)))),
		CustomWizardRows.info("FWD", str(int(counts.get("FWD", 0)))),
		CustomWizardRows.note("Select a player to inspect or edit."),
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
		var error_note := CustomWizardRows.note(draft.save_error, &"danger")
		error_note["pin"] = true
		out.append(error_note)
	out.append(locked(CustomWizardRows.text(draft, base + "name", "Name"), draft, "name"))
	out.append(locked(CustomWizardRows.stepper(draft, base + "number", "Shirt", 1, 99),
		draft, "number"))
	out.append(locked(CustomWizardRows.cycle(draft, base + "role", "Role",
		Formations.CANONICAL_ROLES, "", false), draft, "role"))
	out.append(locked(CustomWizardRows.stepper(draft, base + "age", "Age",
		CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE), draft, "age"))
	out.append(locked(nation_row(draft, base + "nationality"), draft, "nationality"))
	out.append(locked(CustomWizardRows.stepper(draft, base + "height", "Height (cm)", 160, 210),
		draft, "height"))
	out.append(locked(CustomWizardRows.stepper(draft, base + "ovr", "Target OVR", 1, 99),
		draft, "ovr"))
	var randomize := CustomWizardRows.action("act:randomize", "RANDOMIZE")
	randomize["disabled"] = CustomClubPlayerGen.all_locked(draft.locks)
	out.append(randomize)
	out.append(CustomWizardRows.toggle("act:subs", "Edit sub-stats", draft.show_subs))
	if draft.show_subs:
		var sub_roll := CustomWizardRows.action("act:randomize_subs", "RANDOMIZE SUB-STATS")
		sub_roll["disabled"] = CustomClubPlayerGen.subs_all_locked(draft.locks)
		out.append(sub_roll)
		for key in FCRatings.sub_stat_keys():
			out.append(locked(CustomWizardRows.stepper(draft, base + "subs/" + str(key),
				str(key).replace("_", " ").capitalize(), 1, 99), draft, str(key)))
	var at_min: bool = players.size() <= CustomClubPlayers.MIN_PLAYERS
	var remove := CustomWizardRows.action("act:remove", "REMOVE PLAYER", true)
	remove["disabled"] = at_min
	out.append(remove)
	if at_min:
		out.append(CustomWizardRows.note("Minimum 18 players"))
	return out


static func locked(row: Dictionary, draft: CustomClubDraft, key: String) -> Dictionary:
	row["lock"] = {"id": "act:lock:" + key, "locked": CustomClubPlayerOps.locked(draft, key)}
	return row


static func nation_row(draft: CustomClubDraft, path: String) -> Dictionary:
	var raw := draft.text_of(path)
	var shown: String = raw if draft.focus == path else MarketNationalities.label(raw)
	return CustomWizardRows.cycle(draft, path, "Nation",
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
