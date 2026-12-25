class_name CustomClubSquadRows
extends RefCounted

static var _names: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var out: Array = [CustomClubSteps.slider("strength", "Strength", float(draft.strength),
			float(CustomClubStature.MIN_STRENGTH), float(CustomClubStature.MAX_STRENGTH)),
		CustomClubSteps.text(draft, "squad_seed", "Seed"),
		CustomClubSteps.action("act:shuffle", "SHUFFLE SEED"),
		CustomClubSteps.action("act:generate", "GENERATE %d" % CustomClubSquad.SIZE),
		CustomClubSteps.info("Squad", "%d players · %d GK · Avg %d OVR" % [players.size(),
			CustomClubPlayers.keeper_count(club), CustomClubPlayers.average_ovr(club)])]
	if players.size() < CustomClubPlayers.MAX_PLAYERS:
		out.append(CustomClubSteps.action("act:add", "+ ADD PLAYER"))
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
	var out: Array = [CustomClubSteps.text(draft, base + "name", "Name"),
		CustomClubSteps.stepper(draft, base + "number", "Shirt", 1, 99),
		CustomClubSteps.cycle(draft, base + "role", "Role", Formations.CANONICAL_ROLES, "",
			false),
		CustomClubSteps.stepper(draft, base + "age", "Age", CustomClubPlayers.MIN_AGE,
			CustomClubPlayers.MAX_AGE),
		CustomClubSteps.cycle(draft, base + "nationality", "Nation", nationalities(), shown),
		CustomClubSteps.stepper(draft, base + "height", "Height (cm)", 160, 210),
		CustomClubSteps.stepper(draft, base + "ovr", "Target OVR", 1, 99),
		CustomClubSteps.toggle("act:subs", "Edit sub-stats", draft.show_subs)]
	if draft.show_subs:
		for key in FCRatings.sub_stat_keys():
			out.append(CustomClubSteps.stepper(draft, base + "subs/" + str(key),
				str(key).replace("_", " ").capitalize(), 1, 99))
	out.append(CustomClubSteps.action("act:remove", "REMOVE PLAYER", true))
	out.append(CustomClubSteps.action("act:done", "DONE"))
	return out
