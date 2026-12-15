class_name FriendlyLineup
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	var club_id := str(team.get("id", ""))
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var ineligible := LineupEligibility.ineligible(club_id, competition_id, stage)
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var ids: Array = []
	for raw in pool:
		ids.append(str((raw as Dictionary).get("id", "")))
	var conditions := SeasonCondition.map_for(ids)
	var ranked: Array = []
	var fallback: Array = []
	for raw in pool:
		var p: Dictionary = raw
		var id := str(p.get("id", ""))
		if id == "" or ineligible.has(id):
			continue
		var entry := {"player": p, "score": _score(p, conditions), "id": id}
		if unavailable.has(id):
			fallback.append(entry)
		else:
			ranked.append(entry)
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["score"]) != float(b["score"]):
			return float(a["score"]) > float(b["score"])
		return str(a["id"]) < str(b["id"])
	)
	fallback.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["id"]) < str(b["id"])
	)
	var order: Array = ranked + fallback
	var formation := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	var slots: Array = TeamData.jobs(formation)
	var used := {}
	var out: Array = []
	for slot in slots:
		var chosen := {}
		for entry in order:
			var p: Dictionary = (entry as Dictionary)["player"]
			var id := str((entry as Dictionary)["id"])
			if used.has(id):
				continue
			if str(p.get("role", "")) == str(slot):
				chosen = entry
				break
		if chosen.is_empty():
			for entry in order:
				var id := str((entry as Dictionary)["id"])
				if not used.has(id):
					chosen = entry
					break
		if chosen.is_empty():
			break
		var pid := str((chosen as Dictionary)["id"])
		used[pid] = true
		var pd: Dictionary = ((chosen as Dictionary)["player"] as Dictionary).duplicate()
		pd["shirt"] = out.size() + 1
		out.append(pd)
		if out.size() >= 11:
			break
	return out


static func _score(player: Dictionary, conditions: Dictionary) -> float:
	var condition := SeasonCondition.read_in(conditions, str(player.get("id", "")))
	return float(player.get("ovr", 0)) - (1.0 - condition) * 30.0
