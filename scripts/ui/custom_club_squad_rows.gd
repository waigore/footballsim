class_name CustomClubSquadRows
extends RefCounted

static var _names: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var stature := str(club.get("stature", ""))
	var strength := CustomClubStature.strength(stature)
	var keepers := CustomClubPlayers.keeper_count(club)
	var average := CustomClubPlayers.average_ovr(club)
	var summary := "Target %d (%s) · %d players · %d GK · Avg %d OVR" % [strength,
		CustomClubStature.label(stature), players.size(), keepers, average]
	var compact := "Target %d (%s) · %d · %d GK · %d" % [strength,
		CustomClubStature.label(stature), players.size(), keepers, average]
	var out: Array = [{"kind": "summary", "value": summary, "compact": compact, "pin": true},
		{"kind": "seed_row", "path": "squad_seed", "label": "Seed",
			"value": draft.text_of("squad_seed"), "focused": draft.focus == "squad_seed",
			"pin": true}]
	var actions: Array = [{"id": "act:regen", "label": "REGENERATE SQUAD"}]
	if players.size() < CustomClubPlayers.MAX_PLAYERS:
		actions.append({"id": "act:add", "label": "+ ADD PLAYER"})
	out.append({"kind": "actions_row", "options": actions, "pin": true})
	if draft.squad_customized:
		out.append({"kind": "note", "pin": true, "tone": &"dim",
			"label": "Custom edits active — REGENERATE SQUAD or SHUFFLE SEED replaces all 24 players at %s strength (%d)."
				% [CustomClubStature.label(stature), strength]})
	for i in range(players.size()):
		var row: Dictionary = players[i] if players[i] is Dictionary else {}
		out.append({"kind": "player", "id": "player:%d" % i, "label": line(row),
			"chosen": draft.player == i})
		if draft.player == i:
			out.append_array(editor(draft, i))
	return out


static func line(row: Dictionary) -> String:
	return "#%s  %s  ·  %s  ·  %s OVR  ·  %sy" % [CustomClubDraft.shown(row.get("number")),
		str(row.get("name", "")), str(row.get("role", "")), CustomClubDraft.shown(row.get("ovr")),
		CustomClubDraft.shown(row.get("age"))]


static func nationalities() -> Array:
	if not _names.is_empty():
		return _names
	for row in MarketNationalities.rows():
		var name := str((row as Dictionary).get("name", ""))
		if MarketNationalities.known(name):
			_names.append(name)
	return _names


static func editor(draft: CustomClubDraft, index: int) -> Array:
	var base := "players/%d/" % index
	var raw := draft.text_of(base + "nationality")
	var shown := raw if draft.focus == base + "nationality" else MarketNationalities.label(raw)
	var out: Array = [CustomWizardRows.text(draft, base + "name", "Name"),
		CustomWizardRows.stepper(draft, base + "number", "Shirt", 1, 99),
		CustomWizardRows.cycle(draft, base + "role", "Role", Formations.CANONICAL_ROLES, "",
			false),
		CustomWizardRows.stepper(draft, base + "age", "Age", CustomClubPlayers.MIN_AGE,
			CustomClubPlayers.MAX_AGE),
		CustomWizardRows.cycle(draft, base + "nationality", "Nation", nationalities(), shown),
		CustomWizardRows.stepper(draft, base + "height", "Height (cm)", 160, 210),
		CustomWizardRows.stepper(draft, base + "ovr", "Target OVR", 1, 99),
		CustomWizardRows.toggle("act:subs", "Edit sub-stats", draft.show_subs)]
	if draft.show_subs:
		for key in FCRatings.sub_stat_keys():
			out.append(CustomWizardRows.stepper(draft, base + "subs/" + str(key),
				str(key).replace("_", " ").capitalize(), 1, 99))
	out.append(CustomWizardRows.action("act:remove", "REMOVE PLAYER", true))
	out.append(CustomWizardRows.action("act:done", "DONE"))
	return out
