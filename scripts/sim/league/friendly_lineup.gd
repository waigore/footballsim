class_name FriendlyLineup
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	return pick_in(team, str(team.get("formation", TeamData.DEFAULT_FORMATION)),
		competition_id, stage)


static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	var club_id := str(team.get("id", ""))
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var ids: Array = []
	for p in pool:
		var pid := str((p as Dictionary).get("id", ""))
		if pid != "":
			ids.append(pid)
	LineupCondition._conditions = SeasonCondition.map_for(ids)
	LineupCondition._loaded = true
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
