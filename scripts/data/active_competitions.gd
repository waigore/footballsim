class_name ActiveCompetitions
extends RefCounted


static func active_ids() -> Array:
	var out: Array = []
	for row in active():
		out.append(str(row["id"]))
	return out


static func active() -> Array:
	var leagues := PLRepository.shared().leagues()
	if not LeagueLedger.bound():
		return leagues
	var actives: Array = LeagueLedger.competition_ids()
	var out: Array = []
	for row in leagues:
		if actives.has(str(row["id"])):
			out.append(row)
	return out if not out.is_empty() else leagues
