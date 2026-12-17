class_name LineupPick
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	var formation := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	return pick_in(team, formation, competition_id, stage)


static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	LineupCondition.reset()
	var club_id := str(team.get("id", ""))
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var ineligible := LineupEligibility.ineligible(club_id, competition_id, stage)
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var fit: Array = []
	for p in pool:
		var id := str(p.get("id", ""))
		if id == "" or ineligible.has(id) or unavailable.has(id):
			continue
		fit.append(p)
	var slots: Array = TeamData.jobs(formation)
	var out: Array = []
	if slots.is_empty() or fit.is_empty():
		return out
	var used := {}
	var limit := mini(fit.size(), slots.size())
	var association := OnPitchNonEu.association_for(competition_id)
	var cap := OnPitchNonEu.cap_for(competition_id)
	var enforce := OnPitchNonEu.should_enforce(fit, association, cap)
	var non_eu_on := 0
	var keeper: Variant = KeeperNomination.best_keeper(_keeper_pool(fit, association, cap,
		enforce, non_eu_on))
	if keeper == null:
		keeper = KeeperNomination.stand_in(fit)
	if keeper != null:
		used[str((keeper as Dictionary).get("id", ""))] = true
		var pd: Dictionary = (keeper as Dictionary).duplicate()
		pd["shirt"] = 1
		out.append(pd)
		if enforce and OnPitchNonEu.is_non_eu_player(pd, association):
			non_eu_on += 1
	for i in range(1, limit):
		var candidates := fit
		if enforce and non_eu_on >= cap:
			candidates = OnPitchNonEu.eu_only(fit, association)
		var best := StrongestXI._best(candidates, used, str(slots[i]))
		if best.is_empty():
			break
		used[str(best["id"])] = true
		var row: Dictionary = best.duplicate()
		row["shirt"] = out.size() + 1
		out.append(row)
		if enforce and OnPitchNonEu.is_non_eu_player(row, association):
			non_eu_on += 1
	return out


static func _keeper_pool(fit: Array, association: String, cap: int, enforce: bool,
		non_eu_on: int) -> Array:
	if not enforce or non_eu_on < cap:
		return fit
	return OnPitchNonEu.eu_only(fit, association)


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
