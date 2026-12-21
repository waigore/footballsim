class_name LineupKeeperScopes
extends RefCounted


static func keepers_fit(pool: Array, ineligible: Dictionary, unavailable: Dictionary) -> int:
	var count := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if str(p.get("role", "")) != "GK" or id == "":
			continue
		if ineligible.has(id) or unavailable.has(id):
			continue
		count += 1
	return count


static func keepers_in(xi: Array) -> int:
	var count := 0
	for p in xi:
		if str(p.get("role", "")) == "GK":
			count += 1
	return count


static func nominated_first(xi: Array, unavailable: Dictionary) -> bool:
	var fit_outfield: Array = []
	for p in xi:
		if str(p.get("role", "")) == "GK":
			continue
		if unavailable.has(str(p.get("id", ""))):
			continue
		fit_outfield.append(p)
	var nominated: Variant = KeeperNomination.stand_in(fit_outfield)
	if nominated == null:
		nominated = KeeperNomination.stand_in(xi)
	if nominated == null:
		return true
	return str((xi[0] as Dictionary).get("id", "")) == str((nominated as Dictionary)["id"])


static func saved_names_keeper(team: Dictionary, competition_id: String,
		stage: String) -> bool:
	var picked := LineupSelection.pick(team, competition_id, stage)
	var saved := LineupConstraints.saved_xi(team)
	if picked.is_empty() or saved.is_empty():
		return true
	if LineupConstraints.keeper_id(picked) != LineupConstraints.keeper_id(saved):
		return false
	var nominee: Variant = KeeperNomination.pick(saved)
	if nominee == null:
		return true
	return str((saved[0] as Dictionary).get("id", "")) == str((nominee as Dictionary)["id"])
