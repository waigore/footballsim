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


static func submit_all(date: String = "") -> Dictionary:
	var state := submit_all_state(date)
	while bool(state.get("pending", true)):
		submit_all_step(state, -1)
	return state["out"]


static func submit_all_state(date: String = "") -> Dictionary:
	var rows: Array = []
	var full := LeagueSave.current.full_actives() if LeagueSave.current != null else []
	for row in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id <> '' "
			+ "ORDER BY id;"):
		var cid := str(row.get("competition_id", ""))
		if not full.is_empty() and not full.has(cid):
			continue
		rows.append([str(row["id"]), cid])
	return {"rows": rows, "index": 0, "date": date, "done": rows.is_empty(),
		"pending": true, "entries": SquadList.entries_map(),
		"out": {"ok": true, "submitted": 0, "provisional": 0, "frozen": 0,
			"shed": 0, "relisted": 0}}


static func submit_all_step(state: Dictionary, batch: int = 2) -> bool:
	if bool(state.get("done", false)):
		if bool(state.get("pending", true)):
			_finish_submit_all(state)
		return true
	var rows: Array = state["rows"]
	var i := int(state["index"])
	if i >= rows.size():
		_finish_submit_all(state)
		return true
	var out: Dictionary = state["out"]
	var date := str(state["date"])
	var entries: Variant = state.get("entries")
	var started := Time.get_ticks_usec()
	var processed := 0
	while i < rows.size():
		var entry: Array = rows[i]
		var club_id := str(entry[0])
		var competition_id := str(entry[1])
		var extras := _extras_for(state, club_id, entries)
		var ei := int(state.get("extra_index", 0))
		var failed_main := false
		while ei <= extras.size():
			var target := competition_id if ei == 0 else str(extras[ei - 1])
			var submitted: Variant = _submit_target(state, club_id, target, date)
			if not (submitted is Dictionary):
				state["extra_index"] = ei
				state["index"] = i
				return false
			var result: Dictionary = submitted
			var ok := bool(result.get("ok", false))
			if ei == 0:
				if not ok:
					failed_main = true
					break
				out["submitted"] = int(out["submitted"]) + 1
				out["frozen"] = int(out["frozen"]) + int(result.get("frozen", 0))
				out["shed"] = int(out["shed"]) + int(result.get("shed", 0))
				out["relisted"] = int(out["relisted"]) + int(result.get("relisted", 0))
				if str(result.get("state", "")) == MarketRegistration.PROVISIONAL:
					out["provisional"] = int(out["provisional"]) + 1
			elif ok:
				out["shed"] = int(out["shed"]) + int(result.get("shed", 0))
				out["relisted"] = int(out["relisted"]) + int(result.get("relisted", 0))
			ei += 1
			if batch >= 0 and Time.get_ticks_usec() - started >= 8000:
				break
		if not failed_main and ei <= extras.size():
			state["extra_index"] = ei
			state["index"] = i
			return false
		state.erase("extras")
		state.erase("extra_index")
		i += 1
		state["index"] = i
		processed += 1
		if batch >= 0 and processed >= batch:
			break
		if batch >= 0 and Time.get_ticks_usec() - started >= 8000:
			break
	if i >= rows.size():
		_finish_submit_all(state)
		return true
	return false


static func _extras_for(state: Dictionary, club_id: String, entries: Variant) -> Array:
	if state.has("extras"):
		var stored: Array = state["extras"]
		return stored
	var extras: Array
	if entries is Dictionary:
		var cached: Variant = (entries as Dictionary).get(club_id)
		extras = (cached as Array) if cached is Array else []
	else:
		extras = SquadList.entries(club_id)
	state["extras"] = extras
	state["extra_index"] = 0
	return extras


static func _submit_target(state: Dictionary, club_id: String, target: String,
		date: String) -> Variant:
	var runner: Variant = state.get("submit_state", null)
	if runner == null:
		runner = MarketListsSubmitRun.begin(club_id, target, date)
		state["submit_state"] = runner
	if not MarketListsSubmitRun.step(runner, 8000):
		return null
	var result: Dictionary = runner["result"]
	state.erase("submit_state")
	return result


static func _finish_submit_all(state: Dictionary) -> void:
	if LeagueSave.current != null:
		LeagueSave.current.put_meta("lists_submitted", "1")
	state["done"] = true
	state["pending"] = false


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
