class_name LineupPick
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	var formation := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	return pick_in(team, formation, competition_id, stage)


static func fit_pool(team: Dictionary, competition_id: String, stage: String) -> Array:
	var club_id := str(team.get("id", ""))
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	pool.append_array(team.get("outside", []))
	var nations := _nationalities(club_id)
	var ineligible := LineupEligibility.ineligible(club_id, competition_id, stage)
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var fit: Array = []
	for player in pool:
		var id := str(player.get("id", ""))
		if id == "" or ineligible.has(id) or unavailable.has(id):
			continue
		var row: Dictionary = player
		if str(row.get("nationality", "")) == "" and nations.has(id):
			row = row.duplicate()
			row["nationality"] = str(nations[id])
		fit.append(row)
	return LineupSheetCap.limited(fit, competition_id, MarketWindows.country_of_club(team),
		club_id, stage)


static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	LineupCondition.reset()
	var fit := fit_pool(team, competition_id, stage)
	var slots: Array = TeamData.jobs(formation)
	var out: Array = []
	if slots.is_empty() or fit.is_empty():
		return out
	var used := {}
	var limit := mini(fit.size(), slots.size())
	var keeper: Variant = KeeperNomination.best_keeper(fit)
	if keeper == null:
		keeper = KeeperNomination.stand_in(fit)
	if keeper != null:
		used[str((keeper as Dictionary).get("id", ""))] = true
		var pd: Dictionary = (keeper as Dictionary).duplicate()
		pd["shirt"] = 1
		out.append(pd)
	for i in range(1, limit):
		var best := StrongestXI._best(fit, used, str(slots[i]))
		if best.is_empty():
			break
		used[str(best["id"])] = true
		var pd: Dictionary = best.duplicate()
		pd["shirt"] = out.size() + 1
		out.append(pd)
	return out


static func stubbornness_bar(profile: Dictionary) -> float:
	var stubborn := float(profile.get("stubborn", 0.5))
	var reactive := float(profile.get("reactive", 0.5))
	var risk := float(profile.get("risk", 0.5))
	return clampf(4.0 + 16.0 * stubborn - 4.0 * reactive - 2.0 * risk, 0.0, 24.0)


static func shirt_score_sum(xi: Array) -> float:
	var total := 0.0
	for p in xi:
		total += float(p.get("ovr", 0))
	return total


static func _nationalities(club_id: String) -> Dictionary:
	var out := {}
	if club_id == "":
		return out
	for player in PLRepository.shared().squad(club_id):
		out[str(player.get("id", ""))] = str(player.get("nationality", ""))
	return out
