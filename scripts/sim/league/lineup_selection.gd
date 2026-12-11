class_name LineupSelection
extends RefCounted


static func pick(team: Dictionary, competition_id: String = "", stage: String = "") -> Array:
	return LineupPick.pick(team, competition_id, stage)

static func pick_in(team: Dictionary, formation: String, competition_id: String = "",
		stage: String = "") -> Array:
	return LineupPick.pick_in(team, formation, competition_id, stage)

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
	return LineupPick.stubbornness_bar(profile)

static func shirt_score_sum(xi: Array) -> float:
	return LineupPick.shirt_score_sum(xi)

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
	for cid in PLCompetitions.active_ids():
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
