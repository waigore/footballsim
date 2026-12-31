class_name MarketListsSubmitAll
extends RefCounted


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
