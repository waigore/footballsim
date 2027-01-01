class_name MarketLists
extends RefCounted


const SLOTS := 25
const HOMEGROWN_MIN := 8
const U21_AGE := 21


static func slots(competition_id: String = "") -> int:
	return MarketEligibility.slots(competition_id)


static func homegrown_min(club_id: String) -> int:
	if not MarketEligibility.homegrown_applies(_country_of(club_id)):
		return 0
	return MarketEligibility.homegrown_min()


static func slots_used(club_id: String, competition_id: String = "") -> int:
	if club_id == "":
		return 0
	var sql := ("SELECT COUNT(*) AS n FROM player_registration "
		+ "WHERE club_id = ? AND state <> 'closed' AND state <> 'unlisted'")
	if not MarketAustralia.applies(competition_id):
		sql += " AND u21_exempt = 0"
	var bindings: Array = [club_id]
	if competition_id != "":
		sql += " AND competition_id = ?"
		bindings.append(competition_id)
	return int(PLDatabase.row(sql + ";", bindings).get("n", 0))


static func listed_count(club_id: String, competition_id: String = "") -> int:
	if club_id == "":
		return 0
	var sql := ("SELECT COUNT(*) AS n FROM player_registration "
		+ "WHERE club_id = ? AND state <> 'closed' AND state <> 'unlisted'")
	var bindings: Array = [club_id]
	if competition_id != "":
		sql += " AND competition_id = ?"
		bindings.append(competition_id)
	return int(PLDatabase.row(sql + ";", bindings).get("n", 0))


static func homegrown(club_id: String, competition_id: String = "") -> int:
	if club_id == "":
		return 0
	var sql := ("SELECT COUNT(*) AS n FROM player_registration r "
		+ "JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.state <> 'closed' AND r.state <> 'unlisted' "
		+ "AND p.homegrown_club_id = r.club_id")
	var bindings: Array = [club_id]
	if competition_id != "":
		sql += " AND r.competition_id = ?"
		bindings.append(competition_id)
	return int(PLDatabase.row(sql + ";", bindings).get("n", 0))


static func exempt(player_id: String, competition_id: String = "") -> bool:
	if player_id == "":
		return false
	var sql := "SELECT u21_exempt FROM player_registration WHERE player_id = ?"
	var bindings: Array = [player_id]
	if competition_id != "":
		sql += " AND competition_id = ?"
		bindings.append(competition_id)
	return int(PLDatabase.row(sql + " ORDER BY u21_exempt DESC LIMIT 1;",
		bindings).get("u21_exempt", 0)) == 1


static func player_exempt(player_id: String) -> bool:
	if player_id == "":
		return false
	return exempt(player_id) or under_21(player_id)


static func under_21(player_id: String, date: String = "") -> bool:
	if player_id == "":
		return false
	var player := PLDatabase.row("SELECT age, date_of_birth FROM player WHERE id = ?;",
		[player_id])
	return young_on(int(player.get("age", 0)), str(player.get("date_of_birth", "")), date)


static func young_on(age: int, date_of_birth: String, date: String = "") -> bool:
	if date_of_birth != "" and date != "":
		return date < FixtureCalendar.add_years(date_of_birth, U21_AGE)
	return age > 0 and age < U21_AGE


static func registrable(player_id: String, club_id: String, competition_id: String) -> Dictionary:
	if player_id == "" or club_id == "":
		return {"ok": false, "code": "list_full", "detail": "no player or club"}
	if (exempt(player_id, competition_id) or under_21(player_id)) \
			and not MarketAustralia.applies(competition_id):
		return {"ok": true, "code": "ok", "detail": "u21_exempt"}
	var used := slots_used(club_id, competition_id)
	var cap := slots(competition_id)
	if used >= cap:
		return {"ok": false, "code": "list_full",
			"detail": "the list holds %d of %d slots" % [used, cap]}
	return {"ok": true, "code": "ok", "detail": "%d of %d slots" % [used + 1, cap]}


static func list_state(club_id: String, competition_id: String = "") -> String:
	if club_id == "":
		return MarketRegistration.REGISTERED
	return MarketRegistration.state_of(club_id, competition_id)


static func list_reading(club_id: String, competition_id: String = "") -> Dictionary:
	var used := slots_used(club_id, competition_id)
	var cap := slots(competition_id)
	return {
		"used": used,
		"slots": cap,
		"homegrown": homegrown(club_id, competition_id),
		"homegrown_min": homegrown_min(club_id),
		"listed": listed_count(club_id, competition_id),
		"state": list_state(club_id, competition_id),
		"headroom": maxi(cap - used, 0),
		"projection": projection(club_id, competition_id),
	}


static func projection(club_id: String, competition_id: String = "") -> Dictionary:
	var next := next_submission_date(club_id)
	var seen := 0
	for row in PLDatabase.rows(
			"SELECT p.age, p.date_of_birth FROM player_registration r "
			+ "JOIN player p ON p.id = r.player_id WHERE r.club_id = ? "
			+ "AND r.state <> 'closed' AND r.state <> 'unlisted' AND r.u21_exempt = 1"
			+ ("" if competition_id == "" else " AND r.competition_id = ?") + ";",
			[club_id] if competition_id == "" else [club_id, competition_id]):
		if not young_on(int(row.get("age", 0)), str(row.get("date_of_birth", "")), next) \
				and not MarketAustralia.applies(competition_id):
			seen += 1
	var used := slots_used(club_id, competition_id)
	var next_used := used + seen
	var cap := slots(competition_id)
	return {"next_used": next_used, "slots": cap, "lapses": seen,
		"over": maxi(next_used - cap, 0), "date": next}


static func next_submission_date(club_id: String) -> String:
	var day := ""
	if LeagueSave.current != null:
		day = LeagueSave.current.current_date()
	if day == "":
		return ""
	var country := _country_of(club_id)
	if country == "":
		return day
	var window := MarketWindows.open_window(day, country)
	if not window.is_empty():
		return str(window.get("close", day))
	return str(MarketWindows.state(day, country).get("opens_on", day))


static func submit(club_id: String, competition_id: String = "",
		date: String = "") -> Dictionary:
	var state := MarketListsSubmitRun.begin(club_id, competition_id, date)
	while not MarketListsSubmitRun.step(state, 8000):
		pass
	return state["result"]


static func _flag(club_id: String, competition_id: String, ids: Array, flag: int,
		season_index: int) -> void:
	if ids.is_empty():
		return
	var slots := PackedStringArray()
	for i in range(ids.size()):
		slots.append("?")
	var sql := "UPDATE player_registration SET u21_exempt = ?, season_index = ? " \
		+ "WHERE club_id = ?"
	var bindings: Array = [flag, season_index, club_id]
	if competition_id != "":
		sql += " AND competition_id = ?"
		bindings.append(competition_id)
	PLDatabase.execute(sql + " AND player_id IN (" + ",".join(slots) + ");",
		bindings + ids)


static func repair(club_id: String, player_id: String,
		competition_id: String = "") -> Dictionary:
	if club_id == "" or player_id == "":
		return {"ok": false, "code": "no_player"}
	if not MarketRegistration.available():
		return {"ok": false, "code": "no_save"}
	var target := competition_id
	if target == "":
		target = PLRepository.competition_of(club_id)
	var row := MarketRepair.row_of(club_id, target, player_id)
	if row.is_empty():
		return {"ok": false, "code": "not_listed"}
	if not MarketRepairFloors.shed_safe(club_id, target, row):
		return {"ok": false, "code": MarketRepairFloors.first_floor_broken(club_id, target, row),
			"state": MarketRegistration.REGISTERED}
	PLDatabase.execute(
		"UPDATE player_registration SET state = ?, reason = 'unlisted' "
		+ "WHERE club_id = ? AND player_id = ? AND competition_id = ?;",
		[MarketRegistration.UNLISTED, club_id, player_id, target])
	return {"ok": true, "code": "ok", "state": MarketRegistration.UNLISTED,
		"used": slots_used(club_id, target),
		"list_state": list_state(club_id, target)}


static func _country_of(club_id: String) -> String:
	var club := PLRepository.shared().club_row(club_id)
	if club.is_empty():
		return ""
	return MarketWindows.country_of_club(club)
