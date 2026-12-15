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
	var ids: Array = []
	for p in pool:
		var pid := str((p as Dictionary).get("id", ""))
		if pid != "":
			ids.append(pid)
	LineupCondition.load(ids)
	var ineligible := LineupEligibility.ineligible(club_id, competition_id, stage)
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var fit: Array = []
	var fallback: Array = []
	for p in pool:
		var id := str(p.get("id", ""))
		if id == "" or ineligible.has(id):
			continue
		if unavailable.has(id):
			fallback.append(p)
		else:
			fit.append(p)
	var slots: Array = TeamData.jobs(formation)
	var used := {}
	var chosen := {}
	StrongestXI._fill(chosen, used, fit, slots)
	var gk := slots.find("GK")
	var extra: Array = fallback if fit.size() < 11 else []
	var keepers_fit := 0
	for p in fit:
		if str(p.get("role", "")) == "GK":
			keepers_fit += 1
	if not extra.is_empty():
		StrongestXI._fill(chosen, used, extra, slots, keepers_fit > 0)
		for i in range(slots.size()):
			if chosen.has(i):
				continue
			var spare := StrongestXI._best_outfield(extra, used)
			if spare.is_empty():
				break
			used[str(spare["id"])] = true
			chosen[i] = spare
	StrongestXI._top_up(chosen, used, fit, extra, slots, keepers_fit > 0)
	if gk >= 0:
		StrongestXI._nominate_stand_in(chosen, used, fit, extra, gk)
	var out: Array = []
	for i in range(slots.size()):
		if chosen.has(i):
			var pd: Dictionary = (chosen[i] as Dictionary).duplicate()
			pd["shirt"] = i + 1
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
