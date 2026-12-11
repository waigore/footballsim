class_name LineupSelection
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	LineupCondition.reset()
	var formation := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	return pick_in(team, formation, competition_id, stage)

static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	var club_id := str(team.get("id", ""))
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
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

static func choose(team: Dictionary, competition_id: String = "", stage: String = "") -> Dictionary:
	LineupCondition.reset()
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
	var stubborn := float(profile.get("stubborn", 0.5))
	var reactive := float(profile.get("reactive", 0.5))
	var risk := float(profile.get("risk", 0.5))
	return clampf(4.0 + 16.0 * stubborn - 4.0 * reactive - 2.0 * risk, 0.0, 24.0)

static func shirt_score_sum(xi: Array) -> float:
	var total := 0.0
	for p in xi:
		total += float(p.get("ovr", 0))
	return total

static func apply(club_id: String, competition_id: String = "", stage: String = "") -> bool:
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return false
	var choice := choose(team, competition_id, stage)
	if bool(choice.get("xi", []).is_empty()):
		return false
	write(club_id, str(choice["chosen"]), choice["xi"])
	LineupConstraints.after_xi(team, competition_id, stage, choice["xi"])
	return true

static func write(club_id: String, formation: String, xi: Array) -> void:
	if TeamData.is_catalogue(formation):
		PLDatabase.execute("UPDATE club SET formation = ? WHERE id = ?;", [formation, club_id])
	var order := {}
	for i in range(xi.size()):
		order[str(xi[i]["id"])] = i + 1
	var rows := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior() + ";", [club_id])
	var binds: Array = []
	for i in range(rows.size()):
		var id := str(rows[i]["id"])
		var starter := order.has(id)
		binds.append(["starters" if starter else "bench", int(order.get(id, 100 + i)), id])
	PLDatabase.update_many("UPDATE player SET squad = ?, ord = ? WHERE id = ?;", binds)

static func apply_all() -> int:
	var count := 0
	var ids: Array = []
	for cid in ActiveCompetitions.active_ids():
		ids.append_array(TeamData.team_ids(str(cid)))
	if ids.is_empty():
		ids = TeamData.team_ids()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for id in ids:
		if apply(str(id)):
			count += 1
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
	return count
