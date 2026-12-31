class_name JobBootstrapRun
extends RefCounted


const STEP_BUDGET_USEC := 6000


static func begin(save: LeagueSave) -> Dictionary:
	var state := {"done": false, "save": save, "phase": "seats", "clubs": [], "known": {},
		"club_index": 0, "seats": 0, "pool": 0, "missing": -1, "top_index": 0,
		"rep_index": 0, "repaired": 0,
		"result": {"ok": false, "reason": "no_save"}}
	if save == null or not save.ensure_open():
		state["done"] = true
		return state
	if not JobPeople.available() or not JobSeat.available():
		state["done"] = true
		state["result"] = {"ok": false, "reason": "no_tables"}
		return state
	var clubs := JobBootstrap.active_clubs(save)
	if clubs.is_empty():
		state["done"] = true
		state["result"] = {"ok": true, "seats": 0, "pool": 0}
		return state
	state["clubs"] = clubs
	var known := {}
	for row in PLDatabase.rows("SELECT club_id FROM club_seat;"):
		known[str(row.get("club_id", ""))] = true
	state["known"] = known
	PLDatabase.transaction("BEGIN TRANSACTION;")
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	var save: LeagueSave = state["save"]
	var clubs: Array = state["clubs"]
	if phase == "seats":
		return _step_seats(state, save, clubs, budget_usec)
	if phase == "top_up":
		return _step_top_up(state, save, clubs, budget_usec)
	if phase == "repair":
		return _step_repair(state, save, clubs, budget_usec)
	if phase == "clear":
		return _step_clear(state, budget_usec)
	return _finish(state, clubs)


static func _step_seats(state: Dictionary, save: LeagueSave, clubs: Array,
		budget_usec: int) -> bool:
	var started := Time.get_ticks_usec()
	var index := int(state["club_index"])
	var known: Dictionary = state["known"]
	var seats := int(state["seats"])
	while index < clubs.size():
		var club: Dictionary = clubs[index]
		index += 1
		if known.has(str(club.get("id", ""))):
			continue
		JobBootstrap.seed_club(save, club)
		seats += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["club_index"] = index
	state["seats"] = seats
	if index >= clubs.size():
		state["phase"] = "top_up"
	return false


static func _step_top_up(state: Dictionary, save: LeagueSave, clubs: Array,
		budget_usec: int) -> bool:
	if int(state["missing"]) < 0:
		var target := maxi(4, int(round(float(clubs.size()) * 0.17)))
		state["missing"] = maxi(target - JobPeople.count_unemployed(), 0)
	var missing := int(state["missing"])
	var started := Time.get_ticks_usec()
	var i := int(state["top_index"])
	while i < missing:
		JobBootstrap.top_up_one(save, clubs, i)
		i += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["top_index"] = i
	state["pool"] = i
	if i >= missing:
		state["phase"] = "repair"
	return false


static func _step_repair(state: Dictionary, save: LeagueSave, clubs: Array,
		budget_usec: int) -> bool:
	var started := Time.get_ticks_usec()
	var index := int(state["rep_index"])
	var repaired := int(state["repaired"])
	while index < clubs.size():
		repaired += JobBootstrap.repair_one(save, clubs[index])
		index += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["rep_index"] = index
	state["repaired"] = repaired
	if index >= clubs.size():
		state["phase"] = "clear"
		state["clear_keys"] = _cache_keys()
		state["clear_index"] = 0
	return false


static func _step_clear(state: Dictionary, budget_usec: int) -> bool:
	var repo := PLRepository.shared()
	var keys: Array = state["clear_keys"]
	var started := Time.get_ticks_usec()
	var ci := int(state["clear_index"])
	while ci < keys.size():
		repo.forget_club(str(keys[ci]))
		ci += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= 3000:
			break
	state["clear_index"] = ci
	if ci < keys.size():
		return false
	state["phase"] = "done"
	return false


static func _finish(state: Dictionary, clubs: Array) -> bool:
	var repo := PLRepository.shared()
	PLDatabase.transaction("COMMIT;")
	repo.invalidate()
	state["result"] = {"ok": true, "seats": int(state["seats"]), "pool": int(state["pool"]),
		"clubs": clubs.size(), "repaired": int(state["repaired"])}
	state["done"] = true
	return true


static func _cache_keys() -> Array:
	var repo := PLRepository.shared()
	var seen := {}
	for raw in repo._teams.keys():
		seen[str(raw)] = true
	for raw in repo._clubs.keys():
		seen[str(raw)] = true
	for raw in repo._club_rows.keys():
		seen[str(raw)] = true
	var keys: Array = seen.keys()
	return keys
