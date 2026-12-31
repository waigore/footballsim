class_name ClubLinkSeedRun
extends RefCounted


const STEP_BUDGET_USEC := 4000


static func begin(save: LeagueSave) -> Dictionary:
	var state := {"done": false, "save": save, "phase": "specs", "specs": [], "index": 0,
		"written": 0, "result": {"ok": false, "reason": "no_save", "links": 0}}
	if save == null or not save.ensure_open() or not ClubLinks.available():
		state["done"] = true
		return state
	if str(save.meta.get(ClubLinkSeed.META_KEY, "")) == "1":
		state["done"] = true
		state["result"] = {"ok": true, "skipped": true, "links": 0}
		return state
	state["date"] = save.current_date()
	return state


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	if str(state["phase"]) == "specs":
		state["specs"] = ClubLinkSeed.specs()
		state["phase"] = "loop"
		return false
	var save: LeagueSave = state["save"]
	var specs: Array = state["specs"]
	var date := str(state["date"])
	var started := Time.get_ticks_usec()
	var index := int(state["index"])
	var written := int(state["written"])
	while index < specs.size():
		var spec: Dictionary = specs[index]
		var fields := {}
		for key in ClubLinks.FIELDS:
			if spec.has(key):
				fields[key] = spec[key]
		fields["group_name"] = str(spec.get("group", ""))
		var out := ClubLinks.forge(str(spec.get("parent", "")), str(spec.get("feeder", "")),
			str(spec.get("kind", "")), fields, date, "seed")
		if bool(out.get("ok", false)):
			written += 1
		index += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["index"] = index
	state["written"] = written
	if index < specs.size():
		return false
	save.put_meta(ClubLinkSeed.META_KEY, "1")
	state["result"] = {"ok": true, "skipped": false, "links": written}
	state["done"] = true
	return true
