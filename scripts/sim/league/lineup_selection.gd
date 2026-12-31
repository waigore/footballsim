class_name LineupSelection
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	return LineupPick.pick(team, competition_id, stage)

static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	return LineupPick.pick_in(team, formation, competition_id, stage)

static func choose(team: Dictionary, competition_id: String = "", stage: String = "") -> Dictionary:
	var profile := JobPersona.profile(str(team.get("id", "")))
	var chosen_now := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	var preferred := str(profile.get("preferred_formation", ""))
	if preferred == "" or not TeamData.is_catalogue(preferred):
		preferred = chosen_now
	var second := str(profile.get("second_formation", ""))
	if second == "" or not TeamData.is_catalogue(second) or second == preferred:
		return {"chosen": preferred, "xi": pick_in(team, preferred, competition_id, stage)}
	var preferred_xi := pick_in(team, preferred, competition_id, stage)
	var second_xi := pick_in(team, second, competition_id, stage)
	var gap := shirt_score_sum(second_xi) - shirt_score_sum(preferred_xi)
	if gap <= stubbornness_bar(profile):
		return {"chosen": preferred, "xi": preferred_xi}
	return {"chosen": second, "xi": second_xi}

static func stubbornness_bar(profile: Dictionary) -> float:
	return LineupPick.stubbornness_bar(profile)

static func shirt_score_sum(xi: Array) -> float:
	return LineupPick.shirt_score_sum(xi)

static func apply(club_id: String, competition_id: String = "", stage: String = "",
		roster: Array = []) -> bool:
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return false
	var choice := choose(team, competition_id, stage)
	if bool(choice.get("xi", []).is_empty()):
		return false
	write(club_id, str(choice["chosen"]), choice["xi"], roster)
	LineupConstraints.after_xi(team, competition_id, stage, choice["xi"])
	return true

static func write(club_id: String, formation: String, xi: Array, roster: Array = []) -> void:
	if TeamData.is_catalogue(formation):
		PLDatabase.execute("UPDATE club SET formation = ? WHERE id = ?;", [formation, club_id])
	var order := {}
	for i in range(xi.size()):
		order[str(xi[i]["id"])] = i + 1
	var ids: Array = roster if not roster.is_empty() else _roster_ids(club_id)
	if ids.is_empty():
		return
	var squads := PackedStringArray()
	var ords := PackedStringArray()
	var slots := PackedStringArray()
	var squad_binds: Array = []
	var ord_binds: Array = []
	for i in range(ids.size()):
		var id := str(ids[i])
		squads.append("WHEN ? THEN ?")
		ords.append("WHEN ? THEN ?")
		slots.append("?")
		squad_binds.append_array([id, "starters" if order.has(id) else "bench"])
		ord_binds.append_array([id, int(order.get(id, 100 + i))])
	PLDatabase.execute(
		"UPDATE player SET squad = CASE id " + " ".join(squads) + " END, ord = CASE id "
		+ " ".join(ords) + " END WHERE id IN (" + ",".join(slots) + ");",
		squad_binds + ord_binds + ids)


static func _roster_ids(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior() + ";", [club_id]):
		out.append(str(row["id"]))
	return out


static func _rosters(ids: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in("SELECT id, club_id FROM player WHERE", "club_id", ids,
			PlayerRoster.senior() + " ORDER BY club_id, ord;"):
		var club_id := str(row.get("club_id", ""))
		if not out.has(club_id):
			out[club_id] = []
		(out[club_id] as Array).append(str(row.get("id", "")))
	return out

static func _competition_ids() -> Array:
	var save := LeagueSave.current
	if save != null:
		var full := save.full_actives()
		if not full.is_empty():
			return full
	return PLCompetitions.active_ids()


static func apply_all() -> int:
	var count := 0
	var ids: Array = []
	for cid in _competition_ids():
		ids.append_array(TeamData.team_ids(str(cid)))
	if ids.is_empty():
		ids = TeamData.team_ids()
	var rosters := _rosters(ids)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for id in ids:
		if apply(str(id), "", "", rosters.get(str(id), [])):
			count += 1
		PLRepository.shared().forget_club(str(id), rosters.get(str(id), []))
	PLDatabase.transaction("COMMIT;")
	return count


static func begin_state() -> Dictionary:
	var ids: Array = []
	var competitions := _competition_ids()
	if not competitions.is_empty():
		var allowed := {}
		for cid in competitions:
			allowed[str(cid)] = true
		var by_comp := {}
		for row in PLDatabase.rows(
				"SELECT id, competition_id FROM club WHERE stub = 0 "
				+ "ORDER BY competition_id, name;"):
			var cid := str(row.get("competition_id", ""))
			if not allowed.has(cid):
				continue
			if not by_comp.has(cid):
				by_comp[cid] = []
			(by_comp[cid] as Array).append(str(row["id"]))
		for cid in competitions:
			ids.append_array(by_comp.get(str(cid), []))
	if ids.is_empty():
		ids = TeamData.team_ids()
	return {"ids": ids, "index": 0, "count": 0, "done": ids.is_empty()}


static func step_state(state: Dictionary, batch: int = 6) -> bool:
	if bool(state.get("done", false)):
		return true
	var ids: Array = state["ids"]
	var start := int(state["index"])
	if start >= ids.size():
		PLRepository.shared().invalidate()
		state["done"] = true
		return true
	var stop: int = ids.size() if batch < 0 else mini(start + batch, ids.size())
	var chunk: Array = ids.slice(start, stop)
	var rosters := _rosters(chunk)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for raw in chunk:
		if apply(str(raw), "", "", rosters.get(str(raw), [])):
			state["count"] = int(state.get("count", 0)) + 1
		PLRepository.shared().forget_club(str(raw), rosters.get(str(raw), []))
	PLDatabase.transaction("COMMIT;")
	state["index"] = stop
	if stop >= ids.size():
		state["done"] = true
		return true
	return false
