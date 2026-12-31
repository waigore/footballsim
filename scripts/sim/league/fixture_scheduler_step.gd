class_name FixtureSchedulerStep
extends RefCounted


const PAGE := 3000


static func begin(save: LeagueSave) -> Dictionary:
	FixtureScheduler.apply_calls += 1
	return {"save": save, "index": FixtureScheduleIndex.begin_build(save),
		"out": {"ok": true, "moved": [], "conflicts": [], "errors": []},
		"blocked": {}, "guard": 0, "phase": "build", "done": false}


static func step(state: Dictionary, budget_usec: int = -1) -> bool:
	if bool(state.get("done", false)):
		return true
	var save: Variant = state.get("save")
	if not (save is LeagueSave) or PLDatabase.get_db() == null:
		state["done"] = true
		return true
	var index: Dictionary = state["index"]
	var out: Dictionary = state["out"]
	if str(state["phase"]) == "build":
		var page := PAGE if budget_usec >= 0 else -1
		if not FixtureScheduleIndex.step_build(index, page):
			return false
		state["phase"] = "moves"
	if str(state["phase"]) == "moves":
		var started := Time.get_ticks_usec()
		var blocked: Dictionary = state["blocked"]
		var guard := int(state["guard"])
		var exhausted := false
		while guard < FixtureScheduler.MAX_MOVES:
			var hit := FixtureScheduleIndex.first(index, blocked)
			if hit.is_empty():
				exhausted = true
				break
			guard += 1
			FixtureScheduler._reconcile(save, index, hit, blocked, out)
			if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
				break
		state["guard"] = guard
		if not exhausted and guard < FixtureScheduler.MAX_MOVES:
			return false
		state["phase"] = "finish"
	if str(state["phase"]) == "finish":
		if not (out["moved"] as Array).is_empty():
			FixtureScheduleIndex.flush(index)
			PLRepository.shared().invalidate()
		out["ok"] = (out["conflicts"] as Array).is_empty() \
			and (out["errors"] as Array).is_empty()
		FixtureScheduler._store(save, out)
		state["done"] = true
		return true
	return false
