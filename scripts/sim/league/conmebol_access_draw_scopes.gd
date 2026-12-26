class_name ConmebolAccessDrawScopes
extends RefCounted


static func pots(ctx: Dictionary) -> Array:
	var found: Array = []
	var groups: Variant = ctx.get("groups", [])
	if not (groups is Array):
		return found
	var association := {}
	for club in PLRepository.shared().club_ids("LIB"):
		association[str(club)] = PLRepository.shared().club_country(str(club))
	for group in (groups as Array):
		var seen := {}
		for club in (group as Array):
			var iso := str(association.get(str(club), ""))
			if iso != "" and seen.has(iso):
				found.append(_breach(ConmebolAccessConstraints.ID_POTS,
					"group holds two %s clubs" % iso))
			seen[iso] = true
	return found


static func recopa(ctx: Dictionary) -> Array:
	var found: Array = []
	var lib := str(ctx.get("lib_champion", _champion("LIB")))
	var sud := str(ctx.get("sud_champion", _champion("SUD")))
	if lib == "" or sud == "":
		return found
	if lib == sud:
		found.append(_breach(ConmebolAccessConstraints.ID_RECOPA,
			"the Recopa pairs %s with itself" % lib))
	return found


static func _champion(competition_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = 'F' "
		+ "AND winner_club_id <> '' LIMIT 1;", [competition_id])
	return str(row.get("winner_club_id", ""))


static func determinism(ctx: Dictionary) -> Array:
	var found: Array = []
	var first: Variant = ctx.get("groups")
	var again: Variant = ctx.get("groups_again")
	if not (first is Array) or not (again is Array):
		return found
	if JSON.stringify(first) != JSON.stringify(again):
		found.append(_breach(ConmebolAccessConstraints.ID_DETERMINISM,
			"the same seed drew two different group sets"))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return ConmebolAccessConstraints.breach(id, detail)
