class_name SeedSaveRun
extends RefCounted


const STEP_BUDGET_USEC := 8000


static func begin(save: LeagueSave, plan: Array = []) -> Dictionary:
	return {"done": false, "ok": true, "error": "", "save": save, "plan": plan,
		"start": str(save.rules.get("season_start", "")), "phase": "contracts",
		"sub": {}, "saved_actives": null, "result": {"ok": true}}


static func step(state: Dictionary, budget_usec: int = STEP_BUDGET_USEC) -> bool:
	if bool(state.get("done", false)):
		return true
	if not bool(state.get("ok", true)):
		state["done"] = true
		return true
	match str(state["phase"]):
		"contracts":
			return _contracts(state, budget_usec)
		"money":
			return _money(state, budget_usec)
		"staff":
			return _staff(state)
		"academy":
			return _academy(state, budget_usec)
		"youth":
			return _youth(state, budget_usec)
		"development":
			return _development(state, budget_usec)
		"constraints":
			return _constraints(state)
		"jobs":
			return _jobs(state, budget_usec)
	return _links(state, budget_usec)


static func _contracts(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		state["sub"] = MarketContractsRun.begin(save, str(state["start"]))
		return false
	if not MarketContractsRun.step(sub, budget_usec):
		return false
	state["sub"] = {}
	if not bool((sub["result"] as Dictionary).get("ok", false)):
		return _fail(state, "the contracts could not be written")
	state["phase"] = "money"
	return false


static func _money(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		state["saved_actives"] = save.actives.duplicate()
		save.actives.append_array(CustomCompetitionInstall.installed_cup_ids(save))
		state["sub"] = MarketFinanceRun.begin(save)
		return false
	if not MarketFinanceRun.step(sub, budget_usec):
		return false
	save.actives = state["saved_actives"]
	state["saved_actives"] = null
	state["sub"] = {}
	if not bool((sub["result"] as Dictionary).get("ok", false)):
		return _fail(state, "the club finances could not be written")
	state["phase"] = "staff"
	return false


static func _staff(state: Dictionary) -> bool:
	var save: LeagueSave = state["save"]
	if not CustomClubStaff.settle(save, state["plan"]):
		return _fail(state, "the custom club finances could not be written")
	save.put_meta(MarketTick.AI_KEY, "on")
	save.put_meta(JobTick.ENABLED_KEY, "on")
	state["phase"] = "academy"
	return false


static func _academy(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		state["sub"] = DevelopmentBootstrapRun.begin_academy(save)
		return false
	if not DevelopmentBootstrapRun.step(sub, budget_usec):
		return false
	state["sub"] = {}
	if not bool((sub["result"] as Dictionary).get("ok", false)):
		return _fail(state, "the club academy grades could not be written")
	state["phase"] = "youth"
	return false


static func _youth(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		var start := str(state["start"])
		var date := start if start != "" else save.current_date()
		state["sub"] = YouthIntakeRun.begin(save, 0, date, save.full_actives())
		return false
	if not YouthIntakeRun.step(sub, budget_usec):
		return false
	state["sub"] = {}
	if not bool((sub["result"] as Dictionary).get("ok", false)):
		return _fail(state, "the academy intake could not be written")
	state["phase"] = "development"
	return false


static func _development(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		state["sub"] = DevelopmentBootstrapRun.begin(save)
		return false
	if not DevelopmentBootstrapRun.step(sub, budget_usec):
		return false
	state["sub"] = {}
	if not bool((sub["result"] as Dictionary).get("ok", false)):
		return _fail(state, "the player development could not be written")
	state["phase"] = "constraints"
	return false


static func _constraints(state: Dictionary) -> bool:
	MarketConstraints.after_bootstrap()
	state["phase"] = "jobs"
	return false


static func _jobs(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		state["sub"] = JobBootstrapRun.begin(save)
		return false
	if not JobBootstrapRun.step(sub, budget_usec):
		return false
	state["sub"] = {}
	state["phase"] = "links"
	return false


static func _links(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	var sub: Dictionary = state["sub"]
	if sub.is_empty():
		state["sub"] = ClubLinkSeedRun.begin(save)
		return false
	if not ClubLinkSeedRun.step(sub, budget_usec):
		return false
	state["sub"] = {}
	state["done"] = true
	state["result"] = {"ok": true}
	return true


static func _fail(state: Dictionary, message: String) -> bool:
	state["ok"] = false
	state["error"] = message
	state["result"] = {"ok": false, "error": message}
	state["done"] = true
	return true
