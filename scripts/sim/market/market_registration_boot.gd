class_name MarketRegistrationBoot
extends RefCounted


static func declare(club_id: String, competition_id: String,
		season_index: int = -1) -> Dictionary:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return {"ok": false, "code": "no_save"}
	var index := season_index
	if index < 0:
		index = LeagueSave.current.season_index() if LeagueSave.current != null else 0
	var written := 0
	var ineligible := 0
	var rejected: Array = []
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for found in PLDatabase.rows(
			"SELECT p.id FROM player p JOIN player_contract c ON c.player_id = p.id "
			+ "AND c.status = 'active' AND c.club_id = p.club_id "
			+ "WHERE p.club_id = ?" + PlayerRoster.senior() + " ORDER BY p.ord, p.id;", [club_id]):
		var player_id := str(found["id"])
		if not MarketRegistration.row(player_id, competition_id).is_empty():
			written += 1
			continue
		var verdict := MarketRegistrationGate.register(player_id, club_id, competition_id,
			"permanent", "", index)
		if not bool(verdict.get("ok", false)):
			rejected.append({"player": player_id, "code": str(verdict.get("code", ""))})
			continue
		written += 1
		if str(verdict.get("state", "")) == MarketRegistration.INELIGIBLE:
			ineligible += 1
	PLDatabase.transaction("COMMIT;")
	return {"ok": not MarketRegistration.row(_first_player(club_id), competition_id).is_empty(),
		"registered": written, "ineligible": ineligible,
		"state": MarketRegistration.state_of(club_id, competition_id), "rejected": rejected,
		"counts": MarketRegistration.tally(club_id, competition_id)}


static func _first_player(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
		+ " ORDER BY ord, id LIMIT 1;",
		[club_id]).get("id", ""))


static func migrate_moves(save: LeagueSave, before: Dictionary,
		season_index: int = -1) -> Dictionary:
	if save == null or before.is_empty() or not MarketRegistration.available():
		return {"clubs": 0, "registered": 0}
	var index := season_index
	if index < 0:
		index = save.season_index()
	var ids: Array = []
	for raw in before.keys():
		ids.append(str(raw))
	var clubs := 0
	var written := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.select_in(
			"SELECT id, competition_id FROM club WHERE stub = 0 AND", "id", ids,
			" ORDER BY id;"):
		var club_id := str(row.get("id", ""))
		var old_comp := str(before.get(club_id, ""))
		var new_comp := str(row.get("competition_id", ""))
		if new_comp == "" or old_comp == "" or new_comp == old_comp:
			continue
		if not save.is_full(new_comp):
			continue
		clubs += 1
		PLDatabase.execute(
			"UPDATE player_registration SET state = 'closed', reason = 'moved' "
			+ "WHERE club_id = ? AND competition_id = ? AND state <> 'closed';",
			[club_id, old_comp])
		for found in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
				+ " ORDER BY ord, id;", [club_id]):
			MarketRegistrationGate.verify(str(found["id"]), club_id, new_comp, "permanent",
				"", index)
			written += 1
	PLDatabase.transaction("COMMIT;")
	return {"clubs": clubs, "registered": written}


static func declare_entrants(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open() or not MarketRegistration.available():
		return {"ok": false, "reason": "no_save"}
	var uefa_on := str(save.meta.get("uefa", "off")) == "on"
	var afc_on := str(save.meta.get("afc", "off")) == "on"
	var declared := 0
	var provisional := 0
	for competition in PLRepository.shared().continentals():
		var competition_id := str(competition.get("id", ""))
		if not (afc_on if MarketEligibility.is_afc(competition_id) else uefa_on):
			continue
		for found in PLDatabase.rows(
				"SELECT m.member_id AS id FROM competition_member m JOIN club c ON c.id = m.member_id "
				+ "WHERE m.competition_id = ? AND m.member_kind = 'club' AND c.stub = 0 "
				+ "GROUP BY m.member_id ORDER BY m.member_id;", [competition_id]):
			var out := declare(str(found["id"]), competition_id)
			declared += 1
			if str(out.get("state", "")) == MarketRegistration.PROVISIONAL:
				provisional += 1
	return {"ok": true, "declared": declared, "provisional": provisional}


static func bootstrap(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open() or not MarketRegistration.available():
		return {"ok": false, "reason": "no_save"}
	var domestic: Array = LeagueTiers.order()
	var marks := PackedStringArray()
	for i in range(domestic.size()):
		marks.append("?")
	if int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration WHERE competition_id IN ("
			+ ", ".join(marks) + ");", domestic).get("n", 0)) > 0:
		return {"ok": true, "skipped": true, "registered": 0, "provisional": 0}
	return auto_register(save)


static func auto_register(save: LeagueSave) -> Dictionary:
	var index := save.season_index() if save != null else 0
	var written := 0
	var provisional := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for club in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 "
			+ "AND competition_id <> '' ORDER BY id;"):
		var club_id := str(club["id"])
		var competition_id := str(club.get("competition_id", ""))
		if not MarketEligibility.is_domestic(competition_id):
			continue
		for player in PLDatabase.rows(
				"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.senior()
				+ " ORDER BY ord, id;", [club_id]):
			MarketRegistrationGate.verify(str(player["id"]), club_id, competition_id,
				"permanent", "", index)
			written += 1
		if MarketRegistration.state_of(club_id, competition_id) == MarketRegistration.PROVISIONAL:
			provisional += 1
	PLDatabase.transaction("COMMIT;")
	return {"ok": true, "registered": written, "provisional": provisional}
