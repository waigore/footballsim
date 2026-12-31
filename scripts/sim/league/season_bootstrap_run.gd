class_name SeasonBootstrapRun
extends RefCounted


const STEP_BUDGET_USEC := 8000


static func begin(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress",
		placements: Array = [], custom_competitions: Array = [],
		full: Variant = null) -> Dictionary:
	return {"done": false, "ok": true, "error": "", "phase": "boot", "name": name,
		"rules": rules, "seed": seed, "competitions": competitions, "status": status,
		"placements": placements, "custom_competitions": custom_competitions,
		"full": full, "save": null, "boot": {}, "seed_run": {}, "plan": []}


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	var sub_budget := budget_usec if budget_usec < 0 else mini(budget_usec, 5000)
	if phase == "boot":
		var boot: Dictionary = state["boot"]
		if boot.is_empty():
			state["boot"] = LeagueSaveBootRun.begin(str(state["name"]), state["rules"],
				int(state["seed"]), state["competitions"], str(state["status"]),
				state.get("full", null))
			return false
		if not LeagueSaveBootRun.step(boot, sub_budget):
			return false
		state["boot"] = {}
		if not bool(boot.get("ok", true)):
			return _fail(state, str(boot.get("err", "the season could not be created")))
		var save: LeagueSave = boot["save"]
		state["save"] = save
		LeagueSave.current = save
		PLDatabase.transaction("BEGIN TRANSACTION;")
		state["phase"] = "custom_comps"
		return false
	if phase == "custom_comps":
		var save_c: LeagueSave = state["save"]
		var installed := CustomCompetitionInstall.apply(save_c,
			state["custom_competitions"], state["rules"])
		if not bool(installed.get("ok", false)):
			return _fail(state, "custom competitions could not be installed: %s" % str(
				installed.get("error", "")))
		state["plan"] = (installed.get("plan", []) as Array).duplicate()
		state["phase"] = "custom_clubs"
		return false
	if phase == "custom_clubs":
		var save_p: LeagueSave = state["save"]
		var placed := CustomClubRewrite.apply(save_p, state["placements"])
		if not bool(placed.get("ok", false)):
			return _fail(state, "custom clubs could not be placed: %s" % str(
				placed.get("error", "")))
		(state["plan"] as Array).append_array(placed.get("plan", []))
		state["phase"] = "seed"
		return false
	if phase == "seed":
		var save_s: LeagueSave = state["save"]
		var sub: Dictionary = state["seed_run"]
		if sub.is_empty():
			state["seed_run"] = SeedSaveRun.begin(save_s, state["plan"])
			return false
		if not SeedSaveRun.step(sub, sub_budget):
			return false
		state["seed_run"] = {}
		if not bool(sub.get("ok", true)):
			return _fail(state, str(sub.get("error", "the market could not be seeded")))
		PLDatabase.transaction("COMMIT;")
		state["done"] = true
		return true
	state["done"] = true
	return true


static func _fail(state: Dictionary, message: String) -> bool:
	state["ok"] = false
	state["error"] = message
	state["done"] = true
	PLDatabase.transaction("ROLLBACK;")
	var save: Variant = state.get("save")
	if save is LeagueSave:
		LeagueSaveBoot.discard((save as LeagueSave).path)
	elif not (state["boot"] as Dictionary).is_empty():
		LeagueSaveBoot.discard(str(state["boot"].get("error_path", "")))
	return true
