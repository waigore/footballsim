class_name SquadListBootstrap
extends RefCounted


static func bootstrap(save: LeagueSave) -> Dictionary:
	var out := {"ok": false, "lists": 0, "players": 0, "provisional": 0, "skipped": false}
	if save == null or not save.ensure_open():
		return out
	if not SquadList.available() or str(save.meta.get("uefa", "off")) != "on":
		return out
	var index := save.season_index()
	if int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration WHERE season_index = ? "
			+ "AND competition_id IN ('UCL', 'UEL', 'UECL');",
			[index]).get("n", 0)) > 0:
		out["ok"] = true
		out["skipped"] = true
		return out
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var full := save.full_actives()
	for cid in SquadList.UEFA_IDS:
		var list := _bootstrap_competition(str(cid), index, full)
		out["lists"] = int(out["lists"]) + 1
		out["players"] = int(out["players"]) + int(list.get("players", 0))
		out["provisional"] = int(out["provisional"]) + int(list.get("provisional", 0))
	PLDatabase.transaction("COMMIT;")
	out["ok"] = true
	return out


static func reading(club_id: String, competition_id: String) -> Dictionary:
	if not SquadList.is_uefa(competition_id):
		return {}
	var present := SquadList.rows(club_id, competition_id)
	if present.is_empty():
		return {}
	var players: Array = []
	for row in present:
		var player_id := str(row["player_id"])
		var player := PLDatabase.row("SELECT name, pos, nationality, age FROM player WHERE id = ?;",
			[player_id])
		if player.is_empty():
			continue
		players.append({
			"id": player_id,
			"name": str(player.get("name", player_id)),
			"pos": str(player.get("pos", "")),
			"state": str(row.get("state", "")),
			"reason": str(row.get("reason", "")),
			"trained": SquadListEligibility.trained(player_id, club_id),
			"exempt": SquadListEligibility.exempt(player_id),
		})
	return {
		"competition": competition_id,
		"name": str(PLRepository.shared().competition_name(competition_id)),
		"slots": SquadList.slots(),
		"slots_used": SquadListEligibility.slots_used(club_id, competition_id),
		"trained": SquadListEligibility.trained_count(club_id, competition_id),
		"trained_min": SquadList.trained_min(),
		"state": list_state(club_id, competition_id),
		"players": players,
	}


static func list_state(club_id: String, competition_id: String) -> String:
	var reading := MarketLists.list_reading(club_id, competition_id)
	return str(reading.get("state", SquadList.REGISTERED))


static func _bootstrap_competition(competition_id: String, season_index: int,
		full: Array = []) -> Dictionary:
	var out := {"players": 0, "provisional": 0}
	if not SquadList.is_uefa(competition_id):
		return out
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY member_id;", [competition_id]):
		var club_id := str(row["member_id"])
		if not full.is_empty() and not full.has(PLRepository.competition_of(club_id)):
			continue
		var squad := _squad_for(club_id)
		for player_id in squad:
			if SquadList.register(club_id, competition_id, str(player_id), SquadList.REGISTERED,
					"", "", season_index):
				out["players"] = int(out["players"]) + 1
		if list_state(club_id, competition_id) == SquadList.PROVISIONAL:
			out["provisional"] = int(out["provisional"]) + 1
	return out


static func _squad_for(club_id: String) -> Array:
	var club := PLRepository.shared().club_row(club_id)
	var out: Array = []
	if int(club.get("stub", 0)) == 1:
		for row in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
				+ " ORDER BY squad = 'starter' DESC, ord, id LIMIT 11;", [club_id]):
			out.append(str(row["id"]))
		return out
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
			+ " ORDER BY ord;", [club_id]):
		out.append(str(row["id"]))
	return out
